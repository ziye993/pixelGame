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
  const raw =
    snap.dropType ??
    (snap as { type?: DropType }).type;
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
   * 击毁瞬间表现（M2：mapCellDestroyed 即可画出掉落）。
   * 若同格已有 dropSpawned，则跳过，避免双份。
   * dropId 有值时用服务端权威 id，便于后续 dropRemoved。
   */
  spawnFromCellDestroyed(
    tileX: number,
    tileY: number,
    dropType: string,
    dropAmount: number,
    dropId?: string,
  ): void {
    if (dropType !== "gold" && dropType !== "food") return;
    if (dropAmount <= 0) return;
    const key = this.cellKey(tileX, tileY);
    if (this.cellDropIds.has(key)) return;
    if (this.findNearCell(tileX, tileY)) return;

    const id = dropId ?? `pending:${key}`;
    this.spawnFromServer({
      id,
      dropType: dropType as DropType,
      amount: dropAmount,
      x: tileX + 0.5,
      y: tileY + 0.5,
    });
  }

  spawnFromServer(snap: DropSnapshot): void {
    const dropType = resolveDropType(snap);
    if (!dropType || dropType === "none" || snap.amount <= 0) return;

    const key = this.cellKey(snap.x, snap.y);
    const existingId = this.cellDropIds.get(key);
    // 权威 dropSpawned 到来时，替换同格 pending 表现物
    if (existingId && existingId !== snap.id) {
      this.removeById(existingId);
    }
    this.removeById(snap.id);

    const ts = gameSettings.tileSize;
    const { goldColor, goldSizeScale, foodColor, foodRadiusScale, outlineColor, outlineWidth } =
      gameSettings.visuals.drops;
    const wx = snap.x * ts;
    const wy = snap.y * ts;
    const stroke = hexToNumber(outlineColor);
    const sprite =
      dropType === "gold"
        ? this.scene.add
            .rectangle(wx, wy, ts * goldSizeScale, ts * goldSizeScale, hexToNumber(goldColor))
            .setOrigin(0.5)
            .setStrokeStyle(outlineWidth, stroke, 1)
        : this.scene.add
            .circle(wx, wy, ts * foodRadiusScale, hexToNumber(foodColor))
            .setStrokeStyle(outlineWidth, stroke, 1);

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

  clear(): void {
    for (const id of [...this.drops.keys()]) this.removeById(id);
    this.cellDropIds.clear();
  }

  destroy(): void {
    this.clear();
  }
}
