//! Large baked maps (win/docs/37-FLAT-WORLD-10KM-MAP.md).
//!
//! A baked world is produced offline by `win/tools/flat_world_bake/bake.py` and
//! read here, never generated at runtime. The server keeps only the 8-bit tile
//! grid, which it already understands as terrain codes (0 ground, 1 wall,
//! 2 water, 3..7 resources). Heights and decoration are client presentation.
//!
//! The tile grid is never copied into replay logs or snapshots: the slice
//! records only the world directory and its hash, then reloads the same files.

use std::fs;
use std::path::{Path, PathBuf};

use serde_json::Value;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct BakedWorld {
    pub id: String,
    pub dir: PathBuf,
    pub world_hash: String,
    pub width: i32,
    pub height: i32,
    /// Row-major terrain codes, `width * height` bytes.
    pub tiles: Vec<u8>,
    pub spawn: (i32, i32),
    /// Activity arena: origin x, origin y, edge length (tiles).
    pub arena: (i32, i32, i32),
    /// Shop footprints: origin x, origin y, edge length.
    pub shops: Vec<(i32, i32, i32)>,
}

impl BakedWorld {
    pub fn load(dir: &Path) -> Result<Self, String> {
        let manifest_path = dir.join("manifest.json");
        let text = fs::read_to_string(&manifest_path)
            .map_err(|error| format!("{}: {error}", manifest_path.display()))?;
        let manifest: Value = serde_json::from_str(&text).map_err(|error| format!("manifest: {error}"))?;
        let int = |value: &Value| value.as_i64().map(|v| v as i32);
        let width = manifest.get("width").and_then(int).ok_or("manifest: width")?;
        let height = manifest.get("height").and_then(int).ok_or("manifest: height")?;
        let id = manifest.get("id").and_then(Value::as_str).ok_or("manifest: id")?.to_string();
        let world_hash = manifest
            .get("world_hash")
            .and_then(Value::as_str)
            .ok_or("manifest: world_hash")?
            .to_string();
        let pair = |value: Option<&Value>| -> Option<(i32, i32)> {
            let list = value?.as_array()?;
            Some((int(list.first()?)?, int(list.get(1)?)?))
        };
        let spawn = pair(manifest.get("spawn")).ok_or("manifest: spawn")?;
        let arena_value = manifest.get("arena").ok_or("manifest: arena")?;
        let arena = (
            arena_value.get("x").and_then(int).ok_or("manifest: arena.x")?,
            arena_value.get("y").and_then(int).ok_or("manifest: arena.y")?,
            arena_value.get("size").and_then(int).ok_or("manifest: arena.size")?,
        );
        let shops = manifest
            .get("shops")
            .and_then(Value::as_array)
            .map(|list| {
                list.iter()
                    .filter_map(|shop| {
                        Some((
                            shop.get("x").and_then(int)?,
                            shop.get("y").and_then(int)?,
                            shop.get("size").and_then(int)?,
                        ))
                    })
                    .collect()
            })
            .unwrap_or_default();
        let png_path = dir.join("tiles.png");
        let png = fs::read(&png_path).map_err(|error| format!("{}: {error}", png_path.display()))?;
        let image = image::load_from_memory_with_format(&png, image::ImageFormat::Png)
            .map_err(|error| format!("tiles.png: {error}"))?
            .into_luma8();
        if image.width() as i32 != width || image.height() as i32 != height {
            return Err(format!(
                "tiles.png is {}x{}, manifest says {width}x{height}",
                image.width(),
                image.height()
            ));
        }
        let tiles = image.into_raw();
        if let Some(bad) = tiles.iter().find(|&&code| code > 7) {
            return Err(format!("tiles.png holds unknown terrain code {bad}"));
        }
        Ok(Self {
            id,
            dir: dir.to_path_buf(),
            world_hash,
            width,
            height,
            tiles,
            spawn,
            arena,
            shops,
        })
    }

    pub fn code_at(&self, x: i32, y: i32) -> Option<u8> {
        if x < 0 || y < 0 || x >= self.width || y >= self.height {
            return None;
        }
        self.tiles.get((y * self.width + x) as usize).copied()
    }

    /// Static sight blockers: relief (code 1). Resources are dynamic cells.
    pub fn blocks_sight(&self, x: i32, y: i32) -> bool {
        matches!(self.code_at(x, y), Some(1) | None)
    }
}
