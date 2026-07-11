use std::collections::HashMap;
use std::fs;
use std::path::Path;
use std::time::Instant;

use image::GenericImageView;
use serde::de::DeserializeOwned;

use crate::models::{ColorDef, ColorsConfig, PlayerColors};
use crate::settings::MapLoadSettings;

#[derive(Debug)]
pub struct LoadedMap {
    pub width: u32,
    pub height: u32,
    pub colors: Vec<ColorDef>,
    pub static_grid: Vec<u8>,
    pub collision_grid: Vec<bool>,
}

#[derive(Debug, Clone)]
pub struct LoadedColors {
    pub config: ColorsConfig,
    pub tiles: Vec<ColorDef>,
}

fn parse_hex_color(key: &str) -> Option<(u8, u8, u8)> {
    let s = key.trim_start_matches('#');
    if s.len() != 6 {
        return None;
    }
    let r = u8::from_str_radix(&s[0..2], 16).ok()?;
    let g = u8::from_str_radix(&s[2..4], 16).ok()?;
    let b = u8::from_str_radix(&s[4..6], 16).ok()?;
    Some((r, g, b))
}

/// Strip `//` line comments and `/* */` block comments (JSONC) outside of strings.
pub fn strip_jsonc_comments(input: &str) -> String {
    let mut result = String::with_capacity(input.len());
    let mut chars = input.chars().peekable();
    let mut in_string = false;
    let mut escape = false;

    while let Some(c) = chars.next() {
        if in_string {
            result.push(c);
            if escape {
                escape = false;
            } else if c == '\\' {
                escape = true;
            } else if c == '"' {
                in_string = false;
            }
            continue;
        }

        if c == '"' {
            in_string = true;
            result.push(c);
            continue;
        }

        if c == '/' {
            if chars.peek() == Some(&'/') {
                chars.next();
                while chars.next().is_some_and(|ch| ch != '\n') {}
                continue;
            }
            if chars.peek() == Some(&'*') {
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
        }

        result.push(c);
    }
    result
}

pub fn read_json_file(path: &Path) -> Result<String, String> {
    let raw = fs::read_to_string(path).map_err(|e| e.to_string())?;
    Ok(strip_jsonc_comments(&raw))
}

pub fn load_json<T: DeserializeOwned>(path: &Path) -> Result<T, String> {
    let stripped = read_json_file(path)?;
    serde_json::from_str(&stripped).map_err(|e| e.to_string())
}

pub fn load_colors_config(path: &Path) -> Result<LoadedColors, String> {
    let stripped = read_json_file(path)?;
    let config: ColorsConfig = if stripped.trim_start().starts_with('[') {
        let tiles: Vec<ColorDef> = serde_json::from_str(&stripped).map_err(|e| e.to_string())?;
        ColorsConfig {
            players: PlayerColors::default(),
            tiles,
        }
    } else {
        serde_json::from_str(&stripped).map_err(|e| e.to_string())?
    };
    Ok(LoadedColors {
        tiles: config.tiles.clone(),
        config,
    })
}

pub fn load_colors(path: &Path) -> Result<Vec<ColorDef>, String> {
    load_colors_config(path).map(|loaded| loaded.tiles)
}

pub fn load_shop(path: &Path) -> Result<crate::models::ShopCatalog, String> {
    load_json(path)
}

fn ground_color_index(colors: &[ColorDef], ground_tile_name: &str) -> usize {
    colors
        .iter()
        .position(|c| c.name == ground_tile_name)
        .unwrap_or(0)
}

pub fn load_map(
    map_path: &Path,
    colors_path: &Path,
    map_settings: &MapLoadSettings,
) -> Result<LoadedMap, String> {
    let start = Instant::now();
    let colors = load_colors(colors_path)?;
    let reserved: Vec<String> = map_settings
        .reserved_colors
        .iter()
        .map(|c| c.to_uppercase())
        .collect();
    for c in &colors {
        let key = c.color_key.to_uppercase();
        if reserved.contains(&key) {
            return Err(format!(
                "Reserved color {} in colors.json (name={})",
                c.color_key, c.name
            ));
        }
    }
    let color_lookup: HashMap<(u8, u8, u8), usize> = colors
        .iter()
        .enumerate()
        .filter_map(|(i, c)| parse_hex_color(&c.color_key).map(|rgb| (rgb, i)))
        .fold(HashMap::new(), |mut map, (rgb, i)| {
            // First definition wins — e.g. 墙 #000000 before 空地 #000000 for opaque black.
            map.entry(rgb).or_insert(i);
            map
        });

    let img = image::open(map_path).map_err(|e| e.to_string())?;
    let (width, height) = img.dimensions();
    let rgba = img.to_rgba8();

    let mut static_grid = Vec::with_capacity((width * height) as usize);
    let mut collision_grid = Vec::with_capacity((width * height) as usize);
    let ground_idx = ground_color_index(&colors, &map_settings.ground_tile_name);

    for y in 0..height {
        for x in 0..width {
            let pixel = rgba.get_pixel(x, y);
            let alpha = pixel[3];
            let idx = if alpha < map_settings.alpha_ground_threshold {
                ground_idx
            } else {
                let rgb = (pixel[0], pixel[1], pixel[2]);
                let hex = format!("#{:02X}{:02X}{:02X}", rgb.0, rgb.1, rgb.2);
                if reserved.contains(&hex) {
                    return Err(format!(
                        "Reserved color {} at map pixel ({}, {})",
                        hex, x, y
                    ));
                }
                color_lookup.get(&rgb).copied().unwrap_or(ground_idx)
            };
            let def = &colors[idx];
            static_grid.push(idx as u8);
            collision_grid.push(def.blocks_movement);
        }
    }

    let elapsed = start.elapsed();
    tracing::info!(
        "Loaded map {}x{} in {:?} ({} tiles)",
        width,
        height,
        elapsed,
        width * height
    );

    Ok(LoadedMap {
        width,
        height,
        colors,
        static_grid,
        collision_grid,
    })
}
