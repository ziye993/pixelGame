import * as Phaser from "phaser";
import { gameSettings, hexToNumber } from "../config/gameConfig";
import type { MapRuntime } from "./MapRuntime";

interface Bullet {
  id: string;
  sprite: Phaser.GameObjects.Rectangle;
  x: number;
  y: number;
  vx: number;
  vy: number;
  rangeLeft: number;
}

export class ProjectileManager {
  private scene: Phaser.Scene;
  private bullets = new Map<string, Bullet>();
  /** 协议缺 range 时的回退（格） */
  private fallbackRangeTiles: number;

  constructor(_scene: Phaser.Scene, _bulletSpeedTiles: number, fallbackRangeTiles = 40) {
    this.scene = _scene;
    this.fallbackRangeTiles = fallbackRangeTiles > 0 ? fallbackRangeTiles : 40;
  }

  spawnFromServer(
    bulletId: string,
    ownerId: string,
    selfId: string,
    tileX: number,
    tileY: number,
    vxTiles: number,
    vyTiles: number,
    rangeTiles?: number,
  ): void {
    if (this.bullets.has(bulletId)) return;

    const { localColor, remoteColor, outlineColor, outlineWidth, sizePx } =
      gameSettings.visuals.projectile;
    const ts = gameSettings.tileSize;
    const isLocal = ownerId === selfId;
    const color = hexToNumber(isLocal ? localColor : remoteColor);
    const wx = tileX * ts;
    const wy = tileY * ts;
    const vx = vxTiles * ts;
    const vy = vyTiles * ts;
    const range =
      (rangeTiles != null && rangeTiles > 0 ? rangeTiles : this.fallbackRangeTiles) * ts;

    const sprite = this.scene.add
      .rectangle(wx, wy, sizePx, sizePx, color)
      .setOrigin(0.5)
      .setDepth(8);
    if (outlineColor && (outlineWidth ?? 0) > 0) {
      sprite.setStrokeStyle(outlineWidth ?? 2, hexToNumber(outlineColor), 1);
    }

    this.bullets.set(bulletId, {
      id: bulletId,
      sprite,
      x: wx,
      y: wy,
      vx,
      vy,
      rangeLeft: range,
    });
  }

  removeById(bulletId: string): void {
    const bullet = this.bullets.get(bulletId);
    if (bullet) {
      bullet.sprite.destroy();
      this.bullets.delete(bulletId);
    }
  }

  update(dtSeconds: number, map: MapRuntime): void {
    const ts = gameSettings.tileSize;
    for (const [id, bullet] of this.bullets) {
      const step = Math.hypot(bullet.vx, bullet.vy) * dtSeconds;
      bullet.x += bullet.vx * dtSeconds;
      bullet.y += bullet.vy * dtSeconds;
      bullet.rangeLeft -= step;
      bullet.sprite.setPosition(bullet.x, bullet.y);

      const tileX = Math.floor(bullet.x / ts);
      const tileY = Math.floor(bullet.y / ts);

      if (bullet.rangeLeft <= 0 || map.blocksProjectile(tileX, tileY)) {
        bullet.sprite.destroy();
        this.bullets.delete(id);
      }
    }
  }

  destroy(): void {
    for (const bullet of this.bullets.values()) bullet.sprite.destroy();
    this.bullets.clear();
  }
}
