use std::collections::{HashMap, HashSet};
use std::sync::Arc;

use crate::map::MapState;
use crate::models::ColorDef;
use crate::room::systems::economy::ground_color_index;

/// Sparse per-room map mutations layered on shared static map data.
pub struct RoomMapGrid {
    width: u32,
    height: u32,
    static_grid: Arc<Vec<u8>>,
    base_collision: Arc<Vec<bool>>,
    colors: Arc<Vec<ColorDef>>,
    ground_idx: u8,
    destroyed: HashSet<u32>,
    cell_hp: HashMap<u32, i32>,
    /// 运行时放置的地块（资源再生等）；优先于 destroyed/static
    overlays: HashMap<u32, u8>,
}

impl RoomMapGrid {
    pub fn new(map: &MapState) -> Self {
        let ground_idx = ground_color_index(map.colors.as_ref(), &map.ground_tile_name) as u8;
        Self {
            width: map.info.width,
            height: map.info.height,
            static_grid: map.static_grid.clone(),
            base_collision: map.collision_grid.clone(),
            colors: map.colors.clone(),
            ground_idx,
            destroyed: HashSet::new(),
            cell_hp: HashMap::new(),
            overlays: HashMap::new(),
        }
    }

    #[inline]
    pub fn idx(&self, x: u32, y: u32) -> u32 {
        y * self.width + x
    }

    pub fn in_bounds(&self, x: u32, y: u32) -> bool {
        x < self.width && y < self.height
    }

    pub fn width(&self) -> u32 {
        self.width
    }

    pub fn height(&self) -> u32 {
        self.height
    }

    pub fn blocks_movement(&self, x: u32, y: u32) -> bool {
        if !self.in_bounds(x, y) {
            return true;
        }
        let i = self.idx(x, y);
        if let Some(&overlay) = self.overlays.get(&i) {
            return self.colors.get(overlay as usize).map(|d| d.blocks_movement).unwrap_or(false);
        }
        if self.destroyed.contains(&i) {
            return false;
        }
        self.base_collision[i as usize]
    }

    pub fn type_idx_at(&self, x: u32, y: u32) -> u8 {
        let i = self.idx(x, y);
        if let Some(&overlay) = self.overlays.get(&i) {
            return overlay;
        }
        if self.destroyed.contains(&i) {
            self.ground_idx
        } else {
            self.static_grid[i as usize]
        }
    }

    pub fn color_def_at(&self, x: u32, y: u32) -> &ColorDef {
        &self.colors[self.type_idx_at(x, y) as usize]
    }

    /// 击毁后 type_idx 会变成空地；取静态格定义（含 colorKey / drop）仍有效
    pub fn static_color_def_at(&self, x: u32, y: u32) -> Option<&ColorDef> {
        if !self.in_bounds(x, y) {
            return None;
        }
        let i = self.idx(x, y) as usize;
        let static_idx = self.static_grid[i] as usize;
        self.colors.get(static_idx)
    }

    /// 不可摧毁且挡移动（边界墙等）；可摧毁物不算硬遮挡
    pub fn is_hard_blocked(&self, x: u32, y: u32) -> bool {
        if !self.in_bounds(x, y) {
            return true;
        }
        let i = self.idx(x, y);
        if self.overlays.contains_key(&i) {
            let def = self.color_def_at(x, y);
            return def.blocks_movement && !def.destructible;
        }
        if self.destroyed.contains(&i) {
            return false;
        }
        let def = &self.colors[self.static_grid[i as usize] as usize];
        def.blocks_movement && !def.destructible
    }

    pub fn is_placeable_ground(&self, x: u32, y: u32) -> bool {
        if !self.in_bounds(x, y) {
            return false;
        }
        if x == 0 || y == 0 || x + 1 >= self.width || y + 1 >= self.height {
            return false;
        }
        let def = self.color_def_at(x, y);
        !def.blocks_movement && !def.destructible
    }

    pub fn cell_hp_at(&self, x: u32, y: u32) -> i32 {
        let i = self.idx(x, y);
        if let Some(&hp) = self.cell_hp.get(&i) {
            return hp;
        }
        let def = self.color_def_at(x, y);
        if def.destructible {
            def.max_hp as i32
        } else {
            0
        }
    }

    pub fn mark_destroyed(&mut self, x: u32, y: u32) {
        let i = self.idx(x, y);
        self.destroyed.insert(i);
        self.cell_hp.remove(&i);
        self.overlays.remove(&i);
    }

    /// 在空地/已毁格上放置运行时地块（资源再生）
    pub fn place_overlay_tile(&mut self, x: u32, y: u32, type_idx: u8) -> bool {
        if !self.in_bounds(x, y) {
            return false;
        }
        if x == 0 || y == 0 || x + 1 >= self.width || y + 1 >= self.height {
            return false;
        }
        let i = self.idx(x, y);
        self.destroyed.remove(&i);
        self.overlays.insert(i, type_idx);
        self.cell_hp.remove(&i);
        true
    }

    pub fn is_empty_ground(&self, x: u32, y: u32) -> bool {
        self.is_placeable_ground(x, y)
    }

    pub fn blocks_projectile(&self, x: u32, y: u32) -> bool {
        if !self.in_bounds(x, y) {
            return true;
        }
        let def = self.color_def_at(x, y);
        def.blocks_projectile
    }

    pub fn find_color_index_by_name(&self, name: &str) -> Option<u8> {
        self.colors
            .iter()
            .position(|c| c.name == name)
            .map(|i| i as u8)
    }

    /// 可再生物资格：可破坏且有掉落（用于经济缺口统计）
    pub fn is_resource_tile_at(&self, x: u32, y: u32) -> bool {
        if !self.in_bounds(x, y) {
            return false;
        }
        let def = self.color_def_at(x, y);
        def.destructible && def.drop_type != "none" && def.drop_amount > 0
    }

    /// 全图当前资源格数（开局基线 / 缺口统计用）
    pub fn count_resource_tiles(&self) -> u32 {
        let mut n = 0u32;
        for y in 0..self.height {
            for x in 0..self.width {
                if self.is_resource_tile_at(x, y) {
                    n += 1;
                }
            }
        }
        n
    }

    /// 强制清为地面（商店坐落用）；边界墙不清理
    pub fn clear_to_ground(&mut self, x: u32, y: u32) {
        if !self.in_bounds(x, y) {
            return;
        }
        if x == 0 || y == 0 || x + 1 >= self.width || y + 1 >= self.height {
            return;
        }
        self.mark_destroyed(x, y);
    }

    /// Apply damage to a destructible tile. Returns drop info when destroyed.
    pub fn damage_cell(&mut self, x: u32, y: u32, amount: i32) -> Option<(String, u32)> {
        if !self.in_bounds(x, y) {
            return None;
        }
        let i = self.idx(x, y);
        // overlay 优先
        if let Some(&ov) = self.overlays.get(&i) {
            let def = &self.colors[ov as usize];
            if !def.destructible {
                return None;
            }
            let drop_type = def.drop_type.clone();
            let drop_amount = def.drop_amount;
            let hp = self.cell_hp_at(x, y) - amount;
            if hp > 0 {
                self.cell_hp.insert(i, hp);
                return None;
            }
            self.mark_destroyed(x, y);
            return Some((drop_type, drop_amount));
        }
        if self.destroyed.contains(&i) {
            return None;
        }
        let static_idx = self.static_grid[i as usize] as usize;
        let def = &self.colors[static_idx];
        if !def.destructible {
            return None;
        }
        let drop_type = def.drop_type.clone();
        let drop_amount = def.drop_amount;
        let hp = self.cell_hp_at(x, y) - amount;
        if hp > 0 {
            self.cell_hp.insert(i, hp);
            return None;
        }
        self.mark_destroyed(x, y);
        Some((drop_type, drop_amount))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::map::loader::{load_colors_config, load_map};
    use crate::map::MapState;
    use crate::models::{ColorsConfig, MapInfo};
    use crate::settings::MapLoadSettings;
    use std::path::PathBuf;
    use std::sync::Arc;

    fn assets() -> PathBuf {
        PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../assets")
    }

    #[test]
    fn colors_crate_has_gold_drop() {
        let loaded = load_colors_config(&assets().join("config/colors.json")).unwrap();
        let crate_def = loaded.tiles.iter().find(|t| t.name == "木箱").expect("木箱");
        assert_eq!(crate_def.drop_type, "gold");
        assert!(crate_def.drop_amount > 0);
    }

    #[test]
    fn damage_first_destructible_yields_configured_drop() {
        let assets = assets();
        let map_path = assets.join("maps/map_20260711_024525.png");
        let colors_path = assets.join("config/colors.json");
        let settings = MapLoadSettings::default();
        let loaded = load_map(&map_path, &colors_path, &settings).expect("load map");

        let mut found: Option<(u32, u32, String, u32)> = None;
        for y in 0..loaded.height {
            for x in 0..loaded.width {
                let i = (y * loaded.width + x) as usize;
                let def = &loaded.colors[loaded.static_grid[i] as usize];
                if def.destructible && def.drop_type != "none" && def.drop_amount > 0 {
                    found = Some((x, y, def.drop_type.clone(), def.drop_amount));
                    break;
                }
            }
            if found.is_some() {
                break;
            }
        }
        let Some((x, y, expect_type, expect_amt)) = found else {
            eprintln!("NO_DESTRUCTIBLE_WITH_DROP_ON_MAP");
            return;
        };

        let map = MapState {
            info: MapInfo {
                width: loaded.width,
                height: loaded.height,
                tile_count: 0,
                map_url: String::new(),
                map_id: None,
                error: None,
            },
            colors: Arc::new(loaded.colors.clone()),
            colors_config: Arc::new(ColorsConfig {
                players: Default::default(),
                tiles: loaded.colors.clone(),
            }),
            static_grid: Arc::new(loaded.static_grid),
            collision_grid: Arc::new(loaded.collision_grid),
            map_loaded: true,
            ground_tile_name: "空地".into(),
        };
        let mut grid = RoomMapGrid::new(&map);
        let drop = grid.damage_cell(x, y, 999).expect("drop");
        eprintln!("HIT {},{} -> {:?}", x, y, drop);
        assert_eq!(drop.0, expect_type);
        assert_eq!(drop.1, expect_amt);
    }
}
