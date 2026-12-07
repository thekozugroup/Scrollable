use super::{attachments::StagedAttachment, resolve_space_selector, Store};
use anyhow::{ensure, Context, Result};
use rusqlite::{params, OptionalExtension, Transaction, TransactionBehavior};
use serde_json::{Map, Value};
use sha2::{Digest, Sha256};
use std::time::{Duration, Instant};

impl Store {
    pub(super) fn submit_once(&self, args: &Map<String, Value>) -> Result<Value> {
        let key = args
            .get("retry_key")
            .and_then(Value::as_str)
            .context("retry_key must be a string")?;
        ensure!(
            !key.trim().is_empty() && key.len() <= 512,
            "retry_key must contain 1 to 512 bytes"
        );
        let capture = args
            .get("capture")
            .and_then(Value::as_object)
            .context("capture must be an object")?;
        ensure!(
            capture
                .keys()
                .all(|k| matches!(k.as_str(), "title" | "kind" | "body" | "url")),
            "unsupported capture field"
        );
        let kind = capture
            .get("kind")
            .and_then(Value::as_str)
            .context("kind must be a string")?;
        ensure!(
            matches!(kind, "note" | "link"),
            "only notes and links are supported"
        );
        let title = capture
            .get("title")
            .and_then(Value::as_str)
            .context("title must be a string")?;
        let content = match kind {
            "note" => capture.get("body"),
            _ => capture.get("url"),
        }
        .and_then(Value::as_str)
        .context("capture content must be a string")?;
        ensure!(
            !title.trim().is_empty() && !content.trim().is_empty(),
            "title and content must not be empty"
        );
        ensure!(capture.len() == 3, "unexpected capture fields");
        let hash = Sha256::digest(serde_json::to_vec(&[kind, title, content])?);
        let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
        tx.execute_batch("CREATE TABLE IF NOT EXISTS mcp_submission_keys (retry_key TEXT PRIMARY KEY, content_hash BLOB NOT NULL, capture_id TEXT NOT NULL)")?;
        let existing: Option<(Vec<u8>, String)> = tx
            .query_row(
                "SELECT content_hash, capture_id FROM mcp_submission_keys WHERE retry_key = ?",
                [key],
                |row| Ok((row.get(0)?, row.get(1)?)),
            )
            .optional()?;
        let result = if let Some((previous_hash, id)) = existing {
            ensure!(
                previous_hash == hash.as_slice(),
                "retry key already used for different content"
            );
            self.read(&tx, &id)?
        } else {
            let saved = self.write_capture(&tx, "save", capture, None, None)?;
            tx.execute("INSERT INTO mcp_submission_keys(retry_key, content_hash, capture_id) VALUES (?, ?, ?)", params![key, hash.as_slice(), saved.id])?;
            saved
        };
        let result = serde_json::to_value(result)?;
        tx.commit()?;
        Ok(result)
    }
}

use serde::{Deserialize, Serialize};
use serde_json::json;
use std::{
    collections::{BTreeMap, HashSet},
    fs::File,
    io::Read,
    path::Path,
};

#[derive(Deserialize, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct LocalSubmission {
    #[serde(default = "version_one")]
    schema_version: u64,
    #[serde(rename = "requestID")]
    request_id: String,
    items: Vec<LocalItem>,
}

fn version_one() -> u64 {
    1
}

#[derive(Deserialize, Serialize)]
struct LocalItem {
    id: String,
    content: LocalContent,
    metadata: Option<LocalMetadata>,
    organization: Option<LocalOrganization>,
}

#[derive(Deserialize, Serialize)]
struct LocalMetadata {
    title: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    description: Option<String>,
    #[serde(rename = "sourceURL", skip_serializing_if = "Option::is_none")]
    source_url: Option<String>,
}

#[derive(Deserialize, Serialize)]
struct LocalOrganization {
    tags: Option<Vec<String>>,
    #[serde(rename = "spaceIDs", skip_serializing_if = "Option::is_none")]
    space_ids: Option<Vec<String>>,
}

#[derive(Deserialize, Serialize)]
#[serde(tag = "kind", rename_all = "camelCase")]
enum LocalContent {
    Text { text: String },
    Link { url: String },
    Asset { asset: LocalAsset },
}

#[derive(Deserialize, Serialize)]
#[serde(rename_all = "camelCase")]
struct LocalAsset {
    #[serde(rename = "attachmentID")]
    attachment_id: String,
    filename: Option<String>,
    mime_type: Option<String>,
}

impl LocalSubmission {
    pub fn parse(request: Value) -> Result<Self> {
        let request: Self =
            serde_json::from_value(request).context("invalid CaptureRequest schema")?;
        ensure!(
            request.schema_version == 1,
            "unsupported CaptureRequest schemaVersion"
        );
        ensure!(
            valid_local_id(&request.request_id),
            "a valid requestID is required"
        );
        ensure!(
            (1..=100).contains(&request.items.len()),
            "submit between 1 and 100 items"
        );
        let mut ids = HashSet::new();
        for item in &request.items {
            ensure!(valid_local_id(&item.id), "a valid item id is required");
            ensure!(ids.insert(&item.id), "duplicate item ID");
        }
        Ok(request)
    }
}

impl Store {
    /// The local CLI may stage file attachments supplied by its caller.
    pub fn submit_local(
        &self,
        request: LocalSubmission,
        paths: &BTreeMap<String, String>,
    ) -> Result<Value> {
        self.submit(request, Some(paths), true)
    }

    /// Agent batches never receive a file path or create a new Space.
    pub fn submit_mcp(&self, request: LocalSubmission, organize: bool) -> Result<Value> {
        ensure!(
            request
                .items
                .iter()
                .all(|item| !matches!(item.content, LocalContent::Asset { .. })),
            "MCP batch submission accepts text and links"
        );
        self.submit(request, None, organize)
    }

    fn submit(
        &self,
        request: LocalSubmission,
        paths: Option<&BTreeMap<String, String>>,
        organize: bool,
    ) -> Result<Value> {
        let hash = Sha256::digest(serde_json::to_vec(&request)?);
        let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
        tx.execute_batch(
            "CREATE TABLE IF NOT EXISTS cli_submission_assets (
                digest BLOB PRIMARY KEY, capture_id TEXT NOT NULL
             ) WITHOUT ROWID;",
        )?;
        if paths.is_some() {
            self.recover_submit_files(&tx)?;
        }
        let previous: Option<(Vec<u8>, String)> = tx
            .query_row(
                "SELECT fingerprint, result_json FROM cli_submission_receipts WHERE request_id = ?",
                [&request.request_id],
                |row| Ok((row.get(0)?, row.get(1)?)),
            )
            .optional()?;
        if let Some((previous_hash, result)) = previous {
            ensure!(
                previous_hash == hash.as_slice(),
                "idempotency_conflict: request ID already used for different content"
            );
            let mut result: Value = serde_json::from_str(&result)?;
            result["revision"] = json!(
                result["revision"]
                    .as_u64()
                    .context("invalid stored revision")?
                    + 1
            );
            tx.execute(
                "UPDATE cli_submission_receipts SET result_json = ? WHERE request_id = ?",
                params![serde_json::to_string(&result)?, request.request_id],
            )?;
            tx.commit()?;
            return Ok(result);
        }

        let mut sequence: u64 = tx.query_row(
            "SELECT last_sequence FROM vault_intake_sequence WHERE singleton = 1",
            [],
            |row| row.get(0),
        )?;
        let mut items = Vec::new();
        let mut counts = BTreeMap::<&str, usize>::new();
        let mut revision = 2;
        let mut total_bytes = 0;
        let mut retained = Vec::new();
        // Limit extraction under the write lock to less than SQLite's busy timeout.
        let extraction_deadline = Instant::now() + Duration::from_secs(3);
        for item in request.items {
            sequence += 1;
            let mut result =
                json!({"itemID":item.id,"attempt":1,"sequence":sequence,"warnings":[]});
            let title = item
                .metadata
                .as_ref()
                .and_then(|metadata| metadata.title.as_deref())
                .map(str::trim)
                .filter(|title| !title.is_empty());
            let mut files = Vec::new();
            let mut digest = None;
            let fields = match item.content {
                LocalContent::Text { text } if !text.trim().is_empty() => {
                    let title = title.map_or_else(|| super::note_title::from_markdown(&text), str::to_owned);
                    Ok(json!({"kind":"note","title":title,"body":text}))
                }
                LocalContent::Text { .. } => {
                    Err(("invalidInput", "There's no text to capture.", false))
                }
                LocalContent::Link { url } if valid_local_link(&url) => {
                    Ok(json!({"kind":"link","url":url,"title":title.unwrap_or(&url)}))
                }
                LocalContent::Link { .. } => {
                    Err(("invalidInput", "This isn't a valid web link.", false))
                }
                LocalContent::Asset { asset } => match paths
                    .and_then(|paths| paths.get(&asset.attachment_id))
                {
                    None => Err((
                        "sourceUnavailable",
                        "This attachment wasn't supplied. Upload it again.",
                        false,
                    )),
                    Some(path) => {
                        match self.stage_local_asset(&asset, Path::new(path), &mut total_bytes) {
                            Ok((file, hash)) => {
                                let mut fields = json!({"kind":file.0,"title":title.or(file.2.as_deref()).unwrap_or("Attachment")});
                                if file.0 == "image" {
                                    if let Some(name) = file.2.as_deref() {
                                        fields["source_file_name"] = json!(name);
                                    }
                                }
                                files.push(file);
                                digest = Some(hash);
                                Ok(fields)
                            }
                            Err(_) => Err((
                                "persistence",
                                "Couldn't save this capture. Try again.",
                                true,
                            )),
                        }
                    }
                },
            };
            let fields = fields.and_then(|mut fields| {
                if let Some(metadata) = item.metadata {
                    if let Some(description) = metadata
                        .description
                        .as_deref()
                        .map(str::trim)
                        .filter(|value| !value.is_empty())
                    {
                        fields["description"] = json!(description);
                    }
                    if fields["kind"] == "note" {
                        if let Some(url) = metadata
                            .source_url
                            .as_deref()
                            .map(str::trim)
                            .filter(|value| valid_local_link(value))
                        {
                            fields["url"] = json!(url);
                        }
                    }
                }
                if let Some(organization) = item.organization {
                    if let Some(tags) = organization.tags {
                        fields["tags"] = json!(tags);
                    }
                    if let Some(spaces) = organization.space_ids {
                        let resolved = spaces
                            .iter()
                            .map(|space| resolve_space_selector(&tx, space, paths.is_some()))
                            .collect::<Result<Vec<_>>>()
                            .map_err(|_| {
                                (
                                    "invalidInput",
                                    "A Space selector is missing or ambiguous.",
                                    false,
                                )
                            })?;
                        fields["spaces"] = json!(resolved);
                    }
                }
                Ok(fields)
            });
            let state = match fields {
                Ok(mut fields) => {
                    let image = fields["kind"] == "image";
                    let existing: Option<String> = if image {
                        let hash = digest.as_ref().context("image digest is missing")?;
                        let size = files[0].1.as_file().metadata()?.len();
                        self.existing_image(&tx, hash, size)?
                    } else if let Some(hash) = &digest {
                        tx.query_row(
                            "SELECT c.id FROM cli_submission_assets a JOIN captures c ON c.id = a.capture_id
                             WHERE a.digest = ? AND NOT c.trashed AND c.file IS NOT NULL",
                            [hash.as_slice()], |row| row.get(0),
                        ).optional()?
                    } else if fields["kind"] == "link" {
                        let url = fields["url"].as_str().context("link is missing its URL")?;
                        tx.query_row(
                            "SELECT id FROM captures WHERE url = ? AND kind = 'link' AND NOT trashed ORDER BY seq LIMIT 1",
                            [url], |row| row.get(0),
                        ).optional()?
                    } else {
                        None
                    };
                    let existing = if digest.is_some() && !image {
                        existing.filter(|id| {
                            self.read(&tx, id).is_ok_and(|capture| {
                                let mut originals = capture.original_attachments();
                                originals.next().is_some_and(|file| file.path.is_file())
                                    && originals.next().is_none()
                            })
                        })
                    } else {
                        existing
                    };
                    if let Some(id) = existing {
                        let mut update = Map::new();
                        for (field, action) in [("spaces", "add_spaces"), ("tags", "add_tags")] {
                            if let Some(values) = fields.get(field).filter(|value| {
                                value.as_array().is_some_and(|values| !values.is_empty())
                            }) {
                                update.insert(action.into(), values.clone());
                            }
                        }
                        if !update.is_empty() && !organize {
                            revision += 1;
                            result["failure"] = json!({"code":"scope_denied",
                                "message":"Organize access is required to change an existing capture.",
                                "retryable":false});
                            "rejected"
                        } else {
                            revision += 2;
                            if image {
                                update.insert("triage".into(), "inbox".into());
                            }
                            if !update.is_empty() {
                                update.insert("id".into(), json!(id));
                                self.write_capture(&tx, "edit", &update, None, None)?;
                            }
                            if image {
                                super::agent_write::patch_source_metadata(
                                    &tx, &id, fields.as_object().unwrap(),
                                )?;
                            }
                            result["captureID"] = json!(id);
                            "reused"
                        }
                    } else {
                        revision += 2;
                        if let Some((kind, file, _)) = files.first() {
                            if let Some(body) =
                                super::attachment_text::read(file.path(), kind, extraction_deadline)
                            {
                                fields["body"] = json!(body);
                            }
                        }
                        let saved = self.write_capture(
                            &tx,
                            "save",
                            fields.as_object().unwrap(),
                            None,
                            None,
                        )?;
                        super::agent_write::patch_source_metadata(
                            &tx,
                            &saved.id,
                            fields.as_object().unwrap(),
                        )?;
                        if let Some(hash) = digest {
                            self.write_attachment_set(&tx, &saved.id, &files, false)?;
                            if image {
                                let file = &files[0].1;
                                Self::record_image_digest(
                                    &tx, file.path(), file.as_file().metadata()?.len(), &hash,
                                )?;
                            } else {
                                tx.execute(
                                    "INSERT OR REPLACE INTO cli_submission_assets VALUES (?,?)",
                                    params![hash.as_slice(), saved.id],
                                )?;
                            }
                            retained.extend(files.into_iter().map(|(_, file, _)| file));
                        }
                        result["captureID"] = json!(saved.id);
                        "saved"
                    }
                }
                Err((code, message, retryable)) => {
                    revision += 1;
                    result["failure"] =
                        json!({"code":code,"message":message,"retryable":retryable});
                    "rejected"
                }
            };
            if state != "saved" {
                tx.execute(
                    "UPDATE vault_intake_sequence SET last_sequence = last_sequence + 1",
                    [],
                )?;
            }
            *counts.entry(state).or_default() += 1;
            result["state"] = json!(state);
            items.push(result);
        }
        if !retained.is_empty() {
            File::open(&self.files)?.sync_all()?;
        }
        let result = json!({"batchID":request.request_id,"cancelled":false,"paused":false,"inputClosed":true,
                           "revision":revision,"counts":counts,"items":items});
        tx.execute(
            "INSERT INTO cli_submission_receipts VALUES (?,?,?)",
            params![
                request.request_id,
                hash.as_slice(),
                serde_json::to_string(&result)?
            ],
        )?;
        tx.commit()?;
        for file in &mut retained {
            file.disable_cleanup(true);
        }
        Ok(result)
    }

    fn recover_submit_files(&self, tx: &Transaction<'_>) -> Result<()> {
        // The immediate transaction excludes other submitters while their files
        // are staged. A killed process can leave files without committed rows.
        let mut referenced = tx.prepare(
            "SELECT EXISTS(SELECT 1 FROM capture_attachments WHERE file = ?1
                           UNION ALL SELECT 1 FROM captures WHERE file = ?1)",
        )?;
        for entry in std::fs::read_dir(&self.files)? {
            let entry = entry?;
            let filename = entry.file_name();
            if let Some(name) = filename
                .to_str()
                .filter(|name| name.starts_with(SUBMIT_FILE_PREFIX))
            {
                if entry.file_type()?.is_file()
                    && !referenced.query_row([name], |row| row.get::<_, bool>(0))?
                {
                    std::fs::remove_file(entry.path())?;
                }
            }
        }
        Ok(())
    }

    fn stage_local_asset(
        &self,
        asset: &LocalAsset,
        path: &Path,
        total_bytes: &mut u64,
    ) -> Result<(StagedAttachment, [u8; 32])> {
        ensure!(
            path.metadata()?.is_file(),
            "attachment must be a regular file"
        );
        let input = File::open(path)?;
        let info = input.metadata()?;
        ensure!(info.is_file(), "attachment must be a regular file");
        ensure!(
            info.len() <= 256 * 1024 * 1024 && *total_bytes + info.len() <= 512 * 1024 * 1024,
            "attachment size limit exceeded"
        );
        let filename = super::attachments::display_name(asset.filename.as_deref(), path)?;
        let mime = asset.mime_type.as_deref().unwrap_or("");
        let kind = if mime.starts_with("image/") {
            "image"
        } else if mime == "application/pdf" {
            "pdf"
        } else if mime.starts_with("audio/") {
            "audio"
        } else if mime.starts_with("video/") {
            "video"
        } else {
            "file"
        };
        let suffix = path
            .extension()
            .and_then(|value| value.to_str())
            .map(|extension| format!(".{extension}"))
            .unwrap_or_default();
        let mut file = tempfile::Builder::new()
            .prefix(SUBMIT_FILE_PREFIX)
            .suffix(&suffix)
            .tempfile_in(&self.files)?;
        let size = std::io::copy(&mut input.take(info.len() + 1), file.as_file_mut())?;
        ensure!(size == info.len(), "attachment changed while staging");
        file.as_file().sync_all()?;
        *total_bytes += size;
        let mut digest = Sha256::new();
        std::io::copy(&mut File::open(file.path())?, &mut digest)?;
        Ok(((kind.to_owned(), file, filename), digest.finalize().into()))
    }
}

const SUBMIT_FILE_PREFIX: &str = ".scrollable-submit-";

fn valid_local_id(id: &str) -> bool {
    !id.trim().is_empty() && id.len() <= 512 && !id.chars().any(char::is_control)
}

fn valid_local_link(url: &str) -> bool {
    url.strip_prefix("https://")
        .or_else(|| url.strip_prefix("http://"))
        .and_then(|rest| rest.split(['/', '?', '#']).next())
        .is_some_and(|host| !host.is_empty() && !host.contains('@'))
        && !url
            .chars()
            .any(|c| c.is_whitespace() || c.is_control() || c == '\\')
}
