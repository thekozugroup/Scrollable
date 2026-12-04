//! Independent Space records allow empty Spaces and appearance edits to replicate.
use super::*;
use rusqlite::Connection;

// Two 16 KiB names may each expand sixfold when JSON-escaped.
const MAX_SPACE_RECORD: u64 = 256 * 1024;

#[derive(Clone, Debug, Deserialize, Eq, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(deny_unknown_fields)]
struct Property {
    clock: i64,
    value: Option<String>,
}

type Fields = BTreeMap<String, Property>;
type Catalog = BTreeMap<String, Fields>;

#[derive(Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
struct Record {
    id: String,
    fields: Fields,
}

pub(super) fn valid_id(id: &str) -> bool {
    matches!(id.len(), 32 | 64)
        && id
            .bytes()
            .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b))
}

impl Record {
    fn validate(&self) -> Result<()> {
        ensure!(valid_id(&self.id), "invalid Space identity");
        for field in ["name", "area", "color", "icon"] {
            ensure!(self.fields.contains_key(field), "incomplete Space record");
        }
        if let Some(area_id) = self.fields.get("area_id") {
            ensure!(
                area_id.clock == self.fields["area"].clock,
                "Area assignment clocks differ"
            );
            ensure!(
                area_id.value.is_some() == self.fields["area"].value.is_some(),
                "incomplete Area assignment"
            );
        }
        for (key, property) in &self.fields {
            ensure!(
                (1..=9_007_199_254_740_991).contains(&property.clock),
                "invalid Space clock"
            );
            match (key.as_str(), property.value.as_deref()) {
                ("name", Some(v)) | ("area", Some(v)) => ensure!(
                    !v.is_empty() && v.len() <= 16384 && v.trim() == v && !v.contains('\0'),
                    "invalid Space or area name"
                ),
                ("color" | "icon", Some(v)) => ensure!(
                    v.len() <= 128 && !v.chars().any(char::is_control),
                    "invalid Space appearance"
                ),
                ("area_id", Some(v)) => ensure!(valid_id(v), "invalid Area identity"),
                ("area" | "area_id" | "color" | "icon", None) | ("deleted", Some("1")) => (),
                _ => anyhow::bail!("invalid Space property"),
            }
        }
        Ok(())
    }
}

fn merge(fields: &mut Fields, mut other: Fields) {
    if let (Some(area), Some(area_id)) = (other.remove("area"), other.remove("area_id")) {
        let replace = fields
            .get("area")
            .zip(fields.get("area_id"))
            .is_none_or(|(old_area, old_id)| (&area, &area_id) > (old_area, old_id));
        if replace {
            fields.insert("area".into(), area);
            fields.insert("area_id".into(), area_id);
        }
    }
    for (key, property) in other {
        fields
            .entry(key)
            .and_modify(|old| {
                if property > *old {
                    old.clone_from(&property);
                }
            })
            .or_insert(property);
    }
}

fn read_remote(folder: &Path, counts: &mut Counts) -> Result<Catalog> {
    let mut catalog = Catalog::new();
    for entry in fs::read_dir(folder)? {
        let entry = entry?;
        let name = entry.file_name();
        if name.as_encoded_bytes().starts_with(b".") {
            continue;
        }
        let read = || -> Result<Record> {
            let hash = name
                .to_str()
                .and_then(|s| s.strip_suffix(".json"))
                .filter(|s| is_hash(s))
                .context("invalid Space record filename")?;
            let mut bytes = Vec::new();
            regular_file(&entry.path())?
                .take(MAX_SPACE_RECORD + 1)
                .read_to_end(&mut bytes)?;
            ensure!(
                bytes.len() as u64 <= MAX_SPACE_RECORD && digest(&bytes) == hash,
                "invalid Space record bytes"
            );
            let mut record: Record = serde_json::from_slice(&bytes)?;
            record.validate()?;
            if !record.fields.contains_key("area_id") {
                let area = &record.fields["area"];
                record.fields.insert(
                    "area_id".into(),
                    Property {
                        clock: area.clock,
                        value: area.value.as_ref().map(|name| digest(name.as_bytes())),
                    },
                );
            }
            Ok(record)
        };
        match read() {
            Ok(record) => merge(catalog.entry(record.id).or_default(), record.fields),
            Err(_) => counts.invalid += 1,
        }
    }
    Ok(catalog)
}

fn read_local(db: &Connection) -> Result<Catalog> {
    let mut statement = db.prepare("SELECT id,field,clock,value FROM space_replica_properties")?;
    let mut rows = statement.query([])?;
    let mut catalog = Catalog::new();
    while let Some(row) = rows.next()? {
        catalog.entry(row.get(0)?).or_default().insert(
            row.get(1)?,
            Property {
                clock: row.get(2)?,
                value: row.get(3)?,
            },
        );
    }
    Ok(catalog)
}

#[derive(Debug, Eq, PartialEq)]
struct DisplaySpace {
    name: String,
    area: Option<String>,
    color: Option<String>,
    icon: Option<String>,
}

fn display_spaces(catalog: &Catalog) -> BTreeMap<&str, DisplaySpace> {
    let mut names = HashSet::new();
    let mut collisions = Vec::new();
    let mut display = BTreeMap::new();
    for (id, fields) in catalog {
        if fields.contains_key("deleted") {
            continue;
        }
        let value = |field: &str| fields.get(field).and_then(|p| p.value.clone());
        let Some(name) = value("name") else {
            continue;
        };
        if !names.insert(name.to_ascii_lowercase()) {
            collisions.push(id.as_str());
        }
        display.insert(
            id.as_str(),
            DisplaySpace {
                name,
                area: value("area"),
                color: value("color"),
                icon: value("icon"),
            },
        );
    }
    for id in collisions {
        let space = display.get_mut(id).unwrap();
        let base = format!("{} (Sync conflict {})", space.name, &id[..12]);
        let mut name = base.clone();
        let mut suffix = 2;
        while !names.insert(name.to_ascii_lowercase()) {
            name = format!("{base} {suffix}");
            suffix += 1;
        }
        space.name = name;
    }
    display
}

fn materialize(tx: &Transaction<'_>, catalog: &Catalog) -> Result<()> {
    let mut wanted = display_spaces(catalog);
    for (id, space) in &mut wanted {
        let fields = &catalog[*id];
        let area_id = fields
            .get("area_id")
            .and_then(|p| p.value.clone())
            .or_else(|| {
                if fields.contains_key("area_id") {
                    None
                } else {
                    space.area.as_ref().map(|name| digest(name.as_bytes()))
                }
            });
        space.area = match area_id {
            Some(id) => tx
                .query_row(
                    "SELECT name FROM area_replica_lifetimes WHERE id=? AND deleted=0",
                    [id],
                    |r| r.get(0),
                )
                .optional()?,
            None => None,
        };
    }
    let current = {
        let mut query = tx.prepare("SELECT sync_id,name,area,color,icon FROM spaces")?;
        let rows = query.query_map([], |r| {
            Ok((
                r.get::<_, String>(0)?,
                DisplaySpace {
                    name: r.get(1)?,
                    area: r.get(2)?,
                    color: r.get(3)?,
                    icon: r.get(4)?,
                },
            ))
        })?;
        rows.collect::<rusqlite::Result<BTreeMap<_, _>>>()?
    };
    tx.execute(
        "UPDATE space_replica_control SET applying=1 WHERE singleton=1",
        [],
    )?;
    // Move renamed rows aside first. Foreign keys keep memberships attached through swaps.
    for (id, old) in &current {
        match wanted.get(id.as_str()) {
            None => {
                tx.execute("DELETE FROM spaces WHERE sync_id=?", [id])?;
            }
            Some(new) if old.name != new.name => {
                tx.execute(
                    "UPDATE spaces SET name=char(0)||lower(hex(randomblob(16))) WHERE sync_id=?",
                    [id],
                )?;
            }
            _ => (),
        }
    }
    for (id, space) in wanted {
        if current.get(id) == Some(&space) {
            continue;
        }
        if current.contains_key(id) {
            tx.execute(
                "UPDATE spaces SET name=?,area=?,color=?,icon=? WHERE sync_id=?",
                params![space.name, space.area, space.color, space.icon, id],
            )?;
        } else {
            tx.execute(
                "INSERT INTO spaces(name,area,color,icon,sync_id) VALUES (?,?,?,?,?)",
                params![space.name, space.area, space.color, space.icon, id],
            )?;
        }
    }
    tx.execute(
        "UPDATE space_replica_control SET applying=0 WHERE singleton=1",
        [],
    )?;
    Ok(())
}

pub(super) fn sync(db: &Connection, root: &Path, channel: &str, counts: &mut Counts) -> Result<()> {
    let folder = directory(root, "spaces-v1")?;
    let before = inventory(&[&folder])?;
    let cached: bool = db.query_row("SELECT EXISTS(SELECT 1 FROM space_replica_inventory i
        JOIN space_replica_control c ON c.singleton=1 WHERE i.folder=? AND i.fingerprint=? AND i.revision=c.revision)",
        params![channel,before], |r| r.get(0))?;
    if cached {
        return Ok(());
    }

    let remote = read_remote(&folder, counts)?;
    let tx = Transaction::new_unchecked(db, TransactionBehavior::Immediate)?;
    for fields in remote.values() {
        if let (Some(area), Some(area_id)) = (
            fields.get("area").and_then(|p| p.value.as_deref()),
            fields.get("area_id").and_then(|p| p.value.as_deref()),
        ) {
            if area_id == digest(area.as_bytes()) {
                tx.execute(
                    "INSERT OR IGNORE INTO area_replica_lifetimes(id,name) VALUES (?,?)",
                    params![area_id, area],
                )?;
                tx.execute(
                    "UPDATE space_replica_control SET applying=1 WHERE singleton=1",
                    [],
                )?;
                tx.execute("INSERT OR IGNORE INTO areas(name) SELECT name FROM area_replica_lifetimes WHERE id=? AND deleted=0", [area_id])?;
                tx.execute(
                    "UPDATE space_replica_control SET applying=0 WHERE singleton=1",
                    [],
                )?;
            }
        }
    }
    let mut local = read_local(&tx)?;
    for (id, fields) in &remote {
        let row = local.entry(id.clone()).or_default();
        let mut changed = false;
        let area_wins =
            fields
                .get("area")
                .zip(fields.get("area_id"))
                .is_some_and(|(area, area_id)| {
                    row.get("area")
                        .zip(row.get("area_id"))
                        .is_none_or(|(old_area, old_id)| (area, area_id) > (old_area, old_id))
                });
        for (key, value) in fields {
            let replace = if key == "area" || key == "area_id" {
                area_wins
            } else {
                row.get(key).is_none_or(|old| value > old)
            };
            if replace {
                tx.execute(
                    "INSERT INTO space_replica_properties(id,field,clock,value) VALUES (?,?,?,?)
                    ON CONFLICT(id,field) DO UPDATE SET clock=excluded.clock,value=excluded.value",
                    params![id, key, value.clock, value.value],
                )?;
                row.insert(key.clone(), value.clone());
                changed = true;
            }
        }
        counts.spaces_applied += usize::from(changed);
    }
    for (id, fields) in &local {
        if remote.get(id) == Some(fields) {
            continue;
        }
        let record = Record {
            id: id.clone(),
            fields: fields.clone(),
        };
        // Older vaults could contain names outside the wire format. Keep them local
        // and continue exchanging the rest of the library until the user renames them.
        if record.validate().is_err() {
            counts.invalid += 1;
            continue;
        }
        let data = serde_json::to_vec(&record)?;
        let hash = digest(&data);
        counts.spaces_published += usize::from(publish_file(
            &folder.join(format!("{hash}.json")),
            &hash,
            &mut data.as_slice(),
        )?);
    }
    materialize(&tx, &local)?;
    if counts.invalid == 0 && before == inventory(&[&folder])? {
        tx.execute("INSERT INTO space_replica_inventory(folder,fingerprint,revision)
            SELECT ?,?,revision FROM space_replica_control WHERE singleton=1
            ON CONFLICT(folder) DO UPDATE SET fingerprint=excluded.fingerprint,revision=excluded.revision",
            params![channel,before])?;
    }
    tx.commit()?;
    Ok(())
}

/// A pre-identity capture names its Spaces. Peers upgrading the same name derive
/// the same ID, even when a different local Space already occupies that name.
pub(super) fn register_legacy<'a>(
    tx: &Transaction<'_>,
    payloads: impl Iterator<Item = &'a Payload>,
) -> Result<()> {
    let names: BTreeSet<_> = payloads
        .filter(|p| p.space_ids.is_none())
        .flat_map(|p| &p.spaces)
        .collect();
    let mut changed = false;
    for name in names {
        let id = digest(name.as_bytes());
        let inserted = tx.execute(
            "INSERT OR IGNORE INTO space_replica_properties(id,field,clock,value)
            VALUES (?1,'name',1,?2), (?1,'color',1,NULL), (?1,'icon',1,NULL), (?1,'area',1,NULL)",
            params![id, name],
        )?;
        changed |= inserted != 0;
    }
    if changed {
        materialize(tx, &read_local(tx)?)?;
    }
    Ok(())
}

/// Missing metadata may still be arriving from a cloud peer. A deleted identity is final.
pub(super) fn resolve(tx: &Transaction<'_>, payload: &Payload) -> Result<Option<Vec<String>>> {
    let legacy_ids;
    let ids = match &payload.space_ids {
        Some(ids) => ids,
        None => {
            legacy_ids = payload
                .spaces
                .iter()
                .map(|name| digest(name.as_bytes()))
                .collect();
            &legacy_ids
        }
    };
    let mut names = Vec::with_capacity(ids.len());
    for id in ids {
        let name: Option<String> = tx
            .query_row("SELECT name FROM spaces WHERE sync_id=?", [id], |r| {
                r.get(0)
            })
            .optional()?;
        if let Some(name) = name {
            names.push(name);
        } else if !tx.query_row(
            "SELECT EXISTS(SELECT 1 FROM space_replica_properties WHERE id=? AND field='deleted')",
            [id],
            |r| r.get::<_, bool>(0),
        )? {
            return Ok(None);
        }
    }
    Ok(Some(names))
}
