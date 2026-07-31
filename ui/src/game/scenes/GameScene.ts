import * as Phaser from "phaser";
import {
  fetchGameConfig,
  fetchMapColors,
  fetchMapInfo,
  fetchShopCatalog,
  fetchWeapons,
  setNetworkConfig,
} from "../network/api";
import { createGameSocket, type GameSocket } from "../network/ws";
import type {
  ColorDef,
  ConnectionStatus,
  GameCallbacks,
  HudState,
  MapInfo,
  PlayerSnapshot,
  ServerMessage,
  ShopCatalog,
  ShopInstanceInfo,
  WeaponDef,
} from "../types";
import { applyGameConfig, gameSettings, hexToNumber } from "../config/gameConfig";
import { CameraController } from "../systems/CameraController";
import { ChannelRing } from "../systems/ChannelRing";
import { DropManager } from "../systems/DropManager";
import { createMapRuntimeFromImage, loadMapImage, MapRuntime } from "../systems/MapRuntime";
import { MapRenderer } from "../systems/MapRenderer";
import { MeleeFx } from "../systems/MeleeFx";
import { PlayerController } from "../systems/PlayerController";
import { ProjectileManager } from "../systems/ProjectileManager";
import { RemotePlayerManager } from "../systems/RemotePlayerManager";
import { AimIndicatorManager } from "../systems/AimIndicator";
import { ShopRenderer } from "../systems/ShopRenderer";
import { WorldShopMarkers } from "../systems/WorldShopMarkers";
import { ResourceBombFx } from "../systems/ResourceBombFx";

type SpawnPhase = "selecting" | "countdown" | "alive";
type ShopPhase = "idle" | "stillReady" | "doorReady" | "channeling" | "inside" | "cancelled";

/** roomId = mapId（一图一房） */
function mapIdFromInit(data: { mapId?: string }): string {
  if (data.mapId) return data.mapId;
  const params = new URLSearchParams(window.location.search);
  return params.get("map") ?? "";
}

export class GameScene extends Phaser.Scene {
  private callbacks: GameCallbacks | null = null;
  private mapInfo: MapInfo | null = null;
  private colors: ColorDef[] = [];
  private playerColors = { local: "#00FF00", remote: "#FF0000" };
  private mapRuntime: MapRuntime | null = null;
  private mapRenderer: MapRenderer | null = null;
  private cameraController: CameraController | null = null;
  private dropManager: DropManager | null = null;
  private player: PlayerController | null = null;
  private remotePlayers: RemotePlayerManager | null = null;
  private projectiles: ProjectileManager | null = null;
  private aimIndicators: AimIndicatorManager | null = null;
  private shopRenderer: ShopRenderer | null = null;
  private worldShopMarkers: WorldShopMarkers | null = null;
  private channelRing: ChannelRing | null = null;
  private meleeFx: MeleeFx | null = null;
  private resourceBombFx: ResourceBombFx | null = null;
  private socket: GameSocket | null = null;
  private spawnMarker: Phaser.GameObjects.Rectangle | null = null;
  private localInvincibleGlow: Phaser.GameObjects.Arc | null = null;

  private selfId = "";
  private mapId = "";
  private roomId = "";
  private onlineCount = 0;
  private hp = 100;
  private maxHp = 100;
  private gold = 0;
  private food = 0;
  private ammoInMag = 0;
  private ammoReserve = 0;
  private reloadingUntil = 0;
  private speedBuffUntil = 0;
  private accessories: string[] = [];
  private weaponSlot = 3;
  private killStreak = 0;
  private killBuffStacks = 0;
  private berserk = false;
  private inventoryOpen = false;
  private weapon: WeaponDef | null = null;
  private weaponsList: WeaponDef[] = [];
  private lastAttackMs = 0;
  private joined = false;
  private connectionStatus: ConnectionStatus = "disconnected";

  private spawnPhase: SpawnPhase = "selecting";
  private countdownEndsAt = 0;
  private invincibleUntil = 0;
  /** 用 playerState 的 serverTime 估算与服务端时钟差 */
  private serverTimeOffsetMs = 0;

  private shops: ShopInstanceInfo[] = [];
  private shopCatalog: ShopCatalog | null = null;
  private shopPhase: ShopPhase = "idle";
  private shopId: string | null = null;
  private shopChannelEndsAt = 0;
  private shopChannelTotalMs = 0;
  private worldMapW = 0;
  private worldMapH = 0;
  private nearDoorHintActive = false;

  constructor() {
    super("GameScene");
  }

  init(data: { callbacks: GameCallbacks; mapId?: string }) {
    this.callbacks = data.callbacks;
    this.mapId = mapIdFromInit(data);
    this.roomId = this.mapId;
  }

  create() {
    this.input.mouse?.disableContextMenu();
    if (this.game.canvas) {
      this.game.canvas.setAttribute("tabindex", "1");
      this.game.canvas.focus();
    }
    void this.bootstrap();
  }

  private async bootstrap() {
    try {
      if (!this.mapId) {
        this.callbacks?.onHudUpdate({
          error: "缺少 mapId，请从选地图页进入",
          hint: "请返回选地图页",
        });
        return;
      }

      this.syncHud({ hint: "正在加载游戏配置…" });
      const [gameConfig, weapons, shopCatalog] = await Promise.all([
        fetchGameConfig(),
        fetchWeapons(),
        fetchShopCatalog(),
      ]);
      applyGameConfig(gameConfig);
      setNetworkConfig(gameSettings.network);
      this.weaponsList = weapons;
      this.shopCatalog = shopCatalog;
      this.weapon =
        weapons.find((w) => w.id === gameSettings.player.defaultWeaponId) ??
        weapons[0] ??
        null;

      this.syncHud({ hint: "正在连接服务端…" });
      this.mapInfo = await fetchMapInfo(this.mapId);
      this.syncHud({ hint: "正在获取地图配置…" });
      const colorConfig = await fetchMapColors();
      this.colors = colorConfig.tiles;
      this.playerColors = colorConfig.players;

      if (this.mapInfo.error || this.mapInfo.width === 0) {
        this.callbacks?.onHudUpdate({
          error: this.mapInfo.error ?? "地图不可用",
          hint: "请返回选地图页或使用地图编辑器创建",
        });
        return;
      }

      this.syncHud({ hint: "正在加载地图图片…" });
      const mapImg = await loadMapImage(this.mapInfo.mapUrl);

      this.syncHud({ hint: "正在解析地图…" });
      this.mapRuntime = await createMapRuntimeFromImage(
        this.mapInfo.width,
        this.mapInfo.height,
        mapImg,
        this.colors,
        (pct) => this.syncHud({ hint: `正在解析地图… ${pct}%` }),
      );

      this.setupWorld();
      this.connectNetwork();
    } catch (e) {
      const msg = e instanceof Error ? e.message : "加载失败";
      this.callbacks?.onHudUpdate({ error: msg });
    }
  }

  private setupWorld() {
    if (!this.mapInfo || !this.mapRuntime) return;

    const { width, height } = this.mapInfo;

    this.mapRenderer = new MapRenderer(
      this,
      this.mapRuntime,
      width,
      height,
      this.colors,
    );

    this.dropManager = new DropManager(this);
    this.projectiles = new ProjectileManager(
      this,
      this.weapon?.bulletSpeed ?? 14,
      this.weapon?.range ?? 16,
    );
    this.cameraController = new CameraController(this, width, height);
    this.remotePlayers = new RemotePlayerManager(this, this.playerColors.remote);
    this.aimIndicators = new AimIndicatorManager(this);
    this.shopRenderer = new ShopRenderer(this);
    this.worldShopMarkers = new WorldShopMarkers(this);
    this.channelRing = new ChannelRing(this);
    this.meleeFx = new MeleeFx(this);
    this.resourceBombFx = new ResourceBombFx(this);
    this.worldMapW = width;
    this.worldMapH = height;

    // 本地角色先隐藏，等选点倒计时结束后再显示
    const spawn = this.findSpawnTile(width, height);
    this.player = new PlayerController(
      this,
      spawn.x,
      spawn.y,
      hexToNumber(this.playerColors.local),
    );
    this.player.sprite.setVisible(false);

    const spriteSize = gameSettings.tileSize * gameSettings.player.spriteScale;
    const fx = gameSettings.spawn.invincibleFx;
    this.localInvincibleGlow = this.add
      .circle(0, 0, (spriteSize / 2) * fx.glowScale, hexToNumber(fx.glowColor), fx.glowAlpha)
      .setDepth(4)
      .setVisible(false);

    this.cameraController.centerOnWorldPoint(
      (width / 2) * gameSettings.tileSize,
      (height / 2) * gameSettings.tileSize,
    );
    this.mapRenderer.updateVisible(this.cameras.main);

    this.input.on("pointerdown", (pointer: Phaser.Input.Pointer) => {
      if (!pointer.leftButtonDown()) return;
      this.game.canvas?.focus();
      if (this.spawnPhase === "selecting" || this.spawnPhase === "countdown") {
        this.trySelectSpawn(pointer);
        return;
      }
      if (this.shopPhase === "inside" || this.shopPhase === "channeling") return;
      if (!this.player || !this.projectiles) return;
      this.fireAtPointer(pointer);
    });

    this.input.keyboard?.on("keydown-P", () => {
      if (this.spawnPhase !== "alive" || this.hp <= 0) return;
      this.socket?.sendShopToggle();
    });
    this.input.keyboard?.on("keydown-F", () => {
      this.onDoorOrMenuKey();
    });
    this.input.keyboard?.on("keydown-R", () => {
      if (this.spawnPhase !== "alive" || this.hp <= 0) return;
      if (this.shopPhase === "inside" || this.shopPhase === "channeling") return;
      this.socket?.sendReload();
    });
    this.input.keyboard?.on("keydown-ONE", () => this.selectWeaponSlot(1));
    this.input.keyboard?.on("keydown-TWO", () => this.selectWeaponSlot(2));
    this.input.keyboard?.on("keydown-THREE", () => this.selectWeaponSlot(3));
    this.input.keyboard?.on("keydown-TAB", (ev: KeyboardEvent) => {
      ev.preventDefault();
      if (this.spawnPhase !== "alive" || this.hp <= 0) return;
      this.toggleInventory();
    });
    this.input.keyboard?.on("keydown-SPACE", (ev: KeyboardEvent) => {
      ev.preventDefault();
      this.recenterOnPlayer();
    });

    this.syncHud({ hint: "正在连接房间…" });
  }

  /** 空格：镜头尽量居中到本地角色；贴边时钳制在地图内，保证角色在视野中 */
  private recenterOnPlayer() {
    if (!this.cameraController) return;
    if (this.shopPhase === "inside") {
      if (!this.player || this.hp <= 0) return;
      this.cameraController.snapCenterOn(
        this.player.getWorldX(),
        this.player.getWorldY(),
      );
      return;
    }
    if (this.spawnPhase === "selecting") return;
    if (this.spawnPhase === "countdown" && this.spawnMarker) {
      this.cameraController.snapCenterOn(this.spawnMarker.x, this.spawnMarker.y);
      return;
    }
    if (!this.player || this.hp <= 0) return;
    this.cameraController.snapCenterOn(
      this.player.getWorldX(),
      this.player.getWorldY(),
    );
  }

  private connectNetwork() {
    this.roomId = this.mapId;
    this.socket = createGameSocket({
      onConnectionChange: (status, detail) => {
        this.connectionStatus = status;
        if (status === "error" || status === "disconnected") {
          this.syncHud({
            error: detail,
            hint: status === "disconnected" ? "与服务器断开连接" : undefined,
          });
        } else if (status === "connecting") {
          this.syncHud({ hint: "正在连接…", error: undefined });
        }
      },
      onMessage: (msg) => this.handleServerMessage(msg),
    });
    this.socket.connect(this.roomId);
  }

  private handleServerMessage(msg: ServerMessage) {
    switch (msg.type) {
      case "roomState":
        this.onRoomState(msg);
        break;
      case "playerJoin":
        if (msg.player.id !== this.selfId) {
          this.remotePlayers?.upsert(msg.player);
          this.updateRemoteAim(msg.player);
        } else {
          this.applySelfSnapshot(msg.player, true);
        }
        break;
      case "playerLeave":
        this.remotePlayers?.remove(msg.playerId);
        this.aimIndicators?.removeRemote(msg.playerId);
        break;
      case "playerState":
        this.serverTimeOffsetMs = msg.serverTime - Date.now();
        this.onPlayerState(msg.players);
        break;
      case "mapCellDestroyed": {
        const prevColor = this.mapRuntime?.getCell(msg.x, msg.y)?.colorKey;
        this.applyCellDestroyed(msg.x, msg.y);
        // 必须带服务端 dropId，才能与拾取 dropRemoved 对齐
        this.dropManager?.spawnFromCellDestroyed(
          msg.x,
          msg.y,
          msg.dropType,
          msg.dropAmount,
          msg.dropId,
          prevColor,
        );
        break;
      }
      case "mapCellRestored":
        this.applyCellRestored(msg.x, msg.y, msg.colorKey);
        break;
      case "resourceBombWarning":
        this.resourceBombFx?.addWarning(
          msg.bombId,
          msg.x,
          msg.y,
          msg.radius,
          msg.endsAt,
        );
        break;
      case "dropSpawned":
        this.dropManager?.spawnFromServer(msg.drop);
        break;
      case "dropRemoved": {
        const id =
          msg.dropId ||
          (msg as { drop_id?: string }).drop_id ||
          "";
        if (id) this.dropManager?.removeById(id);
        break;
      }
      case "damageEvent":
        this.onDamageEvent(msg);
        break;
      case "spawnPhase":
        this.onSpawnPhase(msg);
        break;
      case "shopPhase":
        this.onShopPhase(msg);
        break;
      case "meleeSwing":
        this.meleeFx?.play(
          msg.x * gameSettings.tileSize,
          msg.y * gameSettings.tileSize,
          msg.aimAngle,
          msg.range,
        );
        break;
      case "projectileSpawned":
        this.projectiles?.spawnFromServer(
          msg.bulletId,
          msg.ownerId,
          this.selfId,
          msg.x,
          msg.y,
          msg.vx,
          msg.vy,
          msg.range,
        );
        break;
      case "projectileRemoved":
        this.projectiles?.removeById(msg.bulletId);
        break;
      case "error":
        this.syncHud({ error: `${msg.code}: ${msg.message}` });
        break;
      default:
        break;
    }
  }

  private onSpawnPhase(msg: Extract<ServerMessage, { type: "spawnPhase" }>) {
    this.spawnPhase = msg.phase;

    if (msg.phase === "selecting") {
      this.hp = 0;
      this.invincibleUntil = 0;
      this.countdownEndsAt = 0;
      this.player?.sprite.setVisible(false);
      this.localInvincibleGlow?.setVisible(false);
      this.clearSpawnMarker();
      this.exitShopView();
      this.channelRing?.hide();
      this.syncHud({
        hint: gameSettings.spawn.selectHint,
        spawnCountdownSec: undefined,
        error: undefined,
      });
      return;
    }

    if (msg.phase === "countdown") {
      this.countdownEndsAt = msg.countdownEndsAt ?? 0;
      const tx = Math.floor(msg.x ?? 0);
      const ty = Math.floor(msg.y ?? 0);
      this.showSpawnMarker(tx, ty);
      if (this.player && msg.x !== undefined && msg.y !== undefined) {
        this.player.setPosition(msg.x, msg.y);
      }
      this.player?.sprite.setVisible(false);
      this.localInvincibleGlow?.setVisible(false);
      this.syncHud({
        hint: gameSettings.spawn.countdownHint,
        error: undefined,
      });
      return;
    }

    // alive
    this.countdownEndsAt = 0;
    this.invincibleUntil = msg.invincibleUntil ?? 0;
    this.clearSpawnMarker();
    this.player?.sprite.setVisible(true);
    this.syncHud({
      hint: gameSettings.hud.controlsHint,
      spawnCountdownSec: undefined,
      error: undefined,
    });
  }

  private onShopPhase(msg: Extract<ServerMessage, { type: "shopPhase" }>) {
    this.shopPhase = msg.phase;
    if (msg.phase === "stillReady") {
      this.channelRing?.hide();
      this.syncHud({ hint: gameSettings.shop.stillReadyHint, error: undefined });
      return;
    }
    if (msg.phase === "doorReady") {
      this.channelRing?.hide();
      this.syncHud({ hint: gameSettings.shop.doorReadyHint, error: undefined });
      return;
    }
    if (msg.phase === "channeling") {
      this.shopChannelEndsAt = msg.endsAt ?? 0;
      this.shopId = msg.shopId ?? null;
      const remain = Math.max(1, this.shopChannelEndsAt - this.estimatedServerNow());
      this.shopChannelTotalMs = remain;
      this.channelRing?.show(this.shopChannelEndsAt, this.shopChannelTotalMs, () => ({
        x: this.player?.getWorldX() ?? 0,
        y: this.player?.getWorldY() ?? 0,
      }));
      this.syncHud({ hint: gameSettings.shop.channelHint, error: undefined });
      return;
    }
    if (msg.phase === "inside") {
      this.shopId = msg.shopId ?? null;
      this.shopChannelEndsAt = msg.endsAt ?? 0;
      this.channelRing?.hide();
      this.enterShopView();
      this.syncHud({
        hint: gameSettings.shop.insideHint,
        shopChannelSec: undefined,
        error: undefined,
      });
      return;
    }
    // idle / cancelled
    this.shopChannelEndsAt = 0;
    this.channelRing?.hide();
    if (msg.phase === "cancelled" || msg.phase === "idle") {
      const wasInside = this.shopRenderer?.getShop() != null;
      this.exitShopView();
      if (wasInside || msg.phase === "idle") {
        this.syncHud({
          hint: gameSettings.hud.controlsHint,
          shopMenuOpen: false,
          shopChannelSec: undefined,
        });
      } else if (msg.phase === "cancelled") {
        this.syncHud({
          hint: "进入商店已取消",
          shopChannelSec: undefined,
        });
      }
    }
  }

  private enterShopView() {
    const shop = this.shops.find((s) => s.id === this.shopId);
    if (!shop || !this.cameraController) return;
    this.hideWorldMap(true);
    this.worldShopMarkers?.setVisible(false);
    this.shopRenderer?.show(shop);
    this.cameraController.setMapSize(shop.width, shop.height);
    this.cameraController.fitToMap();
    this.cameraController.setEdgeScrollEnabled(!gameSettings.shop.disableEdgeScrollInShop);
    this.dropManager?.syncFromServer([]);
  }

  private exitShopView() {
    this.closeShopMenu();
    this.shopRenderer?.hide();
    this.shopId = null;
    this.shopPhase = "idle";
    this.hideWorldMap(false);
    this.worldShopMarkers?.setVisible(true);
    if (this.cameraController && this.worldMapW > 0) {
      this.cameraController.setMapSize(this.worldMapW, this.worldMapH);
      this.cameraController.setEdgeScrollEnabled(true);
      if (this.player) {
        this.cameraController.centerOnWorldPoint(
          this.player.getWorldX(),
          this.player.getWorldY(),
        );
      }
    }
  }

  private hideWorldMap(hide: boolean) {
    this.mapRenderer?.setChunksVisible(!hide);
  }

  /** F：近门且不在店内 → 门禁进店；店内 → 分区菜单 */
  private onDoorOrMenuKey() {
    if (this.spawnPhase !== "alive" || this.hp <= 0) return;
    if (this.shopPhase === "inside") {
      this.tryOpenShopMenu();
      return;
    }
    if (this.shopPhase === "channeling") return;
    if (!this.player || !this.worldShopMarkers) return;
    const nearId = this.worldShopMarkers.findNearDoor(
      this.player.tileX,
      this.player.tileY,
      gameSettings.shop.doorInteractRadius,
    );
    if (nearId) {
      this.socket?.sendShopDoorEnter(nearId);
    }
  }

  private tryOpenShopMenu() {
    if (this.shopPhase !== "inside" || !this.player || !this.shopCatalog) return;
    const shop = this.shopRenderer?.getShop();
    if (!shop) return;
    const region = this.shopRenderer!.regionAt(this.player.tileX, this.player.tileY);
    const zone = this.shopCatalog.zones.find((z) => z.regionIndex === region);
    if (!zone) {
      this.syncHud({ error: "此区域暂无商店（预留）" });
      return;
    }
    this.syncHud({
      shopMenuOpen: true,
      shopMenuTitle: zone.label,
      shopMenuItems: zone.items,
      error: undefined,
    });
  }

  closeShopMenu() {
    this.syncHud({ shopMenuOpen: false, shopMenuItems: undefined });
  }

  buyShopItem(itemId: string) {
    this.socket?.sendShopBuy(itemId);
  }

  toggleInventory() {
    this.inventoryOpen = !this.inventoryOpen;
    this.syncHud({ inventoryOpen: this.inventoryOpen });
  }

  setInventoryOpen(open: boolean) {
    this.inventoryOpen = open;
    this.syncHud({ inventoryOpen: this.inventoryOpen });
  }

  useFood() {
    this.socket?.sendUseItem("food");
  }

  private selectWeaponSlot(slot: number) {
    if (this.spawnPhase !== "alive" || this.hp <= 0) return;
    if (this.shopPhase === "inside" || this.shopPhase === "channeling") return;
    this.socket?.sendSelectWeaponSlot(slot);
  }

  private trySelectSpawn(pointer: Phaser.Input.Pointer) {
    if (!this.mapRuntime || !this.socket || !this.mapInfo) return;
    if (this.socket.getStatus() !== "connected") return;

    const world = this.cameras.main.getWorldPoint(pointer.x, pointer.y);
    const tx = Math.floor(world.x / gameSettings.tileSize);
    const ty = Math.floor(world.y / gameSettings.tileSize);

    if (tx < 0 || ty < 0 || tx >= this.mapInfo.width || ty >= this.mapInfo.height) {
      this.syncHud({ error: "点击位置超出地图" });
      return;
    }
    if (this.mapRuntime.blocksMovement(tx, ty)) {
      this.syncHud({ error: "该格无法出生（障碍物）" });
      return;
    }

    this.showSpawnMarker(tx, ty);
    this.socket.sendSelectSpawn(tx, ty);
    this.syncHud({ error: undefined, hint: gameSettings.spawn.countdownHint });
  }

  private showSpawnMarker(tileX: number, tileY: number) {
    const ts = gameSettings.tileSize;
    const color = hexToNumber(gameSettings.spawn.markerColor);
    if (!this.spawnMarker) {
      this.spawnMarker = this.add
        .rectangle(0, 0, ts * 0.9, ts * 0.9, color, 0.35)
        .setStrokeStyle(2, color, 0.9)
        .setDepth(4);
    }
    this.spawnMarker.setPosition((tileX + 0.5) * ts, (tileY + 0.5) * ts);
    this.spawnMarker.setVisible(true);
  }

  private clearSpawnMarker() {
    this.spawnMarker?.setVisible(false);
  }

  private onRoomState(msg: Extract<ServerMessage, { type: "roomState" }>) {
    this.selfId = msg.selfId;
    this.joined = true;
    this.serverTimeOffsetMs = msg.serverTime - Date.now();

    for (const cell of msg.destroyedCells) {
      this.applyCellDestroyed(cell.x, cell.y);
    }

    this.dropManager?.syncFromServer(msg.drops);

    if (msg.shops) {
      this.shops = msg.shops.map((s) => ({
        ...s,
        worldX: s.worldX ?? 0,
        worldY: s.worldY ?? 0,
        doors: s.doors ?? [],
      }));
      this.worldShopMarkers?.setShops(this.shops);
      this.mapRuntime?.setShopFootprints(this.shops);
    }

    const selfSnap = msg.players.find((p) => p.id === this.selfId);
    if (selfSnap && this.player) {
      this.applySelfSnapshot(selfSnap, true);
    } else {
      // 尚未出生：进入选点
      this.hp = 0;
      this.player?.sprite.setVisible(false);
      this.spawnPhase = "selecting";
    }

    this.syncRemotes(msg.players);

    this.onlineCount = msg.players.filter((p) => p.hp > 0).length;
    this.syncHud({
      roomId: msg.roomId,
      playerId: this.selfId.slice(0, gameSettings.hud.playerIdDisplayLength),
      onlineCount: this.onlineCount,
      hint:
        this.spawnPhase === "alive"
          ? gameSettings.hud.controlsHint
          : gameSettings.spawn.selectHint,
      error: undefined,
    });
  }

  private onDamageEvent(msg: Extract<ServerMessage, { type: "damageEvent" }>) {
    if (msg.targetId === this.selfId) {
      this.hp = msg.newHp;
      if (msg.newHp <= 0) {
        this.player?.sprite.setVisible(false);
        this.localInvincibleGlow?.setVisible(false);
        this.spawnPhase = "selecting";
        this.channelRing?.hide();
      } else {
        this.player?.sprite.setVisible(true);
      }
      this.syncHud();
    } else if (msg.newHp <= 0) {
      this.remotePlayers?.remove(msg.targetId);
      this.aimIndicators?.removeRemote(msg.targetId);
    }
  }

  private onPlayerState(players: PlayerSnapshot[]) {
    const selfSnap = players.find((p) => p.id === this.selfId);
    if (selfSnap) this.applySelfSnapshot(selfSnap, false);

    this.syncRemotes(players);

    this.onlineCount = players.filter((p) => p.hp > 0).length;
    this.syncHud({ onlineCount: this.onlineCount });
  }

  private syncRemotes(players: PlayerSnapshot[]) {
    const myShop = this.shopId;
    const visible = players.filter((p) => {
      if (p.id === this.selfId) return false;
      if (myShop) return p.shopId === myShop;
      return !p.shopId;
    });
    this.remotePlayers?.syncFromSnapshots(
      visible.map((p) => ({ ...p })),
      this.selfId,
    );
    for (const p of visible) {
      if (p.hp > 0) this.updateRemoteAim(p);
    }
  }

  private updateRemoteAim(p: PlayerSnapshot) {
    this.aimIndicators?.updateRemote(
      p.id,
      p.x * gameSettings.tileSize,
      p.y * gameSettings.tileSize,
      p.aimAngle,
    );
  }

  private applySelfSnapshot(snap: PlayerSnapshot, snapImmediate: boolean) {
    const prevGold = this.gold;
    const prevFood = this.food;
    this.hp = snap.hp;
    this.maxHp = snap.maxHp;
    this.gold = snap.gold;
    this.food = snap.food;
    this.ammoInMag = snap.ammoInMag ?? 0;
    this.ammoReserve = snap.ammoReserve ?? 0;
    this.reloadingUntil = snap.reloadingUntil ?? 0;
    this.speedBuffUntil = snap.speedBuffUntil ?? 0;
    this.accessories = snap.accessories ?? [];
    this.invincibleUntil = snap.invincibleUntil ?? 0;
    this.weaponSlot = snap.weaponSlot ?? this.weaponSlot;
    this.killStreak = snap.killStreak ?? 0;
    this.killBuffStacks = snap.killBuffStacks ?? 0;
    this.berserk = snap.berserk ?? false;
    if (snap.weaponId) {
      this.weapon = this.weaponsList.find((w) => w.id === snap.weaponId) ?? this.weapon;
    }

    // 拾取入账后若 dropRemoved 丢包，按角色附近清掉落表现，避免「捡了还在」
    if ((this.gold > prevGold || this.food > prevFood) && this.player) {
      this.dropManager?.removeNear(this.player.tileX, this.player.tileY, 2.5);
    }

    if (!this.player) return;

    if (snap.hp <= 0) {
      this.player.sprite.setVisible(false);
      this.localInvincibleGlow?.setVisible(false);
      return;
    }
    this.player.sprite.setVisible(true);
    this.spawnPhase = "alive";

    // 引导中冻结本地预测：只跟权威位置
    if (this.shopPhase === "channeling" || snapImmediate) {
      this.player.setPosition(snap.x, snap.y);
    } else {
      const dx = Math.abs(this.player.tileX - snap.x);
      const dy = Math.abs(this.player.tileY - snap.y);
      const { correctionThreshold, correctionLerp } = gameSettings.sync;
      if (dx > correctionThreshold || dy > correctionThreshold) {
        const nx = Phaser.Math.Linear(this.player.tileX, snap.x, correctionLerp);
        const ny = Phaser.Math.Linear(this.player.tileY, snap.y, correctionLerp);
        this.player.setPosition(nx, ny);
      }
    }
    this.syncHud();
  }

  private applyCellDestroyed(x: number, y: number) {
    if (!this.mapRuntime?.inBounds(x, y)) return;
    this.mapRuntime.markDestroyed(x, y);
    this.mapRenderer?.updateCell(x, y);
  }

  private applyCellRestored(x: number, y: number, colorKey: string) {
    if (!this.mapRuntime?.inBounds(x, y)) return;
    this.mapRuntime.restoreCell(x, y, colorKey);
    this.mapRenderer?.updateCell(x, y);
  }

  private fireAtPointer(pointer: Phaser.Input.Pointer) {
    if (!this.player || !this.projectiles || !this.socket || this.hp <= 0 || !this.weapon) return;
    if (this.spawnPhase !== "alive") return;
    if (this.shopPhase === "inside" || this.shopPhase === "channeling") return;

    const now = this.time.now;
    const minInterval = 1000 / this.weapon.fireRate;
    if (now - this.lastAttackMs < minInterval) return;

    const px = this.player.getWorldX();
    const py = this.player.getWorldY();
    const world = this.cameras.main.getWorldPoint(pointer.x, pointer.y);
    this.aimIndicators?.updateLocal(px, py, world.x, world.y);

    const fallbackDir = this.aimIndicators?.getLocalAimDirection() ?? { x: 1, y: 0 };
    const aimAngle =
      this.aimIndicators?.getLocalAimAngle() ?? Math.atan2(fallbackDir.y, fallbackDir.x);
    this.socket.sendAttack(aimAngle);
    this.lastAttackMs = now;
  }

  private lastCountdownSec = -1;

  private estimatedServerNow(): number {
    return Date.now() + this.serverTimeOffsetMs;
  }

  private applyLocalInvincibleFx(serverNow: number) {
    if (!this.player || !this.localInvincibleGlow) return;
    const inv = this.invincibleUntil > serverNow;
    const fx = gameSettings.spawn.invincibleFx;
    if (!inv || !this.player.sprite.visible) {
      this.player.sprite.setAlpha(1);
      this.localInvincibleGlow.setVisible(false);
      return;
    }
    this.localInvincibleGlow.setPosition(this.player.getWorldX(), this.player.getWorldY());
    this.localInvincibleGlow.setVisible(true);
    this.localInvincibleGlow.setAlpha(fx.glowAlpha);
    const phase = Math.floor(serverNow / fx.blinkMs) % 2;
    this.player.sprite.setAlpha(phase === 0 ? fx.blinkAlphaMax : fx.blinkAlphaMin);
  }

  update(_time: number, delta: number) {
    const dt = delta / 1000;
    this.cameraController?.update(dt);

    const serverNow = this.estimatedServerNow();

    if (this.spawnPhase === "countdown" && this.countdownEndsAt > 0) {
      const remainMs = Math.max(0, this.countdownEndsAt - serverNow);
      const sec = Math.ceil(remainMs / 1000);
      if (sec !== this.lastCountdownSec) {
        this.lastCountdownSec = sec;
        this.syncHud({
          spawnCountdownSec: sec,
          hint: `${gameSettings.spawn.countdownHint} ${sec}s`,
        });
      }
    } else {
      this.lastCountdownSec = -1;
    }

    if (this.shopPhase === "channeling" && this.shopChannelEndsAt > 0) {
      const remainMs = Math.max(0, this.shopChannelEndsAt - serverNow);
      const sec = Math.ceil(remainMs / 1000);
      this.syncHud({
        shopChannelSec: sec,
        hint: `${gameSettings.shop.channelHint} ${sec}s`,
      });
      this.channelRing?.update(serverNow);
    }

    if (this.shopPhase === "inside" && this.shopChannelEndsAt > 0) {
      const remainMs = Math.max(0, this.shopChannelEndsAt - serverNow);
      const sec = Math.ceil(remainMs / 1000);
      this.syncHud({
        hint: `${gameSettings.shop.insideHint} · 剩余 ${sec}s`,
      });
    }

    this.resourceBombFx?.update(serverNow, this.shopPhase !== "inside");

    // 近门本地提示（服务端 doorReady / stillReady 优先）
    if (
      this.spawnPhase === "alive" &&
      this.hp > 0 &&
      this.player &&
      (this.shopPhase === "idle" || this.shopPhase === "doorReady")
    ) {
      const nearId = this.worldShopMarkers?.findNearDoor(
        this.player.tileX,
        this.player.tileY,
        gameSettings.shop.doorInteractRadius,
      );
      const near = !!nearId;
      if (near !== this.nearDoorHintActive) {
        this.nearDoorHintActive = near;
        this.syncHud({
          hint: near ? gameSettings.shop.doorReadyHint : gameSettings.hud.controlsHint,
        });
      }
    } else if (this.nearDoorHintActive) {
      this.nearDoorHintActive = false;
    }

    if (this.player && this.hp > 0 && this.spawnPhase === "alive") {
      const channeling = this.shopPhase === "channeling";
      const others = this.remotePlayers?.getPositions() ?? [];
      const shop = this.shopRenderer?.getShop();

      if (!channeling) {
        if (shop) {
          this.player.updateInBounds(dt, shop.width, shop.height, others);
        } else if (this.mapRuntime) {
          this.player.update(dt, this.mapRuntime, others);
        }
      }

      this.applyLocalInvincibleFx(serverNow);

      const pointer = this.input.activePointer;
      const world = this.cameras.main.getWorldPoint(pointer.x, pointer.y);
      this.aimIndicators?.updateLocal(
        this.player.getWorldX(),
        this.player.getWorldY(),
        world.x,
        world.y,
      );

      if (this.joined && this.socket?.getStatus() === "connected" && this.aimIndicators) {
        const aimAngle = this.aimIndicators.getLocalAimAngle();
        if (channeling) {
          this.socket.sendInput(0, 0, aimAngle);
        } else {
          const { moveX, moveY } = this.player.getMoveInput();
          this.socket.sendInput(moveX, moveY, aimAngle);
        }
      }
    }

    this.remotePlayers?.interpolate(dt, serverNow);
    if (this.mapRuntime && this.shopPhase !== "inside") {
      this.projectiles?.update(dt, this.mapRuntime);
    }
    if (this.shopPhase !== "inside") {
      this.mapRenderer?.updateVisible(this.cameras.main);
    }
  }

  private findSpawnTile(width: number, height: number): { x: number; y: number } {
    if (!this.mapRuntime) return { x: Math.floor(width / 2), y: Math.floor(height / 2) };

    const cx = Math.floor(width / 2);
    const cy = Math.floor(height / 2);
    if (!this.mapRuntime.blocksMovement(cx, cy)) return { x: cx, y: cy };
    const maxRadius = Math.min(
      gameSettings.sync.spawnSearchMaxRadius,
      Math.max(width, height),
    );
    for (let r = 1; r < maxRadius; r++) {
      for (let y = cy - r; y <= cy + r; y++) {
        for (let x = cx - r; x <= cx + r; x++) {
          if (
            x >= 0 &&
            x < width &&
            y >= 0 &&
            y < height &&
            !this.mapRuntime.blocksMovement(x, y)
          ) {
            return { x, y };
          }
        }
      }
    }
    return { x: cx, y: cy };
  }

  private syncHud(partial?: Partial<HudState>) {
    const serverNow = this.estimatedServerNow();
    this.callbacks?.onHudUpdate({
      hp: this.hp,
      maxHp: this.maxHp,
      gold: this.gold,
      food: this.food,
      weaponName: this.weapon?.name ?? "—",
      weaponRanged: this.weapon?.type === "ranged",
      weaponSlot: this.weaponSlot,
      killStreak: this.killStreak,
      killBuffStacks: this.killBuffStacks,
      berserk: this.berserk,
      ammoInMag: this.ammoInMag,
      ammoReserve: this.ammoReserve,
      reloading: this.reloadingUntil > serverNow,
      inventoryOpen: this.inventoryOpen,
      accessories: this.accessories,
      speedBuffUntil: this.speedBuffUntil,
      connectionStatus: this.connectionStatus,
      roomId: this.roomId,
      playerId: this.selfId
        ? this.selfId.slice(0, gameSettings.hud.playerIdDisplayLength)
        : undefined,
      onlineCount: this.onlineCount || undefined,
      ...partial,
    });
  }

  shutdown() {
    this.socket?.disconnect();
    this.spawnMarker?.destroy();
    this.localInvincibleGlow?.destroy();
    this.channelRing?.destroy();
    this.meleeFx?.destroy();
    this.resourceBombFx?.destroy();
    this.worldShopMarkers?.destroy();
    this.shopRenderer?.destroy();
    this.mapRenderer?.destroy();
    this.dropManager?.destroy();
    this.projectiles?.destroy();
    this.aimIndicators?.destroy();
    this.remotePlayers?.destroy();
  }
}
