use serde::{Deserialize, Serialize};

use crate::models::MapInfo;

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(tag = "type", rename_all = "camelCase")]
pub enum ClientMessage {
    #[serde(rename = "joinRoom")]
    JoinRoom {
        #[serde(rename = "roomId")]
        room_id: String,
        #[serde(rename = "displayName", default)]
        display_name: Option<String>,
    },
    #[serde(rename = "input")]
    Input {
        seq: u64,
        #[serde(rename = "moveX")]
        move_x: f32,
        #[serde(rename = "moveY")]
        move_y: f32,
        #[serde(rename = "aimAngle")]
        aim_angle: f32,
    },
    #[serde(rename = "attack")]
    Attack {
        seq: u64,
        #[serde(rename = "aimAngle")]
        aim_angle: f32,
    },
    #[serde(rename = "reload")]
    Reload,
    #[serde(rename = "useItem")]
    UseItem {
        #[serde(rename = "itemType")]
        item_type: String,
    },
    #[serde(rename = "selectSpawn")]
    SelectSpawn { x: u32, y: u32 },
    /// 静置就绪后进店引导 / 出店
    #[serde(rename = "shopToggle")]
    ShopToggle,
    /// 靠近商店门进店引导
    #[serde(rename = "shopDoorEnter")]
    ShopDoorEnter {
        #[serde(rename = "shopId")]
        shop_id: String,
    },
    #[serde(rename = "shopBuy")]
    ShopBuy {
        #[serde(rename = "itemId")]
        item_id: String,
    },
    /// 切换武器位：1 主 / 2 副 / 3 近战
    #[serde(rename = "selectWeaponSlot")]
    SelectWeaponSlot { slot: u8 },
    #[serde(rename = "leaveRoom")]
    LeaveRoom,
    #[serde(rename = "ping")]
    Ping {
        #[serde(rename = "clientTime")]
        client_time: u64,
    },
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PlayerSnapshot {
    pub id: String,
    pub x: f32,
    pub y: f32,
    pub hp: i32,
    #[serde(rename = "maxHp")]
    pub max_hp: i32,
    pub gold: u32,
    pub food: u32,
    #[serde(rename = "weaponId")]
    pub weapon_id: String,
    /// 当前武器位 1/2/3
    #[serde(rename = "weaponSlot", default)]
    pub weapon_slot: u8,
    #[serde(rename = "primaryWeaponId", default, skip_serializing_if = "String::is_empty")]
    pub primary_weapon_id: String,
    #[serde(rename = "secondaryWeaponId", default, skip_serializing_if = "String::is_empty")]
    pub secondary_weapon_id: String,
    #[serde(rename = "meleeWeaponId", default, skip_serializing_if = "String::is_empty")]
    pub melee_weapon_id: String,
    #[serde(rename = "aimAngle")]
    pub aim_angle: f32,
    #[serde(rename = "invincibleUntil", default)]
    pub invincible_until: u64,
    /// 在商店内时为商店 id；世界中为 null/缺省
    #[serde(rename = "shopId", default, skip_serializing_if = "Option::is_none")]
    pub shop_id: Option<String>,
    #[serde(rename = "ammoInMag", default)]
    pub ammo_in_mag: u32,
    #[serde(rename = "ammoReserve", default)]
    pub ammo_reserve: u32,
    #[serde(rename = "reloadingUntil", default)]
    pub reloading_until: u64,
    #[serde(rename = "speedBuffUntil", default)]
    pub speed_buff_until: u64,
    #[serde(rename = "accessories", default, skip_serializing_if = "Vec::is_empty")]
    pub accessories: Vec<String>,
    #[serde(rename = "killStreak", default)]
    pub kill_streak: u32,
    #[serde(rename = "killBuffStacks", default)]
    pub kill_buff_stacks: u8,
    #[serde(rename = "berserk", default)]
    pub berserk: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ShopDoorSnapshot {
    pub x: u32,
    pub y: u32,
    /// 0上 1右 2下 3左
    pub side: u8,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ShopInstanceSnapshot {
    pub id: String,
    pub width: u32,
    pub height: u32,
    #[serde(rename = "maxOccupants")]
    pub max_occupants: u32,
    #[serde(rename = "worldX", default)]
    pub world_x: u32,
    #[serde(rename = "worldY", default)]
    pub world_y: u32,
    #[serde(default)]
    pub doors: Vec<ShopDoorSnapshot>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct DropSnapshot {
    pub id: String,
    /// gold | food | none — 字段名 dropType，避免与消息 envelope 的 type 混淆
    pub drop_type: String,
    pub amount: u32,
    pub x: f32,
    pub y: f32,
    /// 被击毁 tile 的 colorKey，客户端掉落表现用同色
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub color_key: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct DestroyedCell {
    pub x: u32,
    pub y: u32,
}

#[derive(Debug, Clone, Serialize)]
#[serde(tag = "type", rename_all = "camelCase")]
pub enum ServerMessage {
    #[serde(rename = "roomState")]
    RoomState {
        #[serde(rename = "serverTime")]
        server_time: u64,
        #[serde(rename = "roomId")]
        room_id: String,
        #[serde(rename = "mapInfo")]
        map_info: MapInfo,
        #[serde(rename = "selfId")]
        self_id: String,
        players: Vec<PlayerSnapshot>,
        drops: Vec<DropSnapshot>,
        #[serde(rename = "destroyedCells")]
        destroyed_cells: Vec<DestroyedCell>,
        #[serde(default)]
        shops: Vec<ShopInstanceSnapshot>,
    },
    #[serde(rename = "playerJoin")]
    PlayerJoin { player: PlayerSnapshot },
    #[serde(rename = "playerLeave")]
    PlayerLeave {
        #[serde(rename = "playerId")]
        player_id: String,
    },
    #[serde(rename = "playerState")]
    PlayerState {
        #[serde(rename = "serverTime")]
        server_time: u64,
        players: Vec<PlayerSnapshot>,
    },
    #[serde(rename = "mapCellDestroyed")]
    MapCellDestroyed {
        x: u32,
        y: u32,
        #[serde(rename = "dropType")]
        drop_type: String,
        #[serde(rename = "dropAmount")]
        drop_amount: u32,
        /// 击毁者 id（预留：后期部分物资可直接发放；现行地面掉落不依赖此字段入账）
        #[serde(rename = "sourceId", default, skip_serializing_if = "Option::is_none")]
        source_id: Option<String>,
        /// 若本次击毁生成了地面掉落，带上权威 drop id，便于客户端表现与 dropRemoved 对齐
        #[serde(rename = "dropId", default, skip_serializing_if = "Option::is_none")]
        drop_id: Option<String>,
    },
    /// 经济再生：在空地重新出现的资源格
    #[serde(rename = "mapCellRestored")]
    MapCellRestored {
        x: u32,
        y: u32,
        #[serde(rename = "colorKey")]
        color_key: String,
    },
    /// 物资轰炸预警：落地前浅红外接圆（格坐标圆心 + 半径）
    #[serde(rename = "resourceBombWarning")]
    ResourceBombWarning {
        #[serde(rename = "bombId")]
        bomb_id: String,
        /// 圆心（格）
        x: f32,
        y: f32,
        /// 半径（格）
        radius: f32,
        #[serde(rename = "endsAt")]
        ends_at: u64,
    },
    #[serde(rename = "dropSpawned")]
    DropSpawned { drop: DropSnapshot },
    #[serde(rename = "dropRemoved")]
    DropRemoved {
        #[serde(rename = "dropId")]
        drop_id: String,
    },
    #[serde(rename = "projectileSpawned")]
    ProjectileSpawned {
        #[serde(rename = "bulletId")]
        bullet_id: String,
        #[serde(rename = "ownerId")]
        owner_id: String,
        x: f32,
        y: f32,
        vx: f32,
        vy: f32,
        /// 剩余最大飞行距离（格），与武器 range 一致；客户端表现用
        range: f32,
        #[serde(rename = "isOwnerLocal", skip_serializing_if = "Option::is_none")]
        is_owner_local: Option<bool>,
    },
    #[serde(rename = "projectileRemoved")]
    ProjectileRemoved {
        #[serde(rename = "bulletId")]
        bullet_id: String,
    },
    #[serde(rename = "meleeSwing")]
    MeleeSwing {
        #[serde(rename = "ownerId")]
        owner_id: String,
        x: f32,
        y: f32,
        #[serde(rename = "aimAngle")]
        aim_angle: f32,
        range: f32,
    },
    #[serde(rename = "damageEvent")]
    DamageEvent {
        #[serde(rename = "targetId")]
        target_id: String,
        amount: i32,
        #[serde(rename = "newHp")]
        new_hp: i32,
        #[serde(rename = "sourceId", skip_serializing_if = "Option::is_none")]
        source_id: Option<String>,
    },
    #[serde(rename = "spawnPhase")]
    SpawnPhase {
        phase: String,
        #[serde(skip_serializing_if = "Option::is_none")]
        x: Option<f32>,
        #[serde(skip_serializing_if = "Option::is_none")]
        y: Option<f32>,
        #[serde(rename = "countdownEndsAt", skip_serializing_if = "Option::is_none")]
        countdown_ends_at: Option<u64>,
        #[serde(rename = "invincibleUntil", skip_serializing_if = "Option::is_none")]
        invincible_until: Option<u64>,
    },
    /// idle | stillReady | channeling | inside | cancelled | doorReady
    #[serde(rename = "shopPhase")]
    ShopPhase {
        phase: String,
        #[serde(rename = "shopId", skip_serializing_if = "Option::is_none")]
        shop_id: Option<String>,
        #[serde(rename = "endsAt", skip_serializing_if = "Option::is_none")]
        ends_at: Option<u64>,
        #[serde(skip_serializing_if = "Option::is_none")]
        region: Option<u8>,
    },
    #[serde(rename = "error")]
    Error { code: String, message: String },
    #[serde(rename = "pong")]
    Pong {
        #[serde(rename = "serverTime")]
        server_time: u64,
        #[serde(rename = "clientTime")]
        client_time: u64,
    },
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn client_input_roundtrip() {
        let msg = ClientMessage::Input {
            seq: 1,
            move_x: 0.5,
            move_y: -1.0,
            aim_angle: 1.57,
        };
        let json = serde_json::to_string(&msg).unwrap();
        assert!(json.contains("\"type\":\"input\""));
        let back: ClientMessage = serde_json::from_str(&json).unwrap();
        match back {
            ClientMessage::Input { move_x, .. } => assert!((move_x - 0.5).abs() < 0.001),
            _ => panic!("wrong variant"),
        }
    }

    #[test]
    fn drop_spawned_json_shape() {
        let msg = ServerMessage::DropSpawned {
            drop: DropSnapshot {
                id: "abc".into(),
                drop_type: "gold".into(),
                amount: 2,
                x: 1.5,
                y: 2.5,
                color_key: "#8D6E63".into(),
            },
        };
        let json = serde_json::to_string(&msg).unwrap();
        eprintln!("DROP_JSON={json}");
        assert!(json.contains("\"type\":\"dropSpawned\""));
        assert!(json.contains("\"dropType\":\"gold\""));
        assert!(json.contains("\"colorKey\":\"#8D6E63\""));
        assert!(json.contains("\"amount\":2"));
        assert!(!json.contains("\"drop\":{\"id\":\"abc\",\"type\":"));
    }
}
