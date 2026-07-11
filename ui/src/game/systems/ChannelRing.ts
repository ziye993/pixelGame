import * as Phaser from "phaser";
import { gameSettings, hexToNumber } from "../config/gameConfig";

/** 引导环形进度条：跟随角色，剩余角度 = remaining/total × 2π */
export class ChannelRing {
  private graphics: Phaser.GameObjects.Graphics;
  private endsAt = 0;
  private totalMs = 1;
  private getPos: (() => { x: number; y: number }) | null = null;
  private active = false;

  constructor(scene: Phaser.Scene) {
    const depth = gameSettings.visuals.channelRing.depth;
    this.graphics = scene.add.graphics().setDepth(depth).setVisible(false);
  }

  show(
    endsAt: number,
    totalMs: number,
    getPos: () => { x: number; y: number },
  ): void {
    this.endsAt = endsAt;
    this.totalMs = Math.max(1, totalMs);
    this.getPos = getPos;
    this.active = true;
    this.graphics.setVisible(true);
  }

  update(serverTimeMs: number): void {
    if (!this.active || !this.getPos) return;
    const remaining = Math.max(0, this.endsAt - serverTimeMs);
    if (remaining <= 0) {
      this.hide();
      return;
    }

    const cfg = gameSettings.visuals.channelRing;
    const pos = this.getPos();
    const half = (gameSettings.tileSize * gameSettings.player.spriteScale) / 2;
    const outerR = half * cfg.outerRadiusScale;
    const innerR = Math.max(1, outerR - cfg.thicknessPx);
    const ratio = remaining / this.totalMs;
    const sweep = ratio * Math.PI * 2;
    const start = -Math.PI / 2;

    const g = this.graphics;
    g.clear();
    g.fillStyle(hexToNumber(cfg.color), cfg.alpha);
    g.lineStyle(cfg.lineWidth, hexToNumber(cfg.color), cfg.alpha);
    g.beginPath();
    g.arc(pos.x, pos.y, outerR, start, start + sweep, false);
    g.arc(pos.x, pos.y, innerR, start + sweep, start, true);
    g.closePath();
    g.fillPath();
  }

  hide(): void {
    this.active = false;
    this.getPos = null;
    this.graphics.clear();
    this.graphics.setVisible(false);
  }

  destroy(): void {
    this.hide();
    this.graphics.destroy();
  }
}
