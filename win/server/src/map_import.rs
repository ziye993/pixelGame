//! Map catalog import and editor checks.
//!
//! The checks follow `server/src/map/catalog.rs`, `server/src/map/loader.rs`,
//! and the in-match guards in `server/src/routes/map.rs`. This module writes
//! only under the directory the caller passes. It does not replace the 16x16
//! stand-in room.

use std::collections::HashMap;
use std::fs;
use std::io::Cursor;
use std::path::{Path, PathBuf};

use base64::Engine;
use image::{ImageFormat, Rgba, RgbaImage};
use serde::{Deserialize, Serialize};

pub const ALLOWED_SIZES: [u32; 4] = [100, 300, 500, 1000];
pub const AUTO_ID_PREFIX: &str = "map_";
pub const BORDER_WALL_NAME: &str = "wall";
pub const GROUND_NAME: &str = "ground";
pub const MAX_ID_LENGTH: usize = 64;
pub const MAX_NAME_LENGTH: usize = 32;
pub const MAX_UPLOAD_BYTES: usize = 33_554_432;
pub const ALPHA_GROUND_THRESHOLD: u8 = 128;
pub const RESERVED_COLORS: [&str; 6] = [
    "#00FF00", "#FFB000", "#FFFF00", "#FF0000", "#FF4466", "#FF5566",
];

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct TileDef {
    pub color_key: String,
    pub name: String,
    pub destructible: bool,
    pub blocks_movement: bool,
    pub blocks_projectile: bool,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct MapEntry {
    pub id: String,
    pub name: String,
    pub width: u32,
    pub height: u32,
    pub filename: String,
    pub created_at: String,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ImportedCell {
    pub name: String,
    pub blocks_movement: bool,
    pub blocks_projectile: bool,
    pub blocks_sight: bool,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ImportedGrid {
    pub width: u32,
    pub height: u32,
    pub cells: Vec<ImportedCell>,
}

impl ImportedGrid {
    pub fn cell(&self, x: i32, y: i32) -> Option<&ImportedCell> {
        if x < 0 || y < 0 || x as u32 >= self.width || y as u32 >= self.height {
            return None;
        }
        self.cells.get((y as u32 * self.width + x as u32) as usize)
    }

    pub fn blocks_sight(&self, x: i32, y: i32) -> bool {
        match self.cell(x, y) {
            Some(cell) => cell.blocks_sight,
            None => true,
        }
    }
}

#[derive(Clone, Debug)]
pub struct SaveRequest {
    pub id: Option<String>,
    pub name: Option<String>,
    pub width: u32,
    pub height: u32,
    pub png_base64: String,
    pub created_at: String,
    pub stamp: String,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
struct CatalogFile {
    maps: Vec<MapEntry>,
}

pub fn create_map(
    root: &Path,
    tiles: &[TileDef],
    request: SaveRequest,
) -> Result<MapEntry, &'static str> {
    check_new_size(request.width, request.height)?;
    let png = prepare_png(tiles, &request)?;
    let id = match request
        .id
        .as_deref()
        .map(str::trim)
        .filter(|id| !id.is_empty())
    {
        Some(raw) => sanitize_id(raw)?,
        None => sanitize_id(&format!("{AUTO_ID_PREFIX}{}", request.stamp))?,
    };
    let name = display_name(request.name.as_deref(), &id);
    let mut catalog = read_catalog(root)?;
    if catalog.maps.iter().any(|entry| entry.id == id) {
        return Err("id_exists");
    }
    let filename = format!("{id}.png");
    let path = maps_dir(root).join(&filename);
    if path.exists() {
        return Err("file_exists");
    }
    fs::create_dir_all(maps_dir(root)).map_err(|_| "write_failed")?;
    fs::write(&path, &png).map_err(|_| "write_failed")?;
    let entry = MapEntry {
        id,
        name,
        width: request.width,
        height: request.height,
        filename,
        created_at: request.created_at,
    };
    catalog.maps.push(entry.clone());
    if let Err(code) = write_catalog(root, &catalog) {
        let _ = fs::remove_file(&path);
        return Err(code);
    }
    Ok(entry)
}

pub fn update_map(
    root: &Path,
    tiles: &[TileDef],
    map_id: &str,
    request: SaveRequest,
    in_play: bool,
) -> Result<MapEntry, &'static str> {
    if in_play {
        return Err("in_match");
    }
    let id = sanitize_id(map_id)?;
    let mut catalog = read_catalog(root)?;
    let Some(index) = catalog.maps.iter().position(|entry| entry.id == id) else {
        return Err("map_missing");
    };
    if request.width != catalog.maps[index].width || request.height != catalog.maps[index].height {
        return Err("size_locked");
    }
    check_square(request.width, request.height)?;
    let png = prepare_png(tiles, &request)?;
    let filename = catalog.maps[index].filename.clone();
    let path = maps_dir(root).join(&filename);
    fs::create_dir_all(maps_dir(root)).map_err(|_| "write_failed")?;
    fs::write(&path, &png).map_err(|_| "write_failed")?;
    catalog.maps[index].name = display_name(request.name.as_deref(), &id);
    catalog.maps[index].width = request.width;
    catalog.maps[index].height = request.height;
    write_catalog(root, &catalog)?;
    Ok(catalog.maps[index].clone())
}

pub fn delete_map(
    root: &Path,
    map_id: &str,
    in_play: bool,
    self_play_in_play: bool,
) -> Result<(), &'static str> {
    if in_play || self_play_in_play {
        return Err("in_match_or_self_play");
    }
    let id = sanitize_id(map_id)?;
    let mut catalog = read_catalog(root)?;
    let Some(index) = catalog.maps.iter().position(|entry| entry.id == id) else {
        return Err("map_missing");
    };
    let filename = catalog.maps[index].filename.clone();
    catalog.maps.remove(index);
    write_catalog(root, &catalog)?;
    let path = maps_dir(root).join(filename);
    if path.exists() {
        fs::remove_file(path).map_err(|_| "delete_failed")?;
    }
    Ok(())
}

pub fn list_maps(root: &Path) -> Result<Vec<MapEntry>, &'static str> {
    Ok(read_catalog(root)?.maps)
}

pub fn load_grid(
    root: &Path,
    map_id: &str,
    tiles: &[TileDef],
) -> Result<ImportedGrid, &'static str> {
    let id = sanitize_id(map_id)?;
    let catalog = read_catalog(root)?;
    let Some(entry) = catalog.maps.iter().find(|entry| entry.id == id) else {
        return Err("map_missing");
    };
    let bytes = fs::read(maps_dir(root).join(&entry.filename)).map_err(|_| "bad_png")?;
    decode_grid(&bytes, tiles)
}

pub fn decode_grid(png: &[u8], tiles: &[TileDef]) -> Result<ImportedGrid, &'static str> {
    let reserved = reserved_set();
    for tile in tiles {
        let key = tile.color_key.to_uppercase();
        if reserved.iter().any(|color| color == &key) {
            return Err("reserved_color");
        }
    }
    let mut lookup: HashMap<(u8, u8, u8), usize> = HashMap::new();
    for (index, tile) in tiles.iter().enumerate() {
        if let Some(rgb) = parse_hex(&tile.color_key) {
            lookup.entry(rgb).or_insert(index);
        }
    }
    let ground = tiles
        .iter()
        .position(|tile| tile.name == GROUND_NAME)
        .unwrap_or(0);
    let image = image::load_from_memory(png).map_err(|_| "bad_png")?;
    let rgba = image.to_rgba8();
    let (width, height) = rgba.dimensions();
    let mut cells = Vec::with_capacity((width * height) as usize);
    for y in 0..height {
        for x in 0..width {
            let pixel = rgba.get_pixel(x, y);
            let index = if pixel[3] < ALPHA_GROUND_THRESHOLD {
                ground
            } else {
                let rgb = (pixel[0], pixel[1], pixel[2]);
                let hex = format!("#{:02X}{:02X}{:02X}", rgb.0, rgb.1, rgb.2);
                if reserved.iter().any(|color| color == &hex) {
                    return Err("reserved_pixel");
                }
                lookup.get(&rgb).copied().unwrap_or(ground)
            };
            let tile = tiles.get(index).ok_or("bad_png")?;
            cells.push(ImportedCell {
                blocks_sight: blocks_sight(&tile.name),
                blocks_movement: tile.blocks_movement,
                blocks_projectile: tile.blocks_projectile,
                name: tile.name.clone(),
            });
        }
    }
    Ok(ImportedGrid {
        width,
        height,
        cells,
    })
}

fn check_new_size(width: u32, height: u32) -> Result<(), &'static str> {
    check_square(width, height)?;
    if !ALLOWED_SIZES.contains(&width) {
        return Err("size_not_allowed");
    }
    Ok(())
}

fn check_square(width: u32, height: u32) -> Result<(), &'static str> {
    if width != height {
        return Err("not_square");
    }
    Ok(())
}

fn prepare_png(tiles: &[TileDef], request: &SaveRequest) -> Result<Vec<u8>, &'static str> {
    let wall = resolve_border(tiles)?;
    let wall_rgb = parse_hex(&wall.color_key).ok_or("bad_border_color")?;
    let raw = decode_base64(&request.png_base64)?;
    if raw.len() > MAX_UPLOAD_BYTES {
        return Err("upload_too_large");
    }
    force_border(&raw, request.width, request.height, wall_rgb)
}

fn resolve_border(tiles: &[TileDef]) -> Result<&TileDef, &'static str> {
    if let Some(tile) = tiles.iter().find(|tile| tile.name == BORDER_WALL_NAME) {
        if tile.destructible || !tile.blocks_movement {
            return Err("border_tile_invalid");
        }
        return Ok(tile);
    }
    tiles
        .iter()
        .find(|tile| !tile.destructible && tile.blocks_movement)
        .ok_or("border_tile_missing")
}

fn force_border(
    png: &[u8],
    width: u32,
    height: u32,
    wall_rgb: (u8, u8, u8),
) -> Result<Vec<u8>, &'static str> {
    let image = image::load_from_memory(png).map_err(|_| "bad_png")?;
    let rgba = image.to_rgba8();
    let (found_w, found_h) = rgba.dimensions();
    if found_w != width || found_h != height {
        return Err("png_size_mismatch");
    }
    if width < 3 || height < 3 {
        return Err("map_too_small");
    }
    let wall = Rgba([wall_rgb.0, wall_rgb.1, wall_rgb.2, 255]);
    let mut out: RgbaImage = RgbaImage::from_fn(width, height, |x, y| *rgba.get_pixel(x, y));
    for x in 0..width {
        out.put_pixel(x, 0, wall);
        out.put_pixel(x, height - 1, wall);
    }
    for y in 0..height {
        out.put_pixel(0, y, wall);
        out.put_pixel(width - 1, y, wall);
    }
    let mut buf = Cursor::new(Vec::new());
    image::DynamicImage::ImageRgba8(out)
        .write_to(&mut buf, ImageFormat::Png)
        .map_err(|_| "png_encode_failed")?;
    Ok(buf.into_inner())
}

fn blocks_sight(name: &str) -> bool {
    matches!(name, "wall" | "tree" | "brick")
}

/// Maps legacy Chinese tile IDs to the current English names.
/// Unknown names are returned unchanged so new IDs stay stable.
pub fn canonicalize_tile_name(name: &str) -> String {
    match name {
        "\u{5899}" | "wall" => "wall".into(),
        "\u{7816}\u{5757}" | "brick" => "brick".into(),
        "\u{8349}" | "grass" => "grass".into(),
        "\u{6811}" | "tree" => "tree".into(),
        "\u{6c34}" | "water" => "water".into(),
        "\u{94c1}\u{77ff}" | "ironOre" => "ironOre".into(),
        "\u{6728}\u{7bb1}" | "woodCrate" => "woodCrate".into(),
        "\u{7a7a}\u{5730}" | "ground" => "ground".into(),
        other => other.to_string(),
    }
}

fn reserved_set() -> Vec<String> {
    RESERVED_COLORS
        .iter()
        .map(|color| color.to_uppercase())
        .collect()
}

fn parse_hex(key: &str) -> Option<(u8, u8, u8)> {
    let text = key.trim().trim_start_matches('#');
    if text.len() != 6 {
        return None;
    }
    Some((
        u8::from_str_radix(&text[0..2], 16).ok()?,
        u8::from_str_radix(&text[2..4], 16).ok()?,
        u8::from_str_radix(&text[4..6], 16).ok()?,
    ))
}

fn decode_base64(input: &str) -> Result<Vec<u8>, &'static str> {
    let trimmed = input.trim();
    let body = trimmed
        .find("base64,")
        .map(|index| &trimmed[index + "base64,".len()..])
        .unwrap_or(trimmed);
    base64::engine::general_purpose::STANDARD
        .decode(body.trim())
        .map_err(|_| "bad_base64")
}

fn sanitize_id(raw: &str) -> Result<String, &'static str> {
    let id: String = raw
        .chars()
        .map(|ch| {
            if ch.is_ascii_alphanumeric() || ch == '_' || ch == '-' {
                ch
            } else {
                '_'
            }
        })
        .collect();
    let id = id.trim_matches('_').to_string();
    if id.is_empty() {
        return Err("bad_id");
    }
    if id.len() > MAX_ID_LENGTH {
        return Err("id_too_long");
    }
    Ok(id)
}

fn display_name(name: Option<&str>, id: &str) -> String {
    match name.map(str::trim).filter(|name| !name.is_empty()) {
        Some(name) => name.chars().take(MAX_NAME_LENGTH).collect(),
        None => id.to_string(),
    }
}

fn catalog_path(root: &Path) -> PathBuf {
    root.join("config").join("maps.json")
}

fn maps_dir(root: &Path) -> PathBuf {
    root.join("maps")
}

fn read_catalog(root: &Path) -> Result<CatalogFile, &'static str> {
    let path = catalog_path(root);
    if !path.exists() {
        return Ok(CatalogFile { maps: Vec::new() });
    }
    let raw = fs::read_to_string(&path).map_err(|_| "bad_png")?;
    let stripped = strip_jsonc(&raw);
    serde_json::from_str(&stripped).map_err(|_| "bad_png")
}

fn write_catalog(root: &Path, catalog: &CatalogFile) -> Result<(), &'static str> {
    let path = catalog_path(root);
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).map_err(|_| "catalog_write_failed")?;
    }
    let maps = serde_json::to_string_pretty(&catalog.maps).map_err(|_| "catalog_write_failed")?;
    let body = format!(
        "{{\n  // catalog entries only; a PNG that is not listed here is not a map\n  \"maps\": {maps}\n}}\n"
    );
    fs::write(path, body).map_err(|_| "catalog_write_failed")
}

fn strip_jsonc(input: &str) -> String {
    let mut result = String::with_capacity(input.len());
    let mut chars = input.chars().peekable();
    let mut in_string = false;
    let mut escape = false;
    while let Some(ch) = chars.next() {
        if in_string {
            result.push(ch);
            if escape {
                escape = false;
            } else if ch == '\\' {
                escape = true;
            } else if ch == '"' {
                in_string = false;
            }
            continue;
        }
        if ch == '"' {
            in_string = true;
            result.push(ch);
            continue;
        }
        if ch == '/' && chars.peek() == Some(&'/') {
            chars.next();
            while chars.next().is_some_and(|next| next != '\n') {}
            continue;
        }
        if ch == '/' && chars.peek() == Some(&'*') {
            chars.next();
            loop {
                match chars.next() {
                    None => break,
                    Some('*') if chars.peek() == Some(&'/') => {
                        chars.next();
                        break;
                    }
                    _ => {}
                }
            }
            continue;
        }
        result.push(ch);
    }
    result
}

pub fn load_tile_file(path: &Path) -> Result<Vec<TileDef>, &'static str> {
    let raw = fs::read_to_string(path).map_err(|_| "bad_png")?;
    let value: serde_json::Value =
        serde_json::from_str(&strip_jsonc(&raw)).map_err(|_| "bad_png")?;
    let tiles = value.get("tiles").ok_or("bad_png")?;
    let mut loaded: Vec<TileDef> = serde_json::from_value(tiles.clone()).map_err(|_| "bad_png")?;
    for tile in &mut loaded {
        tile.name = canonicalize_tile_name(&tile.name);
    }
    Ok(loaded)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::{SystemTime, UNIX_EPOCH};

    fn scratch(name: &str) -> PathBuf {
        let nanos = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        let dir = std::env::temp_dir().join(format!("win-map-{name}-{nanos}"));
        fs::create_dir_all(&dir).unwrap();
        dir
    }

    fn tiles() -> Vec<TileDef> {
        vec![
            TileDef {
                color_key: "#000000".into(),
                name: "wall".into(),
                destructible: false,
                blocks_movement: true,
                blocks_projectile: true,
            },
            TileDef {
                color_key: "#808080".into(),
                name: "brick".into(),
                destructible: true,
                blocks_movement: true,
                blocks_projectile: true,
            },
            TileDef {
                color_key: "#ABFFB5".into(),
                name: "grass".into(),
                destructible: true,
                blocks_movement: true,
                blocks_projectile: true,
            },
            TileDef {
                color_key: "#2196F3".into(),
                name: "water".into(),
                destructible: false,
                blocks_movement: true,
                blocks_projectile: false,
            },
            TileDef {
                color_key: "#FFFFFF".into(),
                name: "ground".into(),
                destructible: false,
                blocks_movement: false,
                blocks_projectile: false,
            },
        ]
    }

    fn png(width: u32, paint: impl Fn(u32, u32, &mut RgbaImage)) -> String {
        let mut image = RgbaImage::from_pixel(width, width, Rgba([255, 255, 255, 255]));
        paint(width, width, &mut image);
        let mut buf = Cursor::new(Vec::new());
        image::DynamicImage::ImageRgba8(image)
            .write_to(&mut buf, ImageFormat::Png)
            .unwrap();
        base64::engine::general_purpose::STANDARD.encode(buf.into_inner())
    }

    fn request(width: u32, body: String) -> SaveRequest {
        SaveRequest {
            id: Some("yard".into()),
            name: Some("Yard".into()),
            width,
            height: width,
            png_base64: body,
            created_at: "2026-11-03T00:00:00Z".into(),
            stamp: "20261103_000000".into(),
        }
    }

    #[test]
    fn a_square_of_the_wrong_size_is_rejected_and_the_border_is_forced() {
        let root = scratch("save");
        let small = png(16, |_, _, _| {});
        assert_eq!(
            create_map(&root, &tiles(), request(16, small)),
            Err("size_not_allowed")
        );
        let mut wide = request(100, png(100, |_, _, _| {}));
        wide.height = 80;
        wide.png_base64 = png(100, |_, _, _| {});
        assert_eq!(create_map(&root, &tiles(), wide), Err("not_square"));
        let mut body = request(
            100,
            png(100, |_, _, image| {
                image.put_pixel(0, 0, Rgba([0xAB, 0xFF, 0xB5, 255]));
                image.put_pixel(50, 50, Rgba([0x80, 0x80, 0x80, 255]));
                image.put_pixel(10, 10, Rgba([0x21, 0x96, 0xF3, 255]));
            }),
        );
        body.id = Some("Hello Yard!".into());
        let saved = create_map(&root, &tiles(), body).unwrap();
        assert_eq!(saved.id, "Hello_Yard");
        let again = load_grid(&root, "Hello_Yard", &tiles()).unwrap();
        assert_eq!(again.cell(0, 0).unwrap().name, "wall");
        assert_eq!(again.cell(50, 50).unwrap().name, "brick");
        assert!(again.cell(50, 50).unwrap().blocks_sight);
        let water = again.cell(10, 10).unwrap();
        assert!(water.blocks_movement);
        assert!(!water.blocks_projectile);
        assert!(!water.blocks_sight);
        let reloaded = load_grid(&root, "Hello_Yard", &tiles()).unwrap();
        assert_eq!(reloaded, again);
        assert_eq!(list_maps(&root).unwrap().len(), 1);
        fs::write(maps_dir(&root).join("stray.png"), b"nope").unwrap();
        assert_eq!(list_maps(&root).unwrap().len(), 1);
    }

    #[test]
    fn an_in_match_edit_does_not_change_the_file_and_a_wall_hides_the_far_side() {
        let root = scratch("edit");
        let first = create_map(&root, &tiles(), request(100, png(100, |_, _, _| {}))).unwrap();
        let original = fs::read(maps_dir(&root).join(&first.filename)).unwrap();
        let next = request(
            100,
            png(100, |_, _, image| {
                image.put_pixel(40, 40, Rgba([0x80, 0x80, 0x80, 255]));
            }),
        );
        assert_eq!(
            update_map(&root, &tiles(), &first.id, next.clone(), true).unwrap_err(),
            "in_match"
        );
        assert_eq!(
            fs::read(maps_dir(&root).join(&first.filename)).unwrap(),
            original
        );
        update_map(&root, &tiles(), &first.id, next, false).unwrap();
        let grid = load_grid(&root, &first.id, &tiles()).unwrap();
        assert_eq!(grid.cell(40, 40).unwrap().name, "brick");
        let profile = crate::vision::vision_profile(0);
        let hidden = crate::vision::can_see_point(38.5, 40.5, 0.0, profile, 42.5, 40.5, &|x, y| {
            grid.blocks_sight(x, y)
        });
        assert!(!hidden);
        let open = crate::vision::can_see_point(38.5, 20.5, 0.0, profile, 42.5, 20.5, &|x, y| {
            grid.blocks_sight(x, y)
        });
        assert!(open);
        let resized = request(300, png(300, |_, _, _| {}));
        assert_eq!(
            update_map(&root, &tiles(), &first.id, resized, false).unwrap_err(),
            "size_locked"
        );
        assert_eq!(
            delete_map(&root, &first.id, false, true).unwrap_err(),
            "in_match_or_self_play"
        );
        assert!(maps_dir(&root).join(&first.filename).exists());
        delete_map(&root, &first.id, false, false).unwrap();
        assert!(list_maps(&root).unwrap().is_empty());
        assert!(!maps_dir(&root).join(&first.filename).exists());
    }

    #[test]
    fn reserved_and_duplicate_colors_follow_the_loader() {
        let mut bad = tiles();
        bad[1].color_key = "#FF0000".into();
        let bytes = {
            let image = RgbaImage::from_pixel(4, 4, Rgba([255, 255, 255, 255]));
            let mut buf = Cursor::new(Vec::new());
            image::DynamicImage::ImageRgba8(image)
                .write_to(&mut buf, ImageFormat::Png)
                .unwrap();
            buf.into_inner()
        };
        assert_eq!(decode_grid(&bytes, &bad).unwrap_err(), "reserved_color");
        let mut marked = tiles();
        marked.push(TileDef {
            color_key: "#112233".into(),
            name: "first".into(),
            destructible: false,
            blocks_movement: false,
            blocks_projectile: false,
        });
        marked.push(TileDef {
            color_key: "#112233".into(),
            name: "second".into(),
            destructible: true,
            blocks_movement: true,
            blocks_projectile: true,
        });
        let mut image = RgbaImage::from_pixel(4, 4, Rgba([255, 255, 255, 255]));
        image.put_pixel(1, 1, Rgba([0x11, 0x22, 0x33, 255]));
        image.put_pixel(2, 2, Rgba([0x01, 0x02, 0x03, 255]));
        image.put_pixel(3, 3, Rgba([0xFF, 0xFF, 0xFF, 0]));
        let mut buf = Cursor::new(Vec::new());
        image::DynamicImage::ImageRgba8(image)
            .write_to(&mut buf, ImageFormat::Png)
            .unwrap();
        let grid = decode_grid(&buf.into_inner(), &marked).unwrap();
        assert_eq!(grid.cell(1, 1).unwrap().name, "first");
        assert_eq!(grid.cell(2, 2).unwrap().name, GROUND_NAME);
        assert_eq!(grid.cell(3, 3).unwrap().name, GROUND_NAME);
        let mut hot = RgbaImage::from_pixel(4, 4, Rgba([255, 255, 255, 255]));
        hot.put_pixel(1, 1, Rgba([255, 0, 0, 255]));
        let mut buf = Cursor::new(Vec::new());
        image::DynamicImage::ImageRgba8(hot)
            .write_to(&mut buf, ImageFormat::Png)
            .unwrap();
        assert_eq!(
            decode_grid(&buf.into_inner(), &tiles()).unwrap_err(),
            "reserved_pixel"
        );
    }

    #[test]
    fn the_published_color_file_has_no_reserved_tile_key() {
        let path = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../assets/config/colors.json");
        let loaded = load_tile_file(&path).unwrap();
        assert!(loaded.iter().any(|tile| tile.name == BORDER_WALL_NAME
            && !tile.destructible
            && tile.blocks_movement));
        assert!(decode_grid(
            &{
                let image = RgbaImage::from_pixel(4, 4, Rgba([255, 255, 255, 255]));
                let mut buf = Cursor::new(Vec::new());
                image::DynamicImage::ImageRgba8(image)
                    .write_to(&mut buf, ImageFormat::Png)
                    .unwrap();
                buf.into_inner()
            },
            &loaded,
        )
        .is_ok());
    }
}
