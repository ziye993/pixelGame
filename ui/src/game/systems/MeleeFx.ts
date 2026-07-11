import * as Phaser from "phaser";
import { gameSettings, hexToNumber } from "../config/gameConfig";

/** 近战挥砍弧动画 */
export class MeleeFx {
  private scene: Phaser.Scene;
  private graphics: Phaser.GameObjects.Graphics;

  constructor(scene: Phaser.Scene) {
    this.scene = scene;
    this.graphics = scene.add
      .graphics()
      .setDepth(gameSettings.visuals.melee.depth);
  }

  play(x: number, y: number, aimAngle: number, rangeTiles: number): void {
    const cfg = gameSettings.visuals.melee;
    const ts = gameSettings.tileSize;
    const radius = rangeTiles * ts;
    const halfAngle = 0.9;
    const color = hexToNumber(cfg.arcColor);
    const start = aimAngle - halfAngle;
    const end = aimAngle + halfAngle;

    this.graphics.clear();
    this.graphics.fillStyle(color, cfg.arcAlpha);
    this.graphics.beginPath();
    this.graphics.moveTo(x, y);
    this.graphics.arc(x, y, radius, start, end, false);
    this.graphics.closePath();
    this.graphics.fillPath();

    this.scene.tweens.add({
      targets: this.graphics,
      alpha: 0,
      duration: cfg.durationMs,
      onComplete: () => {
        this.graphics.clear();
        this.graphics.setAlpha(1);
      },
    });
  }

  destroy(): void {
    this.graphics.destroy();
  }
}
