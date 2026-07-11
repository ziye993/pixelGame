import * as Phaser from "phaser";
import { gameSettings, hexToNumber } from "../config/gameConfig";
import type { OtherPlayerPosition } from "./PlayerController";
import type { PlayerSnapshot } from "../types";

interface RemoteEntry {
  sprite: Phaser.GameObjects.Rectangle;
  glow: Phaser.GameObjects.Arc;
  renderX: number;
  renderY: number;
  targetX: number;
  targetY: number;
  hp: number;
  invincibleUntil: number;
}

export class RemotePlayerManager {
  private scene: Phaser.Scene;
  private remoteColor: number;
  private players = new Map<string, RemoteEntry>();

  constructor(scene: Phaser.Scene, remoteColorHex = "#FF0000") {
    this.scene = scene;
    this.remoteColor = hexToNumber(remoteColorHex);
  }

  syncFromSnapshots(snapshots: PlayerSnapshot[], selfId: string): void {
    const alive = new Set<string>();
    for (const snap of snapshots) {
      if (snap.id === selfId || snap.hp <= 0) {
        this.remove(snap.id);
        continue;
      }
      alive.add(snap.id);
      this.upsert(snap);
    }
    for (const id of this.players.keys()) {
      if (!alive.has(id)) this.remove(id);
    }
  }

  upsert(snap: PlayerSnapshot): void {
    if (snap.hp <= 0) {
      this.remove(snap.id);
      return;
    }
    const { tileSize, player } = gameSettings;
    const spriteSize = tileSize * player.spriteScale;
    let entry = this.players.get(snap.id);
    if (!entry) {
      const wx = snap.x * tileSize;
      const wy = snap.y * tileSize;
      const fx = gameSettings.spawn.invincibleFx;
      const glow = this.scene.add
        .circle(wx, wy, (spriteSize / 2) * fx.glowScale, hexToNumber(fx.glowColor), fx.glowAlpha)
        .setDepth(4)
        .setVisible(false);
      const sprite = this.scene.add
        .rectangle(wx, wy, spriteSize, spriteSize, this.remoteColor)
        .setOrigin(0.5)
        .setDepth(5);
      entry = {
        sprite,
        glow,
        renderX: snap.x,
        renderY: snap.y,
        targetX: snap.x,
        targetY: snap.y,
        hp: snap.hp,
        invincibleUntil: snap.invincibleUntil ?? 0,
      };
      this.players.set(snap.id, entry);
    } else {
      entry.targetX = snap.x;
      entry.targetY = snap.y;
      entry.hp = snap.hp;
      entry.invincibleUntil = snap.invincibleUntil ?? 0;
      entry.sprite.setVisible(true);
    }
  }

  remove(playerId: string): void {
    const entry = this.players.get(playerId);
    if (entry) {
      entry.sprite.destroy();
      entry.glow.destroy();
      this.players.delete(playerId);
    }
  }

  interpolate(dtSeconds: number, serverTimeMs = Date.now()): void {
    const lerpSpeed = gameSettings.sync.remoteLerpSpeed;
    const t = Math.min(1, lerpSpeed * dtSeconds);
    const ts = gameSettings.tileSize;
    const fx = gameSettings.spawn.invincibleFx;
    for (const entry of this.players.values()) {
      entry.renderX = Phaser.Math.Linear(entry.renderX, entry.targetX, t);
      entry.renderY = Phaser.Math.Linear(entry.renderY, entry.targetY, t);
      const wx = entry.renderX * ts;
      const wy = entry.renderY * ts;
      entry.sprite.setPosition(wx, wy);
      entry.glow.setPosition(wx, wy);

      const inv = entry.invincibleUntil > serverTimeMs;
      if (inv) {
        const phase = Math.floor(serverTimeMs / fx.blinkMs) % 2;
        const alpha = phase === 0 ? fx.blinkAlphaMax : fx.blinkAlphaMin;
        entry.sprite.setAlpha(alpha);
        entry.glow.setVisible(true);
        entry.glow.setAlpha(fx.glowAlpha);
      } else {
        entry.sprite.setAlpha(1);
        entry.glow.setVisible(false);
      }
    }
  }

  getPositions(): OtherPlayerPosition[] {
    const out: OtherPlayerPosition[] = [];
    for (const [id, entry] of this.players) {
      out.push({ id, x: entry.renderX, y: entry.renderY });
    }
    return out;
  }

  clear(): void {
    for (const id of [...this.players.keys()]) this.remove(id);
  }

  destroy(): void {
    this.clear();
  }
}
