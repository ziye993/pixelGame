//! 地图目录（maps.json）读写与保存校验。

use std::fs;
use std::io::Cursor;
use std::path::{Path, PathBuf};

use base64::Engine;
use image::{ImageBuffer, ImageFormat, Rgba, RgbaImage};
use serde::Serialize;

use crate::models::{
    ColorDef, CreateMapRequest, CreateMapResponse, MapCatalogEntry, MapListItem, MapListResponse,
    MapsCatalogFile,
};
use crate::settings::MapsCatalogSettings;

fn parse_hex_rgb(key: &str) -> Option<(u8, u8, u8)> {
    let s = key.trim_start_matches('#');
    if s.len() != 6 {
        return None;
    }
    let r = u8::from_str_radix(&s[0..2], 16).ok()?;
    let g = u8::from_str_radix(&s[2..4], 16).ok()?;
    let b = u8::from_str_radix(&s[4..6], 16).ok()?;
    Some((r, g, b))
}

pub fn catalog_path(assets_root: &Path, settings: &MapsCatalogSettings) -> PathBuf {
    assets_root.join(&settings.catalog_path)
}

pub fn maps_dir(assets_root: &Path, settings: &MapsCatalogSettings) -> PathBuf {
    assets_root.join(&settings.maps_dir)
}

pub fn load_catalog(path: &Path) -> Result<MapsCatalogFile, String> {
    if !path.exists() {
        return Ok(MapsCatalogFile { maps: Vec::new() });
    }
    crate::map::loader::load_json(path)
}

pub fn find_entry<'a>(catalog: &'a MapsCatalogFile, map_id: &str) -> Option<&'a MapCatalogEntry> {
    catalog.maps.iter().find(|m| m.id == map_id)
}

pub fn to_list_item(entry: &MapCatalogEntry) -> MapListItem {
    let url = format!("/assets/maps/{}", entry.filename);
    MapListItem {
        id: entry.id.clone(),
        name: entry.name.clone(),
        width: entry.width,
        height: entry.height,
        filename: entry.filename.clone(),
        created_at: entry.created_at.clone(),
        thumbnail_url: url.clone(),
        map_url: url,
    }
}

pub fn list_maps(assets_root: &Path, settings: &MapsCatalogSettings) -> Result<MapListResponse, String> {
    let catalog = load_catalog(&catalog_path(assets_root, settings))?;
    Ok(MapListResponse {
        maps: catalog.maps.iter().map(to_list_item).collect(),
    })
}

/// 边界墙：按配置名称查找；须不可破坏且挡移动。
pub fn resolve_border_wall<'a>(
    tiles: &'a [ColorDef],
    border_name: &str,
) -> Result<&'a ColorDef, String> {
    let by_name = tiles.iter().find(|t| t.name == border_name);
    if let Some(t) = by_name {
        if t.destructible || !t.blocks_movement {
            return Err(format!(
                "边界墙 tile「{}」须 destructible=false 且 blocksMovement=true",
                border_name
            ));
        }
        return Ok(t);
    }
    tiles
        .iter()
        .find(|t| !t.destructible && t.blocks_movement)
        .ok_or_else(|| {
            format!(
                "colors.json 中找不到边界墙「{}」，且无可用的不可破坏挡移动 tile",
                border_name
            )
        })
}

fn sanitize_id(raw: &str, max_len: usize) -> Result<String, String> {
    let s: String = raw
        .chars()
        .map(|c| {
            if c.is_ascii_alphanumeric() || c == '_' || c == '-' {
                c
            } else {
                '_'
            }
        })
        .collect();
    let s = s.trim_matches('_').to_string();
    if s.is_empty() {
        return Err("地图 id 无效".to_string());
    }
    if s.len() > max_len {
        return Err(format!("地图 id 过长（最多 {}）", max_len));
    }
    Ok(s)
}

fn decode_png_base64(input: &str) -> Result<Vec<u8>, String> {
    let trimmed = input.trim();
    let b64 = if let Some(idx) = trimmed.find("base64,") {
        &trimmed[idx + "base64,".len()..]
    } else {
        trimmed
    };
    base64::engine::general_purpose::STANDARD
        .decode(b64.trim())
        .map_err(|e| format!("pngBase64 解码失败: {}", e))
}

/// 强制最外一圈为边界墙颜色；返回修正后的 PNG 字节。
fn enforce_border_and_encode(
    png_bytes: &[u8],
    width: u32,
    height: u32,
    wall_rgb: (u8, u8, u8),
) -> Result<Vec<u8>, String> {
    let img = image::load_from_memory(png_bytes).map_err(|e| format!("PNG 解析失败: {}", e))?;
    let rgba = img.to_rgba8();
    let (w, h) = rgba.dimensions();
    if w != width || h != height {
        return Err(format!(
            "PNG 尺寸 {}x{} 与声明 {}x{} 不一致",
            w, h, width, height
        ));
    }
    if width < 3 || height < 3 {
        return Err("地图边长至少为 3".to_string());
    }

    let mut out: RgbaImage = ImageBuffer::from_fn(width, height, |x, y| {
        let p = rgba.get_pixel(x, y);
        *p
    });

    let wall = Rgba([wall_rgb.0, wall_rgb.1, wall_rgb.2, 255]);
    for x in 0..width {
        out.put_pixel(x, 0, wall);
        out.put_pixel(x, height - 1, wall);
    }
    for y in 0..height {
        out.put_pixel(0, y, wall);
        out.put_pixel(width - 1, y, wall);
    }

    let mut buf = Cursor::new(Vec::new());
    out.write_to(&mut buf, ImageFormat::Png)
        .map_err(|e| format!("PNG 编码失败: {}", e))?;
    Ok(buf.into_inner())
}

fn write_catalog_jsonc(path: &Path, catalog: &MapsCatalogFile) -> Result<(), String> {
    #[derive(Serialize)]
    struct CatalogOut<'a> {
        maps: &'a [MapCatalogEntry],
    }
    let body = serde_json::to_string_pretty(&CatalogOut {
        maps: &catalog.maps,
    })
    .map_err(|e| e.to_string())?;
    // 去掉最外层，改写成带注释的 JSONC
    let maps_json = serde_json::to_string_pretty(&catalog.maps).map_err(|e| e.to_string())?;
    let _ = body;
    let content = format!(
        r#"{{
  // 已发布地图目录；编辑器保存后追加；服务端 GET/POST /api/maps 读写本文件
  // 列表严格只显示此处条目（不含磁盘上未登记的 PNG）
  "maps": {maps}
}}
"#,
        maps = maps_json
    );
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).map_err(|e| e.to_string())?;
    }
    fs::write(path, content).map_err(|e| e.to_string())
}

pub fn create_map(
    assets_root: &Path,
    settings: &MapsCatalogSettings,
    tiles: &[ColorDef],
    req: CreateMapRequest,
) -> Result<CreateMapResponse, String> {
    if req.width != req.height {
        return Err("地图须为正方形".to_string());
    }
    if !settings.allowed_sizes.contains(&req.width) {
        return Err(format!(
            "不支持的尺寸 {}；允许: {:?}",
            req.width, settings.allowed_sizes
        ));
    }

    let wall = resolve_border_wall(tiles, &settings.border_wall_tile_name)?;
    let wall_rgb = parse_hex_rgb(&wall.color_key)
        .ok_or_else(|| format!("边界墙 colorKey 无效: {}", wall.color_key))?;

    let png_raw = decode_png_base64(&req.png_base64)?;
    if png_raw.len() > settings.max_upload_bytes {
        return Err(format!(
            "上传过大（{} > {}）",
            png_raw.len(),
            settings.max_upload_bytes
        ));
    }

    let png_fixed = enforce_border_and_encode(&png_raw, req.width, req.height, wall_rgb)?;

    let created_at = chrono::Utc::now().format("%Y-%m-%dT%H:%M:%SZ").to_string();
    let stamp = chrono::Utc::now().format("%Y%m%d_%H%M%S").to_string();

    let id = match req.id.as_deref().map(str::trim).filter(|s| !s.is_empty()) {
        Some(raw) => sanitize_id(raw, settings.max_id_length)?,
        None => {
            let prefix = &settings.auto_id_prefix;
            sanitize_id(&format!("{}{}", prefix, stamp), settings.max_id_length)?
        }
    };

    let name = match req.name.as_deref().map(str::trim).filter(|s| !s.is_empty()) {
        Some(n) => {
            let n = n.chars().take(settings.max_name_length).collect::<String>();
            if n.is_empty() {
                id.clone()
            } else {
                n
            }
        }
        None => id.clone(),
    };

    let filename = format!("{}.png", id);
    let catalog_file = catalog_path(assets_root, settings);
    let mut catalog = load_catalog(&catalog_file)?;
    if catalog.maps.iter().any(|m| m.id == id) {
        return Err(format!("地图 id 已存在: {}", id));
    }

    let dir = maps_dir(assets_root, settings);
    fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    let file_path = dir.join(&filename);
    if file_path.exists() {
        return Err(format!("地图文件已存在: {}", filename));
    }
    fs::write(&file_path, &png_fixed).map_err(|e| format!("写入 PNG 失败: {}", e))?;

    let entry = MapCatalogEntry {
        id: id.clone(),
        name,
        width: req.width,
        height: req.height,
        filename: filename.clone(),
        created_at,
    };
    catalog.maps.push(entry.clone());
    if let Err(e) = write_catalog_jsonc(&catalog_file, &catalog) {
        let _ = fs::remove_file(&file_path);
        return Err(format!("更新 maps.json 失败: {}", e));
    }

    tracing::info!("Saved map {} -> {}", id, file_path.display());
    Ok(CreateMapResponse {
        ok: true,
        map: to_list_item(&entry),
    })
}

/// 覆盖保存已有地图（尺寸须与目录条目一致）
pub fn update_map(
    assets_root: &Path,
    settings: &MapsCatalogSettings,
    tiles: &[ColorDef],
    map_id: &str,
    req: CreateMapRequest,
) -> Result<CreateMapResponse, String> {
    let id = sanitize_id(map_id, settings.max_id_length)?;
    let catalog_file = catalog_path(assets_root, settings);
    let mut catalog = load_catalog(&catalog_file)?;
    let Some(idx) = catalog.maps.iter().position(|m| m.id == id) else {
        return Err(format!("地图不存在: {}", id));
    };

    let entry = &catalog.maps[idx];
    if req.width != entry.width || req.height != entry.height {
        return Err(format!(
            "二次编辑不可改尺寸（原图 {}×{}）",
            entry.width, entry.height
        ));
    }
    if req.width != req.height {
        return Err("地图须为正方形".to_string());
    }

    let wall = resolve_border_wall(tiles, &settings.border_wall_tile_name)?;
    let wall_rgb = parse_hex_rgb(&wall.color_key)
        .ok_or_else(|| format!("边界墙 colorKey 无效: {}", wall.color_key))?;

    let png_raw = decode_png_base64(&req.png_base64)?;
    if png_raw.len() > settings.max_upload_bytes {
        return Err(format!(
            "上传过大（{} > {}）",
            png_raw.len(),
            settings.max_upload_bytes
        ));
    }

    let png_fixed = enforce_border_and_encode(&png_raw, req.width, req.height, wall_rgb)?;

    let name = match req.name.as_deref().map(str::trim).filter(|s| !s.is_empty()) {
        Some(n) => {
            let n = n.chars().take(settings.max_name_length).collect::<String>();
            if n.is_empty() {
                id.clone()
            } else {
                n
            }
        }
        None => catalog.maps[idx].name.clone(),
    };

    let filename = catalog.maps[idx].filename.clone();
    let dir = maps_dir(assets_root, settings);
    fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    let file_path = dir.join(&filename);
    fs::write(&file_path, &png_fixed).map_err(|e| format!("写入 PNG 失败: {}", e))?;

    catalog.maps[idx].name = name;
    catalog.maps[idx].width = req.width;
    catalog.maps[idx].height = req.height;
    write_catalog_jsonc(&catalog_file, &catalog)
        .map_err(|e| format!("更新 maps.json 失败: {}", e))?;

    tracing::info!("Updated map {} -> {}", id, file_path.display());
    Ok(CreateMapResponse {
        ok: true,
        map: to_list_item(&catalog.maps[idx]),
    })
}
