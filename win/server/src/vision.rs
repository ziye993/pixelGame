//! Fog rules copied from `server/src/room/systems/vision.rs`.
//! Weapon range and camera zoom are not inputs.
//! Shop same-space stays in the caller.

pub const BASE_ANGLE_DEG: f32 = 120.0;
pub const BASE_RANGE: f32 = 30.0;
pub const NEAR_CLEAR: f32 = 1.0;

#[derive(Clone, Copy, Debug)]
pub struct VisionProfile {
    pub angle_deg: f32,
    pub range: f32,
}

pub fn vision_profile(head_level: u8) -> VisionProfile {
    match head_level {
        1 | 2 => VisionProfile {
            angle_deg: BASE_ANGLE_DEG * 0.95,
            range: BASE_RANGE + 3.0,
        },
        3 => VisionProfile {
            angle_deg: BASE_ANGLE_DEG * 0.70,
            range: BASE_RANGE,
        },
        _ => VisionProfile {
            angle_deg: BASE_ANGLE_DEG,
            range: BASE_RANGE,
        },
    }
}

/// `visible_cell_indices` scans `ceil(range) + 1` cells past the viewer.
/// That extra cell is the query buffer. Exact visibility is still `can_see_point`.
pub fn query_buffer_cells(range: f32) -> i32 {
    range.ceil() as i32 + 1
}

pub fn tile_blocks_sight(name: &str) -> bool {
    let canonical = crate::map_import::canonicalize_tile_name(name);
    matches!(canonical.as_str(), "wall" | "tree" | "brick")
}

pub fn blocks_sight_cell(tile_name: &str, shop_shell: bool) -> bool {
    shop_shell || tile_blocks_sight(tile_name)
}

pub fn can_see_point(
    origin_x: f32,
    origin_y: f32,
    aim_rad: f32,
    profile: VisionProfile,
    target_x: f32,
    target_y: f32,
    blocks_sight: &dyn Fn(i32, i32) -> bool,
) -> bool {
    let dx = target_x - origin_x;
    let dy = target_y - origin_y;
    if cell_within_near_clear(
        origin_x,
        origin_y,
        target_x.floor() as i32,
        target_y.floor() as i32,
    ) {
        return true;
    }
    let dist_sq = dx * dx + dy * dy;
    let reach = profile.range + 1.0e-3;
    if dist_sq > reach * reach {
        return false;
    }
    if dist_sq > 1.0e-8 {
        let mut delta = dy.atan2(dx) - aim_rad;
        let pi = std::f32::consts::PI;
        while delta > pi {
            delta -= pi * 2.0;
        }
        while delta < -pi {
            delta += pi * 2.0;
        }
        let half = profile.angle_deg * 0.5 * pi / 180.0;
        if delta.abs() > half + 1.0e-4 {
            return false;
        }
    }
    ray_reaches(origin_x, origin_y, target_x, target_y, blocks_sight)
}

pub fn visible_cell_indices(
    origin_x: f32,
    origin_y: f32,
    aim_rad: f32,
    profile: VisionProfile,
    map_w: u32,
    map_h: u32,
    blocks_sight: &dyn Fn(i32, i32) -> bool,
) -> Vec<u32> {
    if map_w == 0 || map_h == 0 {
        return Vec::new();
    }
    let reach = query_buffer_cells(profile.range);
    let cx = origin_x.floor() as i32;
    let cy = origin_y.floor() as i32;
    let x0 = (cx - reach).max(0);
    let y0 = (cy - reach).max(0);
    let x1 = (cx + reach).min(map_w as i32 - 1);
    let y1 = (cy + reach).min(map_h as i32 - 1);
    let mut out = Vec::new();
    for y in y0..=y1 {
        for x in x0..=x1 {
            let px = x as f32 + 0.5;
            let py = y as f32 + 0.5;
            if cell_within_near_clear(origin_x, origin_y, x, y)
                || can_see_point(origin_x, origin_y, aim_rad, profile, px, py, blocks_sight)
            {
                out.push(y as u32 * map_w + x as u32);
            }
        }
    }
    out
}

fn within_near_clear(dx: f32, dy: f32) -> bool {
    let reach = NEAR_CLEAR + 1.0e-3;
    dx * dx + dy * dy <= reach * reach
}

fn cell_within_near_clear(origin_x: f32, origin_y: f32, x: i32, y: i32) -> bool {
    let min_x = x as f32;
    let max_x = min_x + 1.0;
    let min_y = y as f32;
    let max_y = min_y + 1.0;
    let dx = if origin_x < min_x {
        min_x - origin_x
    } else if origin_x > max_x {
        origin_x - max_x
    } else {
        0.0
    };
    let dy = if origin_y < min_y {
        min_y - origin_y
    } else if origin_y > max_y {
        origin_y - max_y
    } else {
        0.0
    };
    within_near_clear(dx, dy)
}

fn ray_reaches(
    x0: f32,
    y0: f32,
    x1: f32,
    y1: f32,
    blocks_sight: &dyn Fn(i32, i32) -> bool,
) -> bool {
    let dest_x = x1.floor() as i32;
    let dest_y = y1.floor() as i32;
    let mut cx = x0.floor() as i32;
    let mut cy = y0.floor() as i32;
    if (cx, cy) == (dest_x, dest_y) {
        return true;
    }

    let dx = x1 - x0;
    let dy = y1 - y0;
    let step_x: i32 = if dx > 0.0 {
        1
    } else if dx < 0.0 {
        -1
    } else {
        0
    };
    let step_y: i32 = if dy > 0.0 {
        1
    } else if dy < 0.0 {
        -1
    } else {
        0
    };
    let inf = f32::MAX;
    let t_delta_x = if step_x == 0 { inf } else { (1.0 / dx).abs() };
    let t_delta_y = if step_y == 0 { inf } else { (1.0 / dy).abs() };
    let mut t_max_x = if step_x > 0 {
        (cx as f32 + 1.0 - x0) / dx
    } else if step_x < 0 {
        (cx as f32 - x0) / dx
    } else {
        inf
    };
    let mut t_max_y = if step_y > 0 {
        (cy as f32 + 1.0 - y0) / dy
    } else if step_y < 0 {
        (cy as f32 - y0) / dy
    } else {
        inf
    };

    for _ in 0..4096 {
        let corner = step_x != 0 && step_y != 0 && (t_max_x - t_max_y).abs() <= 1.0e-5;
        if corner {
            let side_x = cx + step_x;
            let side_y = cy + step_y;
            if stops(side_x, cy, dest_x, dest_y, blocks_sight)
                || stops(cx, side_y, dest_x, dest_y, blocks_sight)
            {
                return false;
            }
            cx = side_x;
            cy = side_y;
            t_max_x += t_delta_x;
            t_max_y += t_delta_y;
        } else if t_max_x < t_max_y {
            cx += step_x;
            t_max_x += t_delta_x;
        } else {
            cy += step_y;
            t_max_y += t_delta_y;
        }
        if (cx, cy) == (dest_x, dest_y) {
            return true;
        }
        if blocks_sight(cx, cy) {
            return false;
        }
    }
    false
}

fn stops(
    x: i32,
    y: i32,
    dest_x: i32,
    dest_y: i32,
    blocks_sight: &dyn Fn(i32, i32) -> bool,
) -> bool {
    if (x, y) == (dest_x, dest_y) {
        false
    } else {
        blocks_sight(x, y)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn open(_: i32, _: i32) -> bool {
        false
    }

    fn deg_point(deg: f32, dist: f32) -> (f32, f32) {
        let r = deg.to_radians();
        (dist * r.cos(), dist * r.sin())
    }

    #[test]
    fn profiles_match_the_old_head_armor_rules() {
        let base = vision_profile(0);
        assert!((base.angle_deg - 120.0).abs() < 1e-3);
        assert!((base.range - 30.0).abs() < 1e-3);
        for level in [1u8, 2] {
            let profile = vision_profile(level);
            assert!((profile.angle_deg - 114.0).abs() < 1e-2);
            assert!((profile.range - 33.0).abs() < 1e-3);
        }
        let top = vision_profile(3);
        assert!((top.angle_deg - 84.0).abs() < 1e-2);
        assert!((top.range - 30.0).abs() < 1e-3);
        assert_eq!(query_buffer_cells(base.range), 31);
    }

    #[test]
    fn cone_range_and_near_clear_match_the_old_tests() {
        let base = vision_profile(0);
        assert!(can_see_point(0.0, 0.0, 0.0, base, 30.0, 0.0, &open));
        assert!(!can_see_point(0.0, 0.0, 0.0, base, 30.2, 0.0, &open));
        let (x, y) = deg_point(50.0, 10.0);
        assert!(can_see_point(0.0, 0.0, 0.0, base, x, y, &open));
        let (x, y) = deg_point(70.0, 10.0);
        assert!(!can_see_point(0.0, 0.0, 0.0, base, x, y, &open));
        assert!(can_see_point(5.5, 5.5, 0.0, base, 4.6, 5.5, &open));
        assert!(!can_see_point(5.5, 5.5, 0.0, base, 3.4, 5.5, &open));
    }

    #[test]
    fn occluders_stop_the_ray_and_do_not_remember() {
        assert!(tile_blocks_sight("wall"));
        assert!(tile_blocks_sight("tree"));
        assert!(tile_blocks_sight("brick"));
        assert!(tile_blocks_sight("\u{5899}"));
        assert!(!tile_blocks_sight("water"));
        assert!(blocks_sight_cell("ground", true));
        let profile = vision_profile(0);
        let wall = |x: i32, y: i32| {
            blocks_sight_cell(
                if x == 4 && y == 1 {
                    "wall"
                } else {
                    "ground"
                },
                false,
            )
        };
        assert!(!can_see_point(1.5, 1.5, 0.0, profile, 8.5, 1.5, &wall));
        assert!(can_see_point(1.5, 1.5, 0.0, profile, 4.5, 1.5, &wall));
        let water = |x: i32, y: i32| {
            blocks_sight_cell(
                if x == 4 && y == 1 {
                    "water"
                } else {
                    "ground"
                },
                false,
            )
        };
        assert!(can_see_point(1.5, 1.5, 0.0, profile, 8.5, 1.5, &water));
        assert!(can_see_point(1.5, 1.5, 0.0, profile, 8.5, 1.5, &open));
        assert!(!can_see_point(1.5, 1.5, 0.0, profile, 8.5, 1.5, &wall));
    }
}
