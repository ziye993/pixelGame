import * as Phaser from "phaser";
import { gameSettings } from "../config/gameConfig";
import type { MapRuntime } from "./MapRuntime";

export interface OtherPlayerPosition {
  id: string;
  x: number;
  y: number;
}

export class PlayerController {
  readonly sprite: Phaser.GameObjects.Rectangle;
  tileX: number;
  tileY: number;
  private keys: {
    W: Phaser.Input.Keyboard.Key;
    A: Phaser.Input.Keyboard.Key;
    S: Phaser.Input.Keyboard.Key;
    D: Phaser.Input.Keyboard.Key;
  };

  constructor(scene: Phaser.Scene, startTileX: number, startTileY: number, color = 0x00ff00) {
    const { tileSize, player } = gameSettings;
    this.tileX = startTileX + 0.5;
    this.tileY = startTileY + 0.5;
    const spriteSize = tileSize * player.spriteScale;
    this.sprite = scene.add
      .rectangle(
        this.tileX * tileSize,
        this.tileY * tileSize,
        spriteSize,
        spriteSize,
        color,
      )
      .setOrigin(0.5)
      .setDepth(5);

    const kb = scene.input.keyboard;
    if (!kb) throw new Error("Keyboard input unavailable");
    this.keys = kb.addKeys(player.moveKeys) as typeof this.keys;
  }

  getWorldX(): number {
    return this.sprite.x;
  }

  getWorldY(): number {
    return this.sprite.y;
  }

  setPosition(tileX: number, tileY: number): void {
    const ts = gameSettings.tileSize;
    this.tileX = tileX;
    this.tileY = tileY;
    this.sprite.setPosition(tileX * ts, tileY * ts);
  }

  getMoveInput(): { moveX: number; moveY: number } {
    let moveX = 0;
    let moveY = 0;
    if (this.keys.W.isDown) moveY -= 1;
    if (this.keys.S.isDown) moveY += 1;
    if (this.keys.A.isDown) moveX -= 1;
    if (this.keys.D.isDown) moveX += 1;
    const len = Math.hypot(moveX, moveY);
    if (len > 0) {
      moveX /= len;
      moveY /= len;
    }
    return { moveX, moveY };
  }

  update(
    dtSeconds: number,
    map: MapRuntime,
    otherPlayers: OtherPlayerPosition[] = [],
  ): void {
    const { moveX, moveY } = this.getMoveInput();
    if (moveX === 0 && moveY === 0) return;

    const { speed, collisionRadius, cornerMargin } = gameSettings.player;
    const dx = moveX * speed * dtSeconds;
    const dy = moveY * speed * dtSeconds;

    const nextX = this.tileX + dx;
    if (
      this.canOccupy(nextX, this.tileY, map, cornerMargin) &&
      !this.collidesWithPlayers(nextX, this.tileY, otherPlayers, collisionRadius)
    ) {
      this.tileX = nextX;
    }

    const nextY = this.tileY + dy;
    if (
      this.canOccupy(this.tileX, nextY, map, cornerMargin) &&
      !this.collidesWithPlayers(this.tileX, nextY, otherPlayers, collisionRadius)
    ) {
      this.tileY = nextY;
    }

    const ts = gameSettings.tileSize;
    this.sprite.setPosition(this.tileX * ts, this.tileY * ts);
  }

  /** 口袋商店内：仅矩形边界碰撞 */
  updateInBounds(
    dtSeconds: number,
    width: number,
    height: number,
    otherPlayers: OtherPlayerPosition[] = [],
  ): void {
    const { moveX, moveY } = this.getMoveInput();
    if (moveX === 0 && moveY === 0) return;

    const { speed, collisionRadius, cornerMargin } = gameSettings.player;
    const dx = moveX * speed * dtSeconds;
    const dy = moveY * speed * dtSeconds;

    const can = (x: number, y: number) => {
      const pts = [
        [x - cornerMargin, y - cornerMargin],
        [x + cornerMargin, y - cornerMargin],
        [x - cornerMargin, y + cornerMargin],
        [x + cornerMargin, y + cornerMargin],
      ];
      for (const [px, py] of pts) {
        if (px < 0 || py < 0 || px >= width || py >= height) return false;
      }
      return !this.collidesWithPlayers(x, y, otherPlayers, collisionRadius);
    };

    const nextX = this.tileX + dx;
    if (can(nextX, this.tileY)) this.tileX = nextX;
    const nextY = this.tileY + dy;
    if (can(this.tileX, nextY)) this.tileY = nextY;

    const ts = gameSettings.tileSize;
    this.sprite.setPosition(this.tileX * ts, this.tileY * ts);
  }

  private canOccupy(tileX: number, tileY: number, map: MapRuntime, margin: number): boolean {
    const points = [
      [tileX - margin, tileY - margin],
      [tileX + margin, tileY - margin],
      [tileX - margin, tileY + margin],
      [tileX + margin, tileY + margin],
    ];
    for (const [x, y] of points) {
      const tx = Math.floor(x);
      const ty = Math.floor(y);
      if (map.blocksMovement(tx, ty)) return false;
    }
    return true;
  }

  private collidesWithPlayers(
    tileX: number,
    tileY: number,
    others: OtherPlayerPosition[],
    collisionRadius: number,
  ): boolean {
    const r = collisionRadius;
    for (const other of others) {
      const dist = Math.hypot(tileX - other.x, tileY - other.y);
      if (dist < r * 2) return true;
    }
    return false;
  }
}
