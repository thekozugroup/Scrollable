use super::{validate_preference, validate_triage, Store, COLUMNS};
use anyhow::{ensure, Context, Result};
use chrono::{DateTime, SecondsFormat, Utc};
use csv::StringRecord;
use rusqlite::{Transaction, TransactionBehavior};
use serde::Deserialize;
use serde_json::{json, Map, Value};
use std::{
    collections::{HashMap, HashSet},
    fs,
    io::Read,
    path::{Component, Path, PathBuf},
};

const HEADERS: &str = "capture_id,external_id,schema_version,type,title,description,user_note,source_kind,source_url,domain,source_app,source_file_name,tags,spaces,space_ids,primary_space,primary_space_id,created_at,updated_at,device_name,pinned_at,later_at,deleted_at,note_path,note_url,asset_path,asset_url,mime_type,original_filename,source_json,organization_json,state_json,content_json,files_json,comments_json,ai_suggested_title,ai_suggested_tags,ai_suggested_spaces,ai_tldr,ai_source_fingerprint,ai_processor_version,ai_generated_at";

#[derive(Deserialize, Default, PartialEq, Eq)]
#[serde(rename_all = "lowercase")]
enum DuplicateAction {
    #[default]
    Skip,
    Update,
    Copy,
}

#[derive(Deserialize)]
struct ImportOptions {
    #[serde(default)]
    duplicates: DuplicateAction,
    #[serde(default = "enabled")]
    preserve_ids: bool,
    #[serde(default = "enabled")]
    create_spaces: bool,
    #[serde(default)]
    download_hosted: bool,
    #[serde(default)]
    hosted_files: HashMap<String, PathBuf>,
}

fn enabled() -> bool {
    true
}

struct ImportRow {
    id: Option<String>,
    created_at: Option<i64>,
    updated_at: Option<i64>,
    device_name: Option<String>,
    fields: Map<String, Value>,
    space_ids: Option<Vec<String>>,
    attachment: Option<PathBuf>,
    inline_image: Option<PathBuf>,
    omitted: Vec<&'static str>,
    hosted_assets: Vec<(String, &'static str)>,
}

impl Store {
    pub(super) fn transfer(&self, op: &str, args: &Map<String, Value>) -> Result<Value> {
        let path = Path::new(super::required(args, "path")?);
        if op == "csv_export" {
            return self.export_csv(path);
        }
        let options: ImportOptions = serde_json::from_value(Value::Object(args.clone()))?;
        let csv_path = if path.is_dir() {
            path.join("captures.csv")
        } else {
            path.to_owned()
        };
        let csv_path = csv_path.canonicalize()?;
        ensure!(csv_path.is_file(), "CSV input must be a regular file");
        let root = csv_path.parent().context("CSV needs a parent folder")?;
        let mut reader = csv::Reader::from_path(&csv_path)?;
        let headers = reader.headers()?.clone();
        let columns: HashMap<_, _> = headers
            .iter()
            .enumerate()
            .map(|(i, name)| (name, i))
            .collect();
        ensure!(columns.len() == headers.len(), "duplicate CSV column name");
        ensure!(columns.contains_key("type"), "CSV requires the type column");

        let preview = op == "csv_preview";
        let (mut valid, mut skipped, mut invalid) = (0, 0, 0);
        let mut valid_rows = 0;
        let mut seen = HashSet::new();
        let mut hosted_seen = HashSet::new();
        let mut hosted_assets = Vec::new();
        let mut problems = Vec::new();
        for record in reader.records() {
            if record.as_ref().is_err_and(|error| error.is_io_error()) {
                return Err(record.unwrap_err().into());
            }
            let line = match &record {
                Ok(row) => row.position(),
                Err(err) => err.position(),
            }
            .map_or(0, |position| position.line());
            let parsed = record.map_err(anyhow::Error::from).and_then(|record| {
                if record.iter().all(|field| field.trim().is_empty()) {
                    return Ok(None);
                }
                let id = csv_cell(&record, &columns, "capture_id").trim();
                let check_duplicate =
                    options.preserve_ids && options.duplicates == DuplicateAction::Skip;
                let exists = options.preserve_ids
                    && !id.is_empty()
                    && (super::capture_deletion::retired(&self.db, id)?
                        || (check_duplicate && has_capture(&self.db, id)?));
                let files = (!preview && !exists).then_some(&options.hosted_files);
                let Some(row) = parse_row(&record, &columns, root, options.download_hosted, files)?
                else {
                    return Ok(None);
                };
                if !exists {
                    resolve_csv_spaces(&self.db, &row, &options, false)?;
                }
                Ok(Some((row, exists)))
            });
            match parsed {
                Ok(Some((mut row, exists))) => {
                    valid_rows += 1;
                    if !options.preserve_ids {
                        row.id = None;
                    }
                    let accepted = if exists {
                        false
                    } else if preview {
                        let accepted = if let (DuplicateAction::Skip, Some(id)) =
                            (&options.duplicates, &row.id)
                        {
                            seen.insert(id.clone())
                        } else {
                            true
                        };
                        if accepted {
                            for (url, kind) in row.hosted_assets {
                                if hosted_seen.insert((url.clone(), kind)) {
                                    ensure!(
                                        hosted_seen.len() <= 100,
                                        "CSV preview exceeds 100 hosted assets"
                                    );
                                    hosted_assets.push(json!({"url":url,"kind":kind}));
                                }
                            }
                        }
                        accepted
                    } else {
                        self.import_csv_row(row, &options)?
                    };
                    if accepted {
                        valid += 1
                    } else {
                        skipped += 1
                    }
                }
                Ok(None) => skipped += 1,
                Err(error) => {
                    invalid += 1;
                    if problems.len() < 3 {
                        problems.push(format!("Row {line}: {error:#}"));
                    }
                }
            }
        }
        let mut result = if preview {
            json!({"valid":valid,"valid_rows":valid_rows,"invalid":invalid,"skipped":skipped,"problems":problems})
        } else {
            json!({"imported":valid,"invalid":invalid,"skipped":skipped})
        };
        if options.download_hosted {
            if preview {
                result["hosted_assets"] = json!(hosted_assets);
            } else {
                result["problems"] = json!(problems);
            }
        }
        Ok(result)
    }

    fn import_csv_row(&self, mut row: ImportRow, options: &ImportOptions) -> Result<bool> {
        let mut inline_image = row
            .inline_image
            .as_deref()
            .map(|path| self.stage_inline_image(path))
            .transpose()?;
        let mut attachment = row
            .attachment
            .as_deref()
            .map(|path| self.copy_attachment(path))
            .transpose()?;
        let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
        if let Some(id) = &row.id {
            if super::capture_deletion::retired(&tx, id)? {
                return Ok(false);
            }
        }
        let exists = row
            .id
            .as_ref()
            .map(|id| has_capture(&tx, id))
            .transpose()?
            .unwrap_or(false);
        if exists && options.duplicates == DuplicateAction::Skip {
            return Ok(false);
        }
        let updating = exists && options.duplicates == DuplicateAction::Update;
        let id: String = match row.id.take() {
            Some(id) if !exists || updating => id,
            _ => tx.query_row("SELECT lower(hex(randomblob(16)))", [], |row| row.get(0))?,
        };
        row.fields.insert(
            "spaces".into(),
            json!(resolve_csv_spaces(&tx, &row, options, true)?),
        );
        if updating {
            row.fields.insert("id".into(), Value::String(id.clone()));
            for field in row.omitted {
                row.fields.remove(field);
            }
        }
        let mut device_name = row.device_name.as_deref();
        if updating && device_name.is_some() && self.read(&tx, &id)?.device_name.is_some() {
            device_name = None;
        }
        self.write_capture_with_device(
            &tx,
            if updating { "update" } else { "save" },
            &row.fields,
            attachment.as_ref(),
            (!updating).then_some((&id, row.created_at)),
            device_name,
        )?;
        if inline_image.is_some() {
            self.set_inline_image(&tx, &id, inline_image.as_ref())?;
        }
        super::agent_write::patch_source_metadata(&tx, &id, &row.fields)?;
        if let Some(updated_at) = row.updated_at.or_else(|| {
            (!updating)
                .then_some(row.created_at)
                .flatten()
                .map(|created| created * 1000)
        }) {
            Self::restore_capture_timestamp(&tx, &id, updated_at)?;
        }
        tx.commit()?;
        if let Some(file) = &mut attachment {
            file.disable_cleanup(true);
        }
        if let Some(file) = &mut inline_image {
            file.disable_cleanup(true);
        }
        Ok(true)
    }

    fn export_csv(&self, destination: &Path) -> Result<Value> {
        let name = destination
            .file_name()
            .context("export folder name is required")?;
        let parent = destination
            .parent()
            .filter(|path| !path.as_os_str().is_empty())
            .unwrap_or_else(|| Path::new("."))
            .canonicalize()?;
        let destination = parent.join(name);
        ensure!(!destination.exists(), "export destination already exists");
        let stage = tempfile::Builder::new()
            .prefix(".scrollable-csv-")
            .tempdir_in(&parent)?;
        let notes = stage.path().join("notes");
        let assets = stage.path().join("assets");
        fs::create_dir(&notes)?;
        fs::create_dir(&assets)?;
        let mut writer = csv::Writer::from_path(stage.path().join("captures.csv"))?;
        let headers: Vec<_> = HEADERS.split(',').collect();
        writer.write_record(&headers)?;

        let mut statement = self.db.prepare(&format!(
            "SELECT {COLUMNS} FROM captures c WHERE c.trashed = 0 ORDER BY c.seq"
        ))?;
        let captures = statement.query_map([], |row| self.capture(row))?;
        let mut exported = 0;
        for capture in captures {
            let capture = capture?;
            let mut originals = capture
                .original_attachments()
                .filter(|item| item.kind != super::note_inline_image::KIND);
            let primary = originals.next();
            ensure!(
                originals.next().is_none() && primary.is_none_or(|file| file.kind == capture.kind),
                "CSV cannot preserve multi-asset posts; create a vault backup instead"
            );
            exported += 1;
            let mut note_path = String::new();
            if !capture.body.is_empty() {
                note_path = format!("notes/{exported}.md");
                fs::write(stage.path().join(&note_path), &capture.body)?;
            }
            let mut asset_path = String::new();
            let mut original_filename = String::new();
            if let Some(primary) = primary {
                let file = &primary.path;
                original_filename = primary.original_filename.clone().unwrap_or_default();
                let extension = file.extension().and_then(|ext| ext.to_str()).unwrap_or("");
                asset_path = if extension.is_empty() {
                    format!("assets/{exported}")
                } else {
                    format!("assets/{exported}.{extension}")
                };
                fs::copy(file, stage.path().join(&asset_path))?;
            }
            let files = if let Some(image) = capture
                .attachments
                .iter()
                .find(|item| item.kind == super::note_inline_image::KIND)
            {
                let path = format!("assets/{exported}-note.png");
                fs::copy(&image.path, stage.path().join(&path))?;
                json!({"scrollable":{"note_inline_image":path}}).to_string()
            } else {
                String::new()
            };
            let created_at = format_date(capture.created_at)?;
            let updated_at = DateTime::<Utc>::from_timestamp_millis(capture.updated_at)
                .context("updated_at timestamp out of range")?
                .to_rfc3339_opts(SecondsFormat::Millis, true);
            let pinned_at = if capture.favorite {
                created_at.as_str()
            } else {
                ""
            };
            let later_at = capture
                .due_at
                .map(format_date)
                .transpose()?
                .unwrap_or_default();
            let tags = capture.tags.join(";");
            let spaces = capture.spaces.join(";");
            let space_ids = capture.space_ids.join(";");
            let state = json!({"scrollable":{"kind":capture.kind,"preference":capture.preference,
                "triage":capture.triage,"due_at":capture.due_at,"favorite":capture.favorite}})
            .to_string();
            let organization =
                json!({"scrollable":{"tags":capture.tags,"spaces":capture.spaces,"space_ids":capture.space_ids,"authors":capture.authors,"attribution":capture.attribution}}).to_string();
            writer.write_record(headers.iter().map(|header| match *header {
                "capture_id" => capture.id.as_str(),
                "type" => public_kind(&capture.kind, capture.file.is_some()),
                "title" => capture.title.as_str(),
                "description" => capture.description.as_deref().unwrap_or(""),
                "user_note" => capture.user_note.as_deref().unwrap_or(""),
                "source_app" => capture.source_app.as_deref().unwrap_or(""),
                "source_url" => capture.url.as_deref().unwrap_or(""),
                "source_kind" if capture.source_file_name.is_some() => "file",
                "source_file_name" => capture.source_file_name.as_deref().unwrap_or(""),
                "tags" => &tags,
                "spaces" => &spaces,
                "space_ids" => &space_ids,
                "primary_space_id" => capture.space_ids.first().map_or("", String::as_str),
                "primary_space" => capture.space.as_deref().unwrap_or(""),
                "created_at" => &created_at,
                "updated_at" => &updated_at,
                "device_name" => capture.device_name.as_deref().unwrap_or(""),
                "pinned_at" => pinned_at,
                "later_at" => &later_at,
                "note_path" => &note_path,
                "asset_path" => &asset_path,
                "original_filename" => &original_filename,
                "organization_json" => &organization,
                "state_json" => &state,
                "files_json" => &files,
                _ => "",
            }))?;
        }
        writer.flush()?;
        drop(writer);
        fs::create_dir(&destination)?;
        if let Err(error) = fs::rename(stage.path(), &destination) {
            let _ = fs::remove_dir(&destination);
            return Err(error.into());
        }
        Ok(json!({"exported":exported}))
    }
}

fn has_capture(db: &rusqlite::Connection, id: &str) -> Result<bool> {
    Ok(db.query_row(
        "SELECT EXISTS(SELECT 1 FROM captures WHERE id = ?)",
        [id],
        |row| row.get(0),
    )?)
}

fn csv_cell<'a>(row: &'a StringRecord, columns: &HashMap<&str, usize>, name: &str) -> &'a str {
    columns.get(name).and_then(|i| row.get(*i)).unwrap_or("")
}

fn parse_row(
    row: &StringRecord,
    columns: &HashMap<&str, usize>,
    root: &Path,
    download_hosted: bool,
    hosted_files: Option<&HashMap<String, PathBuf>>,
) -> Result<Option<ImportRow>> {
    let cell = |name: &str| csv_cell(row, columns, name);
    let field = |name: &str| cell(name).trim();
    let kind = cell("type");
    ensure!(known_kind(kind), "invalid type {kind:?}");
    if !field("deleted_at").is_empty() {
        date(field("deleted_at"), "deleted_at")?;
        return Ok(None);
    }
    let mut json_fields = HashMap::new();
    for name in columns
        .keys()
        .copied()
        .filter(|name| name.ends_with("_json"))
    {
        if !field(name).is_empty() {
            let parsed: Value =
                serde_json::from_str(field(name)).with_context(|| format!("invalid {name}"))?;
            json_fields.insert(name, parsed);
        }
    }
    let empty = Value::Null;
    let state = &json_fields.get("state_json").unwrap_or(&empty)["scrollable"];
    let organization = &json_fields.get("organization_json").unwrap_or(&empty)["scrollable"];

    let mut hosted_assets = Vec::new();
    let mut file = |kind, relative: &str, remote: &str| -> Result<Option<PathBuf>> {
        if !relative.is_empty() || remote.is_empty() {
            return local_file(root, relative);
        }
        ensure!(download_hosted, "hosted downloads are disabled");
        ensure!(
            valid_hosted_url(remote),
            "invalid hosted {kind} URL: {remote:?}"
        );
        hosted_assets.push((remote.to_owned(), kind));
        let Some(files) = hosted_files else {
            return Ok(None);
        };
        let path = files
            .get(remote)
            .with_context(|| format!("missing hosted {kind} download for {remote:?}"))?;
        ensure!(
            path.is_absolute(),
            "hosted {kind} download path must be absolute"
        );
        let file = super::replica::regular_file(path)
            .with_context(|| format!("invalid hosted {kind} download"))?;
        let limit = if kind == "note" { 2 } else { 64 } * 1024 * 1024;
        ensure!(
            file.metadata()?.len() <= limit,
            "hosted {kind} exceeds the size limit"
        );
        Ok(Some(path.clone()))
    };
    let note = file("note", field("note_path"), field("note_url"))?;
    let attachment = file("asset", field("asset_path"), field("asset_url"))?;
    let hosted_note = hosted_assets.iter().any(|(_, kind)| *kind == "note");
    let pending_note = hosted_note && note.is_none();
    let body = match note {
        Some(path) if hosted_note => {
            let mut body = String::new();
            super::replica::regular_file(&path)?
                .take(2 * 1024 * 1024 + 1)
                .read_to_string(&mut body)
                .context("read UTF-8 hosted note")?;
            ensure!(
                body.len() <= 2 * 1024 * 1024,
                "hosted note exceeds the size limit"
            );
            body
        }
        Some(path) => fs::read_to_string(path).context("read UTF-8 note")?,
        None => String::new(),
    };
    let user_note = cell("user_note");
    let url = field("source_url");
    let title = [cell("title"), field("original_filename"), url]
        .into_iter()
        .find(|value| !value.trim().is_empty())
        .unwrap_or(kind);
    let mut spaces = names(&organization["spaces"], cell("spaces"))?;
    let primary = field("primary_space");
    if !primary.is_empty() && organization["spaces"].is_null() {
        spaces.retain(|space| !space.eq_ignore_ascii_case(primary));
        spaces.insert(0, primary.to_owned());
    }
    let space_ids = if let Some(value) = organization.get("space_ids") {
        ensure!(
            organization.get("spaces").is_some(),
            "Space IDs require ordered labels"
        );
        let ids: Vec<String> = serde_json::from_value(value.clone())?;
        ensure!(
            ids.len() == spaces.len(),
            "Space ID and label counts differ"
        );
        let mut seen = HashSet::new();
        ensure!(
            ids.iter()
                .all(|id| valid_transfer_space_id(id) && seen.insert(id)),
            "invalid or duplicate Space ID"
        );
        if columns.contains_key("spaces") {
            ensure!(
                cell("spaces") == spaces.join(";"),
                "CSV Space labels disagree with metadata"
            );
        }
        if columns.contains_key("space_ids") {
            ensure!(
                cell("space_ids") == ids.join(";"),
                "CSV Space IDs disagree with metadata"
            );
        }
        if columns.contains_key("primary_space_id") {
            ensure!(
                field("primary_space_id") == ids.first().map_or("", String::as_str),
                "primary Space ID disagrees with membership order"
            );
        }
        if columns.contains_key("primary_space") {
            ensure!(
                cell("primary_space") == spaces.first().map_or("", String::as_str),
                "primary Space label disagrees with membership order"
            );
        }
        Some(ids)
    } else {
        None
    };
    let tags = names(&organization["tags"], cell("tags"))?;
    let created_at = date(field("created_at"), "created_at")?;
    let updated_at = if field("updated_at").is_empty() {
        None
    } else {
        Some(
            DateTime::parse_from_rfc3339(field("updated_at"))
                .context("invalid updated_at timestamp")?
                .timestamp_millis(),
        )
    };
    let favorite = state["favorite"]
        .as_bool()
        .unwrap_or(date(field("pinned_at"), "pinned_at")?.is_some());
    let later_at = date(field("later_at"), "later_at")?;
    let due_at = if state.get("due_at").is_some() {
        state["due_at"].as_i64()
    } else {
        later_at
    };
    let triage = state["triage"]
        .as_str()
        .unwrap_or(if later_at.is_some() || !spaces.is_empty() {
            "archive"
        } else {
            "inbox"
        });
    let preference = state["preference"]
        .as_str()
        .or_else(|| {
            columns
                .contains_key("preference")
                .then(|| field("preference"))
                .filter(|value| !value.is_empty())
        })
        .unwrap_or("neutral");
    validate_triage(triage)?;
    validate_preference(preference)?;
    let kind = state["kind"]
        .as_str()
        .filter(|kind| !kind.trim().is_empty())
        .unwrap_or(kind);
    let inline_image = json_fields
        .get("files_json")
        .and_then(|files| files.get("scrollable")?.get(super::note_inline_image::KIND))
        .map(|value| -> Result<PathBuf> {
            ensure!(
                if pending_note {
                    matches!(kind, "note" | "markdown" | "md")
                } else {
                    super::note_inline_image::accepts_image(kind, &body)
                },
                "invalid inline note image marker"
            );
            let relative = value.as_str().context("invalid inline note image path")?;
            let path = local_file(root, relative)?.context("missing inline note image path")?;
            super::note_inline_image::png_bytes(super::replica::regular_file(&path)?)?;
            Ok(path)
        })
        .transpose()?;
    let mut fields = json!({"title":title,"kind":kind,"body":body,"url":(!url.is_empty()).then_some(url),
        "spaces":spaces,"tags":tags,"preference":preference,"triage":triage,"due_at":due_at,"favorite":favorite});
    if columns.contains_key("user_note") {
        fields["user_note"] = json!((!user_note.trim().is_empty()).then_some(user_note));
    }
    // Older exports included these headers but left the cells blank.
    for key in ["description", "source_app"] {
        if !field(key).is_empty() {
            fields[key] = json!(cell(key));
        }
    }
    if field("source_kind") == "file" && !field("source_file_name").is_empty() {
        let name = super::attachments::validate_display_name(Some(cell("source_file_name")))?;
        fields["source_file_name"] = json!(name);
    }
    if let Some(value) = organization.get("authors") {
        let authors: Vec<super::authors::Author> = serde_json::from_value(value.clone())?;
        super::authors::validate(&authors)?;
        fields["authors"] = value.clone();
    }
    if let Some(value) = organization.get("attribution") {
        ensure!(value.is_null() || value.is_string(), "invalid attribution");
        fields["attribution"] = value.clone();
    }
    if let Some(path) = &attachment {
        let supplied = field("original_filename");
        fields["original_filename"] = json!(super::attachments::display_name(
            (!supplied.is_empty()).then_some(supplied),
            path
        )?);
    } else if hosted_assets.iter().any(|(_, kind)| *kind == "asset") {
        let supplied = field("original_filename");
        super::attachments::validate_display_name((!supplied.is_empty()).then_some(supplied))?;
    }
    let id = field("capture_id");
    Ok(Some(ImportRow {
        id: (!id.is_empty()).then(|| id.to_owned()),
        omitted: [
            ("body", !field("note_path").is_empty() || hosted_note),
            ("title", !field("title").is_empty()),
            (
                "favorite",
                columns.contains_key("pinned_at") || state.get("favorite").is_some(),
            ),
            (
                "preference",
                columns.contains_key("preference") || state.get("preference").is_some(),
            ),
            (
                "triage",
                columns.contains_key("later_at") || state.get("triage").is_some(),
            ),
            (
                "due_at",
                columns.contains_key("later_at") || state.get("due_at").is_some(),
            ),
            ("url", columns.contains_key("source_url")),
            (
                "tags",
                columns.contains_key("tags") || organization.get("tags").is_some(),
            ),
            (
                "spaces",
                columns.contains_key("spaces")
                    || columns.contains_key("primary_space")
                    || organization.get("spaces").is_some(),
            ),
        ]
        .into_iter()
        .filter_map(|(name, provided)| (!provided).then_some(name))
        .collect(),
        created_at,
        updated_at,
        device_name: (!field("device_name").is_empty()).then(|| cell("device_name").to_owned()),
        space_ids,
        fields: fields.as_object().unwrap().clone(),
        attachment,
        inline_image,
        hosted_assets,
    }))
}

fn valid_hosted_url(url: &str) -> bool {
    let Some((scheme, rest)) = url.split_once("://") else {
        return false;
    };
    let authority = rest.split(['/', '?', '#']).next().unwrap_or("");
    (scheme.eq_ignore_ascii_case("http") || scheme.eq_ignore_ascii_case("https"))
        && !authority.is_empty()
        && !authority.contains('@')
        && url.len() <= 8_192
        && !rest.contains(|c: char| c.is_whitespace() || c.is_control() || c == '\\')
}

fn local_file(root: &Path, relative: &str) -> Result<Option<PathBuf>> {
    if relative.is_empty() {
        return Ok(None);
    }
    let relative = Path::new(relative);
    ensure!(
        relative
            .components()
            .all(|part| matches!(part, Component::Normal(_) | Component::CurDir)),
        "asset or note must use a relative path inside the CSV folder"
    );
    let path = root
        .join(relative)
        .canonicalize()
        .context("asset or note path not found")?;
    ensure!(
        path.starts_with(root) && path.is_file(),
        "asset or note must be a file inside the CSV folder"
    );
    Ok(Some(path))
}

fn valid_transfer_space_id(id: &str) -> bool {
    matches!(id.len(), 32 | 64)
        && id
            .bytes()
            .all(|c| c.is_ascii_digit() || (b'a'..=b'f').contains(&c))
}

pub(super) fn restore_space_identity(
    db: &rusqlite::Connection,
    id: &str,
    label: &str,
    color: Option<&str>,
    icon: Option<&str>,
    create: bool,
    write: bool,
) -> Result<bool> {
    use rusqlite::OptionalExtension;
    ensure!(valid_transfer_space_id(id), "invalid Space ID");
    ensure!(
        !label.trim().is_empty() && label.len() <= 16384 && !label.contains('\0'),
        "invalid Space label"
    );
    let existing: Option<String> = db
        .query_row("SELECT name FROM spaces WHERE sync_id = ?", [id], |row| {
            row.get(0)
        })
        .optional()?;
    if let Some(existing) = existing {
        ensure!(
            existing == label,
            "Space ID {id} has stored label {existing:?}, not {label:?}"
        );
        return Ok(true);
    }
    if !create {
        return Ok(false);
    }
    let deleted = db.query_row(
        "SELECT EXISTS(SELECT 1 FROM space_replica_properties WHERE id = ? AND field = 'deleted' AND value = '1')",
        [id], |row| row.get::<_, bool>(0),
    )?;
    ensure!(!deleted, "Space ID {id} was deleted");
    if write {
        db.execute(
            "INSERT INTO spaces(sync_id, name, color, icon) VALUES (?, ?, ?, ?)",
            (id, label, color, icon),
        )?;
    }
    Ok(true)
}

fn resolve_csv_spaces(
    db: &rusqlite::Connection,
    row: &ImportRow,
    options: &ImportOptions,
    write: bool,
) -> Result<Vec<String>> {
    let labels = row.fields["spaces"]
        .as_array()
        .context("invalid CSV spaces")?;
    let mut resolved = Vec::with_capacity(labels.len());
    for (index, label) in labels.iter().enumerate() {
        let label = label.as_str().context("invalid Space label")?;
        if let Some(ids) = &row.space_ids {
            let id = &ids[index];
            if restore_space_identity(db, id, label, None, None, options.create_spaces, write)? {
                resolved.push(id.clone());
            }
        } else {
            let mut query = db.prepare(
                "SELECT sync_id FROM spaces WHERE name = ? COLLATE NOCASE ORDER BY sync_id",
            )?;
            let ids = query
                .query_map([label], |row| row.get::<_, String>(0))?
                .collect::<rusqlite::Result<Vec<_>>>()?;
            ensure!(
                ids.len() <= 1,
                "Space label {label:?} is ambiguous; use an ID-bearing export ({})",
                ids.join(", ")
            );
            if let Some(id) = ids.into_iter().next() {
                resolved.push(id);
            } else if options.create_spaces {
                if write {
                    resolved.push(db.query_row(
                        "INSERT INTO spaces(name) VALUES (?) RETURNING sync_id",
                        [label],
                        |row| row.get(0),
                    )?);
                } else {
                    ensure!(
                        label.len() <= 16384 && !label.contains('\0'),
                        "invalid Space label"
                    );
                }
            }
        }
    }
    Ok(resolved)
}

fn names(extension: &Value, plain: &str) -> Result<Vec<String>> {
    if extension.is_null() {
        return Ok(plain
            .split(';')
            .map(str::trim)
            .filter(|name| !name.is_empty())
            .map(str::to_owned)
            .collect());
    }
    let names: Vec<String> = serde_json::from_value(extension.clone())?;
    ensure!(
        names.iter().all(|name| !name.trim().is_empty()),
        "blank tag or space name"
    );
    Ok(names)
}

fn date(value: &str, column: &str) -> Result<Option<i64>> {
    if value.is_empty() {
        return Ok(None);
    }
    Ok(Some(
        DateTime::parse_from_rfc3339(value)
            .with_context(|| format!("invalid {column} timestamp"))?
            .timestamp(),
    ))
}

fn format_date(seconds: i64) -> Result<String> {
    Ok(DateTime::<Utc>::from_timestamp(seconds, 0)
        .context("timestamp out of range")?
        .to_rfc3339_opts(SecondsFormat::Secs, true))
}

fn known_kind(kind: &str) -> bool {
    matches!(
        kind,
        "note"
            | "quote"
            | "link"
            | "article"
            | "product"
            | "social"
            | "image"
            | "pdf"
            | "video"
            | "audio"
            | "voiceNote"
            | "file"
            | "color"
    )
}

fn public_kind(kind: &str, attachment: bool) -> &str {
    if known_kind(kind) {
        kind
    } else if attachment {
        "file"
    } else {
        "note"
    }
}
