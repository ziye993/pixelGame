//! Identity and the connection boundary. No socket, Godot, or Steam SDK.
//!
//! The development provider is a local label, not a security scheme.
//! Message size and rate limits are supplied by the host. The old websocket
//! loop in `server/src/ws/mod.rs` does not define either limit.

use std::collections::BTreeMap;

use serde_json::Value;

use crate::PROTOCOL_VERSION;

const DEV_PROVIDER: &str = "development";

const MESSAGE_TYPES: &[&str] = &[
    "joinRoom",
    "input",
    "clientPose",
    "clientAttack",
    "clientImpact",
    "attack",
    "reload",
    "useItem",
    "selectSpawn",
    "chooseSkin",
    "shopToggle",
    "shopDoorEnter",
    "shopBuy",
    "selectWeaponSlot",
    "cheatGrant",
    "startActivity",
    "advanceActivityPhase",
    "devCamera",
    "activityWarning",
    "activityStarted",
    "activityChooseProfession",
    "activityDevChooseProfession",
    "activityDevSetGuardian",
    "activityClaimSupply",
    "activityBlueprint",
    "activityConstruct",
    "activityTurretAuto",
    "activityTurretFire",
    "activityMountTurret",
    "activityLeaveTurret",
    "activityMountedAim",
    "activityMountedShot",
    "activityProfessionAttack",
    "activityRefillAmmo",
    "activityMonsterCommand",
    "activityMonsterWaypoint",
    "activityUpdateMonsterWaypoint",
    "activityRemoveMonsterWaypoint",
    "activityMonsterAttackArea",
    "activityClearMonsterOrders",
    "activityFlyingFire",
    "activityHeavyStomp",
    "activityFireDamage",
    "activityDamageShop",
    "activityMonsterDamageShip",
    "activityDamageMonster",
    "activityDamageStructure",
    "activityDamageSupply",
    "activityMedicHeal",
    "activityMedicBurstHeal",
    "activityDogPounce",
    "activityDamageShip",
    "activityQueuePrint",
    "activityStartPrint",
    "activityRepair",
    "activityDismantle",
    "leaveRoom",
    "ping",
    "roomState",
    "playerJoin",
    "playerLeave",
    "vision",
    "playerState",
    "mapCellDestroyed",
    "mapCellRestored",
    "resourceBombWarning",
    "dropSpawned",
    "dropRemoved",
    "projectileSpawned",
    "projectileRemoved",
    "meleeSwing",
    "damageEvent",
    "spawnPhase",
    "shopPhase",
    "serverClosing",
    "roomClosed",
    "error",
    "pong",
];

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct GateReject {
    pub code: &'static str,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Identity {
    pub provider: &'static str,
    pub player_id: String,
    pub secure: bool,
}

pub trait IdentityProvider {
    fn resolve(&self, credential: &str) -> Result<Identity, GateReject>;
}

#[derive(Clone, Copy, Debug)]
pub struct DevelopmentIdentity;

impl IdentityProvider for DevelopmentIdentity {
    fn resolve(&self, credential: &str) -> Result<Identity, GateReject> {
        let key = credential.trim();
        if key.is_empty() {
            return Err(GateReject {
                code: "invalid_credential",
            });
        }
        Ok(Identity {
            provider: DEV_PROVIDER,
            player_id: format!("dev-{:016x}", fnv64(key.as_bytes())),
            secure: false,
        })
    }
}

/// Reserved adapter. Tickets are not checked and no Steam crate is linked.
#[derive(Clone, Copy, Debug)]
pub struct SteamIdentity;

impl IdentityProvider for SteamIdentity {
    fn resolve(&self, _ticket: &str) -> Result<Identity, GateReject> {
        Err(GateReject {
            code: "steam_not_authorized",
        })
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Session {
    pub token: String,
    pub player_id: String,
    pub world_id: String,
    pub provider: &'static str,
    pub secure: bool,
}

#[derive(Clone, Debug)]
pub struct GateLimits {
    pub max_bytes: usize,
    pub max_messages: u32,
    pub window_ms: u64,
}

pub struct SessionIssuer {
    secret: u64,
    next: u64,
    sessions: BTreeMap<String, Session>,
}

impl SessionIssuer {
    pub fn new(secret: u64) -> Self {
        Self {
            secret,
            next: 1,
            sessions: BTreeMap::new(),
        }
    }

    pub fn issue(&mut self, identity: &Identity, world_id: &str) -> Result<Session, GateReject> {
        if identity.provider != DEV_PROVIDER || identity.secure {
            return Err(GateReject {
                code: "not_a_security_scheme",
            });
        }
        if !valid_player_id(&identity.player_id) || !valid_world_id(world_id) {
            return Err(GateReject {
                code: "invalid_world_id",
            });
        }
        let serial = self.next;
        self.next = self.next.saturating_add(1);
        let mut material = self.secret.to_le_bytes().to_vec();
        material.extend(serial.to_le_bytes());
        material.extend(identity.player_id.as_bytes());
        material.extend(world_id.as_bytes());
        let session = Session {
            token: format!("dev-{:016x}", fnv64(&material)),
            player_id: identity.player_id.clone(),
            world_id: world_id.to_string(),
            provider: DEV_PROVIDER,
            secure: false,
        };
        self.sessions.insert(session.token.clone(), session.clone());
        Ok(session)
    }

    pub fn resume(&self, token: &str) -> Result<Session, GateReject> {
        self.sessions.get(token).cloned().ok_or(GateReject {
            code: "unknown_session",
        })
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Accepted {
    pub player_id: String,
    pub world_id: String,
    pub tick: u64,
    pub event_seq: u64,
    pub message_type: String,
    pub provider: &'static str,
    pub display_name: Option<String>,
    pub privileged: bool,
}

pub struct Gateway {
    world_id: String,
    limits: GateLimits,
    sessions: BTreeMap<String, Session>,
    buckets: BTreeMap<String, Bucket>,
}

struct Bucket {
    window_start: u64,
    count: u32,
}

impl Gateway {
    pub fn new(world_id: impl Into<String>, limits: GateLimits) -> Result<Self, GateReject> {
        let world_id = world_id.into();
        if !valid_world_id(&world_id) {
            return Err(GateReject {
                code: "invalid_world_id",
            });
        }
        if limits.max_bytes == 0 || limits.max_messages == 0 || limits.window_ms == 0 {
            return Err(GateReject {
                code: "invalid_limits",
            });
        }
        Ok(Self {
            world_id,
            limits,
            sessions: BTreeMap::new(),
            buckets: BTreeMap::new(),
        })
    }

    pub fn bind(&mut self, session: Session) -> Result<(), GateReject> {
        if session.world_id != self.world_id || session.provider != DEV_PROVIDER || session.secure {
            return Err(GateReject {
                code: "world_mismatch",
            });
        }
        self.sessions.insert(session.token.clone(), session);
        Ok(())
    }

    pub fn accept(
        &mut self,
        token: &str,
        bytes: &[u8],
        now_ms: u64,
    ) -> Result<Accepted, GateReject> {
        let session = self.sessions.get(token).cloned().ok_or(GateReject {
            code: "unknown_session",
        })?;
        if !self.charge(token, now_ms) {
            return Err(GateReject {
                code: "rate_limited",
            });
        }
        if bytes.len() > self.limits.max_bytes {
            return Err(GateReject {
                code: "message_too_large",
            });
        }
        let value: Value = serde_json::from_slice(bytes).map_err(|_| GateReject {
            code: "bad_message",
        })?;
        let object = value.as_object().ok_or(GateReject {
            code: "bad_message",
        })?;
        let version = object.get("protocolVersion").ok_or(GateReject {
            code: "bad_message",
        })?;
        let Some(version) = version.as_u64() else {
            return Err(GateReject {
                code: "bad_message",
            });
        };
        if version != u64::from(PROTOCOL_VERSION) {
            return Err(GateReject {
                code: "version_mismatch",
            });
        }
        let world_id = required_string(object, "worldId")?;
        if world_id != session.world_id {
            return Err(GateReject {
                code: "world_mismatch",
            });
        }
        let tick = required_u64(object, "tick")?;
        let event_seq = required_u64(object, "eventSeq")?;
        if event_seq == 0 {
            return Err(GateReject {
                code: "bad_message",
            });
        }
        let message_type = required_string(object, "type")?;
        if !MESSAGE_TYPES.contains(&message_type.as_str()) {
            return Err(GateReject {
                code: "bad_message",
            });
        }
        if let Some(claimed) = object.get("playerId") {
            let claimed = claimed.as_str().ok_or(GateReject {
                code: "bad_message",
            })?;
            if !valid_player_id(claimed) {
                return Err(GateReject {
                    code: "bad_message",
                });
            }
            if claimed != session.player_id {
                return Err(GateReject {
                    code: "untrusted_player_id",
                });
            }
        }
        Ok(Accepted {
            player_id: session.player_id,
            world_id: session.world_id,
            tick,
            event_seq,
            message_type,
            provider: session.provider,
            display_name: None,
            privileged: false,
        })
    }

    fn charge(&mut self, token: &str, now_ms: u64) -> bool {
        let window_ms = self.limits.window_ms;
        let max_messages = self.limits.max_messages;
        let bucket = self.buckets.entry(token.to_string()).or_insert(Bucket {
            window_start: now_ms,
            count: 0,
        });
        if now_ms.saturating_sub(bucket.window_start) >= window_ms {
            bucket.window_start = now_ms;
            bucket.count = 0;
        }
        if bucket.count >= max_messages {
            return false;
        }
        bucket.count = bucket.count.saturating_add(1);
        true
    }
}

fn required_string(
    object: &serde_json::Map<String, Value>,
    key: &str,
) -> Result<String, GateReject> {
    object
        .get(key)
        .and_then(Value::as_str)
        .filter(|value| !value.is_empty())
        .map(str::to_string)
        .ok_or(GateReject {
            code: "bad_message",
        })
}

fn required_u64(object: &serde_json::Map<String, Value>, key: &str) -> Result<u64, GateReject> {
    object.get(key).and_then(Value::as_u64).ok_or(GateReject {
        code: "bad_message",
    })
}

fn valid_world_id(value: &str) -> bool {
    (1..=64).contains(&value.len()) && ascii_token(value)
}

fn valid_player_id(value: &str) -> bool {
    (8..=64).contains(&value.len()) && ascii_token(value)
}

fn ascii_token(value: &str) -> bool {
    value
        .chars()
        .all(|ch| ch.is_ascii_alphanumeric() || ch == '_' || ch == '-')
}

fn fnv64(data: &[u8]) -> u64 {
    let mut hash = 0xcbf29ce484222325u64;
    for byte in data {
        hash ^= u64::from(*byte);
        hash = hash.wrapping_mul(0x100000001b3);
    }
    hash
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{Interest, World, WorldConfig, TICK_RATE_HZ};

    fn limits() -> GateLimits {
        GateLimits {
            max_bytes: 256,
            max_messages: 2,
            window_ms: 1000,
        }
    }

    fn envelope(player_id: &str) -> Vec<u8> {
        format!(
            r#"{{"protocolVersion":1,"worldId":"map_test","tick":5,"eventSeq":1,"type":"ping","playerId":"{player_id}","displayName":"Hacker","role":"admin"}}"#
        )
        .into_bytes()
    }

    fn setup(key: &str) -> (Gateway, Session) {
        let identity = DevelopmentIdentity.resolve(key).unwrap();
        let session = SessionIssuer::new(7).issue(&identity, "map_test").unwrap();
        let mut gate = Gateway::new("map_test", limits()).unwrap();
        gate.bind(session.clone()).unwrap();
        (gate, session)
    }

    #[test]
    fn the_same_development_key_reconnects_to_the_same_player_and_world() {
        let first = DevelopmentIdentity.resolve("laptop-key").unwrap();
        let second = DevelopmentIdentity.resolve("laptop-key").unwrap();
        assert_eq!(first, second);
        assert_eq!(first.provider, "development");
        assert!(!first.secure);
        assert_eq!(
            DevelopmentIdentity.resolve("  ").unwrap_err().code,
            "invalid_credential"
        );
        let upgraded = Identity {
            secure: true,
            ..first.clone()
        };
        assert_eq!(
            SessionIssuer::new(1)
                .issue(&upgraded, "map_test")
                .unwrap_err()
                .code,
            "not_a_security_scheme"
        );
        assert_ne!(
            DevelopmentIdentity.resolve("other-key").unwrap().player_id,
            first.player_id
        );
        let (mut gate, session) = setup("laptop-key");
        let accepted = gate
            .accept(&session.token, &envelope(&session.player_id), 0)
            .unwrap();
        assert_eq!(accepted.player_id, session.player_id);
        assert_eq!(accepted.world_id, "map_test");
        assert!(accepted.display_name.is_none());
        assert!(!accepted.privileged);
        let again = gate
            .accept(&session.token, &envelope(&session.player_id), 10)
            .unwrap();
        assert_eq!(again.player_id, accepted.player_id);
        assert_eq!(again.world_id, accepted.world_id);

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
        let mut area = Interest::new(accepted.world_id.clone(), 16, 16);
        area.connect(&accepted.player_id);
        assert_eq!(world.health().tick, 0);
        assert_eq!(area.publish(world.health().tick).packets.len(), 1);
    }

    #[test]
    fn malformed_oversized_and_mismatched_messages_are_rejected() {
        let (mut gate, session) = setup("laptop-key");
        assert_eq!(
            gate.accept(&session.token, b"{", 0).unwrap_err().code,
            "bad_message"
        );
        assert_eq!(
            gate.accept(&session.token, br#"{"protocolVersion":2,"worldId":"map_test","tick":0,"eventSeq":1,"type":"ping"}"#, 0)
                .unwrap_err()
                .code,
            "version_mismatch"
        );
        let (mut sized, session) = setup("size-key");
        let huge = vec![b'x'; limits().max_bytes + 1];
        assert_eq!(
            sized.accept(&session.token, &huge, 0).unwrap_err().code,
            "message_too_large"
        );
        assert_eq!(
            sized
                .accept(&session.token, br#"{"protocolVersion":1}"#, 0)
                .unwrap_err()
                .code,
            "bad_message"
        );
        let (mut limited, session) = setup("rate-key");
        let body = envelope(&session.player_id);
        assert!(limited.accept(&session.token, &body, 50).is_ok());
        assert!(limited.accept(&session.token, &body, 60).is_ok());
        assert_eq!(
            limited.accept(&session.token, &body, 70).unwrap_err().code,
            "rate_limited"
        );
        assert!(limited.accept(&session.token, &body, 1050).is_ok());
    }

    #[test]
    fn client_player_id_and_a_foreign_world_are_not_trusted() {
        let (mut gate, session) = setup("laptop-key");
        let impersonated = envelope("person01");
        assert_eq!(
            gate.accept(&session.token, &impersonated, 0)
                .unwrap_err()
                .code,
            "untrusted_player_id"
        );
        let other_world =
            br#"{"protocolVersion":1,"worldId":"map_other","tick":0,"eventSeq":1,"type":"ping"}"#;
        assert_eq!(
            gate.accept(&session.token, other_world, 0)
                .unwrap_err()
                .code,
            "world_mismatch"
        );
        assert_eq!(
            gate.accept("missing-token", other_world, 0)
                .unwrap_err()
                .code,
            "unknown_session"
        );
        let mut other = Gateway::new("map_other", limits()).unwrap();
        assert_eq!(other.bind(session).unwrap_err().code, "world_mismatch");
    }

    #[test]
    fn steam_is_only_a_reserved_adapter() {
        let error = SteamIdentity.resolve("ticket").unwrap_err();
        assert_eq!(error.code, "steam_not_authorized");
        let forged = Identity {
            provider: "steam",
            player_id: "steam_player_1".into(),
            secure: true,
        };
        assert_eq!(
            SessionIssuer::new(1)
                .issue(&forged, "map_test")
                .unwrap_err()
                .code,
            "not_a_security_scheme"
        );
        let cargo = include_str!("../Cargo.toml");
        assert!(!cargo.to_ascii_lowercase().contains("steam"));
        assert!(!cargo.contains("godot"));
    }
}
