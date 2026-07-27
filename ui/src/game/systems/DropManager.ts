import * as Phaser from "phaser";
import { gameSettings, hexToNumber } from "../config/gameConfig";
import type { DropSnapshot, DropType } from "../types";

interface DropEntity {
  id: string;
  sprite: Phaser.GameObjects.Shape;
  type: DropType;
  amount: number;
  tileX: number;
  tileY: number;
}

function resolveDropType(snap: DropSnapshot): DropType | undefined {
  const raw = snap.dropType ?? (snap as { type?: DropType }).type;
  if (raw === "gold" || raw === "food" || raw === "none") return raw;
  return undefined;
}

/** Server-authoritative drop visuals — no local pickup logic. */
export class DropManager {
  private scene: Phaser.Scene;
  private drops = new Map<string, DropEntity>();
  /** 击毁格 → 已生成的掉落 id，用于 dropSpawned / mapCellDestroyed 去重 */
  private cellDropIds = new Map<string, string>();

  constructor(scene: Phaser.Scene) {
    this.scene = scene;
  }

  private cellKey(tileX: number, tileY: number): string {
    return `${Math.floor(tileX)},${Math.floor(tileY)}`;
  }

  syncFromServer(snapshots: DropSnapshot[]): void {
    const seen = new Set<string>();
    for (const snap of snapshots) {
      seen.add(snap.id);
      if (!this.drops.has(snap.id)) {
        this.spawnFromServer(snap);
      }
    }
    for (const id of this.drops.keys()) {
      if (!seen.has(id)) this.removeById(id);
    }
  }

  /**
   * 击毁瞬间表现：必须带服务端 dropId，才能与 dropRemoved / 拾取对齐。
   */
  spawnFromCellDestroyed(
    tileX: number,
    tileY: number,
    dropType: string,
    dropAmount: number,
    dropId?: string,
    colorKey?: string,
  ): void {
    if (!dropId) return;
    if (dropType !== "gold" && dropType !== "food") return;
    if (dropAmount <= 0) return;
    const key = this.cellKey(tileX, tileY);
    if (this.cellDropIds.has(key)) return;
    if (this.findNearCell(tileX, tileY)) return;

    this.spawnFromServer({
      id: dropId,
      dropType: dropType as DropType,
      amount: dropAmount,
      x: tileX + 0.5,
      y: tileY + 0.5,
      colorKey,
    });
  }

  spawnFromServer(snap: DropSnapshot): void {
    const dropType = resolveDropType(snap);
    if (!dropType || dropType === "none" || snap.amount <= 0) return;

    const key = this.cellKey(snap.x, snap.y);
    const existingId = this.cellDropIds.get(key);
    if (existingId && existingId !== snap.id) {
      this.removeById(existingId);
    }
    this.removeById(snap.id);

    const ts = gameSettings.tileSize;
    const { goldSizeScale, foodRadiusScale } = gameSettings.visuals.drops;
    const fill = hexToNumber(
      snap.colorKey ||
        (dropType === "gold"
          ? gameSettings.visuals.drops.goldColor
          : gameSettings.visuals.drops.foodColor),
    );
    const wx = snap.x * ts;
    const wy = snap.y * ts;
    const sprite =
      dropType === "gold"
        ? this.scene.add
            .rectangle(wx, wy, ts * goldSizeScale, ts * goldSizeScale, fill)
            .setOrigin(0.5)
        : this.scene.add.circle(wx, wy, ts * foodRadiusScale, fill);

    sprite.setDepth(10);
    this.drops.set(snap.id, {
      id: snap.id,
      sprite,
      type: dropType,
      amount: snap.amount,
      tileX: snap.x,
      tileY: snap.y,
    });
    this.cellDropIds.set(key, snap.id);
  }

  private findNearCell(tileX: number, tileY: number): DropEntity | undefined {
    for (const drop of this.drops.values()) {
      if (Math.floor(drop.tileX) === tileX && Math.floor(drop.tileY) === tileY) {
        return drop;
      }
    }
    return undefined;
  }

  removeById(dropId: string): void {
    const drop = this.drops.get(dropId);
    if (drop) {
      drop.sprite.destroy();
      this.drops.delete(dropId);
      const key = this.cellKey(drop.tileX, drop.tileY);
      if (this.cellDropIds.get(key) === dropId) {
        this.cellDropIds.delete(key);
      }
    }
  }

  /** 拾取入账后的表现兜底：清角色附近掉落精灵 */
  removeNear(tileX: number, tileY: number, radiusTiles: number): void {
    for (const drop of [...this.drops.values()]) {
      const dx = drop.tileX - tileX;
      const dy = drop.tileY - tileY;
      if (dx * dx + dy * dy <= radiusTiles * radiusTiles) {
        this.removeById(drop.id);
      }
    }
  }

  clear(): void {
    for (const id of [...this.drops.keys()]) this.removeById(id);
    this.cellDropIds.clear();
  }

  destroy(): void {
    this.clear();
  }
}
