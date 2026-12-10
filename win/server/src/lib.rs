//! Authoritative world kernel.
//!
//! One `World` value is the only writer. `persist` stores that world in a local
//! directory. `gateway` checks identity and envelopes before anything reaches it.

mod activity;
mod baked_world;
mod dev_link;
mod gateway;
mod interest;
mod map_import;
mod persist;
mod slice;
mod vision;
mod world;

pub use activity::{
    ActivityEvent, ActivityPhase, ActivityView, PlanetDefenseActivity, Profession, StructureKind,
    ACTIVITY_END_MS, BUILD_UP_END_MS, GUARDIAN_RETURN_MS, PREPARE_MS, SHIP_MAX_HP, SHIP_SUPPLY_CAP,
};
pub use baked_world::BakedWorld;
pub use dev_link::{
    handle_hello, host_limits, parse_bind, serve_one, serve_slice, AuthoritativePose, DevReply,
};
pub use gateway::{
    Accepted, DevelopmentIdentity, GateLimits, GateReject, Gateway, Identity, IdentityProvider,
    Session, SessionIssuer, SteamIdentity,
};
pub use interest::{ActorPose, DropPose, Interest, ProjectilePose, PublishStats, ViewPacket};
pub use map_import::{
    canonicalize_tile_name, create_map, decode_grid, delete_map, list_maps, load_grid,
    load_tile_file, update_map, ImportedGrid, MapEntry, SaveRequest, TileDef, ALLOWED_SIZES,
    BORDER_WALL_NAME, GROUND_NAME,
};
pub use persist::{Durable, Store, StoreError, FORMAT_VERSION};
pub use slice::{
    compact_verified, replay_all, replay_prefix, replay_through_tick, terrain_codes, GameplayState,
    Slice, SliceOp,
};
pub use world::{
    ApplyResult, Body, Health, LifePhase, Recovery, Reject, SimSnapshot, StopReason, World,
    WorldCommand, WorldConfig, WorldEvent, WorldPhase, PROTOCOL_VERSION, TICK_RATE_HZ,
};
