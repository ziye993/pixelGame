import * as Phaser from "phaser";
import { gameSettings, hexToNumber } from "../config/gameConfig";

export interface AimIndicatorOptions {
  color?: number;
  length?: number;
  lineWidth?: number;
  depth?: number;
  isLocal?: boolean;
}

/** Visual line + arrowhead showing which way a player is aiming. */
export class AimIndicator {
  private graphics: Phaser.GameObjects.Graphics;
  private originX = 0;
  private originY = 0;
  private angleRad = 0;
  private length: number;
  private color: number;
  private lineWidth: number;
  private isLocal: boolean;
  private visible = true;
  private aimCfg = gameSettings.visuals.aim;

  constructor(scene: Phaser.Scene, options: AimIndicatorOptions = {}) {
    this.aimCfg = gameSettings.visuals.aim;
    this.isLocal = options.isLocal ?? false;
    this.length = options.length ?? gameSettings.tileSize * this.aimCfg.lengthMultiplier;
    this.color =
      options.color ??
      hexToNumber(this.isLocal ? this.aimCfg.localColor : this.aimCfg.remoteColor);
    this.lineWidth = options.lineWidth ?? this.aimCfg.lineWidth;
    const depth = options.depth ?? (this.isLocal ? this.aimCfg.localDepth : this.aimCfg.remoteDepth);
    this.graphics = scene.add.graphics().setDepth(depth);
  }

  getAimAngle(): number {
    return this.angleRad;
  }

  getAimDirection(): { x: number; y: number } {
    return {
      x: Math.cos(this.angleRad),
      y: Math.sin(this.angleRad),
    };
  }

  aimAtWorld(originX: number, originY: number, targetX: number, targetY: number): void {
    this.originX = originX;
    this.originY = originY;
    this.angleRad = Math.atan2(targetY - originY, targetX - originX);
    this.redraw();
  }

  setAimFromAngle(originX: number, originY: number, angleRad: number): void {
    this.originX = originX;
    this.originY = originY;
    this.angleRad = angleRad;
    this.redraw();
  }

  setVisible(value: boolean): void {
    this.visible = value;
    if (!value) this.graphics.clear();
    else this.redraw();
  }

  destroy(): void {
    this.graphics.destroy();
  }

  private redraw(): void {
    const g = this.graphics;
    const cfg = this.aimCfg;
    g.clear();
    if (!this.visible) return;

    const tipX = this.originX + Math.cos(this.angleRad) * this.length;
    const tipY = this.originY + Math.sin(this.angleRad) * this.length;

    const headLen = this.lineWidth * cfg.headLenMultiplier;
    const headAngle = cfg.headAngle;
    const leftX = tipX - headLen * Math.cos(this.angleRad - headAngle);
    const leftY = tipY - headLen * Math.sin(this.angleRad - headAngle);
    const rightX = tipX - headLen * Math.cos(this.angleRad + headAngle);
    const rightY = tipY - headLen * Math.sin(this.angleRad + headAngle);

    // 本地瞄准：先画描边再画主线，白地图上对比更清晰
    if (this.isLocal && cfg.localOutlineColor && cfg.outlineWidth) {
      const outline = hexToNumber(cfg.localOutlineColor);
      g.lineStyle(cfg.outlineWidth, outline, cfg.alpha);
      g.beginPath();
      g.moveTo(this.originX, this.originY);
      g.lineTo(tipX, tipY);
      g.strokePath();
      g.fillStyle(outline, cfg.alpha);
      g.fillTriangle(tipX, tipY, leftX, leftY, rightX, rightY);
    }

    g.lineStyle(this.lineWidth, this.color, cfg.alpha);
    g.beginPath();
    g.moveTo(this.originX, this.originY);
    g.lineTo(tipX, tipY);
    g.strokePath();

    g.fillStyle(this.color, cfg.alpha);
    g.fillTriangle(tipX, tipY, leftX, leftY, rightX, rightY);
  }
}

export class AimIndicatorManager {
  private scene: Phaser.Scene;
  private local: AimIndicator;
  private remote = new Map<string, AimIndicator>();

  constructor(scene: Phaser.Scene) {
    this.scene = scene;
    this.local = new AimIndicator(scene, { isLocal: true });
  }

  updateLocal(originX: number, originY: number, targetX: number, targetY: number): void {
    this.local.aimAtWorld(originX, originY, targetX, targetY);
  }

  getLocalAimAngle(): number {
    return this.local.getAimAngle();
  }

  getLocalAimDirection(): { x: number; y: number } {
    return this.local.getAimDirection();
  }

  updateRemote(playerId: string, originX: number, originY: number, angleRad: number): void {
    let indicator = this.remote.get(playerId);
    if (!indicator) {
      indicator = new AimIndicator(this.scene, {
        isLocal: false,
        color: remoteColor(playerId),
        depth: gameSettings.visuals.aim.remoteDepth,
      });
      this.remote.set(playerId, indicator);
    }
    indicator.setAimFromAngle(originX, originY, angleRad);
  }

  removeRemote(playerId: string): void {
    this.remote.get(playerId)?.destroy();
    this.remote.delete(playerId);
  }

  clearRemote(): void {
    for (const indicator of this.remote.values()) indicator.destroy();
    this.remote.clear();
  }

  destroy(): void {
    this.local.destroy();
    this.clearRemote();
  }
}

function remoteColor(playerId: string): number {
  const palette = gameSettings.visuals.aim.remotePalette;
  let hash = 0;
  for (let i = 0; i < playerId.length; i++) {
    hash = (hash * 31 + playerId.charCodeAt(i)) >>> 0;
  }
  return hexToNumber(palette[hash % palette.length] ?? palette[0] ?? "#FF8888");
}
