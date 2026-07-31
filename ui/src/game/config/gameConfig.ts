import * as Phaser from "phaser";
import type { GameConfig } from "../types";

/** 内置默认值 — 与 assets/config/game.json 保持一致，供离线/加载失败时回退。 */
export const DEFAULT_GAME_CONFIG: GameConfig = {
  tileSize: 16,
  camera: {
    defaultZoom: 1.0,
    zoomMin: 0.25,
    zoomMax: 4.0,
    wheelSensitivity: 0.1,
    edgeScrollMargin: 48,
    edgeScrollSpeed: 720,
  },
  player: {
    speed: 5,
    collisionRadius: 0.4,
    cornerMargin: 0.35,
    spriteScale: 0.75,
    moveKeys: "W,A,S,D",
    defaultWeaponId: "knife",
    reloadKey: "R",
    inventoryKey: "TAB",
  },
  pickup: { radius: 1.5 },
  mapRendering: {
    chunkTiles: 32,
    chunkPaddingTiles: 1,
    maxActiveChunks: 256,
    alphaGroundThreshold: 128,
    parseStripSize: 512,
    groundTileName: "空地",
  },
  network: {
    retryDelayMs: 1000,
    maxRetries: 120,
    defaultRoomId: "default",
  },
  mapSelect: {
    title: "选择地图",
    emptyHint: "暂无地图，请用右上角地图编辑器创建",
    editorButtonLabel: "地图编辑器",
    playHint: "点击地图进入对局（同图玩家联机）",
    editMapLabel: "编辑",
  },
  sync: {
    correctionThreshold: 0.5,
    correctionLerp: 0.25,
    remoteLerpSpeed: 12,
    spawnSearchMaxRadius: 256,
  },
  spawn: {
    selectHint: "左键点击空地选择出生点 · 鼠标贴边移动视角 · 滚轮缩放",
    countdownHint: "即将出生…",
    markerColor: "#00FF00",
    invincibleAlpha: 0.55,
    invincibleFx: {
      glowColor: "#88EEFF",
      glowScale: 1.8,
      glowAlpha: 0.35,
      blinkMs: 180,
      blinkAlphaMin: 0.35,
      blinkAlphaMax: 1.0,
    },
  },
  shop: {
    enterKey: "P",
    menuKey: "F",
    doorKey: "F",
    stillReadyHint: "已静置 · 按 P 开始进入商店",
    doorReadyHint: "靠近商店门 · 按 F 进入",
    channelHint: "正在进入商店…",
    insideHint: "商店内 · F 打开分区菜单 · P 离开（最长停留见服务端配置）",
    menuTitle: "商店",
    regionColors: ["#4CAF50", "#FF9800", "#9E9E9E", "#9E9E9E"],
    floorColor: "#ECEFF1",
    worldFootprintColor: "#90A4AE",
    worldFootprintAlpha: 0.35,
    worldDoorColor: "#FFC107",
    disableEdgeScrollInShop: true,
    doorInteractRadius: 1.5,
  },
  inventory: {
    title: "背包",
    useFoodLabel: "使用",
    equipAccessoryLabel: "装配",
    accessoryStubHint: "配件装配即将开放",
    emptyFoodHint: "没有食物",
    foodBuffHint: "使用后回血并加速（持续约 20 秒）",
  },
  visuals: {
    projectile: {
      localColor: "#FFB000",
      remoteColor: "#FF4466",
      outlineColor: "#1A1A1A",
      outlineWidth: 2,
      sizePx: 8,
    },
    drops: {
      goldColor: "#FFD700",
      // 约为先前放大尺寸的 1/4；颜色优先用被击毁 tile 的 colorKey
      goldSizeScale: 0.225,
      foodColor: "#44CC44",
      foodRadiusScale: 0.1125,
    },
    aim: {
      localColor: "#1A1A1A",
      localOutlineColor: "#FFFFFF",
      remoteColor: "#FF8888",
      lengthMultiplier: 1.25,
      lineWidth: 2,
      outlineWidth: 4,
      localDepth: 6,
      remoteDepth: 5,
      headAngle: 0.45,
      headLenMultiplier: 3.5,
      alpha: 0.95,
      remotePalette: ["#FF6666", "#66A3FF", "#FFCC66", "#CC66FF", "#66FFCC"],
    },
    channelRing: {
      outerRadiusScale: 1.6,
      thicknessPx: 3,
      lineWidth: 1,
      color: "#00BCD4",
      alpha: 0.9,
      depth: 7,
    },
    melee: {
      arcColor: "#CCCCCC",
      arcAlpha: 0.7,
      durationMs: 120,
      depth: 8,
    },
    resourceBomb: {
      color: "#FF6B6B",
      fillAlpha: 0.22,
      lineAlpha: 0.55,
      lineWidth: 2,
      depth: 9,
    },
    defaultGroundColor: "#808080",
  },
  phaser: {
    backgroundColor: "#1a1a2e",
    physicsDebug: false,
  },
  hud: {
    title: "像素大乱斗 · M2",
    controlsHint: "WASD 移动 · 1主武器 2副武器 3近战 · 空格定位 · 左键攻击 · R 换弹 · Tab 背包 · 滚轮缩放 · 鼠标贴边平移",
    playerIdDisplayLength: 8,
  },
  reservedColors: ["#00FF00", "#FFB000", "#FFFF00", "#FF0000", "#FF4466", "#FF5566"],
};

/** 运行时配置 — bootstrap 时从服务端加载并合并。 */
export const gameSettings: GameConfig = structuredClone(DEFAULT_GAME_CONFIG);

export function applyGameConfig(patch: Partial<GameConfig>): void {
  if (patch.tileSize !== undefined) gameSettings.tileSize = patch.tileSize;
  if (patch.camera) Object.assign(gameSettings.camera, patch.camera);
  if (patch.player) Object.assign(gameSettings.player, patch.player);
  if (patch.pickup) Object.assign(gameSettings.pickup, patch.pickup);
  if (patch.mapRendering) Object.assign(gameSettings.mapRendering, patch.mapRendering);
  if (patch.network) Object.assign(gameSettings.network, patch.network);
  if (patch.mapSelect) Object.assign(gameSettings.mapSelect, patch.mapSelect);
  if (patch.sync) Object.assign(gameSettings.sync, patch.sync);
  if (patch.spawn) {
    const { invincibleFx, ...rest } = patch.spawn;
    Object.assign(gameSettings.spawn, rest);
    if (invincibleFx) Object.assign(gameSettings.spawn.invincibleFx, invincibleFx);
  }
  if (patch.shop) Object.assign(gameSettings.shop, patch.shop);
  if (patch.inventory) Object.assign(gameSettings.inventory, patch.inventory);
  if (patch.visuals) {
    if (patch.visuals.projectile) Object.assign(gameSettings.visuals.projectile, patch.visuals.projectile);
    if (patch.visuals.drops) Object.assign(gameSettings.visuals.drops, patch.visuals.drops);
    if (patch.visuals.aim) Object.assign(gameSettings.visuals.aim, patch.visuals.aim);
    if (patch.visuals.channelRing) {
      Object.assign(gameSettings.visuals.channelRing, patch.visuals.channelRing);
    }
    if (patch.visuals.melee) Object.assign(gameSettings.visuals.melee, patch.visuals.melee);
    if (patch.visuals.resourceBomb) {
      gameSettings.visuals.resourceBomb = {
        ...(gameSettings.visuals.resourceBomb ?? {
          color: "#FF6B6B",
          fillAlpha: 0.22,
          lineAlpha: 0.55,
          lineWidth: 2,
          depth: 9,
        }),
        ...patch.visuals.resourceBomb,
      };
    }
    if (patch.visuals.defaultGroundColor !== undefined) {
      gameSettings.visuals.defaultGroundColor = patch.visuals.defaultGroundColor;
    }
  }
  if (patch.phaser) Object.assign(gameSettings.phaser, patch.phaser);
  if (patch.hud) Object.assign(gameSettings.hud, patch.hud);
  if (patch.reservedColors) gameSettings.reservedColors = patch.reservedColors;
}

export function hexToNumber(hex: string): number {
  return parseInt(hex.replace("#", ""), 16);
}

export function buildPhaserConfig(): Phaser.Types.Core.GameConfig {
  return {
    type: Phaser.AUTO,
    backgroundColor: gameSettings.phaser.backgroundColor,
    scale: {
      mode: Phaser.Scale.RESIZE,
      autoCenter: Phaser.Scale.CENTER_BOTH,
    },
    physics: {
      default: "arcade",
      arcade: { debug: gameSettings.phaser.physicsDebug },
    },
  };
}
