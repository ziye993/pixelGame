//! Per-viewer vision packets. Gameplay does not live here.
//!
//! Poses are written by the host. A client flag is not an input to visibility.
//! The grid only limits the candidate set. `can_see_point` and shop same-space
//! decide what is serialized. Leaving the area sends an id and no new coordinate.

use std::collections::{BTreeMap, BTreeSet};
use std::sync::Arc;
use std::time::Instant;

use serde::Serialize;

use crate::vision::{
    blocks_sight_cell, can_see_point, query_buffer_cells, visible_cell_indices, vision_profile,
};
use crate::baked_world::BakedWorld;
use crate::PROTOCOL_VERSION;

#[derive(Clone, Debug)]
pub struct ActorPose {
    pub id: String,
    pub x: f32,
    pub y: f32,
    pub aim: f32,
    pub elevation: f32,
    pub climb: i8,
    pub running: bool,
    pub head_level: u8,
    pub hp: i32,
    pub alive: bool,
    pub shop_id: Option<String>,
    /// Character skin the player chose (client skin index), or -1.
    pub skin: i8,
}

#[derive(Clone, Debug)]
pub struct DropPose {
    pub id: String,
    pub x: f32,
    pub y: f32,
}

#[derive(Clone, Debug)]
pub struct ProjectilePose {
    pub elevation: Option<f32>,
    pub id: String,
    pub x: f32,
    pub y: f32,
    pub owner_id: String,
}

#[derive(Clone, Debug, PartialEq, Serialize)]
#[serde(rename_all = "camelCase")]
struct ActorWire {
    id: String,
    x: f32,
    y: f32,
    aim: f32,
    elevation: f32,
    climb: i8,
    running: bool,
    hp: i32,
    #[serde(skip_serializing_if = "skin_unset")]
    skin: i8,
}

fn skin_unset(skin: &i8) -> bool {
    *skin < 0
}

#[derive(Clone, Debug, PartialEq, Serialize)]
#[serde(rename_all = "camelCase")]
struct DropWire {
    id: String,
    x: f32,
    y: f32,
}

#[derive(Clone, Debug, PartialEq, Serialize)]
#[serde(rename_all = "camelCase")]
struct ShotWire {
    #[serde(skip_serializing_if = "Option::is_none")]
    elevation: Option<f32>,
    id: String,
    x: f32,
    y: f32,
    owner_id: String,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct Wire<'a> {
    protocol_version: u32,
    world_id: &'a str,
    tick: u64,
    event_seq: u64,
    #[serde(rename = "type")]
    message_type: &'static str,
    viewer_id: &'a str,
    view_seq: u64,
    full: bool,
    actors: &'a [ActorWire],
    actor_leaves: &'a [String],
    #[serde(skip_serializing_if = "<[String]>::is_empty")]
    fallen_actors: &'a [String],
    drops: &'a [DropWire],
    drop_leaves: &'a [String],
    projectiles: &'a [ShotWire],
    projectile_leaves: &'a [String],
    cells: &'a [u32],
    cell_leaves: &'a [u32],
}

#[derive(Clone, Debug)]
pub struct ViewPacket {
    pub viewer_id: String,
    pub tick: u64,
    pub event_seq: u64,
    pub view_seq: u64,
    pub full: bool,
    pub actor_ids: Vec<String>,
    pub actor_leaves: Vec<String>,
    pub drop_ids: Vec<String>,
    pub projectile_ids: Vec<String>,
    pub cell_count: usize,
    pub cell_leaves: Vec<u32>,
    pub json: String,
}

pub struct PublishStats {
    pub packets: Vec<ViewPacket>,
    pub cpu_ns: u128,
}

struct Link {
    sent_view_seq: u64,
    needs_full: bool,
    actors: BTreeMap<String, ActorWire>,
    drops: BTreeMap<String, DropWire>,
    shots: BTreeMap<String, ShotWire>,
    cells: BTreeSet<u32>,
}

impl Link {
    fn fresh() -> Self {
        Self {
            sent_view_seq: 0,
            needs_full: true,
            actors: BTreeMap::new(),
            drops: BTreeMap::new(),
            shots: BTreeMap::new(),
            cells: BTreeSet::new(),
        }
    }
}

pub struct Interest {
    world_id: String,
    map_w: u32,
    map_h: u32,
    no_fog: bool,
    next_event_seq: u64,
    actors: BTreeMap<String, ActorPose>,
    drops: BTreeMap<String, DropPose>,
    shots: BTreeMap<String, ProjectilePose>,
    actor_grid: BTreeMap<(i32, i32), BTreeSet<String>>,
    drop_grid: BTreeMap<(i32, i32), BTreeSet<String>>,
    shot_grid: BTreeMap<(i32, i32), BTreeSet<String>>,
    blocked: BTreeSet<(i32, i32)>,
    /// Baked worlds keep their relief here instead of in `blocked`: 10^8 tiles
    /// cannot be mirrored into a set on every publish.
    static_walls: Option<Arc<BakedWorld>>,
    links: BTreeMap<String, Link>,
}

impl Interest {
    pub fn new(world_id: impl Into<String>, map_w: u32, map_h: u32) -> Self {
        Self {
            world_id: world_id.into(),
            map_w,
            map_h,
            no_fog: false,
            next_event_seq: 1,
            actors: BTreeMap::new(),
            drops: BTreeMap::new(),
            shots: BTreeMap::new(),
            actor_grid: BTreeMap::new(),
            drop_grid: BTreeMap::new(),
            shot_grid: BTreeMap::new(),
            blocked: BTreeSet::new(),
            static_walls: None,
            links: BTreeMap::new(),
        }
    }

    pub fn set_no_fog(&mut self, enabled: bool) {
        self.no_fog = enabled;
    }

    pub fn no_fog(&self) -> bool {
        self.no_fog
    }

    pub fn actor_count(&self) -> usize {
        self.actors.len()
    }

    pub fn next_event_seq(&self) -> u64 {
        self.next_event_seq
    }

    /// Restart keeps the world counter. A fresh link still sends a full snapshot.
    pub fn restore_event_seq(&mut self, next: u64) {
        self.next_event_seq = next.max(1);
    }

    pub fn set_tile(&mut self, x: i32, y: i32, tile_name: &str, shop_shell: bool) {
        self.set_blocked(x, y, blocks_sight_cell(tile_name, shop_shell));
    }

    pub fn set_static_walls(&mut self, world: Option<Arc<BakedWorld>>) {
        self.static_walls = world;
    }

    /// Drops every dynamic sight blocker (baked worlds rebuild them per publish).
    pub fn clear_blocked(&mut self) {
        self.blocked.clear();
    }

    fn is_blocked(&self, x: i32, y: i32) -> bool {
        self.blocked.contains(&(x, y))
            || self
                .static_walls
                .as_ref()
                .is_some_and(|world| world.blocks_sight(x, y))
    }

    pub fn set_blocked(&mut self, x: i32, y: i32, blocked: bool) {
        if blocked {
            self.blocked.insert((x, y));
        } else {
            self.blocked.remove(&(x, y));
        }
    }

    pub fn upsert_actor(&mut self, pose: ActorPose) {
        let cell = (pose.x.floor() as i32, pose.y.floor() as i32);
        if let Some(previous) = self.actors.get(&pose.id) {
            let old = (previous.x.floor() as i32, previous.y.floor() as i32);
            if old != cell {
                unindex(&mut self.actor_grid, old, &pose.id);
            }
        }
        index(&mut self.actor_grid, cell, &pose.id);
        self.actors.insert(pose.id.clone(), pose);
    }

    pub fn upsert_drop(&mut self, pose: DropPose) {
        let cell = (pose.x.floor() as i32, pose.y.floor() as i32);
        if let Some(previous) = self.drops.get(&pose.id) {
            let old = (previous.x.floor() as i32, previous.y.floor() as i32);
            if old != cell {
                unindex(&mut self.drop_grid, old, &pose.id);
            }
        }
        index(&mut self.drop_grid, cell, &pose.id);
        self.drops.insert(pose.id.clone(), pose);
    }

    pub fn forget_actors_except(&mut self, live: &[String]) {
        let gone: Vec<String> = self
            .actors
            .keys()
            .filter(|id| !live.iter().any(|keep| keep == *id))
            .cloned()
            .collect();
        for id in gone {
            self.remove_actor(&id);
        }
    }

    pub fn remove_actor(&mut self, id: &str) {
        let Some(previous) = self.actors.remove(id) else {
            return;
        };
        let cell = (previous.x.floor() as i32, previous.y.floor() as i32);
        unindex(&mut self.actor_grid, cell, id);
    }

    pub fn remove_drop(&mut self, id: &str) {
        let Some(previous) = self.drops.remove(id) else {
            return;
        };
        let cell = (previous.x.floor() as i32, previous.y.floor() as i32);
        unindex(&mut self.drop_grid, cell, id);
    }

    pub fn remove_projectile(&mut self, id: &str) {
        let Some(previous) = self.shots.remove(id) else {
            return;
        };
        let cell = (previous.x.floor() as i32, previous.y.floor() as i32);
        unindex(&mut self.shot_grid, cell, id);
    }

    pub fn upsert_projectile(&mut self, pose: ProjectilePose) {
        let cell = (pose.x.floor() as i32, pose.y.floor() as i32);
        if let Some(previous) = self.shots.get(&pose.id) {
            let old = (previous.x.floor() as i32, previous.y.floor() as i32);
            if old != cell {
                unindex(&mut self.shot_grid, old, &pose.id);
            }
        }
        index(&mut self.shot_grid, cell, &pose.id);
        self.shots.insert(pose.id.clone(), pose);
    }

    pub fn connect(&mut self, viewer_id: impl Into<String>) {
        let viewer_id = viewer_id.into();
        self.links.entry(viewer_id).or_insert_with(Link::fresh);
    }

    pub fn disconnect(&mut self, viewer_id: &str) {
        self.links.remove(viewer_id);
    }

    pub fn reconnect(&mut self, viewer_id: impl Into<String>) {
        self.links.insert(viewer_id.into(), Link::fresh());
    }

    /// The next packet for this viewer is a full snapshot. Used when a vision
    /// line was replaced because the outbound queue was full.
    pub fn force_full(&mut self, viewer_id: &str) {
        if let Some(link) = self.links.get_mut(viewer_id) {
            link.needs_full = true;
        }
    }

    /// `view_seq` must be the last seq this viewer was sent. Any other value
    /// makes the next packet a full snapshot.
    pub fn client_report(&mut self, viewer_id: &str, view_seq: u64) {
        let Some(link) = self.links.get_mut(viewer_id) else {
            return;
        };
        if view_seq != link.sent_view_seq {
            link.needs_full = true;
        }
    }

    pub fn consider_client_claim(
        &self,
        viewer_id: &str,
        target_id: &str,
        _client_says_visible: bool,
    ) -> bool {
        self.server_sees(viewer_id, target_id)
    }

    pub fn server_sees(&self, viewer_id: &str, target_id: &str) -> bool {
        let Some(viewer) = self.actors.get(viewer_id) else {
            return false;
        };
        let Some(target) = self.actors.get(target_id) else {
            return false;
        };
        sees_actor(viewer, target, &|x, y| self.is_blocked(x, y))
    }

    pub fn publish(&mut self, tick: u64) -> PublishStats {
        let started = Instant::now();
        let viewers: Vec<String> = self.links.keys().cloned().collect();
        let mut packets = Vec::with_capacity(viewers.len());
        for viewer_id in viewers {
            packets.push(self.publish_one(&viewer_id, tick));
        }
        PublishStats {
            packets,
            cpu_ns: started.elapsed().as_nanos(),
        }
    }

    /// Builds an immediate acknowledgement view for one input sender.  The
    /// room broadcaster uses `publish`; this narrow path prevents one player's
    /// movement packet from serializing the entire room for every other player.
    pub fn publish_viewer(&mut self, viewer_id: &str, tick: u64) -> Option<ViewPacket> {
        self.links
            .contains_key(viewer_id)
            .then(|| self.publish_one(viewer_id, tick))
    }

    fn publish_one(&mut self, viewer_id: &str, tick: u64) -> ViewPacket {
        let actors = self.visible_actors(viewer_id);
        let drops = self.visible_drops(viewer_id);
        let shots = self.visible_shots(viewer_id);
        let cells = self.visible_cells(viewer_id);
        let link = self.links.get_mut(viewer_id).expect("viewer");
        let full = link.needs_full || link.sent_view_seq == 0;
        let (actor_rows, actor_leaves) = if full {
            (actors.values().cloned().collect(), Vec::new())
        } else {
            diff_map(&link.actors, &actors)
        };
        let (drop_rows, drop_leaves) = if full {
            (drops.values().cloned().collect(), Vec::new())
        } else {
            diff_map(&link.drops, &drops)
        };
        let (shot_rows, shot_leaves) = if full {
            (shots.values().cloned().collect(), Vec::new())
        } else {
            diff_map(&link.shots, &shots)
        };
        let (cell_rows, cell_leaves) = if full {
            (cells.iter().copied().collect(), Vec::new())
        } else {
            diff_cells(&link.cells, &cells)
        };
        let fallen_actors: Vec<String> = link.actors.keys().filter(|id| {
            !actors.contains_key(*id) && self.actors.get(*id).is_some_and(|actor| actor.hp <= 0)
        }).cloned().collect();
        link.actors = actors;
        link.drops = drops;
        link.shots = shots;
        link.cells = cells;
        link.needs_full = false;
        link.sent_view_seq = link.sent_view_seq.saturating_add(1);
        let view_seq = link.sent_view_seq;
        let event_seq = self.next_event_seq;
        self.next_event_seq = self.next_event_seq.saturating_add(1);
        let wire = Wire {
            protocol_version: PROTOCOL_VERSION,
            world_id: &self.world_id,
            tick,
            event_seq,
            message_type: "vision",
            viewer_id,
            view_seq,
            full,
            actors: &actor_rows,
            actor_leaves: &actor_leaves,
            fallen_actors: &fallen_actors,
            drops: &drop_rows,
            drop_leaves: &drop_leaves,
            projectiles: &shot_rows,
            projectile_leaves: &shot_leaves,
            cells: &cell_rows,
            cell_leaves: &cell_leaves,
        };
        let json = serde_json::to_string(&wire).unwrap_or_default();
        ViewPacket {
            viewer_id: viewer_id.to_string(),
            tick,
            event_seq,
            view_seq,
            full,
            actor_ids: actor_rows.into_iter().map(|row| row.id).collect(),
            actor_leaves,
            drop_ids: drop_rows.into_iter().map(|row| row.id).collect(),
            projectile_ids: shot_rows.into_iter().map(|row| row.id).collect(),
            cell_count: cell_rows.len(),
            cell_leaves,
            json,
        }
    }

    fn visible_actors(&self, viewer_id: &str) -> BTreeMap<String, ActorWire> {
        let Some(viewer) = self.actors.get(viewer_id) else {
            return BTreeMap::new();
        };
        let mut out = BTreeMap::new();
        out.insert(viewer.id.clone(), actor_wire(viewer));
        let mut consider = BTreeSet::new();
        if viewer.shop_id.is_none() && viewer.alive && viewer.hp > 0 {
            let profile = vision_profile(viewer.head_level);
            let reach = query_buffer_cells(profile.range);
            let cx = viewer.x.floor() as i32;
            let cy = viewer.y.floor() as i32;
            for y in cy - reach..=cy + reach {
                for x in cx - reach..=cx + reach {
                    if let Some(ids) = self.actor_grid.get(&(x, y)) {
                        consider.extend(ids.iter().cloned());
                    }
                }
            }
        } else if let Some(shop) = &viewer.shop_id {
            for actor in self.actors.values() {
                if actor.shop_id.as_ref() == Some(shop) {
                    consider.insert(actor.id.clone());
                }
            }
        }
        for id in consider {
            if id == viewer_id {
                continue;
            }
            let Some(target) = self.actors.get(&id) else {
                continue;
            };
            // No-fog removes occlusion, not the subscription radius.  Sending
            // all 500 actors to every ordinary player every tick would turn a
            // visual preference into an O(players²) transport cost.
            if self.no_fog || sees_actor(viewer, target, &|x, y| self.is_blocked(x, y)) {
                out.insert(id, actor_wire(target));
            }
        }
        out
    }

    fn visible_drops(&self, viewer_id: &str) -> BTreeMap<String, DropWire> {
        let Some(viewer) = self.actors.get(viewer_id) else {
            return BTreeMap::new();
        };
        if viewer.shop_id.is_some() || (!self.no_fog && !has_world_gaze(viewer)) {
            return BTreeMap::new();
        }
        let mut out = BTreeMap::new();
        let candidates = self.candidates(&self.drop_grid, viewer);
        for id in candidates {
            let Some(drop) = self.drops.get(&id) else {
                continue;
            };
            if self.no_fog || self.sees_point(viewer, drop.x, drop.y) {
                out.insert(
                    id,
                    DropWire {
                        id: drop.id.clone(),
                        x: drop.x,
                        y: drop.y,
                    },
                );
            }
        }
        out
    }

    fn visible_shots(&self, viewer_id: &str) -> BTreeMap<String, ShotWire> {
        let Some(viewer) = self.actors.get(viewer_id) else {
            return BTreeMap::new();
        };
        if viewer.shop_id.is_some() || (!self.no_fog && !has_world_gaze(viewer)) {
            return BTreeMap::new();
        }
        let mut out = BTreeMap::new();
        let candidates = self.candidates(&self.shot_grid, viewer);
        for id in candidates {
            let Some(shot) = self.shots.get(&id) else {
                continue;
            };
            if !self.no_fog && !self.sees_point(viewer, shot.x, shot.y) {
                continue;
            }
            let owner_known = self.no_fog
                || shot.owner_id == viewer.id
                || self
                    .actors
                    .get(&shot.owner_id)
                    .is_some_and(|owner| sees_actor(viewer, owner, &|x, y| self.is_blocked(x, y)));
            out.insert(
                id,
                ShotWire {
                    id: shot.id.clone(),
                    elevation: shot.elevation,
                    x: shot.x,
                    y: shot.y,
                    owner_id: if owner_known {
                        shot.owner_id.clone()
                    } else {
                        String::new()
                    },
                },
            );
        }
        out
    }

    fn visible_cells(&self, viewer_id: &str) -> BTreeSet<u32> {
        let Some(viewer) = self.actors.get(viewer_id) else {
            return BTreeSet::new();
        };
        if !has_world_gaze(viewer) {
            return BTreeSet::new();
        }
        let profile = vision_profile(viewer.head_level);
        let blocked = |x: i32, y: i32| self.is_blocked(x, y);
        visible_cell_indices(
            viewer.x, viewer.y, viewer.aim, profile, self.map_w, self.map_h, &blocked,
        )
        .into_iter()
        .collect()
    }

    fn candidates(
        &self,
        grid: &BTreeMap<(i32, i32), BTreeSet<String>>,
        viewer: &ActorPose,
    ) -> BTreeSet<String> {
        let profile = vision_profile(viewer.head_level);
        let reach = query_buffer_cells(profile.range);
        let cx = viewer.x.floor() as i32;
        let cy = viewer.y.floor() as i32;
        let mut ids = BTreeSet::new();
        for y in cy - reach..=cy + reach {
            for x in cx - reach..=cx + reach {
                if let Some(found) = grid.get(&(x, y)) {
                    ids.extend(found.iter().cloned());
                }
            }
        }
        ids
    }

    fn sees_point(&self, viewer: &ActorPose, x: f32, y: f32) -> bool {
        if !has_world_gaze(viewer) {
            return false;
        }
        let profile = vision_profile(viewer.head_level);
        let blocked = |cx: i32, cy: i32| self.is_blocked(cx, cy);
        can_see_point(viewer.x, viewer.y, viewer.aim, profile, x, y, &blocked)
    }
}

fn actor_wire(actor: &ActorPose) -> ActorWire {
    ActorWire {
        id: actor.id.clone(),
        x: actor.x,
        y: actor.y,
        aim: actor.aim,
        elevation: actor.elevation,
        climb: actor.climb,
        running: actor.running,
        hp: actor.hp,
        skin: actor.skin,
    }
}

fn has_world_gaze(actor: &ActorPose) -> bool {
    actor.alive && actor.hp > 0 && actor.shop_id.is_none()
}

fn same_space(viewer: &ActorPose, target: &ActorPose) -> bool {
    match (&viewer.shop_id, &target.shop_id) {
        (Some(left), Some(right)) => left == right,
        (Some(_), None) | (None, Some(_)) => false,
        (None, None) => true,
    }
}

/// Same order as `Room::sees_player`: shop viewers return before the viewer's own hp check.
fn sees_actor(
    viewer: &ActorPose,
    target: &ActorPose,
    blocked: &dyn Fn(i32, i32) -> bool,
) -> bool {
    if viewer.id == target.id {
        return true;
    }
    if target.hp <= 0 || !target.alive {
        return false;
    }
    if !same_space(viewer, target) {
        return false;
    }
    if viewer.shop_id.is_some() {
        return true;
    }
    if viewer.hp <= 0 || !viewer.alive {
        return false;
    }
    let profile = vision_profile(viewer.head_level);
    let blocks = |x: i32, y: i32| blocked(x, y);
    can_see_point(
        viewer.x, viewer.y, viewer.aim, profile, target.x, target.y, &blocks,
    )
}

fn index(grid: &mut BTreeMap<(i32, i32), BTreeSet<String>>, cell: (i32, i32), id: &str) {
    grid.entry(cell).or_default().insert(id.to_string());
}

fn unindex(grid: &mut BTreeMap<(i32, i32), BTreeSet<String>>, cell: (i32, i32), id: &str) {
    if let Some(ids) = grid.get_mut(&cell) {
        ids.remove(id);
        if ids.is_empty() {
            grid.remove(&cell);
        }
    }
}

fn diff_map<T: Clone + PartialEq>(
    previous: &BTreeMap<String, T>,
    next: &BTreeMap<String, T>,
) -> (Vec<T>, Vec<String>) {
    let mut rows = Vec::new();
    let mut leaves = Vec::new();
    for (id, value) in next {
        if previous.get(id) != Some(value) {
            rows.push(value.clone());
        }
    }
    for id in previous.keys() {
        if !next.contains_key(id) {
            leaves.push(id.clone());
        }
    }
    (rows, leaves)
}

fn diff_cells(previous: &BTreeSet<u32>, next: &BTreeSet<u32>) -> (Vec<u32>, Vec<u32>) {
    let rows = next.difference(previous).copied().collect();
    let leaves = previous.difference(next).copied().collect();
    (rows, leaves)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{World, WorldConfig, TICK_RATE_HZ};

    fn pose(id: &str, x: f32, y: f32) -> ActorPose {
        ActorPose {
            id: id.into(),
            x,
            y,
            aim: 0.0,
            elevation: 0.0,
            climb: 0,
            running: false,
            head_level: 0,
            skin: -1,
            hp: 100,
            alive: true,
            shop_id: None,
        }
    }

    fn open_world() -> Interest {
        Interest::new("map_test", 80, 80)
    }

    fn one(stats: PublishStats) -> ViewPacket {
        assert_eq!(stats.packets.len(), 1);
        stats.packets.into_iter().next().unwrap()
    }

    #[test]
    fn boundary_hides_the_entity_and_a_client_claim_does_not_reveal_it() {
        let mut area = open_world();
        area.upsert_actor(pose("viewer01", 5.0, 5.0));
        area.upsert_actor(pose("nearbody", 20.0, 5.0));
        area.upsert_actor(pose("edgeout1", 36.5, 5.0));
        let wide = 70.0_f32.to_radians();
        area.upsert_actor(pose(
            "wide_aim",
            5.0 + 10.0 * wide.cos(),
            5.0 + 10.0 * wide.sin(),
        ));
        area.connect("viewer01");
        assert!(!area.consider_client_claim("viewer01", "edgeout1", true));
        assert!(area.server_sees("viewer01", "nearbody"));
        let packet = one(area.publish(4));
        assert!(packet.full);
        assert_eq!(packet.view_seq, 1);
        assert_eq!(packet.event_seq, 1);
        assert!(packet.actor_ids.contains(&"nearbody".into()));
        assert!(!packet.json.contains("edgeout1"));
        assert!(!packet.json.contains("36.5"));
        assert!(!packet.json.contains("wide_aim"));
        assert_eq!(area.actor_count(), 4);
        assert_eq!(query_buffer_cells(30.0), 31);
        assert_eq!(36_i32 - 5, 31);
    }

    #[test]
    fn leaving_the_area_sends_the_id_without_the_new_coordinate() {
        let mut area = open_world();
        area.upsert_actor(pose("viewer01", 5.0, 5.0));
        area.upsert_actor(pose("walker01", 15.0, 5.0));
        area.connect("viewer01");
        let first = one(area.publish(1));
        assert!(first.json.contains("walker01"));
        area.upsert_actor(pose("walker01", 70.5, 5.0));
        let second = one(area.publish(2));
        assert!(!second.full);
        assert_eq!(second.view_seq, 2);
        assert_eq!(second.actor_leaves, vec!["walker01".to_string()]);
        assert!(!second.actor_ids.contains(&"walker01".into()));
        assert!(second.json.contains("walker01"));
        assert!(!second.json.contains("70.5"));
        assert!(!second.json.contains("fallenActors"));
        assert!(area.actors.contains_key("walker01"));
    }

    #[test]
    fn previously_visible_death_is_reported_once() {
        let mut area = open_world();
        area.upsert_actor(pose("viewer01", 5.0, 5.0));
        let mut target = pose("walker01", 15.0, 5.0);
        area.upsert_actor(target.clone());
        area.connect("viewer01");
        one(area.publish(1));
        target.hp = 0;
        area.upsert_actor(target);
        let packet: serde_json::Value = serde_json::from_str(&one(area.publish(2)).json).unwrap();
        assert_eq!(packet["fallenActors"], serde_json::json!(["walker01"]));
        assert!(!one(area.publish(3)).json.contains("fallenActors"));
    }

    #[test]
    fn deltas_stay_ordered_until_a_bad_seq_forces_a_snapshot() {
        let mut area = open_world();
        area.upsert_actor(pose("viewer01", 5.0, 5.0));
        area.upsert_actor(pose("nearbody", 16.0, 5.0));
        area.connect("viewer01");
        let first = one(area.publish(1));
        assert!(first.full && first.view_seq == 1);
        area.upsert_actor(pose("nearbody", 17.0, 5.0));
        let second = one(area.publish(2));
        assert!(!second.full && second.view_seq == 2 && second.event_seq == 2);
        assert_eq!(second.actor_ids, vec!["nearbody".to_string()]);
        area.client_report("viewer01", 99);
        let third = one(area.publish(3));
        assert!(third.full);
        assert_eq!(third.view_seq, 3);
        assert!(third.actor_ids.contains(&"nearbody".into()));
        area.client_report("viewer01", 0);
        let fourth = one(area.publish(4));
        assert!(fourth.full);
        assert_eq!(fourth.view_seq, 4);
    }

    #[test]
    fn reconnect_starts_a_new_view_without_rewinding_the_world_seq() {
        let mut area = open_world();
        area.upsert_actor(pose("viewer01", 5.0, 5.0));
        area.upsert_actor(pose("nearbody", 16.0, 5.0));
        area.upsert_actor(pose("far_body", 70.0, 5.0));
        area.connect("viewer01");
        let _ = area.publish(1);
        area.disconnect("viewer01");
        assert!(area.publish(2).packets.is_empty());
        area.reconnect("viewer01");
        let packet = one(area.publish(3));
        assert!(packet.full);
        assert_eq!(packet.view_seq, 1);
        assert_eq!(packet.event_seq, 2);
        assert!(packet.actor_ids.contains(&"nearbody".into()));
        assert!(!packet.json.contains("far_body"));
    }

    #[test]
    fn shop_space_and_occlusion_do_not_leak_across_viewers() {
        let mut area = open_world();
        let mut shopper = pose("shopper1", 10.0, 10.0);
        shopper.shop_id = Some("shop_a".into());
        let mut mate = pose("shopmate", 11.0, 10.0);
        mate.shop_id = Some("shop_a".into());
        area.upsert_actor(shopper);
        area.upsert_actor(mate);
        area.upsert_actor(pose("world001", 10.0, 10.0));
        area.upsert_actor(pose("outside1", 12.0, 10.0));
        area.set_tile(20, 10, "wall", false);
        area.upsert_actor(pose("behind01", 24.0, 10.0));
        area.upsert_drop(DropPose {
            id: "drop_far".into(),
            x: 70.0,
            y: 10.0,
        });
        area.upsert_drop(DropPose {
            id: "drop_see".into(),
            x: 14.0,
            y: 10.0,
        });
        area.upsert_projectile(ProjectilePose {
            elevation: None,
            id: "shot_see".into(),
            x: 15.0,
            y: 10.0,
            owner_id: "farowner".into(),
        });
        area.connect("shopper1");
        area.connect("world001");
        let stats = area.publish(1);
        assert_eq!(stats.packets.len(), 2);
        let shop = stats
            .packets
            .iter()
            .find(|p| p.viewer_id == "shopper1")
            .unwrap();
        let world = stats
            .packets
            .iter()
            .find(|p| p.viewer_id == "world001")
            .unwrap();
        assert!(shop.actor_ids.contains(&"shopmate".into()));
        assert!(!shop.json.contains("outside1"));
        assert!(!shop.json.contains("world001"));
        assert!(shop.cell_count == 0);
        assert!(world.actor_ids.contains(&"outside1".into()));
        assert!(!world.json.contains("shopper1"));
        assert!(!world.json.contains("shopmate"));
        assert!(!world.json.contains("behind01"));
        assert!(world.drop_ids.contains(&"drop_see".into()));
        assert!(!world.json.contains("drop_far"));
        assert!(world.projectile_ids.contains(&"shot_see".into()));
        assert!(!world.json.contains("farowner"));
        assert_ne!(shop.event_seq, world.event_seq);
    }

    #[test]
    fn turned_aim_forgets_cells_that_left_the_cone() {
        let mut area = Interest::new("map_test", 16, 16);
        area.upsert_actor(pose("viewer01", 8.5, 8.5));
        area.connect("viewer01");
        let first = one(area.publish(1));
        assert!(first.cell_count > 0);
        let mut turned = pose("viewer01", 8.5, 8.5);
        turned.aim = std::f32::consts::PI;
        area.upsert_actor(turned);
        let second = one(area.publish(2));
        assert!(!second.full);
        assert!(second.cell_count > 0);
        assert!(!second.cell_leaves.is_empty());
    }

    #[test]
    fn publish_uses_the_world_tick_and_does_not_advance_it() {
        let mut world = World::new(WorldConfig {
            world_id: "map_test".into(),
            tick_rate_hz: TICK_RATE_HZ,
            room_ttl_sec: 300,
            self_play_room: false,
            self_play_on: false,
            self_play_bot_count: 2,
            max_bots: 0,
            bots_enabled: true,
        })
        .unwrap();
        world.start().unwrap();
        world.tick().unwrap();
        let mut area = open_world();
        area.upsert_actor(pose("viewer01", 5.0, 5.0));
        area.connect("viewer01");
        let packet = one(area.publish(world.health().tick));
        assert_eq!(packet.tick, 1);
        assert_eq!(world.health().tick, 1);
        assert!(packet.json.contains("\"type\":\"vision\""));
        assert!(packet.json.contains("\"protocolVersion\":1"));
    }

    #[test]
    fn load_scene_measures_filtered_bytes_and_cpu() {
        let mut area = open_world();
        area.upsert_actor(pose("viewer01", 10.0, 10.0));
        for index in 0..4 {
            area.upsert_actor(pose(&format!("see_{index:02}"), 12.0 + index as f32, 10.0));
        }
        for index in 0..400 {
            area.upsert_actor(pose(&format!("hid_{index:03}"), 70.0, (index % 40) as f32));
        }
        area.connect("viewer01");
        let stats = area.publish(1);
        let cpu_ns = stats.cpu_ns;
        let packet = one(stats);
        assert_eq!(packet.actor_ids.len(), 5);
        assert!(area.actor_count() == 405);
        assert!(!packet.json.contains("hid_000"));
        assert!(!packet.json.contains("hid_399"));
        let steady = one(area.publish(2));
        assert!(!steady.full);
        assert!(steady.actor_ids.is_empty());
        assert!(steady.json.len() < packet.json.len());
        eprintln!(
            "AOI_MEASURE snapshot_bytes={} delta_bytes={} snapshot_cpu_ns={} actors={} visible_actors={} cells={}",
            packet.json.len(),
            steady.json.len(),
            cpu_ns,
            area.actor_count(),
            packet.actor_ids.len(),
            packet.cell_count
        );
    }

    #[test]
    fn no_fog_removes_occlusion_but_keeps_distance_subscription() {
        let mut area = open_world();
        area.upsert_actor(pose("viewer01", 10.0, 10.0));
        area.set_tile(12, 10, "wall", false);
        area.upsert_actor(pose("near_wall", 14.0, 10.0));
        area.upsert_actor(pose("far_body", 70.0, 10.0));
        area.set_no_fog(true);
        area.connect("viewer01");
        let packet = one(area.publish(1));
        assert!(packet.actor_ids.contains(&"near_wall".into()));
        assert!(!packet.actor_ids.contains(&"far_body".into()));
    }
}
