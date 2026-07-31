export type DropType = "gold" | "food" | "none";

export interface ColorDef {
  colorKey: string;
  name: string;
  destructible: boolean;
  maxHp: number;
  dropType: DropType;
  dropAmount: number;
  blocksMovement: boolean;
  blocksProjectile: boolean;
  opacity?: number;
}

export interface PlayerColors {
  local: string;
  remote: string;
}

export interface ColorsConfig {
  tiles: ColorDef[];
  players: PlayerColors;
}

export interface ShopItem {
  id: string;
  name: string;
  description: string;
  priceGold: number;
  effectType: string;
  effectValue: number;
}

export interface MapInfo {
  width: number;
  height: number;
  tileCount: number;
  mapUrl: string;
  mapId?: string;
  error?: string;
}

export interface MapListItem {
  id: string;
  name: string;
  width: number;
  height: number;
  filename: string;
  createdAt: string;
  thumbnailUrl: string;
  mapUrl: string;
}

export interface MapListResponse {
  maps: MapListItem[];
}

export interface CreateMapRequest {
  id?: string;
  name?: string;
  width: number;
  height: number;
  pngBase64: string;
}

export interface CreateMapResponse {
  ok: boolean;
  map: MapListItem;
}

export interface EditorConfig {
  sizePresets: number[];
  brushSizes: number[];
  defaultBrushSize: number;
  defaultGroundTileName: string;
  borderWallTileName: string;
  zoomMin: number;
  zoomMax: number;
  defaultZoom: number;
  wheelSensitivity: number;
  displayTileSize: number;
  viewportPaddingTiles: number;
  maxNameLength: number;
  autoIdPrefix: string;
  saveSuccessHint: string;
  /** 二次编辑覆盖保存成功提示 */
  saveUpdateSuccessHint?: string;
  ui: {
    title: string;
    editTitle?: string;
    backLabel: string;
    sizeStepLabel: string;
    brushStepLabel: string;
    saveLabel: string;
    updateLabel?: string;
    namePlaceholder: string;
    panHint: string;
  };
}

export interface MapSelectConfig {
  title: string;
  emptyHint: string;
  editorButtonLabel: string;
  playHint: string;
  editMapLabel?: string;
}

export interface ShopItemDef {
  id: string;
  name: string;
  description: string;
  priceGold: number;
  effectType: string;
  effectValue: number;
  weaponId?: string;
}

export interface ShopZoneDef {
  id: string;
  regionIndex: number;
  label: string;
  items: ShopItemDef[];
}

export interface ShopCatalog {
  zones: ShopZoneDef[];
}

export interface ShopUiConfig {
  enterKey: string;
  menuKey: string;
  doorKey: string;
  stillReadyHint: string;
  doorReadyHint: string;
  channelHint: string;
  insideHint: string;
  menuTitle: string;
  regionColors: string[];
  floorColor: string;
  worldFootprintColor: string;
  worldFootprintAlpha: number;
  worldDoorColor: string;
  disableEdgeScrollInShop: boolean;
  doorInteractRadius: number;
}

export interface ShopDoorInfo {
  x: number;
  y: number;
  /** 0上 1右 2下 3左 */
  side: number;
}

export interface ShopInstanceInfo {
  id: string;
  width: number;
  height: number;
  maxOccupants: number;
  worldX: number;
  worldY: number;
  doors: ShopDoorInfo[];
}

export interface WeaponDef {
  id: string;
  name: string;
  type: "melee" | "ranged";
  /** primary | secondary | melee */
  slot?: string;
  damage: number;
  range: number;
  fireRate: number;
  bulletSpeed?: number;
  supportsHold: boolean;
  magazineSize?: number;
  reloadSec?: number;
  ammoGrant?: number;
  meleeRange?: number;
  /** 瞄准散布半角（度）；0/缺省=直射。冲锋枪等用不稳定弹道（逻辑待接） */
  aimSpreadDeg?: number;
}

export interface InvincibleFxConfig {
  glowColor: string;
  glowScale: number;
  glowAlpha: number;
  blinkMs: number;
  blinkAlphaMin: number;
  blinkAlphaMax: number;
}

export interface InventoryUiConfig {
  title: string;
  useFoodLabel: string;
  equipAccessoryLabel: string;
  accessoryStubHint: string;
  emptyFoodHint: string;
  foodBuffHint: string;
}

export interface GameConfig {
  tileSize: number;
  camera: {
    defaultZoom: number;
    zoomMin: number;
    zoomMax: number;
    wheelSensitivity: number;
    edgeScrollMargin: number;
    edgeScrollSpeed: number;
  };
  player: {
    speed: number;
    collisionRadius: number;
    cornerMargin: number;
    spriteScale: number;
    moveKeys: string;
    defaultWeaponId: string;
    reloadKey: string;
    inventoryKey: string;
  };
  pickup: { radius: number };
  mapRendering: {
    chunkTiles: number;
    chunkPaddingTiles: number;
    maxActiveChunks: number;
    alphaGroundThreshold: number;
    parseStripSize: number;
    groundTileName: string;
  };
  network: {
    retryDelayMs: number;
    maxRetries: number;
    defaultRoomId: string;
  };
  mapSelect: MapSelectConfig;
  sync: {
    correctionThreshold: number;
    correctionLerp: number;
    remoteLerpSpeed: number;
    spawnSearchMaxRadius: number;
  };
  spawn: {
    selectHint: string;
    countdownHint: string;
    markerColor: string;
    invincibleAlpha: number;
    invincibleFx: InvincibleFxConfig;
  };
  shop: ShopUiConfig;
  inventory: InventoryUiConfig;
  visuals: {
    projectile: {
      localColor: string;
      remoteColor: string;
      outlineColor?: string;
      outlineWidth?: number;
      sizePx: number;
    };
    drops: {
      goldColor: string;
      goldSizeScale: number;
      foodColor: string;
      foodRadiusScale: number;
    };
    aim: {
      localColor: string;
      localOutlineColor?: string;
      remoteColor: string;
      lengthMultiplier: number;
      lineWidth: number;
      outlineWidth?: number;
      localDepth: number;
      remoteDepth: number;
      headAngle: number;
      headLenMultiplier: number;
      alpha: number;
      remotePalette: string[];
    };
    channelRing: {
      outerRadiusScale: number;
      thicknessPx: number;
      lineWidth: number;
      color: string;
      alpha: number;
      depth: number;
    };
    melee: {
      arcColor: string;
      arcAlpha: number;
      durationMs: number;
      depth: number;
    };
    /** 物资轰炸预警圆 */
    resourceBomb?: {
      color: string;
      fillAlpha: number;
      lineAlpha: number;
      lineWidth: number;
      depth: number;
    };
    defaultGroundColor: string;
  };
  phaser: { backgroundColor: string; physicsDebug: boolean };
  hud: {
    title: string;
    controlsHint: string;
    playerIdDisplayLength: number;
  };
  reservedColors: string[];
}

export interface RuntimeCell {
  colorKey: string;
  hp: number;
  destructible: boolean;
  dropType: DropType;
  dropAmount: number;
  blocksMovement: boolean;
  blocksProjectile: boolean;
}

export type ConnectionStatus = "connecting" | "connected" | "disconnected" | "error";

export interface HudState {
  hp: number;
  maxHp: number;
  gold: number;
  food: number;
  weaponName: string;
  hint: string;
  error?: string;
  connectionStatus?: ConnectionStatus;
  playerId?: string;
  roomId?: string;
  onlineCount?: number;
  /** 出生倒计时剩余秒数（展示用） */
  spawnCountdownSec?: number;
  /** 商店菜单是否打开 */
  shopMenuOpen?: boolean;
  shopMenuTitle?: string;
  shopMenuItems?: ShopItemDef[];
  shopChannelSec?: number;
  ammoInMag?: number;
  ammoReserve?: number;
  reloading?: boolean;
  inventoryOpen?: boolean;
  accessories?: string[];
  speedBuffUntil?: number;
  /** 当前武器是否远程（HUD 弹药显示） */
  weaponRanged?: boolean;
  weaponSlot?: number;
  killStreak?: number;
  killBuffStacks?: number;
  berserk?: boolean;
}

export interface GameCallbacks {
  onHudUpdate: (state: Partial<HudState>) => void;
  onShopBuy?: (itemId: string) => void;
}

export interface DropPickup {
  type: DropType;
  amount: number;
}

/** Local or remote player aim — for HUD / future WebSocket sync. */
export interface PlayerAimState {
  playerId: string;
  x: number;
  y: number;
  aimAngle: number;
  isLocal?: boolean;
}

// --- WebSocket protocol (mirrors server protocol/messages.rs) ---

export interface PlayerSnapshot {
  id: string;
  x: number;
  y: number;
  hp: number;
  maxHp: number;
  gold: number;
  food: number;
  weaponId: string;
  /** 1 主 / 2 副 / 3 近战 */
  weaponSlot?: number;
  primaryWeaponId?: string;
  secondaryWeaponId?: string;
  meleeWeaponId?: string;
  aimAngle: number;
  /** 无敌结束时间（服务端毫秒）；0 或缺失表示无 */
  invincibleUntil?: number;
  /** 在商店内时为商店 id */
  shopId?: string;
  ammoInMag?: number;
  ammoReserve?: number;
  reloadingUntil?: number;
  speedBuffUntil?: number;
  accessories?: string[];
  killStreak?: number;
  killBuffStacks?: number;
  berserk?: boolean;
}

export interface DropSnapshot {
  id: string;
  /** gold | food | none — 与消息 envelope 的 type 区分 */
  dropType: DropType;
  amount: number;
  x: number;
  y: number;
  /** 被击毁 tile 的 colorKey；掉落表现用同色 */
  colorKey?: string;
}

export interface DestroyedCell {
  x: number;
  y: number;
}

export type ClientMessage =
  | { type: "joinRoom"; roomId: string; displayName?: string }
  | { type: "input"; seq: number; moveX: number; moveY: number; aimAngle: number }
  | { type: "attack"; seq: number; aimAngle: number }
  | { type: "reload" }
  | { type: "useItem"; itemType: string }
  | { type: "selectSpawn"; x: number; y: number }
  | { type: "shopToggle" }
  | { type: "shopDoorEnter"; shopId: string }
  | { type: "shopBuy"; itemId: string }
  | { type: "selectWeaponSlot"; slot: number }
  | { type: "leaveRoom" }
  | { type: "ping"; clientTime: number };

export type ServerMessage =
  | {
      type: "roomState";
      serverTime: number;
      roomId: string;
      mapInfo: MapInfo;
      selfId: string;
      players: PlayerSnapshot[];
      drops: DropSnapshot[];
      destroyedCells: DestroyedCell[];
      shops?: ShopInstanceInfo[];
    }
  | { type: "playerJoin"; player: PlayerSnapshot }
  | { type: "playerLeave"; playerId: string }
  | { type: "playerState"; serverTime: number; players: PlayerSnapshot[] }
  | {
      type: "mapCellDestroyed";
      x: number;
      y: number;
      dropType: string;
      dropAmount: number;
      sourceId?: string;
      /** 若服务端已生成掉落，权威 id（与 dropSpawned / dropRemoved 一致） */
      dropId?: string;
    }
  | {
      type: "mapCellRestored";
      x: number;
      y: number;
      colorKey: string;
    }
  | {
      type: "resourceBombWarning";
      bombId: string;
      /** 圆心（格） */
      x: number;
      y: number;
      /** 半径（格） */
      radius: number;
      endsAt: number;
    }
  | { type: "dropSpawned"; drop: DropSnapshot }
  | { type: "dropRemoved"; dropId: string }
  | {
      type: "projectileSpawned";
      bulletId: string;
      ownerId: string;
      x: number;
      y: number;
      vx: number;
      vy: number;
      /** 最大飞行距离（格），与武器 range 一致 */
      range: number;
      isOwnerLocal?: boolean;
    }
  | { type: "projectileRemoved"; bulletId: string }
  | {
      type: "meleeSwing";
      ownerId: string;
      x: number;
      y: number;
      aimAngle: number;
      range: number;
    }
  | {
      type: "damageEvent";
      targetId: string;
      amount: number;
      newHp: number;
      sourceId?: string;
    }
  | {
      type: "spawnPhase";
      phase: "selecting" | "countdown" | "alive";
      x?: number;
      y?: number;
      countdownEndsAt?: number;
      invincibleUntil?: number;
    }
  | {
      type: "shopPhase";
      phase: "idle" | "stillReady" | "doorReady" | "channeling" | "inside" | "cancelled";
      shopId?: string;
      endsAt?: number;
      region?: number;
    }
  | { type: "error"; code: string; message: string }
  | { type: "pong"; serverTime: number; clientTime: number };
