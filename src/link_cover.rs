use super::*;
use serde::Deserialize;

#[derive(Clone, Copy, Deserialize, Eq, PartialEq, Serialize)]
#[serde(rename_all = "lowercase")]
pub(super) enum LinkCover {
    Custom,
    Page,
    Screenshot,
    Default,
}

impl LinkCover {
    pub(super) const SOURCES: [Self; 3] = [Self::Custom, Self::Page, Self::Screenshot];

    pub(super) fn name(self) -> &'static str {
        match self {
            Self::Custom => "custom",
            Self::Page => "page",
            Self::Screenshot => "screenshot",
            Self::Default => "default",
        }
    }

    pub(super) fn kind(self) -> &'static str {
        match self {
            Self::Custom => "link_cover_custom",
            Self::Page => "link_cover_page",
            Self::Screenshot => "link_cover_screenshot",
            Self::Default => unreachable!(),
        }
    }
}

pub const MAX_CAPTURE_ATTACHMENTS: usize =
    attachments::MAX_ATTACHMENTS + 2 + LinkCover::SOURCES.len();

pub const LINK_FAVICON_KIND: &str = "link_favicon";

pub fn is_link_cover(kind: &str) -> bool {
    link_cover_position(kind).is_some()
}

pub(super) fn link_cover_position(kind: &str) -> Option<usize> {
    LinkCover::SOURCES
        .iter()
        .position(|source| source.kind() == kind)
        .map(|index| attachments::MAX_ATTACHMENTS + 1 + index)
}

pub fn preferred_link_cover(mode: Option<&str>, attachments: &[Value]) -> Option<usize> {
    let find = |source: LinkCover| {
        attachments
            .iter()
            .position(|item| item["kind"] == source.kind())
    };
    find(LinkCover::Custom).or_else(|| {
        LinkCover::SOURCES
            .into_iter()
            .find(|source| Some(source.name()) == mode)
            .and_then(find)
            .or_else(|| LinkCover::SOURCES.into_iter().find_map(find))
    })
}

impl Store {
    pub(super) fn set_link_cover(&self, args: &Map<String, Value>) -> Result<Value> {
        ensure!(
            args.keys()
                .all(|key| matches!(key.as_str(), "id" | "source_url" | "mode" | "images")),
            "unsupported link cover field"
        );
        let id = required(args, "id")?;
        let source_url = required(args, "source_url")?;
        let mode = optional(args, "mode")?;
        ensure!(
            mode.is_none()
                || LinkCover::SOURCES
                    .iter()
                    .any(|source| Some(source.name()) == mode),
            "invalid link cover mode"
        );
        let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
        let capture = self.read(&tx, id)?;
        ensure!(
            reader_articles::link_kind(&capture.kind) && !capture.trashed,
            "expected an active link capture"
        );
        ensure!(
            capture.url.as_deref() == Some(source_url),
            "link cover source URL changed"
        );

        let mut staged = Vec::new();
        if let Some(images) = args.get("images") {
            let images = images
                .as_object()
                .context("link cover images must be an object")?;
            for (key, value) in images {
                let source = LinkCover::SOURCES
                    .into_iter()
                    .find(|source| source.name() == key)
                    .context("invalid link cover source")?;
                let file = if value.is_null() {
                    None
                } else {
                    let path = Path::new(
                        value
                            .as_str()
                            .context("link cover image must be a path or null")?,
                    );
                    ensure!(path.is_absolute(), "link cover image path must be absolute");
                    Some(self.stage_inline_image(path)?)
                };
                staged.push((source, file));
            }
        }
        let mut changed = false;
        for (source, file) in &staged {
            let kind = source.kind();
            changed |= tx.execute(
                "DELETE FROM capture_attachments WHERE capture = (SELECT seq FROM captures WHERE id = ?) AND kind = ?",
                params![id, kind],
            )? != 0;
            if let Some(file) = file {
                let name = file
                    .path()
                    .file_name()
                    .and_then(|name| name.to_str())
                    .context("invalid managed file name")?;
                tx.execute(
                    "INSERT INTO capture_attachments(capture, position, file, kind)
                     SELECT seq, ?, ?, ? FROM captures WHERE id = ?",
                    params![link_cover_position(kind), name, kind, id],
                )?;
                changed = true;
            }
        }
        let mode = if args.contains_key("mode") {
            mode
        } else {
            capture.link_cover.as_deref()
        };
        if changed || mode != capture.link_cover.as_deref() {
            tx.execute(
                "UPDATE captures SET link_cover = ? WHERE id = ?",
                params![mode, id],
            )?;
            tx.execute(
                "UPDATE capture_history SET updated_at = max(updated_at + 1, CAST(unixepoch('subsec') * 1000 AS INTEGER))
                 WHERE capture_id = ?",
                [id],
            )?;
        }
        let capture = self.read(&tx, id)?;
        tx.commit()?;
        for (_, file) in &mut staged {
            if let Some(file) = file {
                file.disable_cleanup(true);
            }
        }
        Ok(serde_json::to_value(capture)?)
    }

    pub(super) fn clear_link_cover(&self, tx: &Transaction<'_>, id: &str) -> Result<()> {
        tx.execute(
            "DELETE FROM capture_attachments WHERE capture = (SELECT seq FROM captures WHERE id = ?)
             AND kind IN (?, ?, ?, ?)",
            params![id, LinkCover::Custom.kind(), LinkCover::Page.kind(), LinkCover::Screenshot.kind(), LINK_FAVICON_KIND],
        )?;
        tx.execute(
            "UPDATE captures SET link_cover = NULL WHERE id = ? AND link_cover IS NOT NULL",
            [id],
        )?;
        Ok(())
    }
}
