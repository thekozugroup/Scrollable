//! Reader for extracted library archives.
use super::{reader_articles::ReaderArticle, *};
use chrono::DateTime;
use rusqlite::OptionalExtension;
use serde_json::json;
use sha2::{Digest, Sha256};
use std::collections::{BTreeMap, HashSet};
use std::io::Read;
use std::path::Component;

const MAX_JSON: u64 = 16 * 1024 * 1024;
const MAX_THUMBNAIL: u64 = 8 * 1024 * 1024;
const MAX_COLORS: u64 = 16 * 1024;
const MAX_NOTE: u64 = 32 * 1024 * 1024;
const MAX_ANNOTATION_PROVENANCE: usize = 64 * 1024;

type Fields = Map<String, Value>;
type VideoSidecar = (&'static str, &'static str, &'static str, Vec<u8>, String);

#[derive(Clone)]
struct ImportedSpace {
    name: String,
    color: Option<String>,
    icon: Option<String>,
    deleted: bool,
    smart_query: Value,
}

struct Record {
    id: String,
    created: i64,
    updated: i64,
    trash_expires_at: Option<i64>,
    opened: Option<i64>,
    fields: Value,
    memberships: Vec<(String, ImportedSpace)>,
    authors: Vec<(String, String)>,
    primary: Option<PathBuf>,
    asset_hash: Option<String>,
    thumbnail: Option<(Vec<u8>, String)>,
    colors: Option<(Vec<u8>, String)>,
    text: Option<(Vec<u8>, String)>,
    video_sidecars: Vec<VideoSidecar>,
    reader_article: Option<ReaderArticle>,
    reader_files: Vec<VideoSidecar>,
    link_images: Vec<(&'static str, Vec<u8>, String, Option<String>)>,
    cover_mode: Option<&'static str>,
    fingerprint_before_link_images: String,
    legacy_fingerprint: String,
    fingerprint_without_text: String,
    fingerprint: String,
    source_receipt: Value,
    comments: Vec<ImportedAnnotation>,
}

struct ImportedAnnotation {
    kind: &'static str,
    text: String,
    created: i64,
    quote: Option<String>,
    page: Option<i64>,
    provenance: Value,
}

impl Store {
    pub(super) fn archive_transfer(&self, op: &str, path: &Path) -> Result<Value> {
        let root = path.canonicalize()?;
        let target = self.files.parent().context("vault directory missing")?;
        ensure!(
            !root.starts_with(target) && !target.starts_with(&root),
            "Select an extracted archive outside the active vault"
        );
        if root.join("captures").is_dir() && root.join(".config/vault.json").is_file() {
            bail!("This is an older library format. Export a copy in the current archive format, then select the extracted folder");
        }
        let shared = confined(&root, Path::new("System/shared"), true)?;
        let manifest = read_json(&confined(&shared, Path::new("vault.json"), false)?)?;
        ensure!(
            manifest["schemaVersion"] == 1
                && manifest["app"]["minimumSupportedVersion"]
                    .as_str()
                    .is_some_and(|v| v.starts_with("2.")),
            "unsupported library archive manifest"
        );
        let vault_id = identity(&manifest["vaultId"], "vault_")?;
        let spaces = load_spaces(&shared)?;
        let authors = load_authors(&shared)?;
        let library = confined(&root, Path::new("Library"), true)?;
        let mut candidates = BTreeMap::<String, Vec<(usize, PathBuf)>>::new();
        let mut years = children(&library)?;
        years.sort_unstable();
        let mut layout = Sha256::new();
        let mut size = 0;
        for year in years {
            let mut months = children(&year)?;
            months.sort_unstable();
            for month in months {
                for capture in children(&month)? {
                    let name = capture
                        .file_name()
                        .and_then(|name| name.to_str())
                        .unwrap_or("");
                    let relative = capture
                        .strip_prefix(&library)?
                        .as_os_str()
                        .as_encoded_bytes();
                    layout.update((relative.len() as u64).to_be_bytes());
                    layout.update(relative);
                    candidates
                        .entry(name.to_owned())
                        .or_default()
                        .push((size, capture));
                    size += 1;
                }
            }
        }
        let layout = format!("{:x}", layout.finalize());

        let preview = op == "archive_preview";
        let (mut valid, mut imported, mut skipped, mut invalid) = (0, 0, 0, 0);
        let mut problems = Vec::new();
        let (new_spaces, skipped_spaces, invalid_spaces) =
            self.transfer_archive_spaces(vault_id, &spaces, &authors, preview, &mut problems)?;
        for (id, paths) in candidates {
            let result = (|| -> Result<Option<bool>> {
                let (rank, path) = match paths.as_slice() {
                    [one] => one,
                    [first, second] => complete_image_copy(&library, &id, first, second)?,
                    _ => bail!("duplicate capture identity in source"),
                };
                let relative = path.strip_prefix(&library)?;
                let directory = confined(&library, relative, true)?;
                let mut record = parse_record(&directory, &id, &spaces, &authors)?;
                let created = parse_date(&record.source_receipt["createdAt"], "createdAt")?
                    .context("missing creation date")?;
                if relative.parent() == Some(Path::new(&created.format("%Y/%m").to_string())) {
                    record.source_receipt["browseOrder"] =
                        json!({"layout":layout,"rank":rank,"size":size});
                }
                if let Some(missing_receipt_fields) = check_identity(&self.db, vault_id, &record)? {
                    if !preview && missing_receipt_fields {
                        backfill_source_receipt(&self.db, vault_id, &record)?;
                    }
                    return Ok(None);
                }
                if preview {
                    check_author_collisions(&self.db, &record.authors)?;
                }
                for (id, space) in &record.memberships {
                    super::transfer::restore_space_identity(
                        &self.db,
                        &source_space_id(vault_id, id),
                        &space.name,
                        space.color.as_deref(),
                        space.icon.as_deref(),
                        true,
                        false,
                    )?;
                }
                if !preview {
                    return self
                        .import_archive_record(vault_id, record)
                        .map(|saved| saved.then_some(true));
                }
                Ok(Some(false))
            })();
            match result {
                Ok(Some(true)) => imported += 1,
                Ok(Some(false)) => valid += 1,
                Ok(None) => skipped += 1,
                Err(error) => {
                    invalid += 1;
                    if problems.len() < 10 {
                        problems.push(format!("{id}: {error:#}"));
                    }
                }
            }
        }
        Ok(if preview {
            json!({"valid":valid,"skipped":skipped,"invalid":invalid,"problems":problems,
                "spaces":{"valid":new_spaces,"skipped":skipped_spaces,"invalid":invalid_spaces}})
        } else {
            json!({"imported":imported,"skipped":skipped,"invalid":invalid,"problems":problems,
                "spaces":{"imported":new_spaces,"skipped":skipped_spaces,"invalid":invalid_spaces}})
        })
    }

    fn transfer_archive_spaces(
        &self,
        vault: &str,
        spaces: &BTreeMap<String, ImportedSpace>,
        authors: &BTreeMap<String, String>,
        preview: bool,
        problems: &mut Vec<String>,
    ) -> Result<(usize, usize, usize)> {
        let behavior = if preview {
            TransactionBehavior::Deferred
        } else {
            TransactionBehavior::Immediate
        };
        let tx = Transaction::new_unchecked(&self.db, behavior)?;
        let (mut new, mut skipped, mut invalid) = (0, 0, 0);
        {
            let mut known = tx.prepare(
                "SELECT EXISTS(SELECT 1 FROM spaces WHERE sync_id = ?1)
                    OR EXISTS(SELECT 1 FROM space_replica_properties
                              WHERE id = ?1 AND field = 'deleted' AND value = '1')",
            )?;
            for (source_id, space) in spaces.iter().filter(|(_, space)| !space.deleted) {
                let id = source_space_id(vault, source_id);
                let exists = if space.smart_query.is_null() {
                    known.query_row([&id], |row| row.get::<_, bool>(0))?
                } else {
                    tx.query_row(
                        "SELECT EXISTS(SELECT 1 FROM archive_smart_view_imports WHERE id = ?1)
                            OR EXISTS(SELECT 1 FROM smart_views WHERE id = ?1)",
                        [&id], |row| row.get::<_, bool>(0),
                    )?
                };
                if exists {
                    skipped += 1;
                    continue;
                }
                let restored = if space.smart_query.is_null() {
                    super::transfer::restore_space_identity(
                        &tx, &id, &space.name, space.color.as_deref(), space.icon.as_deref(), true, !preview,
                    ).map(|_| ())
                } else {
                    archive_smart_filters(&space.smart_query, authors, vault, spaces)
                        .and_then(|filters| self.restore_archive_smart_view(&tx, &id, space, &filters, preview))
                };
                match restored {
                    Ok(()) => new += 1,
                    Err(error) => {
                        invalid += 1;
                        if problems.len() < 10 {
                            problems.push(format!("{source_id}: {error:#}"));
                        }
                    }
                }
            }
        }
        tx.commit()?;
        Ok((new, skipped, invalid))
    }

    fn restore_archive_smart_view(
        &self,
        tx: &Transaction<'_>,
        id: &str,
        space: &ImportedSpace,
        filters: &Value,
        preview: bool,
    ) -> Result<()> {
        let filters = self.saved_filters(filters)?;
        let color = space.color.as_deref().map(color_search::normalized).transpose()?;
        if !preview {
            tx.execute_batch("SAVEPOINT import_smart_view")?;
            let result = (|| -> Result<()> {
                tx.execute("INSERT INTO smart_views(id, name, filters, sidebar_color) VALUES (?, ?, ?, ?)",
                    params![id, space.name, filters, color])?;
                tx.execute("INSERT INTO archive_smart_view_imports(id) VALUES (?)", [id])?;
                Ok(())
            })();
            if result.is_err() {
                tx.execute_batch("ROLLBACK TO import_smart_view")?;
            }
            tx.execute_batch("RELEASE import_smart_view")?;
            result?;
        }
        Ok(())
    }

    pub(super) fn imported_find_sample_ids(&self, args: &Fields) -> Result<Vec<String>> {
        let (filter, values) = self.capture_filter(args)?;
        // Use the recorded order only when one complete layout accounts for every eligible capture.
        let mut statement = self.db.prepare(&format!(
            "WITH eligible AS MATERIALIZED (
                SELECT c.id, r.vault_id,
                       json_extract(r.source_dates, '$.browseOrder.layout') AS layout,
                       json_extract(r.source_dates, '$.browseOrder.rank') AS rank,
                       json_extract(r.source_dates, '$.browseOrder.size') AS size
                FROM captures c LEFT JOIN archive_imports r ON r.capture_id = c.id {filter}
             ), cohort AS (
                SELECT min(vault_id) AS vault_id, min(layout) AS layout, min(size) AS size
                FROM eligible
                HAVING count(rank) = count(*) AND min(vault_id) = max(vault_id)
                   AND min(layout) = max(layout) AND min(size) = max(size)
             )
             SELECT eligible.id FROM eligible CROSS JOIN cohort
             WHERE cohort.size = (
                SELECT count(*) FROM archive_imports r WHERE r.vault_id = cohort.vault_id
                AND json_extract(r.source_dates, '$.browseOrder.layout') = cohort.layout
             )
             ORDER BY eligible.rank LIMIT 3"
        ))?;
        let rows = statement.query_map(params_from_iter(values), |row| row.get(0))?;
        Ok(rows.collect::<rusqlite::Result<_>>()?)
    }

    fn import_archive_record(&self, vault: &str, mut record: Record) -> Result<bool> {
        let mut attachment = record
            .primary
            .as_deref()
            .map(|path| self.copy_attachment(path))
            .transpose()?;
        if let Some(file) = attachment.as_ref() {
            ensure!(
                Some(file_hash(file.path())?) == record.asset_hash,
                "source attachment changed during import"
            );
        }
        let mut files = Vec::new();
        let kind = required(record.fields.as_object().context("capture fields")?, "kind")?;
        let (text_role, text_name) = if kind == "image" {
            (IMAGE_OCR_KIND, "ocr.txt")
        } else {
            (PDF_TEXT_KIND, "extracted-text.txt")
        };
        let derived = [
            (&record.thumbnail, PDF_THUMBNAIL_KIND, ".png", "thumb.png"),
            (&record.colors, IMAGE_COLORS_KIND, ".json", "colors.json"),
            (&record.text, text_role, ".txt", text_name),
        ];
        for (role, suffix, name, bytes) in derived
            .into_iter()
            .filter_map(|(file, role, suffix, name)| {
                Some((role, suffix, name, file.as_ref()?.0.as_slice()))
            })
            .chain(
                record
                    .video_sidecars
                    .iter()
                    .chain(&record.reader_files)
                    .map(|(role, suffix, name, bytes, _)| {
                        (*role, *suffix, *name, bytes.as_slice())
                    }),
            )
            .chain(
                record
                    .link_images
                    .iter()
                    .map(|(role, bytes, _, _)| (*role, ".png", "image.png", bytes.as_slice())),
            )
        {
            if let Some(original) = attachment.take() {
                files.push((
                    kind.to_owned(),
                    original,
                    record.fields["original_filename"]
                        .as_str()
                        .map(str::to_owned),
                ));
            }
            let mut file = tempfile::Builder::new()
                .suffix(suffix)
                .tempfile_in(&self.files)?;
            std::io::Write::write_all(file.as_file_mut(), bytes)?;
            file.as_file().sync_all()?;
            File::open(&self.files)?.sync_all()?;
            let original_name = match record
                .link_images
                .iter()
                .find(|(kind, _, _, _)| *kind == role)
            {
                Some((_, _, _, original_name)) => original_name.clone(),
                None => Some(name.to_owned()),
            };
            files.push((role.to_owned(), file, original_name));
        }
        let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
        if let Some(missing_receipt_fields) = check_identity(&tx, vault, &record)? {
            if missing_receipt_fields {
                backfill_source_receipt(&tx, vault, &record)?;
            }
            tx.commit()?;
            return Ok(false);
        }
        let mut space_ids = Vec::with_capacity(record.memberships.len());
        for (id, space) in &record.memberships {
            let id = source_space_id(vault, id);
            super::transfer::restore_space_identity(
                &tx,
                &id,
                &space.name,
                space.color.as_deref(),
                space.icon.as_deref(),
                true,
                true,
            )?;
            space_ids.push(id);
        }
        record.fields["spaces"] = serde_json::json!(space_ids);
        check_author_collisions(&tx, &record.authors)?;
        self.write_capture(
            &tx,
            "save",
            record.fields.as_object().context("capture fields")?,
            attachment
                .as_ref()
                .or_else(|| files.first().map(|(_, file, _)| file)),
            Some((&record.id, Some(record.created))),
        )?;
        if !record.authors.is_empty() {
            let mut source_ids = Vec::with_capacity(record.authors.len());
            for (source_id, name) in &record.authors {
                let local_id =
                    super::authors::resolve(&tx, name)?.context("imported author is missing")?;
                source_ids.push(json!([source_id, local_id]));
            }
            record.source_receipt["authorIds"] = Value::Array(source_ids);
        }
        super::agent_write::patch_source_metadata(
            &tx,
            &record.id,
            record.fields.as_object().unwrap(),
        )?;
        if !files.is_empty() {
            self.write_attachment_set(&tx, &record.id, &files, false)?;
        }
        if let Some(mode) = record.cover_mode {
            tx.execute(
                "UPDATE captures SET link_cover = ? WHERE id = ?",
                params![mode, record.id],
            )?;
        }
        if let Some(article) = &record.reader_article {
            super::reader_articles::write_reader_article(&tx, &record.id, article)?;
        }
        let mut provenance = Map::new();
        let mut provenance_budget = MAX_ANNOTATION_PROVENANCE;
        for annotation in record.comments {
            let key: String = tx.query_row(
                "INSERT INTO annotations(capture_id,kind,text,created_at,quote,page)
                 VALUES (?,?,?,?,?,?) RETURNING key",
                params![
                    record.id,
                    annotation.kind,
                    annotation.text,
                    annotation.created,
                    annotation.quote,
                    annotation.page
                ],
                |row| row.get(0),
            )?;
            let size = serde_json::to_vec(&annotation.provenance)?.len() + key.len() + 8;
            if size <= provenance_budget {
                provenance_budget -= size;
                provenance.insert(key, annotation.provenance);
            }
        }
        if !provenance.is_empty() {
            record.source_receipt["annotationProvenance"] = Value::Object(provenance);
        }
        if let Some(deadline) = record.trash_expires_at {
            tx.execute(
                "UPDATE captures SET trash_expires_at = ? WHERE id = ?",
                params![deadline, record.id],
            )?;
        }
        Self::restore_capture_timestamp(&tx, &record.id, record.updated)?;
        if let Some(opened) = record.opened {
            tx.execute(
                "UPDATE capture_history SET opened_at = ? WHERE capture_id = ?",
                params![opened, record.id],
            )?;
        }
        tx.execute(
            "INSERT INTO archive_imports VALUES (?,?,?,?,?)",
            params![
                vault,
                record.id,
                record.id,
                record.fingerprint,
                record.source_receipt.to_string()
            ],
        )?;
        tx.commit()?;
        if let Some(file) = &mut attachment {
            file.disable_cleanup(true);
        }
        for (_, file, _) in &mut files {
            file.disable_cleanup(true);
        }
        Ok(true)
    }
}

// A matching receipt reports whether it can be filled in from this source record.
fn check_identity(db: &Connection, vault: &str, record: &Record) -> Result<Option<bool>> {
    if super::capture_deletion::retired(db, &record.id)? {
        return Ok(Some(false));
    }
    let previous: Option<(String, bool)> = db
        .query_row(
            "SELECT fingerprint, json_type(source_dates, '$.sourceSnapshot') IS NULL
                OR json_type(source_dates, '$.fileAliases') IS NULL
                OR (?3 AND json_type(source_dates, '$.browseOrder') IS NULL)
                OR (?4 AND json_extract(source_dates, '$.sourceNotePath') IS NOT 'note.md')
                OR (?5 AND json_type(source_dates, '$.enriched') IS NULL)
                OR (?6 AND json_type(source_dates, '$.fileDimensions') IS NULL)
             FROM archive_imports WHERE vault_id = ?1 AND source_id = ?2",
            params![
                vault,
                record.id,
                record.source_receipt.get("browseOrder").is_some(),
                record.source_receipt["sourceNotePath"] == "note.md",
                record.source_receipt["enriched"] == true,
                record.source_receipt.get("fileDimensions").is_some()
            ],
            |row| Ok((row.get(0)?, row.get(1)?)),
        )
        .optional()?;
    if let Some((previous, missing_snapshot)) = previous {
        ensure!(
            previous == record.fingerprint
                || previous == record.fingerprint_before_link_images
                || previous == record.fingerprint_without_text
                || previous == record.legacy_fingerprint,
            "source record changed after import; existing capture preserved"
        );
        return Ok(Some(missing_snapshot));
    }
    let exists: bool = db.query_row(
        "SELECT EXISTS(SELECT 1 FROM captures WHERE id = ?)",
        [&record.id],
        |row| row.get(0),
    )?;
    ensure!(!exists, "capture identity already exists in destination");
    Ok(None)
}
fn check_author_collisions(db: &Connection, authors: &[(String, String)]) -> Result<()> {
    let mut names = HashSet::new();
    let mut ids = HashSet::new();
    for (_, name) in authors {
        ensure!(
            names.insert(super::authors::name_key(name)),
            "duplicate author name"
        );
        if let Some(id) = super::authors::resolve(db, name)? {
            ensure!(
                ids.insert(id),
                "multiple source authors match local author {name}"
            );
        }
    }
    Ok(())
}

fn backfill_source_receipt(db: &Connection, vault: &str, record: &Record) -> Result<()> {
    db.execute(
        "UPDATE archive_imports
         SET source_dates = json_patch(json_patch(json_patch(
             json_set(source_dates,
                 '$.sourceSnapshot', coalesce(json_extract(source_dates, '$.sourceSnapshot'), json_extract(?1, '$.sourceSnapshot')),
                 '$.fileAliases', coalesce(json_extract(source_dates, '$.fileAliases'), json_extract(?1, '$.fileAliases')),
                 '$.sourceNotePath', coalesce(json_extract(source_dates, '$.sourceNotePath'), json_extract(?1, '$.sourceNotePath'))),
             CASE WHEN json_type(source_dates, '$.browseOrder') IS NULL
                       AND json_type(?1, '$.browseOrder') = 'object'
                  THEN json_object('browseOrder', json_extract(?1, '$.browseOrder'))
                  ELSE '{}' END),
             CASE WHEN json_type(source_dates, '$.enriched') IS NULL
                       AND json_extract(?1, '$.enriched') = 1
                  THEN json_object('enriched', json('true'))
                  ELSE '{}' END),
             CASE WHEN json_type(source_dates, '$.fileDimensions') IS NULL
                       AND json_type(?1, '$.fileDimensions') = 'object'
                  THEN json_object('fileDimensions', json_extract(?1, '$.fileDimensions'))
                  ELSE '{}' END)
         WHERE vault_id = ?2 AND source_id = ?3
           AND (json_type(source_dates, '$.sourceSnapshot') IS NULL
                OR json_type(source_dates, '$.fileAliases') IS NULL
                OR (json_extract(?1, '$.sourceNotePath') = 'note.md'
                    AND json_extract(source_dates, '$.sourceNotePath') IS NOT 'note.md')
                OR (json_type(?1, '$.browseOrder') IS NOT NULL
                    AND json_type(source_dates, '$.browseOrder') IS NULL)
                OR (json_extract(?1, '$.enriched') = 1
                    AND json_type(source_dates, '$.enriched') IS NULL)
                OR (json_type(?1, '$.fileDimensions') = 'object'
                    AND json_type(source_dates, '$.fileDimensions') IS NULL))
           AND fingerprint IN (?4, ?5, ?6, ?7)",
        params![
            record.source_receipt.to_string(),
            vault,
            record.id,
            record.fingerprint,
            record.fingerprint_before_link_images,
            record.fingerprint_without_text,
            record.legacy_fingerprint,
        ],
    )?;
    Ok(())
}

fn source_snapshot(data: &Value) -> Value {
    let mut snapshot = Fields::new();
    let source = &data["source"];
    for (value, key) in [
        (&source["kind"], "kind"),
        (&source["fileName"], "fileName"),
        (&data["deviceName"], "deviceName"),
    ] {
        if let Some(text) = value
            .as_str()
            .filter(|text| !text.is_empty() && text.len() <= 1024)
        {
            snapshot.insert(key.into(), json!(text));
        }
    }
    let mut metadata = Fields::new();
    for (key, shape) in [
        ("origin", Value::is_object as fn(&Value) -> bool),
        ("contexts", Value::is_array),
        ("fields", Value::is_object),
        ("attributions", Value::is_array),
    ] {
        let value = &source["metadata"][key];
        if shape(value) && value.to_string().len() <= 8 * 1024 {
            metadata.insert(key.into(), value.clone());
        }
    }
    if !metadata.is_empty() {
        snapshot.insert("metadata".into(), Value::Object(metadata));
    }
    Value::Object(snapshot)
}

fn complete_image_copy<'a>(
    library: &Path,
    id: &str,
    first: &'a (usize, PathBuf),
    second: &'a (usize, PathBuf),
) -> Result<&'a (usize, PathBuf)> {
    let read = |path: &Path| -> Result<_> {
        let directory = confined(library, path.strip_prefix(library)?, true)?;
        let data = read_json(&confined(&directory, Path::new("capture.json"), false)?)?;
        let created = parse_date(&data["createdAt"], "createdAt")?.context("missing creation date")?;
        let updated = parse_date(&data["updatedAt"], "updatedAt")?.context("missing update date")?;
        ensure!(
            data["schemaVersion"] == 1
                && data["id"] == id
                && data["type"] == "image"
                && path.strip_prefix(library)?.parent()
                    == Some(Path::new(&created.format("%Y/%m").to_string())),
            "duplicate capture identity in source"
        );
        Ok((directory, data, updated))
    };
    let first_record = read(&first.1)?;
    let second_record = read(&second.1)?;
    let (older, newer, selected) = if first_record.2 < second_record.2 {
        (first_record, second_record, second)
    } else {
        (second_record, first_record, first)
    };
    let (old_path, mut old, old_updated) = older;
    let (_, mut new, new_updated) = newer;
    // An archive can retain the pre-move image metadata after a creation-date change.
    ensure!(
        old_updated < new_updated
            && old["state"] == json!({})
            && new["state"]
                .as_object()
                .is_some_and(|state| state.keys().all(|key| key == "deleteChangedAt")),
        "duplicate capture identity in source"
    );
    for entry in fs::read_dir(old_path)? {
        let entry = entry?;
        if entry.file_name() == "capture.json" {
            continue;
        }
        ensure!(
            entry.file_name() == "files"
                && entry.file_type()?.is_dir()
                && fs::read_dir(entry.path())?.next().is_none(),
            "duplicate capture identity in source"
        );
    }
    let old_files = array(&old["files"], "files")?;
    let new_files = array(&new["files"], "files")?;
    ensure!(
        old_files.len() == new_files.len()
            && old_files.iter().any(|file| file["kind"] == "original" && file["checksum"].is_string()),
        "duplicate capture identity in source"
    );
    for (old_file, new_file) in old_files.iter().zip(new_files) {
        let mut comparable = new_file.clone();
        if matches!(old_file["kind"].as_str(), Some("colors" | "ocr"))
            && old_file.get("checksum").is_none()
        {
            let fields = comparable.as_object_mut().context("invalid file record")?;
            fields.remove("checksum");
            if let Some(updated) = parse_date(&old_file["updatedAt"], "older sidecar update date")? {
                if parse_date(&new_file["updatedAt"], "newer sidecar update date")?
                    .is_some_and(|date| date >= updated)
                {
                    fields.insert("updatedAt".to_owned(), old_file["updatedAt"].clone());
                }
            }
        }
        ensure!(*old_file == comparable, "duplicate capture identity in source");
    }
    for key in ["createdAt", "updatedAt", "state", "files"] {
        old.as_object_mut().unwrap().remove(key);
        new.as_object_mut().unwrap().remove(key);
    }
    ensure!(old == new, "duplicate capture identity in source");
    Ok(selected)
}

fn parse_record(
    directory: &Path,
    id: &str,
    space_registry: &BTreeMap<String, ImportedSpace>,
    author_registry: &BTreeMap<String, String>,
) -> Result<Record> {
    let data = read_json(&confined(directory, Path::new("capture.json"), false)?)?;
    ensure!(
        data["schemaVersion"] == 1 && identity(&data["id"], "cap_")? == id,
        "unsupported capture schema or mismatched identity"
    );
    let kind = data["type"].as_str().context("capture type is missing")?;
    let is_file = matches!(kind, "file" | "image" | "pdf" | "video" | "audio");
    ensure!(
        is_file || matches!(kind, "note" | "quote" | "link"),
        "unsupported capture type {kind}"
    );
    let title = optional(&data, "title")?.filter(|value| !value.trim().is_empty());
    let created = parse_date(&data["createdAt"], "createdAt")?.context("missing creation date")?;
    let updated = parse_date(&data["updatedAt"], "updatedAt")?
        .unwrap_or(created)
        .timestamp_millis();
    let opened =
        parse_date(&data["lastOpenedAt"], "lastOpenedAt")?.map(|date| date.timestamp_millis());
    let state = object(&data["state"], "state")?;
    for key in ["archivedAt", "pinnedAt", "deletedAt", "laterAt", "returnAt"] {
        date(&data["state"][key], key)?;
    }
    ensure!(
        state.keys().all(|key| matches!(
            key.as_str(),
            "archivedAt"
                | "archiveChangedAt"
                | "laterAt"
                | "laterChangedAt"
                | "returnAt"
                | "pinnedAt"
                | "pinChangedAt"
                | "deletedAt"
                | "deleteChangedAt"
                | "deletedChangedAt"
        )),
        "unsupported capture state fields"
    );
    let archive = !data["state"]["archivedAt"].is_null();
    let due = date(&data["state"]["returnAt"], "returnAt")?;
    let later = !data["state"]["laterAt"].is_null();
    ensure!(
        !(archive && later) && later == due.is_some(),
        "ambiguous archive or later state"
    );

    let org = object(&data["organization"], "organization")?;
    let authors = strings(&data["organization"]["authorIds"], "authorIds")?
        .into_iter()
        .map(|id| {
            let name = author_registry
                .get(&id)
                .with_context(|| format!("unknown author {id}"))?;
            Ok((id, name.clone()))
        })
        .collect::<Result<Vec<_>>>()?;
    ensure!(
        org.keys().all(|key| matches!(
            key.as_str(),
            "authorIds"
                | "removedAuthorIds"
                | "spaceIds"
                | "primarySpaceId"
                | "removedSpaceIds"
                | "tags"
                | "removedTags"
        )),
        "unsupported capture organization fields"
    );
    let mut ids: Vec<String> = strings(&data["organization"]["spaceIds"], "spaceIds")?;
    if let Some(primary) = optional(&data["organization"], "primarySpaceId")? {
        let position = ids
            .iter()
            .position(|id| id == primary)
            .context("primary space is not a membership")?;
        let primary = ids.remove(position);
        ids.insert(0, primary);
    }
    let mut seen = HashSet::new();
    let memberships = ids
        .iter()
        .map(|id| {
            let space = space_registry
                .get(id)
                .with_context(|| format!("unknown space {id}"))?;
            ensure!(seen.insert(id), "duplicate space membership");
            Ok((id.clone(), space.clone()))
        })
        .collect::<Result<Vec<_>>>()?;
    let spaces: Vec<_> = memberships.iter().map(|(_, space)| &space.name).collect();
    let tags = strings(&data["organization"]["tags"], "tags")?;
    let content = object(&data["content"], "content")?;
    ensure!(
        content.keys().all(
            |key| matches!(key.as_str(), "notePath" | "ai" | "colorSwatches")
                || (kind == "quote" && key == "quoteAttribution")
                || (kind == "link"
                    && key == "coverSource"
                    && matches!(content[key].as_str(), Some("screenshot")))
                || (kind == "link"
                    && key == "productPrice"
                    && (content[key].is_object() || content[key].is_null()))
        ),
        "unsupported capture content fields"
    );
    array(&data["content"]["colorSwatches"], "colorSwatches")?;
    let note_path = optional(&data["content"], "notePath")?;
    let mut body = String::new();
    let mut note_hash = None;
    let mut primary = None;
    let mut asset_hash = None;
    let mut original_filename = None;
    let mut thumbnail = None;
    let mut colors = None;
    let mut text = None;
    let mut video_sidecars = Vec::new();
    let mut reader_text = None;
    let mut reader_hashes = Vec::new();
    let mut reader_files = Vec::new();
    let mut file_aliases = Fields::new();
    let mut file_dimensions = Fields::new();
    let mut link_images = Vec::new();
    let mut listed = HashSet::from([directory.join("capture.json")]);
    for record in array(&data["files"], "files")? {
        let role = record["kind"].as_str().context("missing file role")?;
        let path = record["path"].as_str().context("missing file path")?;
        let resolved = confined(directory, Path::new(path), false)?;
        ensure!(listed.insert(resolved.clone()), "duplicate file path");
        let (stored_kind, expected_hash) = if role == "note" {
            ensure!(
                note_path == Some(path) && note_hash.is_none(),
                "ambiguous note file"
            );
            let bytes = limited_read(&resolved, MAX_NOTE)?;
            let hash = format!("{:x}", Sha256::digest(&bytes));
            verify_file(record, &resolved, &hash)?;
            body = String::from_utf8(bytes).context("note must be UTF-8")?;
            note_hash = Some(hash.clone());
            ("note", hash)
        } else if (kind, role, path) == ("pdf", "thumbnail", "files/thumb.png") {
            let bytes = thumbnail_bytes(&resolved)?;
            let hash = format!("{:x}", Sha256::digest(&bytes));
            ensure!(
                record["sizeBytes"].as_u64() == Some(bytes.len() as u64),
                "thumbnail size mismatch"
            );
            if !record["checksum"].is_null() {
                verify_file(record, &resolved, &hash)?;
            }
            thumbnail = Some((bytes, hash.clone()));
            (PDF_THUMBNAIL_KIND, hash)
        } else if (kind, role, path) == ("image", "colors", "files/colors.json") {
            let (bytes, hash) = derived_file(record, &resolved, MAX_COLORS)?;
            let value: Value =
                serde_json::from_slice(&bytes).context("invalid image colors JSON")?;
            ensure!(value.is_array(), "image colors must be an array");
            colors = Some((bytes, hash.clone()));
            (IMAGE_COLORS_KIND, hash)
        } else if matches!(
            (kind, role, path),
            ("image", "ocr", "files/ocr.txt")
                | ("pdf", "extractedText", "files/extracted-text.txt")
        ) {
            let (bytes, hash) = derived_file(record, &resolved, MAX_NOTE)?;
            let value = std::str::from_utf8(&bytes).context("extracted text must be UTF-8")?;
            ensure!(!value.contains('\0'), "extracted text contains NUL");
            text = Some((bytes, hash.clone()));
            (
                if kind == "image" {
                    IMAGE_OCR_KIND
                } else {
                    PDF_TEXT_KIND
                },
                hash,
            )
        } else if kind == "link"
            && ((role == "heroImage"
                && record["id"] == "file_page_snapshot"
                && path.starts_with("files/page-snapshot-")
                && path.ends_with(".png"))
                || (role == "favicon"
                    && record["id"] == "file_favicon"
                    && path == "files/favicon.png")
                || (role == "ogImage"
                    && record["id"] == "file_og_image"
                    && path == "files/og-image.png")
                || (role == "customCover"
                    && record["id"] == "file_custom_cover"
                    && path == "files/custom-cover.png"))
        {
            let image_kind = match role {
                "favicon" => LINK_FAVICON_KIND,
                "ogImage" => LinkCover::Page.kind(),
                "customCover" => LinkCover::Custom.kind(),
                _ => LinkCover::Screenshot.kind(),
            };
            ensure!(
                !link_images
                    .iter()
                    .any(|(kind, _, _, _)| *kind == image_kind),
                "duplicate link image"
            );
            ensure!(
                record["mimeType"] == "image/png",
                "invalid link image MIME type"
            );
            let bytes =
                super::note_inline_image::png_bytes(super::replica::regular_file(&resolved)?)?;
            ensure!(
                record["sizeBytes"].as_u64() == Some(bytes.len() as u64),
                "link image size mismatch"
            );
            let hash = format!("{:x}", Sha256::digest(&bytes));
            if !record["checksum"].is_null() {
                verify_file(record, &resolved, &hash)?;
            }
            for (key, offset) in [("width", 16), ("height", 20)] {
                if !record[key].is_null() {
                    ensure!(
                        record[key].as_u64()
                            == Some(
                                u32::from_be_bytes(bytes[offset..offset + 4].try_into()?) as u64
                            ),
                        "link image dimension mismatch"
                    );
                }
            }
            let name =
                super::attachments::validate_display_name(optional(record, "originalFilename")?)?
                    .map(str::to_owned);
            link_images.push((image_kind, bytes, hash.clone(), name));
            (image_kind, hash)
        } else if let Some(sidecar) = video_sidecar(kind, role, path, record, &resolved)? {
            let binding = (sidecar.0, sidecar.4.clone());
            video_sidecars.push(sidecar);
            binding
        } else if matches!(
            (kind, role, path),
            ("link", "readerText", "files/reader.txt")
                | ("link", "readerHtml", "files/reader.html")
                | ("link", "readerMarkdown", "files/reader.md")
                | ("link", "readerMeta", "files/reader-meta.json")
        ) {
            let (bytes, hash) = derived_file(
                record,
                &resolved,
                if role == "readerMeta" {
                    MAX_COLORS
                } else {
                    MAX_NOTE
                },
            )?;
            let value = std::str::from_utf8(&bytes).context("reader file must be UTF-8")?;
            ensure!(!value.contains('\0'), "reader file contains NUL");
            let (stored, suffix, name) = match role {
                "readerText" => {
                    reader_text = Some(value.to_owned());
                    (READER_TEXT_KIND, ".txt", "reader.txt")
                }
                "readerHtml" => (READER_HTML_KIND, ".html", "reader.html"),
                "readerMarkdown" => (READER_MARKDOWN_KIND, ".md", "reader.md"),
                _ => {
                    let value: Value =
                        serde_json::from_str(value).context("invalid reader metadata JSON")?;
                    object(&value, "reader metadata")?;
                    (READER_METADATA_KIND, ".json", "reader-meta.json")
                }
            };
            reader_hashes.push((path, hash.clone()));
            reader_files.push((stored, suffix, name, bytes, hash.clone()));
            (stored, hash)
        } else {
            ensure!(
                role == "original" && is_file && primary.is_none(),
                "unsupported or multiple primary files"
            );
            let hash = file_hash(&resolved)?;
            verify_file(record, &resolved, &hash)?;
            original_filename =
                super::attachments::display_name(optional(record, "originalFilename")?, &resolved)?;
            primary = Some(resolved);
            asset_hash = Some(hash.clone());
            (kind, hash)
        };
        if let Some(id) = record["id"].as_str().filter(|id| valid_archive_file_id(id)) {
            ensure!(
                file_aliases
                    .insert(
                        id.to_owned(),
                        json!({
                            "kind":stored_kind,"sha256":expected_hash
                        })
                    )
                    .is_none(),
                "duplicate source file ID"
            );
            if let (Some(width), Some(height)) = (record["width"].as_u64(), record["height"].as_u64()) {
                if (1..=32768).contains(&width)
                    && (1..=32768).contains(&height)
                    && width * height <= 100_000_000
                {
                    file_dimensions.insert(id.to_owned(), json!([width, height]));
                }
            }
        }
    }
    let mut pending = vec![directory.to_owned()];
    while let Some(path) = pending.pop() {
        for entry in fs::read_dir(path)? {
            let entry = entry?;
            if entry.file_name() == ".DS_Store" {
                continue;
            }
            let file_type = entry.file_type()?;
            let path = entry.path();
            // An archive can retain this file after clearing the custom cover.
            let leftover_cover = kind == "link"
                && path.strip_prefix(directory)? == Path::new("files/custom-cover.png");
            if file_type.is_dir() && !leftover_cover {
                pending.push(path);
            } else {
                ensure!(
                    file_type.is_file() && (listed.contains(&path) || leftover_cover),
                    "unlisted or unsupported capture file"
                );
            }
        }
    }
    ensure!(!is_file || primary.is_some(), "primary file is missing");
    if let Some(note) = note_path {
        if note_hash.is_none() {
            // The measured file capture declares a default note path without a note record.
            ensure!(
                (is_file || kind == "link")
                    && note == "note.md"
                    && matches!(directory.join(note).symlink_metadata(), Err(ref error) if error.kind() == std::io::ErrorKind::NotFound),
                "note path lacks a matching file record"
            );
        }
    }
    ensure!(
        !matches!(kind, "note" | "quote") || note_hash.is_some(),
        "note body is missing"
    );

    let mut comments = Vec::new();
    let mut comment_ids = HashSet::new();
    for comment in array(&data["comments"], "comments")? {
        let fields = object(comment, "comment")?;
        ensure!(
            fields.keys().all(|k| matches!(
                k.as_str(),
                "id" | "text"
                    | "createdAt"
                    | "updatedAt"
                    | "source"
                    | "quote"
                    | "textPrefix"
                    | "textSuffix"
                    | "pdfPageIndex"
                    | "pdfRects"
            )),
            "unsupported comment fields"
        );
        let comment_id = comment["id"]
            .as_str()
            .filter(|id| !id.is_empty())
            .context("missing comment ID")?;
        ensure!(comment_ids.insert(comment_id), "duplicate comment identity");
        let text = comment["text"].as_str().context("missing comment text")?;
        let quote = optional(comment, "quote")?.filter(|quote| !quote.trim().is_empty());
        let page = optional_integer(fields, "pdfPageIndex")?;
        ensure!(
            page.is_none_or(|page| page >= 0 && kind == "pdf"),
            "invalid PDF comment page"
        );
        let rects = array(&comment["pdfRects"], "pdfRects")?;
        ensure!(
            rects.iter().all(|rect| {
                page.is_some()
                    && rect["pageIndex"].as_i64() == page
                    && ["x", "y", "width", "height"].into_iter().all(|key| {
                        rect[key]
                            .as_f64()
                            .is_some_and(|value| (0.0..=1.0).contains(&value))
                    })
            }),
            "invalid PDF comment rectangle"
        );
        let prefix = optional(comment, "textPrefix")?;
        let suffix = optional(comment, "textSuffix")?;
        ensure!(
            quote.is_some()
                || (page.is_none()
                    && prefix.is_none()
                    && suffix.is_none()
                    && !text.trim().is_empty()),
            "missing annotation text or quote"
        );
        let created =
            date(&comment["createdAt"], "comment createdAt")?.context("missing comment date")?;
        let mut provenance = json!({
            "sourceId":comment_id, "createdAt":comment["createdAt"],
            "textDigest":format!("{:x}", Sha256::digest(text.as_bytes()))
        });
        if let Some(updated) = comment["updatedAt"].as_str() {
            if DateTime::parse_from_rfc3339(updated).is_ok() {
                provenance["updatedAt"] = json!(updated);
            }
        }
        for field in ["source", "textPrefix", "textSuffix"] {
            if let Some(value) = comment[field].as_str() {
                provenance[field] = json!(value);
            }
        }
        if !rects.is_empty() {
            provenance["pdfRects"] = json!(rects
                .iter()
                .map(|rect| json!({
                    "pageIndex":rect["pageIndex"],"x":rect["x"],"y":rect["y"],
                    "width":rect["width"],"height":rect["height"]
                }))
                .collect::<Vec<_>>());
        }
        comments.push(ImportedAnnotation {
            kind: if text.trim().is_empty() {
                "highlight"
            } else {
                "comment"
            },
            text: text.to_owned(),
            created,
            quote: quote.map(str::to_owned),
            page,
            provenance,
        });
    }
    for deleted in array(&data["deletedComments"], "deletedComments")? {
        let id = deleted
            .as_str()
            .or_else(|| deleted["id"].as_str())
            .context("unsupported deleted comment identity")?;
        ensure!(
            !comment_ids.contains(id),
            "comment is both active and deleted"
        );
    }
    let url = optional(&data["source"], "url")?;
    ensure!(
        url.is_none_or(|url| url.starts_with("https://") || url.starts_with("http://")),
        "unsupported source URL"
    );
    let description = optional(&data, "description")?.filter(|value| !value.trim().is_empty());
    let separate_description = matches!(kind, "note" | "quote") && note_hash.is_some();
    if let Some(description) = description.filter(|_| !separate_description) {
        if !body.is_empty() {
            body.push_str("\n\n");
        }
        body.push_str(description);
    }
    ensure!(
        kind != "link" || url.is_some(),
        "link has no supported source URL"
    );
    let reader_article = if let Some(text) = reader_text {
        let source = url
            .context("reader article source URL is missing")?
            .to_owned();
        // shortcut: Import plain text without executing source HTML, revisit if the backup exposes a sanitized reader format.
        let article = ReaderArticle {
            source_url: source.clone(),
            final_url: source,
            text,
        };
        ensure!(
            super::reader_articles::valid_article(&article),
            "invalid imported reader article"
        );
        Some(article)
    } else {
        ensure!(reader_hashes.is_empty(), "reader text is missing");
        None
    };
    let title = title
        .or((kind == "note").then_some(""))
        .context("missing title")?;
    if note_hash.is_none() {
        if let Some((bytes, _)) = &text {
            let text = std::str::from_utf8(bytes)?;
            // shortcut: Index the first 2 MiB, revisit for page-level indexing.
            let end = text.floor_char_boundary(text.len().min(2 * 1024 * 1024));
            body = text[..end].to_owned();
        }
    }
    let mut fields = serde_json::json!({"title":title,"kind":kind,"body":body,"spaces":spaces,"tags":tags,
        "url":url,"triage":if later {"later"} else if archive {"archive"} else {"inbox"},
        "due_at":due,"original_filename":original_filename,"trashed":!data["state"]["deletedAt"].is_null(),"favorite":!data["state"]["pinnedAt"].is_null()});
    if separate_description {
        if let Some(description) = description {
            fields["description"] = serde_json::json!(description);
        }
    }
    if let Some(note) = optional(&data, "userNote")? {
        fields["user_note"] = serde_json::json!(note);
    }
    let attribution = optional(&data["content"], "quoteAttribution")?;
    if let Some(attribution) = attribution {
        fields["attribution"] = json!(attribution);
    }
    if !authors.is_empty() || attribution.is_some() {
        fields["authors"] = Value::Array(
            authors
                .iter()
                .map(|(_, name)| json!({"name":name}))
                .collect(),
        );
    }
    if let Some(app) = optional(&data["source"], "app")?.filter(|app| !app.trim().is_empty()) {
        fields["source_app"] = serde_json::json!(app);
    }
    let fingerprint_bytes = if authors.is_empty() {
        serde_json::to_vec(&(&data, &note_hash, &asset_hash, &spaces))?
    } else {
        serde_json::to_vec(&(&data, &note_hash, &asset_hash, &spaces, &authors))?
    };
    let legacy_fingerprint = format!("{:x}", Sha256::digest(&fingerprint_bytes));
    let fingerprint_without_text = if let Some((_, hash)) = thumbnail.as_ref().or(colors.as_ref()) {
        format!(
            "{:x}",
            Sha256::digest(serde_json::to_vec(&(&legacy_fingerprint, hash))?)
        )
    } else {
        legacy_fingerprint.clone()
    };
    let mut fingerprint = if let Some((_, hash)) = &text {
        format!(
            "{:x}",
            Sha256::digest(serde_json::to_vec(&(&fingerprint_without_text, hash))?)
        )
    } else {
        fingerprint_without_text.clone()
    };
    if !video_sidecars.is_empty() {
        let hashes = video_sidecars
            .iter()
            .map(|(kind, _, _, _, hash)| (*kind, hash))
            .collect::<Vec<_>>();
        fingerprint = format!(
            "{:x}",
            Sha256::digest(serde_json::to_vec(&(&fingerprint, hashes))?)
        );
    }
    if !reader_hashes.is_empty() {
        fingerprint = format!(
            "{:x}",
            Sha256::digest(serde_json::to_vec(&(&fingerprint, reader_hashes))?)
        );
    }
    let fingerprint_before_link_images = fingerprint.clone();
    if !link_images.is_empty() {
        let hashes = link_images
            .iter()
            .map(|(kind, _, hash, _)| (*kind, hash))
            .collect::<Vec<_>>();
        fingerprint = format!(
            "{:x}",
            Sha256::digest(serde_json::to_vec(&(&fingerprint, hashes))?)
        );
    }
    let mut source_receipt = json!({"createdAt":data["createdAt"],"updatedAt":data["updatedAt"],
        "state":data["state"],"sourceSnapshot":source_snapshot(&data),"fileAliases":file_aliases});
    if !file_dimensions.is_empty() {
        source_receipt["fileDimensions"] = Value::Object(file_dimensions);
    }
    let ai = &data["content"]["ai"];
    if ai["clearedAt"].is_null() && ai["generatedAt"].as_str()
        .is_some_and(|value| DateTime::parse_from_rfc3339(value).is_ok()) {
        source_receipt["enriched"] = json!(true);
    }
    if note_path == Some("note.md") {
        source_receipt["sourceNotePath"] = json!("note.md");
    }
    Ok(Record {
        id: id.to_owned(),
        created: created.timestamp(),
        updated,
        trash_expires_at: date(&data["state"]["deletedAt"], "deletedAt")?
            .map(|deleted| deleted + super::capture_deletion::RETENTION_SECONDS),
        opened,
        fields,
        memberships,
        authors,
        primary,
        asset_hash,
        comments,
        source_receipt,
        thumbnail,
        colors,
        text,
        video_sidecars,
        reader_article,
        reader_files,
        cover_mode: (data["content"]["coverSource"] == "screenshot").then_some("screenshot"),
        link_images,
        fingerprint_before_link_images,
        legacy_fingerprint,
        fingerprint_without_text,
        fingerprint,
    })
}

fn source_space_id(vault: &str, id: &str) -> String {
    format!("{:x}", Sha256::digest(format!("\u{72}esurf-space:{vault}:{id}")))
}

fn load_spaces(shared: &Path) -> Result<BTreeMap<String, ImportedSpace>> {
    let path = shared.join("spaces.json");
    if matches!(path.symlink_metadata(), Err(ref e) if e.kind() == std::io::ErrorKind::NotFound) {
        return Ok(BTreeMap::new());
    }
    let value = read_json(&confined(shared, Path::new("spaces.json"), false)?)?;
    let mut out = BTreeMap::new();
    for item in value.as_array().context("invalid spaces registry")? {
        let id = identity(&item["id"], "space_")?;
        let name = item["name"]
            .as_str()
            .filter(|name| !name.is_empty() && name.trim() == *name)
            .context("invalid space name")?;
        let appearance = |key| -> Result<Option<String>> {
            let value = optional(item, key)?;
            ensure!(
                value.is_none_or(|value| value.len() <= 128 && !value.chars().any(char::is_control)),
                "invalid Space {key}"
            );
            Ok(value.map(str::to_owned))
        };
        let space = ImportedSpace {
            name: name.to_owned(),
            color: appearance("color")?,
            icon: appearance("icon")?,
            deleted: !item["deletedAt"].is_null(),
            smart_query: item["smartQuery"].clone(),
        };
        ensure!(
            out.insert(id.to_owned(), space).is_none(),
            "duplicate space ID"
        );
    }
    Ok(out)
}
fn load_authors(shared: &Path) -> Result<BTreeMap<String, String>> {
    let path = shared.join("authors.json");
    if matches!(path.symlink_metadata(), Err(ref e) if e.kind() == std::io::ErrorKind::NotFound) {
        return Ok(BTreeMap::new());
    }
    let value = read_json(&confined(shared, Path::new("authors.json"), false)?)?;
    let mut authors = BTreeMap::new();
    for author in value.as_array().context("invalid author registry")? {
        let id = identity(&author["id"], "author_")?;
        let name = author["name"].as_str().context("missing author name")?;
        let name = super::authors::check_name(name)?;
        ensure!(
            authors.insert(id.to_owned(), name.to_owned()).is_none(),
            "duplicate author ID"
        );
    }
    Ok(authors)
}

fn archive_smart_filters(
    value: &Value,
    authors: &BTreeMap<String, String>,
    vault: &str,
    spaces: &BTreeMap<String, ImportedSpace>,
) -> Result<Value> {
    let query: Value = serde_json::from_str(
        value.as_str().context("Smart Space rule must be encoded as text")?,
    )?;
    let rule = query.as_object().context("Smart Space rule must be an object")?;
    for (key, value) in rule {
        match key.as_str() {
            "terms" | "text" | "dateRange" | "sort" | "randomSeed" | "similarTo" | "tags"
            | "authorIDs" | "sources" | "spaceIDs" | "status" | "isPinned" | "contentTypes" => {}
            "facets" | "has" => {
                ensure!(value.as_array().is_some_and(Vec::is_empty), "unsupported Smart Space filter {key}");
            }
            _ => bail!("unsupported Smart Space field {key}"),
        }
    }
    let mut terms = strings(&query["terms"], "Smart Space terms")?;
    ensure!(terms.iter().all(|term| !term.trim().is_empty()), "empty Smart Space term");
    if let Some(text) = optional(&query, "text")?.filter(|text| !text.trim().is_empty()) {
        ensure!(terms.is_empty(), "unsupported combination of Smart Space text and terms");
        terms.push(text.to_owned());
    }
    let mut filters = json!({});
    let kinds = strings(&query["contentTypes"], "Smart Space content types")?;
    for kind in &kinds {
        ensure!(
            matches!(kind.as_str(), "article" | "quote"),
            "unsupported Smart Space content type {kind}"
        );
    }
    if !kinds.is_empty() {
        filters["kinds"] = json!(kinds);
    }
    if let Some(pinned) = query.get("isPinned").filter(|value| !value.is_null()) {
        if pinned.as_bool().context("Smart Space isPinned must be a boolean")? {
            filters["pinned"] = json!(true);
        } else {
            bail!("Smart Space unpinned filter is unsupported");
        }
    }
    for status in strings(&query["status"], "Smart Space status")? {
        ensure!(status == "unenriched", "unsupported Smart Space status {status}");
        filters["unenriched"] = json!(true);
    }
    let sources = strings(&query["sources"], "Smart Space sources")?;
    ensure!(sources.len() <= 1, "multiple Smart Space sources are unsupported");
    if let Some(source) = sources.first() {
        let host = normalized_source_host(source).context("invalid Smart Space source hostname")?;
        filters["source"] = json!(host);
    }
    let space_ids = array(&query["spaceIDs"], "Smart Space Space IDs")?;
    ensure!(space_ids.len() <= 1, "multiple Smart Space source Spaces are unsupported");
    if let Some(value) = space_ids.first() {
        let id = identity(value, "space_")?;
        ensure!(
            spaces.get(id).is_some_and(|space| !space.deleted && space.smart_query.is_null()),
            "unknown or unavailable Smart Space Space {id}"
        );
        filters["spaces"] = json!([source_space_id(vault, id)]);
    }
    let tags = strings(&query["tags"], "Smart Space tags")?;
    if !tags.is_empty() {
        filters["tags"] = json!(tags);
    }
    let author_ids = strings(&query["authorIDs"], "Smart Space author IDs")?;
    ensure!(author_ids.len() <= 1, "multiple Smart Space authors are unsupported");
    if let Some(id) = author_ids.first() {
        let name = authors.get(id).with_context(|| format!("unknown Smart Space author {id}"))?;
        filters["author"] = json!(name);
    }
    if !query["similarTo"].is_null() {
        filters["like_this"] = json!(identity(&query["similarTo"], "cap_")?);
    }
    if !terms.is_empty() {
        filters["query"] = json!(terms.join(" "));
        filters["text_criteria"] = json!(terms);
    }
    if !query["dateRange"].is_null() {
        let range = query["dateRange"].as_object().context("invalid Smart Space date range")?;
        ensure!(range.keys().all(|key| matches!(key.as_str(), "start" | "end" | "label")),
                "unsupported Smart Space date field");
        let start = date(&query["dateRange"]["start"], "Smart Space start")?.context("missing Smart Space start")?;
        let end = date(&query["dateRange"]["end"], "Smart Space end")?.context("missing Smart Space end")?;
        filters["created_since"] = json!(start);
        filters["created_before"] = json!(end);
    }
    match optional(&query, "sort")? {
        Some("random") if filters["like_this"].is_null() => {
            filters["sort"] = json!("shuffle");
            filters["seed"] = json!(query["randomSeed"]
                .as_i64()
                .context("invalid Smart Space random seed")?);
        }
        Some("relevance")
            if !filters["like_this"].is_null()
                && (query["randomSeed"].is_null() || query["randomSeed"] == 0) => {}
        Some("created")
            if filters["like_this"].is_null()
                && (query["randomSeed"].is_null() || query["randomSeed"] == 0) => {}
        Some(sort) => bail!("unsupported Smart Space sort {sort}"),
        None => ensure!(
            query["randomSeed"].is_null(),
            "Smart Space random seed requires random sort"
        ),
    }
    Ok(filters)
}

fn children(path: &Path) -> Result<Vec<PathBuf>> {
    let mut paths = Vec::new();
    for entry in fs::read_dir(path)? {
        let entry = entry?;
        let name = entry.file_name();
        if name.to_string_lossy().starts_with('.') {
            continue;
        }
        ensure!(
            !entry.file_type()?.is_symlink(),
            "symlink in archive Library directory tree"
        );
        if entry.file_type()?.is_dir() {
            paths.push(entry.path());
        }
    }
    Ok(paths)
}

fn confined(root: &Path, relative: &Path, directory: bool) -> Result<PathBuf> {
    ensure!(
        relative
            .components()
            .all(|part| matches!(part, Component::Normal(_))),
        "paths must be relative and stay inside the vault"
    );
    let mut path = root.to_owned();
    for name in relative.components() {
        path.push(name.as_os_str());
        ensure!(
            !path.symlink_metadata()?.is_symlink(),
            "symlink in source path"
        );
    }
    let path = path.canonicalize()?;
    ensure!(
        path.starts_with(root)
            && if directory {
                path.is_dir()
            } else {
                path.is_file()
            },
        "source path has an unsupported type or escapes its folder"
    );
    Ok(path)
}

fn limited_read(path: &Path, maximum: u64) -> Result<Vec<u8>> {
    let mut bytes = Vec::new();
    File::open(path)?
        .take(maximum + 1)
        .read_to_end(&mut bytes)?;
    ensure!(bytes.len() as u64 <= maximum, "source file is too large");
    Ok(bytes)
}

fn video_sidecar(
    kind: &str,
    role: &str,
    path: &str,
    record: &Value,
    resolved: &Path,
) -> Result<Option<VideoSidecar>> {
    let (role, suffix, name, maximum) = match (kind, role, path) {
        ("video", "thumbnail", "files/thumb.png") => {
            (VIDEO_THUMBNAIL_KIND, ".png", "thumb.png", MAX_THUMBNAIL)
        }
        ("video", "previewStrip", "files/preview-strip.jpg") => (
            VIDEO_PREVIEW_STRIP_KIND,
            ".jpg",
            "preview-strip.jpg",
            MAX_THUMBNAIL,
        ),
        ("video", "previewStripMeta", "files/preview-strip-640.json") => (
            VIDEO_PREVIEW_METADATA_KIND,
            ".json",
            "preview-strip-640.json",
            MAX_COLORS,
        ),
        _ => return Ok(None),
    };
    let (bytes, hash) = derived_file(record, resolved, maximum)?;
    match role {
        VIDEO_THUMBNAIL_KIND => validate_png_thumbnail(&bytes)?,
        VIDEO_PREVIEW_STRIP_KIND => {
            ensure!(
                bytes.starts_with(b"\xff\xd8\xff"),
                "invalid video preview JPEG header"
            );
            let size = imagesize::blob_size(&bytes).context("invalid video preview dimensions")?;
            ensure!(
                size.width > 0
                    && size.height > 0
                    && size
                        .width
                        .checked_mul(size.height)
                        .is_some_and(|area| area <= 16 * 1024 * 1024),
                "invalid video preview dimensions"
            );
        }
        _ => {
            let metadata: Value =
                serde_json::from_slice(&bytes).context("invalid video preview metadata")?;
            object(&metadata, "video preview metadata")?;
        }
    }
    Ok(Some((role, suffix, name, bytes, hash)))
}

pub fn valid_archive_file_id(id: &str) -> bool {
    !id.is_empty()
        && id.len() <= 128
        && !matches!(id, "." | "..")
        && id
            .bytes()
            .all(|byte| byte.is_ascii_alphanumeric() || b"_.-".contains(&byte))
}

fn derived_file(record: &Value, path: &Path, maximum: u64) -> Result<(Vec<u8>, String)> {
    let mut bytes = Vec::new();
    super::replica::regular_file(path)?
        .take(maximum + 1)
        .read_to_end(&mut bytes)?;
    ensure!(bytes.len() as u64 <= maximum, "derived file is too large");
    ensure!(
        record["sizeBytes"].as_u64() == Some(bytes.len() as u64),
        "derived file size mismatch"
    );
    let hash = format!("{:x}", Sha256::digest(&bytes));
    if !record["checksum"].is_null() {
        verify_file(record, path, &hash)?;
    }
    Ok((bytes, hash))
}

fn thumbnail_bytes(path: &Path) -> Result<Vec<u8>> {
    let parent = path.parent().context("thumbnail directory missing")?;
    let resolved = confined(parent, Path::new("thumb.png"), false)?;
    ensure!(resolved == path, "thumbnail path changed");
    use std::os::unix::fs::OpenOptionsExt;
    #[cfg(target_os = "macos")]
    const SAFE_OPEN: i32 = 0x100 | 0x04; // O_NOFOLLOW | O_NONBLOCK
    #[cfg(not(target_os = "macos"))]
    const SAFE_OPEN: i32 = 0x20000 | 0x800; // O_NOFOLLOW | O_NONBLOCK on Linux
    let file = fs::OpenOptions::new()
        .read(true)
        .custom_flags(SAFE_OPEN)
        .open(resolved)?;
    ensure!(
        file.metadata()?.is_file(),
        "thumbnail must be a regular file"
    );
    let mut bytes = Vec::new();
    file.take(MAX_THUMBNAIL + 1).read_to_end(&mut bytes)?;
    ensure!(
        bytes.len() as u64 <= MAX_THUMBNAIL,
        "thumbnail is too large"
    );
    validate_png_thumbnail(&bytes)?;
    Ok(bytes)
}

fn validate_png_thumbnail(bytes: &[u8]) -> Result<()> {
    ensure!(
        bytes.get(..16) == Some(b"\x89PNG\r\n\x1a\n\0\0\0\x0dIHDR") && bytes.len() >= 33,
        "invalid PNG thumbnail header"
    );
    let width = u32::from_be_bytes(bytes[16..20].try_into()?);
    let height = u32::from_be_bytes(bytes[20..24].try_into()?);
    ensure!(
        (1..=8192).contains(&width)
            && (1..=8192).contains(&height)
            && u64::from(width) * u64::from(height) <= 16 * 1024 * 1024,
        "invalid PNG thumbnail dimensions"
    );
    Ok(())
}

fn read_json(path: &Path) -> Result<Value> {
    Ok(serde_json::from_slice(&limited_read(path, MAX_JSON)?)?)
}

fn file_hash(path: &Path) -> Result<String> {
    let mut hash = Sha256::new();
    std::io::copy(&mut File::open(path)?, &mut hash)?;
    Ok(format!("{:x}", hash.finalize()))
}

fn verify_file(record: &Value, path: &Path, hash: &str) -> Result<()> {
    let size = record["sizeBytes"].as_u64().context("missing file size")?;
    ensure!(size == path.metadata()?.len(), "file size mismatch");
    ensure!(
        record["checksum"].as_str() == Some(&format!("sha256:{hash}")),
        "file checksum mismatch"
    );
    Ok(())
}

fn date(value: &Value, key: &str) -> Result<Option<i64>> {
    Ok(parse_date(value, key)?.map(|date| date.timestamp()))
}

fn parse_date(value: &Value, key: &str) -> Result<Option<DateTime<chrono::FixedOffset>>> {
    if value.is_null() {
        return Ok(None);
    }
    let date = value.as_str().with_context(|| format!("invalid {key}"))?;
    Ok(Some(
        DateTime::parse_from_rfc3339(date).with_context(|| format!("invalid {key}"))?,
    ))
}

fn identity<'a>(value: &'a Value, prefix: &str) -> Result<&'a str> {
    value
        .as_str()
        .filter(|id| {
            id.strip_prefix(prefix)
                .is_some_and(|suffix| !suffix.is_empty())
                && id.len() <= 128
                && id
                    .bytes()
                    .all(|byte| byte.is_ascii_alphanumeric() || byte == b'_')
        })
        .context("invalid archive identity")
}

fn object<'a>(value: &'a Value, field: &str) -> Result<&'a Fields> {
    value
        .as_object()
        .with_context(|| format!("{field} must be an object"))
}

fn array<'a>(value: &'a Value, field: &str) -> Result<&'a [Value]> {
    if value.is_null() {
        return Ok(&[]);
    }
    value
        .as_array()
        .map(Vec::as_slice)
        .with_context(|| format!("{field} must be an array"))
}

fn strings(value: &Value, field: &str) -> Result<Vec<String>> {
    let mut seen = HashSet::new();
    array(value, field)?
        .iter()
        .map(|value| {
            let text = value
                .as_str()
                .filter(|text| !text.is_empty() && text.trim() == *text)
                .with_context(|| format!("invalid {field} name"))?;
            ensure!(seen.insert(text), "duplicate {field} entry");
            Ok(text.to_owned())
        })
        .collect()
}

fn optional<'a>(value: &'a Value, key: &str) -> Result<Option<&'a str>> {
    match &value[key] {
        Value::Null => Ok(None),
        Value::String(value) => Ok(Some(value)),
        _ => bail!("{key} must be a string"),
    }
}
