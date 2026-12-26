//! Local capture store used by the Scrollable RPC and MCP frontends.
//!
//! Lists exclude trash by default. Text searches rank title matches first, then newest;
//! other lists sort newest first. List takes `sort` (newest, oldest, title, shuffle, or relevance) and a
//! signed integer `seed` for shuffle (default 0). Pages default to 100 rows,
//! with an explicit maximum of 1000. `count` uses the same filters and returns
//! the total before pagination. Search matches every whitespace-separated term as a literal
//! prefix phrase. Omitted update fields keep their values. JSON null clears
//! `url`, `space`, `file`, and `due_at`. Updates can merge
//! `add_tags`, `remove_tags`, `add_spaces`, and `remove_spaces` arrays in
//! one transaction, applying removals before additions. Capture `spaces` is ordered, and its
//! first entry is returned in the legacy `space` field. An explicit `spaces`
//! array replaces all memberships and takes precedence over `space`; a legacy
//! `space` patch sets or removes the primary membership and keeps the others.
//! Explicit `triage` takes precedence over `inbox`. A legacy false `inbox` moves
//! an inbox capture to archive and preserves later/archive on other captures.
//! `due_at` is a nullable Unix timestamp in seconds. It does not change triage.
//! List filters include `space`, `area`, `triage` and inclusive `due_before`.
//! `areas` and `list_areas` return [{name, spaces}]; `add_area {name}` returns
//! the same shape. `add_space {name, area?}` groups or moves a space. Pass a null
//! area to ungroup it. Space operations return the legacy flat name list.
//! `assign_space {id, ids, additive}` uses the stable Space ID from `library_page`.
//! It atomically assigns active captures, archives Inbox items, and returns null.
//!
//! `annotations {id}` lists annotations in creation order. `add_annotation`
//! accepts the capture ID, kind (highlight or comment), text, and optional page,
//! start, length, and quote. The reader uses zero-based pages and UTF-16 ranges.
//! `delete_annotation {id, key}` returns null on success.
//! `backup {path}` creates a new vault directory and returns its absolute path
//! and the number of attachments copied. The destination parent must exist.
//! CSV preview and import accept a CSV file or its containing folder. CSV
//! export writes active captures to a new folder. Use backup for a full vault
//! copy including trash, annotations, and area definitions.
//! `sync {path}` opts into one exchange with a selected folder and returns
//! published, applied, conflicts, invalid, and deferred counts. The folder
//! contains immutable capture revisions and content-addressed attachments.

mod agent_write;
mod assistant_history;
mod ai_review;
mod annotations;
mod attachments;
mod note_title;
pub const PDF_THUMBNAIL_KIND: &str = "pdf_thumbnail";
pub const IMAGE_COLORS_KIND: &str = "image_colors";
pub const IMAGE_OCR_KIND: &str = "image_ocr";
pub const PDF_TEXT_KIND: &str = "pdf_extracted_text";
pub const VIDEO_THUMBNAIL_KIND: &str = "video_thumbnail";
pub const VIDEO_PREVIEW_STRIP_KIND: &str = "video_preview_strip";
pub const VIDEO_PREVIEW_METADATA_KIND: &str = "video_preview_metadata";

pub const READER_HTML_KIND: &str = "\u{72}esurf_reader_html";
pub const READER_MARKDOWN_KIND: &str = "\u{72}esurf_reader_markdown";
pub const READER_TEXT_KIND: &str = "\u{72}esurf_reader_text";
pub const READER_METADATA_KIND: &str = "\u{72}esurf_reader_metadata";

pub fn is_reader_sidecar(kind: &str) -> bool {
    matches!(
        kind,
        READER_HTML_KIND | READER_MARKDOWN_KIND | READER_TEXT_KIND | READER_METADATA_KIND
    )
}

pub fn is_derived_attachment(kind: &str) -> bool {
    is_link_cover(kind)
        || is_reader_sidecar(kind)
        || kind == LINK_FAVICON_KIND
        || matches!(
            kind,
            PDF_THUMBNAIL_KIND
                | IMAGE_COLORS_KIND
                | IMAGE_OCR_KIND
                | PDF_TEXT_KIND
                | VIDEO_THUMBNAIL_KIND
                | VIDEO_PREVIEW_STRIP_KIND
                | VIDEO_PREVIEW_METADATA_KIND
        )
}
mod attachment_text;
mod authors;
pub use attachment_text::bundled_preview_helper;
mod backup;
mod capture_deletion;
mod color_search;
pub use color_search::apply_query_colors;
mod literal_search;
pub use literal_search::{collapse_spaces, query_terms, reported_query_terms};
mod handoffs;
mod index_maintenance;
mod import_storage;
pub use import_storage::prepare as prepare_import_storage;
mod link_capture;
mod link_cover;
pub use link_cover::{
    is_link_cover, preferred_link_cover, LINK_FAVICON_KIND, MAX_CAPTURE_ATTACHMENTS,
};
use link_cover::{link_cover_position, LinkCover};
mod note_inline_image;
mod organization;
mod quick_search;
mod reader_articles;
mod replica;
mod archive_import;
pub use archive_import::valid_archive_file_id;
mod smart_views;
mod social_post;
mod stacks;
mod submissions;
pub use submissions::LocalSubmission;
mod transfer;

use anyhow::{bail, ensure, Context, Result};
use organization::apply_membership_delta;
use rusqlite::types::Value as SqlValue;
use rusqlite::OptionalExtension;
use rusqlite::{params, params_from_iter, Connection, Row, Transaction, TransactionBehavior};
use serde::Serialize;
use serde_json::{Map, Value};
use std::fs::{self, File};
use std::path::{Path, PathBuf};
use std::time::Duration;
use tempfile::NamedTempFile;

const DEFAULT_PAGE_SIZE: i64 = 100;
const MAX_PAGE_SIZE: i64 = 1000;

const STYLE_CONTEXT: &str = "substr(c.user_note,1,1024),
    (SELECT substr(description,1,512) FROM capture_source_metadata WHERE capture_id = c.id),
    (SELECT json_group_array(tag) FROM
        (SELECT substr(value,1,100) AS tag FROM json_each(c.tags)
         WHERE type = 'text' ORDER BY key LIMIT 32))";

const COLUMNS: &str = "c.id, c.title, c.kind, c.body, c.url, c.tags,
    c.preference, c.favorite, c.inbox, c.trashed, c.created_at, c.file, c.triage, c.due_at,
    (SELECT json_group_array(space) FROM
        (SELECT s.name AS space FROM capture_spaces m JOIN spaces s ON s.sync_id=m.space WHERE m.capture = c.seq ORDER BY m.position)), c.attribution, (SELECT json_group_array(json(author_json)) FROM (
        SELECT json_object('name', a.name, 'aliases',
            (SELECT json_group_array(display) FROM
                (SELECT display FROM author_names WHERE author = a.id AND alias = 1 ORDER BY normalized)))
            AS author_json
        FROM authors a JOIN capture_authors ca ON ca.author = a.id
        WHERE ca.capture = c.seq ORDER BY a.name COLLATE NOCASE, a.name
    )), (SELECT json_group_array(json_object('path', file, 'kind', kind, 'original_filename', original_filename)) FROM
        (SELECT file, kind, original_filename FROM capture_attachments WHERE capture = c.seq ORDER BY position)), c.original_filename,
    (SELECT description FROM capture_source_metadata WHERE capture_id = c.id),
    (SELECT source_app FROM capture_source_metadata WHERE capture_id = c.id),
    (SELECT revision FROM replica_changes WHERE capture_id = c.id),
    (SELECT updated_at FROM capture_history WHERE capture_id = c.id),
    (SELECT opened_at FROM capture_history WHERE capture_id = c.id),
    (SELECT json_group_array(space) FROM (SELECT space FROM capture_spaces WHERE capture=c.seq ORDER BY position)), c.user_note, c.link_cover, c.source_file_name, c.trash_expires_at,
    coalesce(c.device_name, (SELECT json_extract(source_dates, '$.sourceSnapshot.deviceName')
        FROM archive_imports WHERE capture_id = c.id
          AND json_type(source_dates, '$.sourceSnapshot.deviceName') = 'text'))";

/// A vault directory contains the SQLite database and managed attachment files.
pub struct Store {
    db: Connection,
    files: PathBuf,
}

type FindRefinementCounts = [std::collections::HashMap<String, usize>; 3];
type FindComments = std::collections::HashMap<String, String>;
const IMPORTED_CREATION: &str =
    "coalesce((SELECT unixepoch(json_extract(source_dates,'$.createdAt'),'subsec')
    FROM archive_imports WHERE capture_id = c.id
    AND unixepoch(json_extract(source_dates,'$.createdAt')) = c.created_at), c.created_at)";

pub struct FindPage {
    pub rows: Vec<Value>,
    pub comments: FindComments,
    pub total: u64,
    pub fingerprint: String,
    pub refinements: Option<FindRefinementCounts>,
    pub alternatives: Option<FindAlternatives>,
    pub meaning_total: u64,
    pub meaning_matches: std::collections::HashSet<String>,
}

pub struct FindAlternatives {
    pub total: i64,
    pub rows: Vec<Value>,
    pub comments: FindComments,
}

pub enum SemanticInput {
    Count(i64),
    Document(Value),
}

#[derive(Debug, PartialEq, Eq, Serialize)]
pub struct ImageCandidate {
    pub id: String,
    pub name: String,
}

#[derive(Serialize)]
pub struct ImageSimilarityInput {
    pub id: String,
    pub name: String,
    pub tags: Vec<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub note: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub description: Option<String>,
    pub preference: String,
}

#[derive(Serialize)]
pub struct ImageSimilarityInputs {
    pub anchors: Vec<ImageSimilarityInput>,
    pub candidates: Vec<ImageSimilarityInput>,
}

pub fn valid_image_similarity_id(id: &str) -> bool {
    !id.trim().is_empty() && id.len() <= 256 && !id.chars().any(char::is_control)
}

#[derive(Serialize)]
struct Capture {
    id: String,
    authors: Vec<authors::Author>,
    attribution: Option<String>,
    description: Option<String>,
    source_app: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    source_file_name: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    device_name: Option<String>,
    title: String,
    kind: String,
    body: String,
    user_note: Option<String>,
    url: Option<String>,
    space: Option<String>,
    spaces: Vec<String>,
    space_ids: Vec<String>,
    triage: String,
    due_at: Option<i64>,
    tags: Vec<String>,
    preference: String,
    favorite: bool,
    inbox: bool,
    trashed: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    trash_expires_at: Option<i64>,
    created_at: i64,
    updated_at: i64,
    opened_at: Option<i64>,
    file: Option<PathBuf>,
    attachments: Vec<attachments::Attachment>,
    #[serde(skip_serializing_if = "Option::is_none")]
    link_cover: Option<String>,
    #[serde(skip)]
    explicit_attachments: bool,
    #[serde(skip)]
    version: i64,
}

impl Capture {
    fn original_attachments(&self) -> impl Iterator<Item = &attachments::Attachment> {
        self.attachments
            .iter()
            .filter(|file| !is_derived_attachment(&file.kind))
    }
}

impl Store {
    /// Map unambiguous labels to durable IDs. Use space_labels to enumerate all Spaces.
    pub fn space_identities(&self) -> Result<std::collections::HashMap<String, String>> {
        let mut query = self.db.prepare(
            "SELECT name, min(sync_id) FROM spaces GROUP BY name COLLATE NOCASE HAVING count(*)=1",
        )?;
        let rows = query.query_map([], |row| Ok((row.get(0)?, row.get(1)?)))?;
        Ok(rows.collect::<rusqlite::Result<_>>()?)
    }

    pub fn space_labels(&self) -> Result<std::collections::HashMap<String, String>> {
        let mut query = self.db.prepare("SELECT sync_id, name FROM spaces")?;
        let rows = query.query_map([], |row| Ok((row.get(0)?, row.get(1)?)))?;
        Ok(rows.collect::<rusqlite::Result<_>>()?)
    }

    pub fn resolve_space_selector(&self, selector: &str, allow_new: bool) -> Result<String> {
        resolve_space_selector(&self.db, selector, allow_new)
    }

    pub fn open(vault: &Path) -> Result<Self> {
        fs::create_dir_all(vault)?;
        let vault = vault.canonicalize()?;
        let files = vault.join("files");
        fs::create_dir_all(&files)?;
        ensure!(
            !files.symlink_metadata()?.is_symlink(),
            "vault files directory is a symlink"
        );
        let db = Connection::open(vault.join("scrollable.sqlite3"))?;
        db.busy_timeout(Duration::from_secs(5))?;
        db.create_scalar_function(
            "capture_is_youtube",
            1,
            rusqlite::functions::FunctionFlags::SQLITE_UTF8
                | rusqlite::functions::FunctionFlags::SQLITE_DETERMINISTIC,
            |context| {
                let url = context.get::<Option<String>>(0)?;
                Ok(url.as_deref().and_then(web_source_host).is_some_and(|host| {
                    host == "youtube.com" || host == "youtu.be" || host.ends_with(".youtube.com")
                }))
            },
        )?;
        db.create_scalar_function(
            "capture_source_host",
            1,
            rusqlite::functions::FunctionFlags::SQLITE_UTF8
                | rusqlite::functions::FunctionFlags::SQLITE_DETERMINISTIC,
            |context| Ok(context.get::<Option<String>>(0)?.as_deref().and_then(web_source_host)),
        )?;
        db.create_scalar_function(
            "capture_shuffle",
            2,
            rusqlite::functions::FunctionFlags::SQLITE_UTF8
                | rusqlite::functions::FunctionFlags::SQLITE_DETERMINISTIC,
            |context| Ok(shuffle_key(context.get(0)?, context.get(1)?)),
        )?;
        db.create_scalar_function(
            "legacy_space_id",
            1,
            rusqlite::functions::FunctionFlags::SQLITE_UTF8
                | rusqlite::functions::FunctionFlags::SQLITE_DETERMINISTIC,
            |context| {
                use sha2::{Digest, Sha256};
                let name = context.get::<String>(0)?;
                Ok(format!("{:x}", Sha256::digest(name.as_bytes())))
            },
        )?;
        db.execute_batch("PRAGMA foreign_keys = ON; PRAGMA synchronous = FULL;")?;
        literal_search::register(&db)?;
        let version =
            |db: &Connection| db.query_row("PRAGMA user_version", [], |row| row.get::<_, i64>(0));
        if version(&db)? < 38 {
            let tx = Transaction::new_unchecked(&db, TransactionBehavior::Immediate)?;
            let previous = version(&tx)?;
            if (6..=37).contains(&previous) {
                // Keep import receipts and stable identifiers from existing libraries.
                for (legacy, current) in [
                    ("\u{72}esurf_imports", "archive_imports"),
                    ("\u{72}esurf_smart_view_imports", "archive_smart_view_imports"),
                ] {
                    let exists: bool = tx.query_row(
                        "SELECT EXISTS(SELECT 1 FROM sqlite_schema WHERE type = 'table' AND name = ?)",
                        [legacy],
                        |row| row.get(0),
                    )?;
                    if exists {
                        tx.execute_batch(&format!("ALTER TABLE {legacy} RENAME TO {current};"))?;
                    }
                }
                if previous == 37 {
                    tx.execute_batch("DROP TRIGGER IF EXISTS \u{72}esurf_device_name_replica_update;")?;
                }
            }
            if version(&tx)? == 0 {
                tx.execute_batch(include_str!("store.sql"))?;
            }
            if version(&tx)? == 1 {
                tx.execute_batch(include_str!("store_v2.sql"))?;
            }
            if version(&tx)? == 2 {
                tx.execute_batch(include_str!("store_v3.sql"))?;
            }
            if version(&tx)? == 3 {
                tx.execute_batch(include_str!("store_v4.sql"))?;
            }
            if version(&tx)? == 4 {
                tx.execute_batch(include_str!("store_v5.sql"))?;
            }
            if version(&tx)? == 5 {
                tx.execute_batch(include_str!("store_v6.sql"))?;
            }
            if version(&tx)? == 6 {
                tx.execute_batch(include_str!("store_v7.sql"))?;
            }
            if version(&tx)? == 7 {
                tx.execute_batch(include_str!("store_v8.sql"))?;
            }
            if version(&tx)? == 8 {
                tx.execute_batch(include_str!("store_v9.sql"))?;
            }
            if version(&tx)? == 9 {
                tx.execute_batch(include_str!("store_v10.sql"))?;
            }
            if version(&tx)? == 10 {
                tx.execute_batch(include_str!("store_v11.sql"))?;
            }
            if version(&tx)? == 11 {
                tx.execute_batch(include_str!("store_v12.sql"))?;
            }
            if version(&tx)? == 12 {
                tx.execute_batch(include_str!("store_v13.sql"))?;
            }
            if version(&tx)? == 13 {
                tx.execute_batch(include_str!("store_v14.sql"))?;
            }
            if version(&tx)? == 14 {
                tx.execute_batch(include_str!("store_v15.sql"))?;
            }
            if version(&tx)? == 15 {
                tx.execute_batch(include_str!("store_v16.sql"))?;
            }
            if version(&tx)? == 16 {
                tx.execute_batch(include_str!("store_v17.sql"))?;
            }
            if version(&tx)? == 17 {
                tx.execute_batch(include_str!("store_v18.sql"))?;
            }
            if version(&tx)? == 18 {
                tx.execute_batch(include_str!("store_v19.sql"))?;
            }
            if version(&tx)? == 19 {
                tx.execute_batch(include_str!("store_v20.sql"))?;
            }
            if version(&tx)? == 20 {
                tx.execute_batch(include_str!("store_v21.sql"))?;
            }
            if version(&tx)? == 21 {
                tx.execute_batch(include_str!("store_v22.sql"))?;
            }
            if version(&tx)? == 22 {
                tx.execute_batch(include_str!("store_v23.sql"))?;
                let name = vault
                    .file_name()
                    .and_then(|value| value.to_str())
                    .unwrap_or("Library");
                tx.execute("INSERT INTO vault_identity(singleton,id,name) VALUES(1,lower(hex(randomblob(16))),?)", [name])?;
                tx.pragma_update(None, "user_version", 23)?;
            }
            if version(&tx)? == 23 {
                tx.execute_batch(include_str!("store_v24.sql"))?;
            }
            if version(&tx)? == 24 {
                tx.execute_batch(include_str!("store_v25.sql"))?;
            }
            if version(&tx)? == 25 {
                tx.execute_batch(include_str!("store_v26.sql"))?;
            }
            if version(&tx)? == 26 {
                tx.execute_batch(include_str!("store_v27.sql"))?;
            }
            if version(&tx)? == 27 {
                tx.execute_batch(include_str!("store_v28.sql"))?;
            }
            if version(&tx)? == 28 {
                tx.execute_batch(include_str!("store_v29.sql"))?;
            }
            if version(&tx)? == 29 {
                tx.execute_batch(include_str!("store_v30.sql"))?;
            }
            if version(&tx)? == 30 {
                tx.execute_batch(include_str!("store_v31.sql"))?;
            }
            if version(&tx)? == 31 {
                tx.execute_batch(include_str!("store_v32.sql"))?;
            }
            if version(&tx)? == 32 {
                tx.execute_batch(include_str!("store_v33.sql"))?;
            }
            if version(&tx)? == 33 {
                tx.execute_batch(include_str!("store_v34.sql"))?;
            }
            if version(&tx)? == 34 {
                tx.execute_batch(include_str!("store_v35.sql"))?;
            }
            if version(&tx)? == 35 {
                tx.execute_batch(include_str!("store_v36.sql"))?;
            }
            if version(&tx)? == 36 {
                tx.execute_batch(include_str!("store_v37.sql"))?;
            }
            if version(&tx)? == 37 {
                tx.execute_batch(include_str!("store_v38.sql"))?;
            }
            tx.commit()?;
        }
        let version = version(&db)?;
        ensure!(version == 38, "unsupported vault schema version {version}");
        color_search::register(&db, files.clone())?;
        let store = Self { db, files };
        let _ = store.retry_deleted_files();
        Ok(store)
    }

    /// Calls one operation with a JSON object and returns its raw JSON result.
    pub fn call(&self, op: &str, args: &Value) -> Result<Value> {
        let args = args.as_object().context("args must be a JSON object")?;
        if matches!(
            op,
            "library_page"
                | "quick_search"
                | "library_sources"
                | "list"
                | "list_ids"
                | "count"
                | "scope_counts"
                | "read"
                | "read_batch"
                | "agent_read"
                | "read_handoff"
                | "update"
                | "bulk_organize"
                | "backup"
        ) {
            self.expire_trash()?;
        }
        if matches!(
            op,
            "library_page"
                | "quick_search"
                | "library_sources"
                | "library_file_bytes"
                | "list"
                | "list_ids"
                | "read_batch"
                | "count"
                | "read"
        ) {
            self.db.execute("UPDATE captures SET triage = 'inbox', inbox = 1 WHERE triage = 'later' AND trashed = 0 AND due_at IS NOT NULL AND due_at <= unixepoch()", [])?;
        }
        match op {
            "assistant_history" => self.assistant_history(args),
            "read_assistant_conversation" => self.read_assistant_conversation(args),
            "read_assistant_exchange" => self.read_assistant_exchange(args),
            "save_assistant_exchange" => self.save_assistant_exchange(args),
            "library_color_swatches" => color_search::library_swatches(&self.db, &self.files),
            "library_sources" => self.library_sources(args),
            "library_color_options" => Ok(color_search::library_options(
                optional(args, "query")?.unwrap_or_default(),
            )),
            "create_handoff" | "read_handoff" => self.handoff(op, args),
            "pending_reminders" => {
                let mut statement = self.db.prepare(
                    "SELECT id, title, due_at FROM captures WHERE triage = 'later' AND trashed = 0 AND due_at > unixepoch() ORDER BY due_at, id LIMIT 65",
                )?;
                let rows = statement.query_map([], |row| {
                    Ok(serde_json::json!({"id": row.get::<_, String>(0)?, "title": row.get::<_, String>(1)?, "due_at": row.get::<_, i64>(2)?}))
                })?;
                Ok(Value::Array(rows.collect::<rusqlite::Result<Vec<_>>>()?))
            }
            "widget_candidates" => self.widget_candidates(),
            "list" => serde_json::to_value(self.list(args)?).map_err(Into::into),
            "quick_search" => self.quick_search(args),
            "list_ids" => serde_json::to_value(self.list_ids(args)?).map_err(Into::into),
            "graph_inputs" => self.graph_inputs(args),
            "read_batch" => self.read_batch(args),
            "space_counts" => {
                let mut statement = self.db.prepare(
                    "SELECT s.name, count(c.seq), s.sync_id FROM spaces s
                     LEFT JOIN capture_spaces m ON m.space = s.sync_id
                     LEFT JOIN captures c ON c.seq = m.capture AND c.trashed = 0
                     GROUP BY s.sync_id ORDER BY s.name COLLATE NOCASE, s.name, s.sync_id",
                )?;
                let spaces = statement.query_map([], |row| {
                    Ok(serde_json::json!({"name":row.get::<_, String>(0)?, "count":row.get::<_, i64>(1)?, "id":row.get::<_,String>(2)?}))
                })?;
                Ok(Value::Array(spaces.collect::<rusqlite::Result<Vec<_>>>()?))
            }
            "scope_counts" => {
                let keys = ["all", "inbox", "later", "archive", "favorites", "trash"];
                let counts = self.db.query_row(
                    "SELECT count(*) FILTER (WHERE NOT trashed),
                            count(*) FILTER (WHERE NOT trashed AND triage = 'inbox'),
                            count(*) FILTER (WHERE NOT trashed AND triage = 'later'),
                            count(*) FILTER (WHERE NOT trashed AND triage = 'archive'),
                            count(*) FILTER (WHERE NOT trashed AND favorite),
                            count(*) FILTER (WHERE trashed) FROM captures",
                    [],
                    |row| {
                        keys.iter()
                            .enumerate()
                            .map(|(i, key)| {
                                Ok(((*key).to_owned(), Value::from(row.get::<_, i64>(i)?)))
                            })
                            .collect::<rusqlite::Result<Map<String, Value>>>()
                    },
                )?;
                Ok(counts.into())
            }
            "semantic_documents" => self.semantic_documents(args),
            "image_candidates" => Ok(serde_json::to_value(
                self.filtered_image_candidates(required(args, "anchor")?, args)?,
            )?),
            "image_similarity_inputs" => {
                Ok(serde_json::to_value(self.image_similarity_inputs(args)?)?)
            }
            "count" => Ok(self.filtered_count(args)?.into()),
            "library_file_bytes" => Ok(self.library_file_bytes(args)?.into()),
            "library_page" => self.library_page(args),
            "smart_views" => self.smart_views(),
            "add_smart_view" | "update_smart_view" | "delete_smart_view" => {
                self.write_smart_view(op, args)
            }
            "authors" | "capture_authors" | "add_author" | "link_author" | "unlink_author" => {
                self.author_operation(op, args)
            }
            "agent_create" | "agent_update" | "receipt_update" | "agent_create_receipt"
            | "agent_update_receipt" => self.agent_write(op, args),
            "agent_trash" => self.agent_trash(args),
            "ai_review" | "save_ai_review" | "apply_ai_review" | "discard_ai_review"
            | "claim_automatic_ai" => self.ai_review(op, args),
            "receipt_update_batch" => self.receipt_update_batch(args),
            "reader_article" => Ok(serde_json::to_value(
                self.article(&self.db, required(args, "id")?)?,
            )?),
            "save_reader_article" => self.save_article(args),
            "agent_read" => {
                let tx = self.db.unchecked_transaction()?;
                let value = self.agent_capture(&tx, required(args, "id")?)?;
                tx.commit()?;
                Ok(value)
            }
            "capture_version" => Ok(Value::from(
                self.read(&self.db, required(args, "id")?)?.version,
            )),
            "assign_space" => self.assign_space(args),
            "move_space" => {
                ensure!(args.contains_key("area"), "missing area");
                let changed = self.db.execute(
                    "UPDATE spaces SET area=? WHERE sync_id=?",
                    params![optional(args, "area")?, required(args, "id")?],
                )?;
                ensure!(changed == 1, "Space no longer exists in this library");
                Ok(Value::Null)
            }
            "record_open" => {
                let count = self.db.execute(
                    "UPDATE capture_history SET opened_at = max(coalesce(opened_at, 0) + 1, CAST(unixepoch('subsec') * 1000 AS INTEGER)) WHERE capture_id = ?",
                    [required(args, "id")?],
                )?;
                ensure!(count == 1, "capture not found");
                Ok(Value::Null)
            }
            "read" => serde_json::to_value(self.read(&self.db, required(args, "id")?)?)
                .map_err(Into::into),
            "submit_once" => self.submit_once(args),
            "save_social_post" => self.save_social_post(args),
            "save_or_organize_link" => self.save_or_organize_link(args),
            "import_image" => {
                ensure!(string(args, "kind")? == "image", "expected an image");
                self.save_or_reuse_file(args, false, true)
            }
            "prepare_import_storage" => import_storage::prepare(args),
            "set_link_cover" => self.set_link_cover(args),
            "save_sampled_color" => self.save_sampled_color(args),
            "set_capture_date" => {
                serde_json::to_value(self.set_capture_date(args)?).map_err(Into::into)
            }
            "save_voice" => {
                let mut fields = args.clone();
                fields.insert("kind".into(), "voiceNote".into());
                let capture = self.write("save", &fields, false)?;
                let version = capture.version;
                let mut value = serde_json::to_value(capture)?;
                value["version"] = version.into();
                Ok(value)
            }
            "save" | "update" => {
                serde_json::to_value(self.write(op, args, false)?).map_err(Into::into)
            }
            "bulk_organize" => self.organize(args),
            "delete_trashed" => self.delete_trashed(args),
            "list_stacks"
            | "list_stack_details"
            | "stack_selection"
            | "create_stack"
            | "ungroup_stack"
            | "append_stack"
            | "remove_stack_members"
            | "promote_stack"
            | "rename_stack"
            | "delete_stack" => self.stacks(op, args),
            "spaces" | "space_details" | "add_space" | "update_space" | "rename_space"
            | "delete_space" => self.spaces(op, args),
            "areas" | "list_areas" | "add_area" | "delete_area" => self.areas(op, args),
            "annotations" | "add_annotation" | "add_annotation_receipt" | "delete_annotation" => {
                self.annotations(op, args)
            }
            "archive_preview" | "archive_import" => {
                self.archive_transfer(op, Path::new(required(args, "path")?))
            }
            "\u{72}esurf_preview" => {
                self.archive_transfer("archive_preview", Path::new(required(args, "path")?))
            }
            "\u{72}esurf_import" => {
                self.archive_transfer("archive_import", Path::new(required(args, "path")?))
            }
            "csv_preview" | "csv_import" | "csv_export" => self.transfer(op, args),
            "sync" => self.sync(Path::new(required(args, "path")?)),
            "sync_guarded" => self.sync_guarded(
                Path::new(required(args, "path")?),
                args.get("identity").context("sync identity is required")?,
            ),
            "backup" => self.backup(required(args, "path")?),
            "create_tag" => {
                let name = required(args, "name")?.trim();
                ensure!(
                    !name.is_empty() && name.len() <= 500 && !name.chars().any(char::is_control),
                    "invalid tag name"
                );
                self.db.execute(
                    "INSERT OR IGNORE INTO tag_catalog (tag) VALUES (?1)",
                    [name],
                )?;
                Ok(Value::String(name.to_owned()))
            }
            "tags" => {
                let mut statement = self.db.prepare(
                    "SELECT tag FROM (SELECT tag FROM capture_tags UNION SELECT tag FROM tag_catalog)
                     ORDER BY tag COLLATE NOCASE, tag",
                )?;
                let tags = statement.query_map([], |row| row.get::<_, String>(0))?;
                Ok(serde_json::to_value(
                    tags.collect::<rusqlite::Result<Vec<_>>>()?,
                )?)
            }
            _ => bail!("unknown operation {op}"),
        }
    }

    fn agent_capture(&self, db: &Connection, id: &str) -> Result<Value> {
        let capture = self.read(db, id)?;
        let version = capture.version;
        let article = if reader_articles::link_kind(&capture.kind) && !capture.trashed {
            reader_articles::stored_reader_article(db, id)?
                .filter(|article| Some(&article.source_url) == capture.url.as_ref())
        } else {
            None
        };
        let mut value = serde_json::to_value(capture)?;
        value["version"] = version.into();
        value["annotations"] = Self::capture_annotations(db, id)?;
        if let Some(article) = article {
            value["reader_article"] = serde_json::to_value(article)?;
        }
        Ok(value)
    }

    fn read(&self, db: &Connection, id: &str) -> Result<Capture> {
        let sql = format!("SELECT {COLUMNS} FROM captures c WHERE id = ?");
        db.query_row(&sql, [id], |row| self.capture(row))
            .with_context(|| format!("read capture {id}"))
    }

    fn capture(&self, row: &Row<'_>) -> rusqlite::Result<Capture> {
        let spaces = json_strings(row, 14)?;
        let kind: String = row.get(2)?;
        let file = row
            .get::<_, Option<String>>(11)?
            .map(|name| self.files.join(name));
        let encoded: String = row.get(17)?;
        let mut attachments: Vec<attachments::Attachment> = serde_json::from_str(&encoded)
            .map_err(|error| {
                rusqlite::Error::FromSqlConversionFailure(
                    17,
                    rusqlite::types::Type::Text,
                    Box::new(error),
                )
            })?;
        let explicit_attachments = !attachments.is_empty();
        for attachment in &mut attachments {
            attachment.path = self.files.join(&attachment.path);
        }
        if let Some(path) = &file {
            if attachments.iter().all(|item| {
                item.kind == note_inline_image::KIND
                    || is_link_cover(&item.kind)
                    || is_reader_sidecar(&item.kind)
                    || item.kind == LINK_FAVICON_KIND
            }) {
                attachments.insert(
                    0,
                    attachments::Attachment {
                        path: path.clone(),
                        kind: kind.clone(),
                        original_filename: row.get(18)?,
                    },
                );
            }
        }
        Ok(Capture {
            id: row.get(0)?,
            attribution: row.get(15)?,
            description: row.get(19)?,
            source_app: row.get(20)?,
            source_file_name: row.get(27)?,
            device_name: row.get(29)?,
            version: row.get(21)?,
            authors: {
                let value: String = row.get(16)?;
                serde_json::from_str(&value).map_err(|error| {
                    rusqlite::Error::FromSqlConversionFailure(
                        16,
                        rusqlite::types::Type::Text,
                        Box::new(error),
                    )
                })?
            },
            title: row.get(1)?,
            kind,
            body: row.get(3)?,
            user_note: row.get(25)?,
            url: row.get(4)?,
            space: spaces.first().cloned(),
            spaces,
            space_ids: json_strings(row, 24)?,
            tags: json_strings(row, 5)?,
            preference: row.get(6)?,
            favorite: row.get(7)?,
            inbox: row.get(8)?,
            trashed: row.get(9)?,
            trash_expires_at: row.get(28)?,
            created_at: row.get(10)?,
            updated_at: row.get(22)?,
            opened_at: row.get(23)?,
            file,
            attachments,
            explicit_attachments,
            link_cover: row.get(26)?,
            triage: row.get(12)?,
            due_at: row.get(13)?,
        })
    }

    fn capture_filter(&self, args: &Map<String, Value>) -> Result<(String, Vec<SqlValue>)> {
        let scope = optional(args, "scope")?.unwrap_or("all");
        let scope_sql = match scope {
            "all" => "c.trashed = 0",
            "any_state" => "1",
            "inbox" => "c.trashed = 0 AND c.inbox = 1",
            "later" => "c.trashed = 0 AND c.triage = 'later'",
            "archive" => "c.trashed = 0 AND c.triage = 'archive'",
            "trash" => "c.trashed = 1",
            "favorites" => "c.trashed = 0 AND c.favorite = 1",
            _ => bail!("unknown scope {scope}"),
        };
        let mut sql = format!("WHERE {scope_sql}");
        let mut values = Vec::new();
        if let Some(id) = optional(args, "image_search_anchor")? {
            sql.push_str(
                " AND c.kind = 'image' AND c.trashed = 0 AND c.file IS NOT NULL AND c.id != ?",
            );
            values.push(id.to_owned().into());
        }
        for key in ["related_ids", "meaning_filter_ids"] {
            if let Some(ids) = library_capture_ids(args, key)? {
                sql.push_str(" AND c.id IN (SELECT value FROM json_each(?))");
                values.push(ids.into());
            }
        }
        if let Some(color) = color_search::filter(args)? {
            sql.push_str(" AND ");
            sql.push_str(color_search::distance_sql!());
            sql.push_str(" IS NOT NULL");
            values.push(color.into());
        }
        if let Some(color) = color_search::named_filter(args)? {
            sql.push_str(" AND ");
            sql.push_str(color_search::distance_sql!());
            sql.push_str(" IS NOT NULL");
            values.push(color.into());
        }
        if let Some(colors) = args.get("query_colors") {
            sql.push_str(" AND ");
            sql.push_str(color_search::distance_sql!());
            sql.push_str(" IS NOT NULL");
            values.push(colors.to_string().into());
        }
        if let Some(query) = optional(args, "query")? {
            ensure!(!query.contains('\0'), "query contains a null character");
            if query_terms(query).next().is_some() {
                let meaning_only = args.get("meaning_only") == Some(&Value::Bool(true));
                if meaning_only {
                    sql.push_str(" AND NOT (");
                } else {
                    sql.push_str(" AND (");
                }
                sql.push_str(&literal_search::capture_condition(
                    query,
                    &mut values,
                    args.get("quick_search_space_names").and_then(Value::as_bool) == Some(true),
                ));
                let ids = library_meaning_ids(args)?;
                if meaning_only {
                    sql.push_str(") AND c.id IN (SELECT value FROM json_each(?)");
                    values.push(ids.unwrap_or_else(|| "[]".into()).into());
                } else if let Some(ids) = ids {
                    sql.push_str(" OR c.id IN (SELECT value FROM json_each(?))");
                    values.push(ids.into());
                }
                sql.push(')');
            } else if args.get("meaning_only") == Some(&Value::Bool(true)) {
                sql.push_str(" AND c.id IN (SELECT value FROM json_each(?))");
                values.push(
                    library_meaning_ids(args)?
                        .unwrap_or_else(|| "[]".into())
                        .into(),
                );
            }
        }
        for (key, clause) in [
            ("space", " AND c.seq IN (SELECT capture FROM capture_spaces WHERE space = ?)"),
            ("area", " AND c.seq IN (SELECT m.capture FROM spaces s JOIN capture_spaces m ON m.space = s.sync_id WHERE s.area = ?)"),
            ("triage", " AND c.triage = ?"),
            ("kind", " AND c.kind = ?"),
            ("preference", " AND c.preference = ?"),
            (
                "tag",
                " AND c.seq IN (SELECT capture FROM capture_tags WHERE tag = ?)",
            ),
        ] {
            if let Some(value) = optional(args, key)? {
                if key == "preference" {
                    validate_preference(value)?;
                } else if key == "triage" {
                    validate_triage(value)?;
                }
                sql.push_str(clause);
                values.push(SqlValue::from(if key == "space" {
                    // An absent Space filter matches no captures.
                    lookup_space(&self.db, value)?.unwrap_or_default()
                } else { value.to_owned() }));
            }
        }
        if let Some(favorite) = args.get("favorite").and_then(Value::as_bool) {
            sql.push_str(" AND c.favorite = ?");
            values.push(SqlValue::from(i64::from(favorite)));
        }
        if let Some(kinds) = args
            .get("kinds")
            .and_then(Value::as_array)
            .filter(|items| !items.is_empty())
        {
            sql.push_str(" AND c.kind IN (SELECT value FROM json_each(?))");
            values.push(serde_json::to_string(kinds)?.into());
        }
        for (key, table, field, mode, defaults_to_any) in [
            ("tags", "capture_tags", "tag", "tag_match", false),
            ("spaces", "capture_spaces", "space", "space_match", true),
        ] {
            let Some(selectors) = args
                .get(key)
                .and_then(Value::as_array)
                .filter(|items| !items.is_empty())
            else {
                continue;
            };
            let any = args
                .get(mode)
                .and_then(Value::as_str)
                .map_or(defaults_to_any, |mode| mode == "any");
            let comparison = if any { "> 0" } else { "= json_array_length(?)" };
            sql.push_str(&format!(
                " AND (SELECT count(*) FROM json_each(?) AS wanted
                WHERE EXISTS (SELECT 1 FROM {table} AS selected
                WHERE selected.capture = c.seq AND selected.{field} = wanted.value)) {comparison}"
            ));
            let list = serde_json::to_string(selectors)?;
            values.push(list.clone().into());
            if !any {
                values.push(list.into());
            }
        }
        if let Some(filters) = args.get("quick_search_filters") {
            let filters = filters.as_array().context("Quick Search filters must be an array")?;
            ensure!(filters.len() <= 24, "too many Quick Search filters");
            let mut type_filters = Vec::new();
            let mut facet_filters = Vec::new();
            for filter in filters {
                let filter = filter.as_object().context("each Quick Search filter must be an object")?;
                ensure!(!filter.contains_key("quick_search_filters"), "nested Quick Search filters");
                let (conditions, parameters) = self.capture_filter(filter)?;
                let predicate = format!("({})", &conditions["WHERE ".len()..]);
                match optional(filter, "quick_search_group")? {
                    Some("type") => type_filters.push((predicate, parameters)),
                    Some("facet") => facet_filters.push((predicate, parameters)),
                    None => {
                        sql.push_str(" AND ");
                        sql.push_str(&predicate);
                        values.extend(parameters);
                    }
                    Some(group) => bail!("unknown Quick Search filter group {group}"),
                }
            }
            // Alternatives within a group are combined before intersecting with the rest of the query.
            for filters in [type_filters, facet_filters] {
                if filters.is_empty() {
                    continue;
                }
                let (predicates, parameters): (Vec<_>, Vec<_>) = filters.into_iter().unzip();
                sql.push_str(" AND (");
                sql.push_str(&predicates.join(" OR "));
                sql.push(')');
                values.extend(parameters.into_iter().flatten());
            }
        }
        for (key, clause) in [
            ("pinned", " AND c.favorite = 1"),
            ("untagged", " AND NOT EXISTS (SELECT 1 FROM capture_tags WHERE capture = c.seq)"),
            ("unenriched", " AND NOT EXISTS (SELECT 1 FROM capture_ai_reviews WHERE capture_id = c.id)
                             AND NOT EXISTS (SELECT 1 FROM capture_ai_applied WHERE capture_id = c.id)
                             AND NOT EXISTS (SELECT 1 FROM archive_imports WHERE capture_id = c.id
                                             AND json_extract(source_dates, '$.enriched') = 1)"),
            ("unopened", " AND NOT EXISTS (SELECT 1 FROM capture_history WHERE capture_id = c.id AND opened_at IS NOT NULL)"),
            ("has_note", " AND c.user_note IS NOT NULL"),
            ("has_reader", " AND lower(c.kind) IN ('link', 'url', 'web', 'article')
                             AND EXISTS (SELECT 1 FROM reader_articles r
                                         WHERE r.capture_id = c.id AND r.source_url = c.url)"),
            ("has_comments", " AND EXISTS (SELECT 1 FROM annotations WHERE capture_id = c.id AND kind = 'comment')"),
            ("has_reminder", " AND c.triage = 'later' AND c.due_at > unixepoch()"),
        ] {
            if let Some(value) = args.get(key) {
                if value.as_bool().with_context(|| format!("{key} must be a boolean"))? {
                    sql.push_str(clause);
                }
            }
        }
        if let Some(source) = optional(args, "source")? {
            if source == "youtube" {
                sql.push_str(" AND capture_is_youtube(c.url)");
            } else {
                let host = normalized_source_host(source).context("invalid source hostname")?;
                sql.push_str(" AND capture_source_host(c.url) = ?");
                values.push(host.into());
            }
        }
        if let Some(author) = optional(args, "author")? {
            sql.push_str(
                " AND c.seq IN (SELECT ca.capture FROM capture_authors ca
                JOIN author_names n ON n.author = ca.author WHERE n.normalized = ?)",
            );
            values.push(authors::name_key(author).into());
        }
        let created_since = optional_integer(args, "created_since")?;
        let created_before = optional_integer(args, "created_before")?;
        if let (Some(since), Some(before)) = (created_since, created_before) {
            ensure!(
                since <= before,
                "created_since must not exceed created_before"
            );
        }
        if let Some(created_since) = created_since {
            sql.push_str(" AND c.created_at >= ?");
            values.push(created_since.into());
        }
        if let Some(created_before) = created_before {
            sql.push_str(" AND c.created_at < ?");
            values.push(created_before.into());
        }
        if let Some(due_before) = optional_integer(args, "due_before")? {
            sql.push_str(" AND c.due_at <= ?");
            values.push(due_before.into());
        }
        Ok((sql, values))
    }

    fn capture_order(
        &self,
        args: &Map<String, Value>,
        values: &mut Vec<SqlValue>,
    ) -> Result<std::borrow::Cow<'static, str>> {
        let seed = optional_integer(args, "seed")?.unwrap_or(0);
        let query = optional(args, "query")?.filter(|q| query_terms(q).next().is_some());
        let color = color_search::filter(args)?;
        let named_color = color_search::named_filter(args)?;
        let query_colors = args.get("query_colors");
        let related = library_related_ids(args)?;
        let meaning_filter = library_capture_ids(args, "meaning_filter_ids")?;
        let default_sort = if query.is_some()
            || color.is_some()
            || named_color.is_some()
            || query_colors.is_some()
            || meaning_filter.is_some()
        {
            "relevance"
        } else {
            "newest"
        };
        let sort = optional(args, "sort")?.unwrap_or(default_sort);
        if sort == "relevance"
            && color.is_none()
            && named_color.is_none()
            && query_colors.is_none()
            && related.is_none()
            && meaning_filter.is_none()
        {
            if let Some(query) = query {
                let title = literal_search::condition(query, values, true);
                let mut order = format!("({title}) DESC, ");
                let space_names = args.get("quick_search_space_names") == Some(&Value::Bool(true));
                if let Some(ids) = library_meaning_ids(args)? {
                    let words = literal_search::capture_condition(query, values, space_names);
                    values.push(ids.into());
                    order.push_str(&format!("CASE WHEN ({words}) THEN -1 ELSE (SELECT key FROM json_each(?) WHERE value=c.id) END, "));
                }
                let find_literal_rank = args.get("find_literal_rank") == Some(&Value::Bool(true));
                if find_literal_rank {
                    let mut terms = query_terms(query);
                    if let (Some(term), None) = (terms.next(), terms.next()) {
                        if !term.quoted {
                            let needle = term.text.to_lowercase();
                            order.push_str("EXISTS (SELECT 1 FROM capture_tags t WHERE t.capture = c.seq AND literal_contains(t.tag, ?)) DESC, ");
                            order.push_str(literal_search::SPACE_NAME_MATCH);
                            order.push_str(" DESC, ");
                            values.extend([needle.clone().into(), needle.into()]);
                        }
                    }
                }
                if args.get("quick_search_updated_order") == Some(&Value::Bool(true)) {
                    order.push_str("(SELECT updated_at FROM capture_history WHERE capture_id = c.id) DESC, ");
                }
                order.push_str("c.created_at DESC, ");
                if find_literal_rank {
                    order.push_str(IMPORTED_CREATION);
                    order.push_str(" DESC, ");
                }
                order.push_str("c.seq DESC");
                return Ok(order.into());
            }
        }
        Ok(match sort {
            "relevance" if query_colors.is_some() => {
                values.push(query_colors.unwrap().to_string().into());
                concat!(color_search::distance_sql!(), " ASC, c.created_at DESC, c.seq DESC")
            }
            "relevance" if named_color.is_some() => {
                values.push(named_color.unwrap().into());
                concat!(color_search::distance_sql!(), " ASC, c.created_at DESC, c.seq DESC")
            }
            "relevance" if color.is_some() => {
                values.push(color.unwrap().into());
                concat!(color_search::distance_sql!(), " ASC, c.created_at DESC, c.seq DESC")
            }
            "relevance" if related.is_some() => {
                values.push(related.unwrap().into());
                "(SELECT key FROM json_each(?) WHERE value=c.id), c.seq ASC"
            }
            "relevance" if meaning_filter.is_some() => {
                values.extend(meaning_filter.map(SqlValue::from));
                "(SELECT key FROM json_each(?) WHERE value=c.id), c.seq ASC"
            }
            "relevance" => "c.created_at DESC, c.seq DESC",
            "newest" if optional(args, "scope")? == Some("inbox") => "(c.triage = 'inbox' AND c.due_at IS NOT NULL AND c.due_at <= unixepoch()) DESC, CASE WHEN c.due_at <= unixepoch() THEN c.due_at END DESC, c.created_at DESC, c.seq DESC",
            "newest" => "c.created_at DESC, c.seq DESC",
            "updated" => "(SELECT updated_at FROM capture_history WHERE capture_id = c.id) DESC, c.seq DESC",
            "updated_asc" => "(SELECT updated_at FROM capture_history WHERE capture_id = c.id) ASC, c.seq ASC",
            "opened" => "(SELECT opened_at FROM capture_history WHERE capture_id = c.id) DESC NULLS LAST, c.seq ASC",
            "opened_asc" => "(SELECT opened_at FROM capture_history WHERE capture_id = c.id) ASC NULLS LAST, c.seq ASC",
            "cli_updated" => "(SELECT updated_at FROM capture_history WHERE capture_id = c.id) DESC, c.id ASC",
            "cli_updated_asc" => "(SELECT updated_at FROM capture_history WHERE capture_id = c.id) ASC, c.id ASC",
            "cli_opened" => "(SELECT opened_at FROM capture_history WHERE capture_id = c.id) DESC NULLS LAST, c.id ASC",
            "cli_opened_asc" => "(SELECT opened_at FROM capture_history WHERE capture_id = c.id) ASC NULLS FIRST, c.id ASC",
            "cli_created" | "cli_created_asc" => {
                let ascending = sort == "cli_created_asc";
                let has_imports = self.db.query_row("SELECT EXISTS(SELECT 1 FROM archive_imports)", [], |row| row.get::<_, bool>(0))?;
                match (ascending, has_imports) {
                    (false, false) => "c.created_at DESC, c.seq DESC",
                    (true, false) => "c.created_at ASC, c.seq ASC",
                    (_, true) => {
                        let direction = if ascending { "ASC" } else { "DESC" };
                        return Ok(format!(
                            "c.created_at {direction}, {IMPORTED_CREATION} {direction},
                             CASE WHEN c.id IN (SELECT capture_id FROM archive_imports) THEN 0 ELSE c.seq END {direction},
                             c.id ASC"
                        ).into());
                    }
                }
            }
            "oldest" => "c.created_at ASC, c.seq ASC",
            "title" => "c.title COLLATE NOCASE ASC, c.seq ASC",
            "title_desc" => "c.title COLLATE NOCASE DESC, c.seq ASC",
            "shuffle" => {
                values.push(seed.into());
                "capture_shuffle(c.seq, ?) ASC, c.seq ASC"
            }
            sort => bail!("unknown sort {sort}"),
        }.into())
    }

    fn widget_candidates(&self) -> Result<Value> {
        use rusqlite::functions::FunctionFlags;
        self.db.create_scalar_function(
            "widget_cover_name",
            1,
            FunctionFlags::SQLITE_UTF8 | FunctionFlags::SQLITE_DETERMINISTIC,
            |context| {
                Ok(context
                    .get::<Option<String>>(0)?
                    .filter(|name| widget_cover_name(name)))
            },
        )?;
        let tx = self.db.unchecked_transaction()?;
        let now: i64 = tx.query_row("SELECT unixepoch()", [], |row| row.get(0))?;
        let inbox_count: i64 = tx.query_row(
            "SELECT count(*) FROM captures
             WHERE trashed = 0 AND (triage = 'inbox' OR (triage = 'later' AND due_at <= ?1))",
            [now],
            |row| row.get(0),
        )?;
        // Rank thin rows only. The correlated cover lookup uses the attachment position key.
        // Within each eligibility tier, a weighted daily draw still gives every row a chance.
        let mut stmt = tx.prepare(
            "WITH candidates AS (
                SELECT c.seq, c.id, c.title, c.created_at, c.favorite, h.opened_at,
                    CASE WHEN c.kind IN ('post','pdf','video') THEN (
                        SELECT widget_cover_name(a.file)
                        FROM capture_attachments a WHERE a.capture = c.seq
                        AND (a.kind IN ('pdf_thumbnail','video_thumbnail') OR (c.kind = 'post' AND a.kind IN ('image','file')))
                        AND widget_cover_name(a.file) IS NOT NULL
                        ORDER BY a.position LIMIT 1
                    ) WHEN c.kind IN ('image','file') THEN widget_cover_name(c.file) END AS cover
                FROM captures c LEFT JOIN capture_history h ON h.capture_id = c.id
                WHERE c.trashed = 0
             )
             SELECT id, title, created_at, cover FROM candidates
             ORDER BY CASE
                WHEN created_at <= ?1 - 259200 AND (opened_at IS NULL OR opened_at <= (?1 - 1209600) * 1000) THEN 0
                WHEN opened_at IS NULL OR opened_at <= (?1 - 1209600) * 1000 THEN 1
                ELSE 2 END,
                ((capture_shuffle(seq, ?1 / 86400) >> 11) + 4503599627370496.0)
                  / (1 + 2 * favorite + (opened_at IS NULL) + (cover IS NOT NULL)), seq
             LIMIT 16",
        )?;
        let captures = stmt
            .query_map([now], |row| {
                let cover = row.get::<_, Option<String>>(3)?.filter(|name| {
                    self.files
                        .join(name)
                        .symlink_metadata()
                        .is_ok_and(|info| info.is_file())
                });
                Ok(serde_json::json!({
                    "id": row.get::<_, String>(0)?, "title": row.get::<_, String>(1)?,
                    "created_at": row.get::<_, i64>(2)?, "cover_file": cover
                }))
            })?
            .collect::<rusqlite::Result<Vec<_>>>()?;
        Ok(serde_json::json!({"captures":captures,"inbox_count":inbox_count}))
    }

    fn semantic_documents(&self, args: &Map<String, Value>) -> Result<Value> {
        let (filter, mut values) = self.capture_filter(args)?;
        let limit = page_number(args, "limit", 64)?;
        ensure!(limit <= 64, "semantic document limit must be at most 64");
        let offset = page_number(args, "offset", 0)?;
        let order = self.capture_order(args, &mut values)?;
        values.extend([SqlValue::from(limit), SqlValue::from(offset)]);
        let mut documents = Vec::new();
        self.visit_semantic_rows(&filter, &order, " LIMIT ? OFFSET ?", values, |document| {
            documents.push(document);
            Ok(())
        })?;
        Ok(Value::Array(documents))
    }

    /// Streams one stable snapshot to the native ranker without holding every document in memory.
    pub fn visit_semantic_documents(
        &self,
        filters: &Map<String, Value>,
        mut write: impl FnMut(SemanticInput) -> Result<()>,
    ) -> Result<()> {
        let tx = self.db.unchecked_transaction()?;
        write(SemanticInput::Count(self.filtered_count(filters)?))?;
        let (filter, mut values) = self.capture_filter(filters)?;
        let order = self.capture_order(filters, &mut values)?;
        self.visit_semantic_rows(&filter, &order, "", values, |document| {
            write(SemanticInput::Document(document))
        })?;
        tx.commit()?;
        Ok(())
    }

    fn visit_semantic_rows(
        &self,
        filter: &str,
        order: &str,
        pagination: &str,
        values: Vec<SqlValue>,
        mut document: impl FnMut(Value) -> Result<()>,
    ) -> Result<()> {
        let sql = format!(
            "SELECT c.id, substr(c.title,1,480), substr(c.body,1,3840),
                    substr(a.text,1,3840), c.tags, c.preference, c.created_at,
                    (SELECT json_group_array(space) FROM
                        (SELECT s.name AS space FROM capture_spaces m JOIN spaces s ON s.sync_id=m.space WHERE m.capture = c.seq ORDER BY m.position)),
                    CASE WHEN lower(c.kind) = 'pdf' AND length(c.body) > 1920
                         THEN substr(c.body,1,2097152) END,
                    CASE WHEN length(a.text) > 3840 THEN substr(a.text,1,2097152) END,
                    substr(c.user_note,1,3840),
                    CASE WHEN lower(c.kind) != 'pdf' AND length(c.body) > 3840
                         THEN substr(c.body,1,2097152) END,
                    CASE WHEN length(c.user_note) > 3840 THEN substr(c.user_note,1,2097152) END,
                    CASE WHEN lower(c.kind) = 'image' THEN c.file END,
                    (SELECT substr(description,1,1000) FROM capture_source_metadata WHERE capture_id = c.id)
             FROM captures c
             LEFT JOIN reader_articles a ON a.capture_id = c.id AND a.source_url = c.url AND lower(c.kind) IN ('link', 'url', 'web', 'article')
             {filter} ORDER BY {order}{pagination}"
        );
        let mut statement = self.db.prepare(&sql)?;
        let rows = statement.query_map(params_from_iter(values), |row| {
            let mut value = serde_json::json!({
                "id": row.get::<_, String>(0)?, "title": row.get::<_, String>(1)?,
                "body": row.get::<_, String>(2)?, "article": row.get::<_, Option<String>>(3)?,
                "tags": json_strings(row, 4)?, "preference": row.get::<_, String>(5)?,
                "created_at": row.get::<_, i64>(6)?, "spaces": json_strings(row, 7)?,
                "user_note": row.get::<_, Option<String>>(10)?,
                "image_file": row.get::<_, Option<String>>(13)?,
                "description": row.get::<_, Option<String>>(14)?
            });
            for (index, field) in [
                (8, "pdf_passages"),
                (9, "article_passages"),
                (11, "body_passages"),
                (12, "user_note_passages"),
            ] {
                if let rusqlite::types::ValueRef::Text(bytes) = row.get_ref(index)? {
                    let text = std::str::from_utf8(bytes).map_err(|error| {
                        rusqlite::Error::FromSqlConversionFailure(
                            index,
                            rusqlite::types::Type::Text,
                            Box::new(error),
                        )
                    })?;
                    value[field] = serde_json::json!(sample_semantic_passages(text));
                }
            }
            Ok(value)
        })?;
        for row in rows {
            document(row?)?;
        }
        Ok(())
    }

    fn filtered_count(&self, args: &Map<String, Value>) -> Result<i64> {
        let (filter, values) = self.capture_filter(args)?;
        Ok(self.db.query_row(
            &format!("SELECT count(*) FROM captures c {filter}"),
            params_from_iter(values),
            |row| row.get(0),
        )?)
    }

    fn library_sources(&self, args: &Map<String, Value>) -> Result<Value> {
        let (filter, values) = self.capture_filter(args)?;
        let mut statement = self.db.prepare(&format!(
            "WITH sourced AS MATERIALIZED (
                SELECT capture_source_host(c.url) AS host FROM captures c {filter} AND c.url IS NOT NULL
             ) SELECT host, count(*) FROM sourced WHERE host IS NOT NULL
             GROUP BY host ORDER BY count(*) DESC, host ASC"
        ))?;
        let rows = statement.query_map(params_from_iter(values), |row| {
            Ok(serde_json::json!({"host": row.get::<_, String>(0)?, "count": row.get::<_, i64>(1)?}))
        })?;
        Ok(Value::Array(rows.collect::<rusqlite::Result<_>>()?))
    }

    fn find_refinement_counts(&self, args: &Map<String, Value>) -> Result<FindRefinementCounts> {
        let (filter, values) = self.capture_filter(args)?;
        let mut statement = self.db.prepare(&format!(
            "WITH matching AS MATERIALIZED (SELECT c.seq, c.kind FROM captures c {filter})
             SELECT 0, kind, count(*) FROM matching GROUP BY kind
             UNION ALL
             SELECT 1, t.tag, count(*) FROM matching m JOIN capture_tags t ON t.capture = m.seq GROUP BY t.tag
             UNION ALL
             SELECT 2, s.space, count(*) FROM matching m JOIN capture_spaces s ON s.capture = m.seq GROUP BY s.space"
        ))?;
        let mut counts: [_; 3] = std::array::from_fn(|_| std::collections::HashMap::new());
        let mut rows = statement.query(params_from_iter(values))?;
        while let Some(row) = rows.next()? {
            let index: usize = row.get(0)?;
            counts[index].insert(row.get(1)?, row.get(2)?);
        }
        Ok(counts)
    }

    fn library_file_bytes(&self, args: &Map<String, Value>) -> Result<u64> {
        let (filter, values) = self.capture_filter(args)?;
        let mut statement = self.db.prepare(&format!(
            "WITH matching AS (SELECT c.seq, c.file FROM captures c {filter})
             SELECT file FROM matching WHERE file IS NOT NULL
             UNION SELECT a.file FROM capture_attachments a JOIN matching m ON a.capture = m.seq"
        ))?;
        let files = statement.query_map(params_from_iter(values), |row| row.get::<_, String>(0))?;
        let mut bytes = 0u64;
        for file in files {
            let name = file?;
            if Path::new(&name)
                .file_name()
                .is_some_and(|part| part == name.as_str())
            {
                if let Ok(metadata) = self.files.join(name).symlink_metadata() {
                    if metadata.is_file() {
                        bytes = bytes.saturating_add(metadata.len());
                    }
                }
            }
        }
        Ok(bytes)
    }

    fn library_page(&self, args: &Map<String, Value>) -> Result<Value> {
        let tx = self.db.unchecked_transaction()?;
        let include_ordered_ids = args.get("include_ordered_ids") == Some(&Value::Bool(true));
        let (items, ordered_ids) = if include_ordered_ids && !args.contains_key("page_ids") {
            let (limit, offset) = list_page_bounds(args)?;
            // Use one ordering pass for the snapshot, its count, and the page of full captures.
            let ids = self.list_ids(args)?;
            let start = usize::try_from(offset).unwrap_or(usize::MAX).min(ids.len());
            let end = start.saturating_add(limit as usize).min(ids.len());
            let mut statement = tx.prepare(&format!(
                "SELECT {COLUMNS} FROM json_each(?) p
                 CROSS JOIN captures c ON c.id = p.value ORDER BY p.key"
            ))?;
            let rows = statement.query_map([serde_json::to_string(&ids[start..end])?], |row| {
                self.capture(row)
            })?;
            (rows.collect::<rusqlite::Result<Vec<_>>>()?, Some(ids))
        } else {
            (self.list(args)?, None)
        };
        let spaces = {
            let mut statement = tx.prepare(
                "SELECT s.name, s.color, s.icon, s.area, count(c.seq), s.sync_id FROM spaces s
                 LEFT JOIN capture_spaces m ON m.space = s.sync_id
                 LEFT JOIN captures c ON c.seq = m.capture AND c.trashed = 0
                 GROUP BY s.sync_id ORDER BY s.name COLLATE NOCASE, s.name, s.sync_id",
            )?;
            let rows = statement.query_map([], |r| {
                Ok(serde_json::json!({
                    "name":r.get::<_,String>(0)?, "color":r.get::<_,Option<String>>(1)?,
                    "icon":r.get::<_,Option<String>>(2)?, "area":r.get::<_,Option<String>>(3)?,
                    "count":r.get::<_,i64>(4)?, "id":r.get::<_,String>(5)?
                }))
            })?;
            rows.collect::<rusqlite::Result<Vec<_>>>()?
        };
        let mut statement =
            tx.prepare("SELECT name FROM areas ORDER BY name COLLATE NOCASE, name")?;
        let areas = statement
            .query_map([], |r| r.get::<_, String>(0))?
            .collect::<rusqlite::Result<Vec<_>>>()?;
        drop(statement);
        let empty = serde_json::json!({});
        let kinds = if args.get("include_search_kinds") == Some(&Value::Bool(true)) {
            let mut scope = args.clone();
            for key in ["kind", "kinds", "query", "meaning_ids", "meaning_only"] {
                scope.remove(key);
            }
            let (filter, values) = self.capture_filter(&scope)?;
            let mut statement = tx.prepare(&format!(
                "SELECT c.kind FROM captures c {filter}
                 GROUP BY c.kind ORDER BY count(*) DESC, c.kind COLLATE NOCASE, c.kind"
            ))?;
            let rows =
                statement.query_map(params_from_iter(values), |row| row.get::<_, String>(0))?;
            rows.collect::<rusqlite::Result<Vec<_>>>()?
        } else {
            Vec::new()
        };
        let total = match &ordered_ids {
            Some(ids) => ids.len() as i64,
            None => self.filtered_count(args)?,
        };
        let search_counts = if let Some(ids) = args.get("search_ranked_ids") {
            let mut filters = args.clone();
            filters.remove("meaning_only");
            filters.remove("meaning_ids");
            if optional(args, "image_search_anchor")?.is_some() {
                filters.remove("related_ids");
            }
            let words = self.filtered_count(&filters)?;
            filters.insert("meaning_ids".into(), ids.clone());
            let both = self.filtered_count(&filters)?;
            Some(serde_json::json!({"words":words,"meaning":both.saturating_sub(words)}))
        } else {
            None
        };
        let ordered_ids = match ordered_ids {
            None if include_ordered_ids => Some(self.list_ids(args)?),
            ids => ids,
        };
        let page = serde_json::json!({"items":items, "total":total,
        "spaces":spaces, "tags":self.call("tags", &empty)?, "areas":areas,
        "counts":self.call("scope_counts", &empty)?, "smart_views":self.smart_views()?,
            "search_kinds":kinds, "search_counts":search_counts, "ordered_ids":ordered_ids,
        });
        tx.commit()?;
        Ok(page)
    }

    pub fn find_page(
        &self,
        args: &Map<String, Value>,
        include_refinements: bool,
    ) -> Result<FindPage> {
        use sha2::{Digest, Sha256};

        let mut find_args = args.clone();
        find_args.insert("quick_search_space_names".into(), Value::Bool(true));
        find_args.insert("find_literal_rank".into(), Value::Bool(true));
        let args = &find_args;
        let tx = self.db.unchecked_transaction()?;
        let (filter, mut values) = self.capture_filter(args)?;
        let order = self.capture_order(args, &mut values)?;
        let (total, fingerprint) = {
            let mut statement = tx.prepare(&format!(
                "SELECT c.id FROM captures c {filter} ORDER BY {order}"
            ))?;
            let mut matches = statement.query(params_from_iter(values))?;
            let mut hash = Sha256::new();
            let mut total = 0;
            while let Some(row) = matches.next()? {
                let id = row.get_ref(0)?.as_str()?;
                hash.update((id.len() as u64).to_be_bytes());
                hash.update(id.as_bytes());
                total += 1;
            }
            (total, format!("{:x}", hash.finalize()))
        };
        let refinements = include_refinements
            .then(|| self.find_refinement_counts(args))
            .transpose()?;
        let captures = if page_number(args, "offset", 0)? as u64 >= total {
            Vec::new()
        } else {
            self.list(args)?
        };
        let (rows, comments) = self.find_rows(args, captures)?;
        let mut meaning_total = 0;
        let mut meaning_matches = std::collections::HashSet::new();
        if let (Some(query), Some(_)) = (optional(args, "query")?, library_meaning_ids(args)?) {
            let mut filters = args.clone();
            filters.insert("meaning_only".into(), Value::Bool(true));
            meaning_total = self.filtered_count(&filters)? as u64;
            if meaning_total > 0 && !rows.is_empty() {
                let ids: Vec<_> = rows.iter().map(|row| &row["id"]).collect();
                let mut values = vec![serde_json::to_string(&ids)?.into()];
                let words = literal_search::capture_condition(query, &mut values, true);
                let mut statement = tx.prepare(&format!(
                    "SELECT c.id FROM json_each(?) j JOIN captures c ON c.id = j.value WHERE NOT ({words})"
                ))?;
                meaning_matches = statement
                    .query_map(params_from_iter(values), |row| row.get(0))?
                    .collect::<rusqlite::Result<_>>()?;
            }
        }
        let alternatives = if total == 0 && include_refinements {
            self.find_alternatives(args)?
        } else {
            None
        };
        tx.commit()?;
        Ok(FindPage {
            rows,
            comments,
            total,
            fingerprint,
            refinements,
            alternatives,
            meaning_total,
            meaning_matches,
        })
    }

    fn find_alternatives(&self, args: &Map<String, Value>) -> Result<Option<FindAlternatives>> {
        let mut unfiltered = args.clone();
        for key in ["kinds", "tags", "spaces", "triage", "favorite"] {
            unfiltered.remove(key);
        }
        if unfiltered == *args {
            return Ok(None);
        }
        unfiltered.remove("meaning_ids");
        let total = self.filtered_count(&unfiltered)?;
        if total == 0 {
            return Ok(None);
        }
        unfiltered.insert("limit".into(), Value::from(3));
        unfiltered.remove("sort");
        if optional(&unfiltered, "query")?.is_none_or(|query| query.trim().is_empty()) {
            let ids = self.imported_find_sample_ids(&unfiltered)?;
            if !ids.is_empty() {
                unfiltered.insert("page_ids".into(), serde_json::json!(ids));
            }
        }
        let (rows, comments) = self.find_rows(&unfiltered, self.list(&unfiltered)?)?;
        Ok(Some(FindAlternatives {
            total,
            rows,
            comments,
        }))
    }

    fn find_rows(
        &self,
        args: &Map<String, Value>,
        captures: Vec<Capture>,
    ) -> Result<(Vec<Value>, FindComments)> {
        let mut comments = std::collections::HashMap::new();
        if !captures.is_empty() && optional(args, "query")?.is_some() {
            let ids: Vec<_> = captures.iter().map(|capture| &capture.id).collect();
            let mut query = self.db.prepare_cached(
                "SELECT c.id, f.comments FROM json_each(?) j
                 JOIN captures c ON c.id = j.value JOIN capture_search_fields f ON f.seq = c.seq
                 WHERE f.comments IS NOT NULL",
            )?;
            comments = query
                .query_map([serde_json::to_string(&ids)?], |row| {
                    Ok((row.get(0)?, row.get(1)?))
                })?
                .collect::<rusqlite::Result<_>>()?;
        }
        let rows = captures
            .into_iter()
            .map(|capture| {
                let version = capture.version;
                let mut row = serde_json::to_value(capture)?;
                row["version"] = Value::from(version);
                Ok(row)
            })
            .collect::<Result<_>>()?;
        Ok((rows, comments))
    }

    fn list(&self, args: &Map<String, Value>) -> Result<Vec<Capture>> {
        let (mut filter, mut values) = self.capture_filter(args)?;
        let (limit, offset) = list_page_bounds(args)?;
        let order = if let Some(ids) = library_capture_ids(args, "page_ids")? {
            filter.push_str(" AND c.id IN (SELECT value FROM json_each(?))");
            values.push(ids.clone().into());
            values.push(ids.into());
            "(SELECT key FROM json_each(?) WHERE value=c.id)".into()
        } else {
            self.capture_order(args, &mut values)?
        };
        values.push(limit.into());
        values.push(offset.into());

        let sql =
            format!("SELECT {COLUMNS} FROM captures c {filter} ORDER BY {order} LIMIT ? OFFSET ?");
        let mut statement = self.db.prepare(&sql)?;
        let rows = statement.query_map(params_from_iter(values), |row| self.capture(row))?;
        Ok(rows.collect::<rusqlite::Result<Vec<_>>>()?)
    }

    /// Copy only the ranker's inputs so a slow image decode cannot hold a SQLite read open.
    pub fn image_candidates(
        &self,
        anchor: &str,
        preference: Option<&str>,
    ) -> Result<Vec<ImageCandidate>> {
        self.image_candidates_in_space(anchor, preference, None)
    }

    pub fn image_candidates_in_space(
        &self,
        anchor: &str,
        preference: Option<&str>,
        space_id: Option<&str>,
    ) -> Result<Vec<ImageCandidate>> {
        let spaces = space_id.map(|id| [id]);
        let filters = serde_json::json!({"preference":preference,"spaces":spaces});
        self.filtered_image_candidates(anchor, filters.as_object().unwrap())
    }

    fn filtered_image_candidates(
        &self,
        anchor: &str,
        filters: &Map<String, Value>,
    ) -> Result<Vec<ImageCandidate>> {
        let (filter, values) = self.image_candidate_filter(anchor, filters)?;
        let mut query = self.db.prepare(&format!(
            "SELECT c.id, c.file FROM captures c {filter}
             ORDER BY c.created_at, c.seq"
        ))?;
        let rows = query.query_map(params_from_iter(values), |row| {
            Ok(ImageCandidate {
                id: row.get(0)?,
                name: row.get(1)?,
            })
        })?;
        let mut candidates = Vec::new();
        for row in rows {
            let candidate = row?;
            if Path::new(&candidate.name)
                .file_name()
                .is_some_and(|name| name == candidate.name.as_str())
            {
                candidates.push(candidate);
            }
        }
        Ok(candidates)
    }

    fn image_candidate_filter(
        &self,
        anchor: &str,
        filters: &Map<String, Value>,
    ) -> Result<(String, Vec<SqlValue>)> {
        let mut filters = filters.clone();
        filters.insert("image_search_anchor".into(), anchor.into());
        Ok(
            if let Some(query) = optional(&filters, "quick_search_rank_query")? {
                let query = query.trim().to_owned();
                filters.insert("query".into(), query.clone().into());
                filters.insert("quick_search_space_names".into(), true.into());
                if let Some((colored, explicit)) = quick_search::color_filters(&filters, &query) {
                    let (color_filter, mut values) = self.capture_filter(&colored)?;
                    if explicit {
                        (color_filter, values)
                    } else {
                        let (literal, literal_values) = self.capture_filter(&filters)?;
                        values.extend(literal_values);
                        (
                            format!("WHERE ({}) OR ({})", &color_filter[6..], &literal[6..]),
                            values,
                        )
                    }
                } else {
                    self.capture_filter(&filters)?
                }
            } else {
                self.capture_filter(&filters)?
            },
        )
    }

    fn is_managed_image(&self, name: &str) -> bool {
        !name.contains(['/', '\\', ':'])
            && !name.chars().any(char::is_control)
            && Path::new(name).file_name().is_some()
            && self
                .files
                .join(name)
                .symlink_metadata()
                .is_ok_and(|info| info.is_file())
    }

    /// Page by sequence so imports between reads cannot duplicate or skip older references.
    /// The graph never needs full documents, annotation bodies, author lists or attachments.
    fn graph_inputs(&self, args: &Map<String, Value>) -> Result<Value> {
        let cursor = optional_integer(args, "before")?.unwrap_or(i64::MAX);
        ensure!(cursor > 0, "invalid graph cursor");
        let mut values = vec![SqlValue::Integer(cursor)];
        let scope = if let Some(space) = optional(args, "space")? {
            values.push(resolve_space_selector(&self.db, space, false)?.into());
            "AND c.seq IN (SELECT capture FROM capture_spaces WHERE space = ?)"
        } else {
            ""
        };
        let mut query = self.db.prepare(&format!(
            "SELECT c.seq, c.id, lower(c.kind), substr(c.title,1,180),
                    CASE WHEN lower(c.kind) = 'image' THEN c.file ELSE NULL END,
                    CASE WHEN lower(c.kind) IN ('link', 'url', 'web', 'article') THEN substr(c.body,1,256) || ' ' ||
                      coalesce((SELECT substr(text,1,255) FROM reader_articles WHERE capture_id=c.id AND source_url=c.url),'')
                      WHEN lower(c.kind) != 'image' THEN substr(c.body,1,512) ELSE '' END,
                    {STYLE_CONTEXT}
             FROM captures c WHERE c.trashed = 0 AND c.seq < ? {scope}
             ORDER BY c.seq DESC LIMIT 512"
        ))?;
        let files = self
            .files
            .symlink_metadata()
            .is_ok_and(|info| info.is_dir());
        let rows = query.query_map(params_from_iter(values), |row| {
            let file: Option<String> = row.get(4)?;
            Ok(serde_json::json!({
                "seq":row.get::<_,i64>(0)?, "id":row.get::<_,String>(1)?,
                "kind":row.get::<_,String>(2)?, "title":row.get::<_,String>(3)?,
                "file":file.filter(|name| files && self.is_managed_image(name)).map(|name| self.files.join(name)),
                "excerpt":row.get::<_,String>(5)?, "note":row.get::<_,Option<String>>(6)?,
                "description":row.get::<_,Option<String>>(7)?, "tags":json_strings(row,8)?
            }))
        })?;
        Ok(Value::Array(rows.collect::<rusqlite::Result<_>>()?))
    }

    /// Copy active managed references and matching candidates from the same read snapshot.
    pub fn image_similarity_inputs(
        &self,
        args: &Map<String, Value>,
    ) -> Result<ImageSimilarityInputs> {
        let anchor = required(args, "anchor")?;
        ensure!(
            valid_image_similarity_id(anchor),
            "invalid image similarity anchor ID"
        );
        let mut references = vec![anchor];
        if let Some(ids) = args.get("reference_ids") {
            let ids = ids.as_array().context("reference_ids must be an array")?;
            ensure!(ids.len() <= 5000, "too many image similarity references");
            for id in ids {
                let id = id
                    .as_str()
                    .filter(|id| valid_image_similarity_id(id))
                    .context("invalid ID in reference_ids")?;
                references.push(id);
            }
        }
        let references = serde_json::to_string(&references)?;
        let tx = self.db.unchecked_transaction()?;
        let (filter, mut values) = self.image_candidate_filter(anchor, args)?;
        values.push(references.clone().into());
        let mut candidates_sql = format!(
            "WHERE ({}) AND c.id NOT IN (SELECT value FROM json_each(?))",
            &filter["WHERE ".len()..]
        );
        if let Some(space) = optional(args, "exclude_space")? {
            let space = resolve_space_selector(&tx, space, false)?;
            candidates_sql.push_str(
                " AND NOT EXISTS (SELECT 1 FROM capture_spaces WHERE capture = c.seq AND space = ?)",
            );
            values.push(space.into());
        }
        candidates_sql.push_str(" ORDER BY c.created_at, c.seq");
        ensure!(
            self.files.symlink_metadata()?.is_dir(),
            "invalid vault files directory"
        );
        let read = |selection: &str, params: Vec<SqlValue>| -> Result<Vec<ImageSimilarityInput>> {
            let mut query = tx.prepare(&format!(
                "SELECT c.id, c.file, c.preference, {STYLE_CONTEXT}
                 FROM captures c {selection}"
            ))?;
            let rows = query.query_map(params_from_iter(params), |row| {
                Ok(ImageSimilarityInput {
                    id: row.get(0)?,
                    name: row.get(1)?,
                    preference: row.get(2)?,
                    note: row.get(3)?,
                    description: row.get(4)?,
                    tags: json_strings(row, 5)?,
                })
            })?;
            let mut inputs = Vec::new();
            for row in rows {
                let input = row?;
                if self.is_managed_image(&input.name) {
                    inputs.push(input);
                }
            }
            Ok(inputs)
        };
        let anchors = read(
            "JOIN (SELECT value, min(key) AS position FROM json_each(?) GROUP BY value) refs
                ON refs.value = c.id
             WHERE c.kind = 'image' AND c.trashed = 0 AND c.file IS NOT NULL ORDER BY refs.position",
            vec![references.into()],
        )?;
        let candidates = read(&candidates_sql, values)?;
        tx.commit()?;
        Ok(ImageSimilarityInputs {
            anchors,
            candidates,
        })
    }

    pub fn save_local_file(&self, fields: &Map<String, Value>, enrich: bool) -> Result<Value> {
        required(fields, "file")?;
        Ok(serde_json::to_value(self.write("save", fields, enrich)?)?)
    }

    pub fn save_or_reuse_local_file(&self, fields: &Map<String, Value>, enrich: bool) -> Result<Value> {
        self.save_or_reuse_file(fields, enrich, false)
    }

    fn save_or_reuse_file(
        &self,
        fields: &Map<String, Value>,
        enrich: bool,
        library_import: bool,
    ) -> Result<Value> {
        let source = Path::new(required(fields, "file")?);
        let file = self.copy_attachment(source)?;
        let mut fields = fields.clone();
        let explicit_title = optional(&fields, "title")?.map(str::to_owned);
        fields.entry("title").or_insert_with(|| {
            source
                .file_name()
                .and_then(|name| name.to_str())
                .unwrap_or("Attachment")
                .into()
        });
        if let Some(name) = attachments::source_name(source).filter(|_| {
            !library_import || fields.get("file_picker_source") == Some(&Value::Bool(true))
        }) {
            fields.insert("source_file_name".into(), name.into());
        }
        if enrich && !fields.contains_key("body") {
            let kind = fields.get("kind").and_then(Value::as_str).unwrap_or("file");
            let deadline = std::time::Instant::now() + Duration::from_secs(10);
            if let Some(body) = attachment_text::read(file.path(), kind, deadline) {
                fields.insert("body".into(), body.into());
            }
        }
        let image_digest = if fields.get("kind").and_then(Value::as_str) == Some("image") {
            Some(attachments::file_digest(file.path())?)
        } else {
            None
        };
        let size = file.as_file().metadata()?.len();
        let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
        let existing = match image_digest.as_ref() {
            Some(hash) => self.existing_image(&tx, hash, size)?,
            None => None,
        };
        let capture = if let Some(id) = existing.as_ref() {
            let mut update = Map::from_iter([("id".into(), serde_json::json!(id))]);
            if library_import {
                if let Some(space) = optional(&fields, "space")? {
                    update.insert("add_spaces".into(), serde_json::json!([space]));
                }
            } else {
                update.insert("triage".into(), "inbox".into());
                if let Some(title) = explicit_title {
                    update.insert("title".into(), title.into());
                }
                for (source, target) in [("spaces", "add_spaces"), ("tags", "add_tags")] {
                    if let Some(value) = fields.get(source) {
                        update.insert(target.into(), value.clone());
                    }
                }
            }
            if update.len() > 1 {
                self.write_capture(&tx, "update", &update, None, None)?
            } else {
                self.read(&tx, id)?
            }
        } else {
            let capture = self.write_capture(&tx, "save", &fields, Some(&file), None)?;
            if let Some(hash) = image_digest.as_ref() {
                Self::record_image_digest(&tx, file.path(), size, hash)?;
            }
            capture
        };
        let capture = if library_import {
            capture
        } else {
            agent_write::patch_source_metadata(&tx, &capture.id, &fields)?;
            self.read(&tx, &capture.id)?
        };
        tx.commit()?;
        if existing.is_none() {
            let mut file = file;
            file.disable_cleanup(true);
        }
        Ok(serde_json::json!({
            "capture": capture, "outcome": if existing.is_some() { "existing" } else { "created" }
        }))
    }

    fn write(&self, op: &str, args: &Map<String, Value>, enrich: bool) -> Result<Capture> {
        let mut inline_image = args
            .contains_key(note_inline_image::KIND)
            .then(|| {
                ensure!(
                    !args.contains_key("attachments"),
                    "use note_inline_image separately from attachments"
                );
                self.stage_inline_image(Path::new(required(args, note_inline_image::KIND)?))
            })
            .transpose()?;
        if let Some(value) = args.get("attachments") {
            ensure!(
                !args.contains_key("reader_article"),
                "reader articles and attachment sets cannot be saved together"
            );
            ensure!(
                !args.contains_key("file"),
                "use attachments or file, not both"
            );
            let supplied: Vec<attachments::Attachment> = serde_json::from_value(value.clone())
                .context("attachments must be an array of {path, kind}")?;
            ensure!(
                supplied.len() <= attachments::MAX_ATTACHMENTS,
                "too many attachments"
            );
            let mut staged = Vec::with_capacity(supplied.len());
            for item in supplied {
                attachments::validate_kind(&item.kind)?;
                ensure!(
                    !is_derived_attachment(&item.kind),
                    "derived attachment role is reserved"
                );
                ensure!(
                    item.kind != note_inline_image::KIND,
                    "inline note image is a reserved attachment role"
                );
                let name =
                    attachments::display_name(item.original_filename.as_deref(), &item.path)?;
                staged.push((item.kind, self.copy_attachment(&item.path)?, name));
            }
            let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
            let capture = self.write_capture(&tx, op, args, None, None)?;
            let capture = self.write_attachment_set(&tx, &capture.id, &staged, false)?;
            tx.commit()?;
            for (_, mut file, _) in staged {
                file.disable_cleanup(true);
            }
            return Ok(capture);
        }
        let mut attachment = None;
        if let Some(source) = optional(args, "file")? {
            attachment = Some(self.copy_attachment(Path::new(source))?);
        }

        let mut fields = std::borrow::Cow::Borrowed(args);
        if args.get("file_picker_source") == Some(&Value::Bool(true)) {
            ensure!(
                op == "save",
                "file picker provenance requires a new capture"
            );
            let source = Path::new(required(args, "file")?);
            if let Some(name) = attachments::source_name(source) {
                fields
                    .to_mut()
                    .insert("source_file_name".into(), name.into());
            }
        }
        if let Some(file) = attachment
            .as_ref()
            .filter(|_| enrich && !args.contains_key("body"))
        {
            let kind = args.get("kind").and_then(Value::as_str).unwrap_or("file");
            let deadline = std::time::Instant::now() + Duration::from_secs(10);
            if let Some(body) = attachment_text::read(file.path(), kind, deadline) {
                fields.to_mut().insert("body".into(), body.into());
            }
        }
        let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
        let mut capture = self.write_capture(&tx, op, &fields, attachment.as_ref(), None)?;
        if let Some(file) = inline_image.as_ref() {
            ensure!(note_inline_image::accepts_image(&capture.kind, &capture.body),
                "inline note image requires a note or Markdown capture with a standalone image marker");
            self.set_inline_image(&tx, &capture.id, Some(file))?;
            capture = self.read(&tx, &capture.id)?;
        }
        if let Some(value) = args.get("reader_article") {
            ensure!(
                op == "save",
                "reader_article is only supported when saving a capture"
            );
            let article = serde_json::from_value(value.clone())?;
            self.put_article(&tx, &capture.id, &article)?;
        }
        tx.commit()?;
        if let Some(file) = inline_image.as_mut() {
            file.disable_cleanup(true);
        }
        if let Some(mut file) = attachment {
            file.disable_cleanup(true);
        }
        Ok(capture)
    }

    // Transfer writes apply this after all capture and relationship triggers.
    fn restore_capture_timestamp(tx: &Transaction<'_>, id: &str, updated_at: i64) -> Result<()> {
        tx.execute(
            "UPDATE capture_history SET updated_at = ? WHERE capture_id = ?",
            params![updated_at, id],
        )?;
        Ok(())
    }

    fn set_capture_date(&self, args: &Map<String, Value>) -> Result<Capture> {
        let id = required(args, "id")?;
        let date = optional_integer(args, "created_at")?.context("created_at is required")?;
        let expected =
            optional_integer(args, "if_created_at")?.context("if_created_at is required")?;
        ensure!(
            chrono::DateTime::from_timestamp(date, 0).is_some(),
            "invalid creation date"
        );
        let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
        let mut capture = self.read(&tx, id)?;
        ensure!(
            !capture.trashed,
            "restore this capture before changing its creation date"
        );
        if capture.created_at != date {
            ensure!(
                capture.created_at == expected,
                "the creation date changed. Reopen the editor and try again."
            );
            tx.execute(
                "UPDATE captures SET created_at = ? WHERE id = ?",
                params![date, id],
            )?;
            tx.execute(
                "UPDATE capture_history SET updated_at = max(updated_at + 1, CAST(unixepoch('subsec') * 1000 AS INTEGER)) WHERE capture_id = ?",
                [id],
            )?;
            capture = self.read(&tx, id)?;
        }
        tx.commit()?;
        Ok(capture)
    }

    fn save_sampled_color(&self, args: &Map<String, Value>) -> Result<Value> {
        let color = color_search::normalized(required(args, "color")?)?;
        let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
        let existing: Option<String> = tx
            .query_row(
                "SELECT id FROM captures WHERE kind = 'color' AND trashed = 0
             AND body = ? COLLATE NOCASE ORDER BY seq LIMIT 1",
                [&color],
                |row| row.get(0),
            )
            .optional()?;
        let (outcome, capture) = if let Some(id) = existing {
            ("reused", self.read(&tx, &id)?)
        } else {
            let fields = serde_json::json!({"kind":"color","title":color,"body":color});
            (
                "saved",
                self.write_capture(&tx, "save", fields.as_object().unwrap(), None, None)?,
            )
        };
        tx.commit()?;
        Ok(serde_json::json!({"outcome":outcome,"capture":capture}))
    }

    fn write_capture(
        &self,
        tx: &Transaction<'_>,
        op: &str,
        args: &Map<String, Value>,
        attachment: Option<&NamedTempFile>,
        imported: Option<(&str, Option<i64>)>,
    ) -> Result<Capture> {
        let device_name = if op == "save" && imported.is_none() {
            std::env::var("SCROLLABLE_CAPTURE_DEVICE").ok()
        } else {
            None
        };
        self.write_capture_with_device(
            tx,
            op,
            args,
            attachment,
            imported,
            device_name.as_deref(),
        )
    }

    fn write_capture_with_device(
        &self,
        tx: &Transaction<'_>,
        op: &str,
        args: &Map<String, Value>,
        attachment: Option<&NamedTempFile>,
        imported: Option<(&str, Option<i64>)>,
        device_name: Option<&str>,
    ) -> Result<Capture> {
        let id = if op == "save" {
            let kind = if args
                .get("attachments")
                .and_then(Value::as_array)
                .is_some_and(|items| !items.is_empty())
            {
                "post"
            } else if args.contains_key(note_inline_image::KIND) {
                "note"
            } else if attachment.is_some() {
                "file"
            } else if optional(args, "url")?.is_some() {
                "link"
            } else {
                "note"
            };
            let (id, created_at) = imported.map_or((None, None), |(id, date)| (Some(id), date));
            let title = if imported.is_some() {
                string(args, "title")?.to_owned()
            } else if optional(args, "kind")?.unwrap_or(kind) == "note" && args.contains_key("body") {
                match optional(args, "title")? {
                    Some(title) if !title.trim().is_empty() => title.to_owned(),
                    Some(_) => {
                        required(args, "body")?;
                        String::new()
                    }
                    None => note_title::from_markdown(required(args, "body")?),
                }
            } else {
                required(args, "title")?.to_owned()
            };
            tx.query_row(
                "INSERT INTO captures(id, title, kind, body, tags, preference, created_at)
                 VALUES (coalesce(?, lower(hex(randomblob(16)))), ?, ?, '', '[]', 'neutral',
                         coalesce(?, unixepoch())) RETURNING id",
                params![
                    id,
                    title,
                    kind,
                    created_at
                ],
                |row| row.get::<_, String>(0),
            )?
        } else {
            required(args, "id")?.to_owned()
        };
        let mut capture = self.read(tx, &id)?;
        let previous_kind = capture.kind.clone();
        let previous_url = capture.url.clone();
        for (key, field) in [
            ("title", &mut capture.title),
            ("body", &mut capture.body),
            ("kind", &mut capture.kind),
            ("preference", &mut capture.preference),
        ] {
            if args.contains_key(key) {
                *field = string(args, key)?.to_owned();
            }
        }
        if args.contains_key("url") {
            capture.url = optional(args, "url")?.map(str::to_owned);
        }
        if previous_kind != capture.kind || previous_url != capture.url {
            self.clear_link_cover(tx, &id)?;
        }
        if args.contains_key("user_note") {
            capture.user_note = optional(args, "user_note")?
                .filter(|value| !value.trim().is_empty())
                .map(str::to_owned);
        }
        let previous_spaces = capture.space_ids.clone();
        if let Some(spaces) = args.get("spaces") {
            let selectors: Vec<String> = serde_json::from_value(spaces.clone())
                .context("spaces must be an array of strings")?;
            capture.space_ids.clear();
            for selector in selectors {
                let id = ensure_space(tx, &selector)?;
                if !capture.space_ids.contains(&id) {
                    capture.space_ids.push(id);
                }
            }
        } else if args.contains_key("space") {
            if !capture.space_ids.is_empty() {
                capture.space_ids.remove(0);
            }
            if let Some(selector) = optional(args, "space")? {
                let id = ensure_space(tx, selector)?;
                capture.space_ids.retain(|existing| existing != &id);
                capture.space_ids.insert(0, id);
            }
        }
        for (key, add) in [("add_spaces", true), ("remove_spaces", false)] {
            if let Some(value) = args.get(key) {
                for selector in serde_json::from_value::<Vec<String>>(value.clone())? {
                    if add {
                        let id = ensure_space(tx, &selector)?;
                        if !capture.space_ids.contains(&id) {
                            capture.space_ids.push(id);
                        }
                    } else if let Some(id) = lookup_space(tx, &selector)? {
                        capture.space_ids.retain(|existing| existing != &id);
                    }
                }
            }
        }
        if let Some(value) = args.get("inbox") {
            let inbox = value.as_bool().context("inbox must be a boolean")?;
            if inbox {
                capture.triage = "inbox".to_owned();
            } else if capture.triage == "inbox" {
                capture.triage = "archive".to_owned();
            }
        }
        if args.contains_key("triage") {
            let triage = string(args, "triage")?;
            validate_triage(triage)?;
            capture.triage = triage.to_owned();
        }
        capture.inbox = capture.triage == "inbox";
        if args.contains_key("due_at") {
            capture.due_at = optional_integer(args, "due_at")?;
        }
        if let Some(tags) = args.get("tags") {
            let supplied: Vec<String> =
                serde_json::from_value(tags.clone()).context("tags must be an array of strings")?;
            let mut seen = std::collections::HashSet::new();
            capture.tags = supplied
                .into_iter()
                .map(|tag| tag.trim().to_owned())
                .filter(|tag| !tag.is_empty() && seen.insert(tag.clone()))
                .collect();
        }
        apply_membership_delta(args, "add_tags", "remove_tags", &mut capture.tags)?;
        for (key, field) in [
            ("favorite", &mut capture.favorite),
            ("trashed", &mut capture.trashed),
        ] {
            if let Some(value) = args.get(key) {
                *field = value
                    .as_bool()
                    .with_context(|| format!("{key} must be a boolean"))?;
            }
        }
        validate_preference(&capture.preference)?;
        ensure!(!capture.kind.trim().is_empty(), "kind must not be empty");

        if attachment.is_some() || args.contains_key("file") {
            ensure!(
                imported.is_some()
                    || capture
                        .original_attachments()
                        .filter(|item| item.kind != note_inline_image::KIND)
                        .count()
                        <= 1,
                "use attachments to replace a multi-file capture"
            );
            tx.execute("DELETE FROM capture_attachments WHERE capture = (SELECT seq FROM captures WHERE id = ?)
                        AND (? OR (kind != ? AND kind NOT IN (?, ?, ?, ?)))",
                params![id, imported.is_some(), note_inline_image::KIND,
                    LinkCover::Custom.kind(), LinkCover::Page.kind(), LinkCover::Screenshot.kind(), LINK_FAVICON_KIND])?;

            capture.file = attachment.map(|file| file.path().to_path_buf());
            let original_filename = if attachment.is_some() {
                match args.get("original_filename") {
                    Some(Value::Null) => None,
                    Some(value) => attachments::validate_display_name(Some(
                        value
                            .as_str()
                            .context("original_filename must be a string or null")?,
                    ))?,
                    None => optional(args, "file")?
                        .and_then(|source| attachments::source_name(Path::new(source))),
                }
            } else {
                None
            };
            tx.execute(
                "UPDATE captures SET original_filename = ? WHERE id = ?",
                params![original_filename, id],
            )?;
        }
        let stored_file = capture
            .file
            .as_ref()
            .and_then(|path| path.file_name())
            .and_then(|name| name.to_str());
        tx.execute(
            "UPDATE captures SET title = ?, kind = ?, body = ?, url = ?, tags = ?,
             preference = ?, favorite = ?, inbox = ?, trashed = ?, file = ?, triage = ?, due_at = ?,
             user_note = ?, device_name = coalesce(?, device_name) WHERE id = ?",
            params![
                capture.title,
                capture.kind,
                capture.body,
                capture.url,
                serde_json::to_string(&capture.tags)?,
                capture.preference,
                capture.favorite,
                capture.inbox,
                capture.trashed,
                stored_file,
                capture.triage,
                capture.due_at,
                capture.user_note,
                device_name.filter(|name| !name.trim().is_empty()),
                id
            ],
        )?;
        if args.contains_key("source_file_name") {
            let name = attachments::validate_display_name(optional(args, "source_file_name")?)?;
            tx.execute(
                "UPDATE captures SET source_file_name = ?1 WHERE id = ?2 AND source_file_name IS NOT ?1",
                params![name, id],
            )?;
        }
        if previous_spaces != capture.space_ids {
            let seq: i64 = tx.query_row("SELECT seq FROM captures WHERE id = ?", [&id], |row| {
                row.get(0)
            })?;
            tx.execute("DELETE FROM capture_spaces WHERE capture = ?", [seq])?;
            for (position, space) in capture.space_ids.iter().enumerate() {
                tx.execute(
                    "INSERT INTO capture_spaces(capture, space, position) VALUES (?, ?, ?)",
                    params![seq, space, position],
                )?;
            }
        }
        if args.contains_key("attribution") {
            let attribution = optional(args, "attribution")?
                .map(str::trim)
                .filter(|name| !name.is_empty());
            tx.execute(
                "UPDATE captures SET attribution = ? WHERE id = ?",
                params![attribution, id],
            )?;
        }
        if let Some(value) = args.get("authors") {
            let authors: Vec<authors::Author> = serde_json::from_value(value.clone())
                .context("authors must be an array of {name, aliases?}")?;
            authors::replace(tx, &id, &authors, imported.is_none())?;
        } else if op == "save" && capture.kind == "quote" {
            if let Some(name) = optional(args, "attribution")?
                .map(str::trim)
                .filter(|name| !name.is_empty() && !name.contains("://"))
            {
                authors::replace(
                    tx,
                    &id,
                    &[authors::Author {
                        name: name.to_owned(),
                        aliases: Vec::new(),
                    }],
                    true,
                )?;
            }
        }
        if imported.is_none()
            && (args.contains_key("body") || args.contains_key("kind"))
            && !note_inline_image::accepts_image(&capture.kind, &capture.body)
        {
            self.set_inline_image(tx, &id, None)?;
        }
        self.read(tx, &id)
    }

    fn copy_attachment(&self, source: &Path) -> Result<NamedTempFile> {
        ensure!(
            source.metadata()?.is_file(),
            "attachment must be a regular file"
        );
        let mut input = File::open(source)?;
        let extension = source
            .extension()
            .and_then(|ext| ext.to_str())
            .unwrap_or_default();
        let suffix = if extension.is_empty() {
            String::new()
        } else {
            format!(".{extension}")
        };
        let mut staged = attachments::stage_managed_file(&self.files, &suffix)?;
        std::io::copy(&mut input, staged.as_file_mut())?;
        staged.as_file().sync_all()?;
        File::open(&self.files)?.sync_all()?;
        Ok(staged)
    }

    fn spaces(&self, op: &str, args: &Map<String, Value>) -> Result<Value> {
        let behavior = if matches!(op, "spaces" | "space_details") {
            TransactionBehavior::Deferred
        } else {
            TransactionBehavior::Immediate
        };
        let tx = Transaction::new_unchecked(&self.db, behavior)?;
        match op {
            "add_space" => {
                let name = required(args, "name")?.trim();
                ensure!(!name.is_empty(), "space name must not be empty");
                let existing = lookup_space_label(&tx, name)?;
                let created = existing.is_none();
                let id = match existing {
                    Some(id) => id,
                    None => tx.query_row(
                        "INSERT INTO spaces(name) VALUES (?) RETURNING sync_id",
                        [name],
                        |r| r.get(0),
                    )?,
                };
                for key in ["color", "icon"] {
                    if created && args.contains_key(key) {
                        let value = optional(args, key)?;
                        ensure!(
                            value
                                .is_none_or(|v| v.len() <= 128 && !v.chars().any(char::is_control)),
                            "invalid space appearance"
                        );
                        let sql = if key == "color" {
                            "UPDATE spaces SET color=? WHERE sync_id=?"
                        } else {
                            "UPDATE spaces SET icon=? WHERE sync_id=?"
                        };
                        tx.execute(sql, params![value, id])?;
                    }
                }
                if args.contains_key("area") {
                    let area = optional(args, "area")?.map(str::trim);
                    tx.execute(
                        "UPDATE spaces SET area = ? WHERE sync_id = ?",
                        params![area, id],
                    )?;
                }
            }
            "update_space" => {
                let id = resolve_space_selector(&tx, required(args, "name")?, false)?;
                for key in ["color", "icon"] {
                    if args.contains_key(key) {
                        let value = optional(args, key)?;
                        ensure!(
                            value
                                .is_none_or(|v| v.len() <= 128 && !v.chars().any(char::is_control)),
                            "invalid space appearance"
                        );
                        let sql = if key == "color" {
                            "UPDATE spaces SET color=? WHERE sync_id=?"
                        } else {
                            "UPDATE spaces SET icon=? WHERE sync_id=?"
                        };
                        tx.execute(sql, params![value, id])?;
                    }
                }
            }
            "rename_space" => {
                let changed = tx.execute(
                    "UPDATE spaces SET name = ? WHERE sync_id = ?",
                    params![
                        required(args, "new_name")?.trim(),
                        resolve_space_selector(&tx, required(args, "name")?, false)?
                    ],
                )?;
                ensure!(changed == 1, "space not found");
            }
            "delete_space" => {
                let changed = tx.execute(
                    "DELETE FROM spaces WHERE sync_id = ?",
                    [resolve_space_selector(&tx, required(args, "name")?, false)?],
                )?;
                ensure!(changed == 1, "space not found");
            }
            _ => {}
        }
        if op == "space_details" {
            let mut statement =
                tx.prepare("SELECT name,color,icon,sync_id FROM spaces ORDER BY name COLLATE NOCASE,name,sync_id")?;
            let rows = statement.query_map([], |row| Ok(serde_json::json!({"name":row.get::<_, String>(0)?,"color":row.get::<_, Option<String>>(1)?,"icon":row.get::<_, Option<String>>(2)?,"id":row.get::<_,String>(3)?})))?.collect::<rusqlite::Result<Vec<_>>>()?;
            return Ok(Value::Array(rows));
        }
        let spaces = {
            let mut statement =
                tx.prepare("SELECT name FROM spaces ORDER BY name COLLATE NOCASE, name")?;
            let rows = statement.query_map([], |row| row.get::<_, String>(0))?;
            rows.collect::<rusqlite::Result<Vec<_>>>()?
        };
        tx.commit()?;
        Ok(serde_json::to_value(spaces)?)
    }
    fn areas(&self, op: &str, args: &Map<String, Value>) -> Result<Value> {
        #[derive(Serialize)]
        struct Area {
            name: String,
            spaces: Vec<String>,
        }

        let behavior = if matches!(op, "add_area" | "delete_area") {
            TransactionBehavior::Immediate
        } else {
            TransactionBehavior::Deferred
        };
        let tx = Transaction::new_unchecked(&self.db, behavior)?;
        if op == "add_area" {
            tx.execute(
                "INSERT OR IGNORE INTO areas(name) VALUES (?)",
                [required(args, "name")?.trim()],
            )?;
        }
        if op == "delete_area" {
            let name = required(args, "name")?.trim();
            ensure!(
                tx.execute("DELETE FROM areas WHERE name=?", [name])? == 1,
                "area not found"
            );
            tx.execute(
                "INSERT INTO area_replica_lifetimes(id,name,deleted) VALUES(legacy_space_id(?),?,1)
                ON CONFLICT(id) DO UPDATE SET deleted=1",
                [name, name],
            )?;
        }
        let areas = {
            let mut statement = tx.prepare(
                "SELECT a.name, (SELECT json_group_array(name) FROM
                    (SELECT name FROM spaces WHERE area = a.name ORDER BY name COLLATE NOCASE, name))
                 FROM areas a ORDER BY a.name COLLATE NOCASE, a.name",
            )?;
            let rows = statement.query_map([], |row| {
                Ok(Area {
                    name: row.get(0)?,
                    spaces: json_strings(row, 1)?,
                })
            })?;
            rows.collect::<rusqlite::Result<Vec<_>>>()?
        };
        tx.commit()?;
        Ok(serde_json::to_value(areas)?)
    }
}

fn lookup_space(db: &Connection, selector: &str) -> Result<Option<String>> {
    let selector = selector.trim();
    ensure!(!selector.is_empty(), "space selector must not be empty");
    let exact = db
        .query_row(
            "SELECT sync_id FROM spaces WHERE sync_id=?",
            [selector],
            |r| r.get(0),
        )
        .optional()?;
    if exact.is_some() {
        return Ok(exact);
    }
    lookup_space_label(db, selector)
}

fn lookup_space_label(db: &Connection, selector: &str) -> Result<Option<String>> {
    let mut query =
        db.prepare("SELECT sync_id FROM spaces WHERE name=? COLLATE NOCASE ORDER BY sync_id")?;
    let ids = query
        .query_map([selector], |r| r.get::<_, String>(0))?
        .collect::<rusqlite::Result<Vec<_>>>()?;
    ensure!(
        ids.len() <= 1,
        "space selector {selector} is ambiguous; use an ID ({})",
        ids.join(", ")
    );
    Ok(ids.into_iter().next())
}

fn resolve_space_selector(db: &Connection, selector: &str, allow_new: bool) -> Result<String> {
    if let Some(id) = lookup_space(db, selector)? {
        return Ok(id);
    }
    let selector = selector.trim();
    let looks_like_id =
        matches!(selector.len(), 32 | 64) && selector.bytes().all(|c| c.is_ascii_hexdigit());
    ensure!(
        allow_new && !looks_like_id,
        "space {selector} does not exist"
    );
    Ok(selector.to_owned())
}

fn ensure_space(db: &Connection, selector: &str) -> Result<String> {
    if let Some(id) = lookup_space(db, selector)? {
        return Ok(id);
    }
    let name = resolve_space_selector(db, selector, true)?;
    Ok(db.query_row(
        "INSERT INTO spaces(name) VALUES (?) RETURNING sync_id",
        [name],
        |r| r.get(0),
    )?)
}

fn web_source_host(url: &str) -> Option<String> {
    let (scheme, path) = url.split_once("://")?;
    if !scheme.eq_ignore_ascii_case("http") && !scheme.eq_ignore_ascii_case("https") {
        return None;
    }
    let authority = path.split(['/', '?', '#']).next()?;
    let (host, port) = if authority.starts_with('[') {
        let (address, suffix) = authority.split_once(']')?;
        let port = if suffix.is_empty() {
            None
        } else {
            Some(suffix.strip_prefix(':')?)
        };
        (&authority[..address.len() + 1], port)
    } else {
        authority
            .split_once(':')
            .map_or((authority, None), |(host, port)| (host, Some(port)))
    };
    if let Some(port) = port {
        port.parse::<u16>().ok()?;
    }
    normalized_source_host(host)
}

fn normalized_source_host(host: &str) -> Option<String> {
    if let Some(address) = host.strip_prefix('[').and_then(|address| address.strip_suffix(']')) {
        return Some(format!("[{}]", address.parse::<std::net::Ipv6Addr>().ok()?));
    }
    let host = host.trim_end_matches('.').to_lowercase();
    let host = host.trim_start_matches("www.");
    let valid = host.contains('.') && host.len() <= 253 && host.split('.').all(|label| {
        !label.is_empty()
            && !label.starts_with('-')
            && !label.ends_with('-')
            && label.chars().all(|character| character.is_alphanumeric() || character == '-')
    });
    valid.then(|| host.to_owned())
}

fn library_meaning_ids(args: &Map<String, Value>) -> Result<Option<String>> {
    Ok(library_capture_ids(args, "meaning_ids")?.filter(|ids| ids != "[]"))
}

fn library_related_ids(args: &Map<String, Value>) -> Result<Option<String>> {
    library_capture_ids(args, "related_ids")
}

fn library_capture_ids(args: &Map<String, Value>, key: &str) -> Result<Option<String>> {
    let Some(value) = args.get(key) else {
        return Ok(None);
    };
    let ids = value
        .as_array()
        .with_context(|| format!("{key} must be an array"))?;
    ensure!(
        ids.len() <= 200
            && ids.iter().all(|id| id
                .as_str()
                .is_some_and(|id| !id.is_empty() && id.len() <= 256)),
        "invalid Library capture IDs in {key}"
    );
    Ok(Some(value.to_string()))
}

fn widget_cover_name(name: &str) -> bool {
    !name.contains(['/', '\\', ':'])
        && !name.chars().any(char::is_control)
        && Path::new(name)
            .extension()
            .and_then(|ext| ext.to_str())
            .is_some_and(|ext| {
                matches!(
                    ext.to_ascii_lowercase().as_str(),
                    "png"
                        | "jpeg"
                        | "jpg"
                        | "gif"
                        | "webp"
                        | "heic"
                        | "heif"
                        | "tif"
                        | "tiff"
                        | "bmp"
                        | "avif"
                )
            })
}

fn shuffle_key(sequence: i64, seed: i64) -> i64 {
    let mut value = (sequence as u64).wrapping_add((seed as u64).wrapping_mul(0x9e3779b97f4a7c15));
    value = (value ^ (value >> 30)).wrapping_mul(0xbf58476d1ce4e5b9);
    value = (value ^ (value >> 27)).wrapping_mul(0x94d049bb133111eb);
    (value ^ (value >> 31)) as i64
}

fn sample_semantic_passages(text: &str) -> Vec<&str> {
    const PASSAGE_CHARS: usize = 480;
    const MAX_PASSAGES: usize = 24;
    let text = &text[..text.floor_char_boundary(text.len().min(2 * 1024 * 1024))];
    let last_start = text.chars().count().saturating_sub(PASSAGE_CHARS);
    if last_start == 0 {
        return vec![text];
    }
    // Overlap consecutive windows when they fit. For longer text, sample across the bounded span.
    let count = (last_start.div_ceil(400) + 1).min(MAX_PASSAGES);
    let mut indices = text.char_indices();
    let mut position = 0;
    (0..count)
        .map(|index| {
            let start = index * last_start / (count - 1);
            let byte_start = indices
                .nth(start - position)
                .expect("passage start is in bounds")
                .0;
            position = start + 1;
            let remaining = &text[byte_start..];
            let byte_end = remaining
                .char_indices()
                .nth(PASSAGE_CHARS)
                .map_or(remaining.len(), |(end, _)| end);
            &remaining[..byte_end]
        })
        .collect()
}

fn json_strings(row: &Row<'_>, index: usize) -> rusqlite::Result<Vec<String>> {
    let value: String = row.get(index)?;
    serde_json::from_str(&value).map_err(|err| {
        rusqlite::Error::FromSqlConversionFailure(index, rusqlite::types::Type::Text, Box::new(err))
    })
}

fn optional_integer(args: &Map<String, Value>, key: &str) -> Result<Option<i64>> {
    match args.get(key) {
        None | Some(Value::Null) => Ok(None),
        Some(value) => value
            .as_i64()
            .map(Some)
            .with_context(|| format!("{key} must be an integer")),
    }
}

fn validate_triage(value: &str) -> Result<()> {
    ensure!(
        matches!(value, "inbox" | "later" | "archive"),
        "invalid triage {value}"
    );
    Ok(())
}

fn optional<'a>(args: &'a Map<String, Value>, key: &str) -> Result<Option<&'a str>> {
    match args.get(key) {
        None | Some(Value::Null) => Ok(None),
        Some(value) => value
            .as_str()
            .map(Some)
            .with_context(|| format!("{key} must be a string")),
    }
}

fn string<'a>(args: &'a Map<String, Value>, key: &str) -> Result<&'a str> {
    optional(args, key)?.with_context(|| format!("{key} is required"))
}

fn required<'a>(args: &'a Map<String, Value>, key: &str) -> Result<&'a str> {
    let value = string(args, key)?;
    ensure!(!value.trim().is_empty(), "{key} must not be empty");
    Ok(value)
}

fn validate_preference(value: &str) -> Result<()> {
    ensure!(
        matches!(value, "neutral" | "like" | "dislike"),
        "invalid preference {value}"
    );
    Ok(())
}

fn list_page_bounds(args: &Map<String, Value>) -> Result<(i64, i64)> {
    let limit = page_number(args, "limit", DEFAULT_PAGE_SIZE)?;
    ensure!(
        limit <= MAX_PAGE_SIZE,
        "limit must be at most {MAX_PAGE_SIZE}"
    );
    Ok((limit, page_number(args, "offset", 0)?))
}

fn page_number(args: &Map<String, Value>, key: &str, default: i64) -> Result<i64> {
    match args.get(key) {
        None | Some(Value::Null) => Ok(default),
        Some(value) => value
            .as_i64()
            .filter(|number| *number >= 0)
            .with_context(|| format!("{key} must be a nonnegative integer")),
    }
}
