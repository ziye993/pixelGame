import * as Phaser from "phaser";
import { gameSettings, hexToNumber } from "../config/gameConfig";

interface BombZone {
  bombId: string;
  tileX: number;
  tileY: number;
  radiusTiles: number;
  endsAt: number;
}

/** 物资轰炸预警：浅红外接圆（类 PUBG 轰炸区） */
export class ResourceBombFx {
  private graphics: Phaser.GameObjects.Graphics;
  private zones: BombZone[] = [];

  constructor(scene: Phaser.Scene) {
    const depth = gameSettings.visuals.resourceBomb?.depth ?? 9;
    this.graphics = scene.add.graphics().setDepth(depth);
  }

  addWarning(bombId: string, tileX: number, tileY: number, radiusTiles: number, endsAt: number): void {
    this.zones = this.zones.filter((z) => z.bombId !== bombId);
    this.zones.push({ bombId, tileX, tileY, radiusTiles, endsAt });
  }

  clear(): void {
    this.zones = [];
    this.graphics.clear();
  }

  update(serverTimeMs: number, visible: boolean): void {
    this.zones = this.zones.filter((z) => z.endsAt > serverTimeMs);
    this.graphics.clear();
    if (!visible || this.zones.length === 0) return;

    const cfg = gameSettings.visuals.resourceBomb;
    const ts = gameSettings.tileSize;
    const color = hexToNumber(cfg?.color ?? "#FF6B6B");
    const fillAlpha = cfg?.fillAlpha ?? 0.22;
    const lineAlpha = cfg?.lineAlpha ?? 0.55;
    const lineWidth = cfg?.lineWidth ?? 2;

    for (const z of this.zones) {
      const wx = z.tileX * ts;
      const wy = z.tileY * ts;
      const r = z.radiusTiles * ts;
      this.graphics.fillStyle(color, fillAlpha);
      this.graphics.fillCircle(wx, wy, r);
      this.graphics.lineStyle(lineWidth, color, lineAlpha);
      this.graphics.strokeCircle(wx, wy, r);
    }
  }

  destroy(): void {
    this.clear();
    this.graphics.destroy();
  }
}
