import * as Phaser from "phaser";
import { gameSettings, hexToNumber } from "../config/gameConfig";
import type { ShopInstanceInfo } from "../types";

/** 世界地图上绘制商店占地矩形与门标记 */
export class WorldShopMarkers {
  private scene: Phaser.Scene;
  private root: Phaser.GameObjects.Container;
  private shops: ShopInstanceInfo[] = [];

  constructor(scene: Phaser.Scene) {
    this.scene = scene;
    this.root = scene.add.container(0, 0).setDepth(2);
  }

  setShops(shops: ShopInstanceInfo[]): void {
    this.shops = shops;
    this.redraw();
  }

  clear(): void {
    this.shops = [];
    this.root.removeAll(true);
  }

  setVisible(visible: boolean): void {
    this.root.setVisible(visible);
  }

  /** 找距玩家最近且在 radius（格）内的商店门，返回 shopId */
  findNearDoor(px: number, py: number, radius: number): string | null {
    let bestId: string | null = null;
    let bestDist = radius;
    for (const shop of this.shops) {
      for (const door of shop.doors ?? []) {
        const dx = px - (door.x + 0.5);
        const dy = py - (door.y + 0.5);
        const dist = Math.hypot(dx, dy);
        if (dist <= bestDist) {
          bestDist = dist;
          bestId = shop.id;
        }
      }
    }
    return bestId;
  }

  destroy(): void {
    this.clear();
    this.root.destroy(true);
  }

  private redraw(): void {
    this.root.removeAll(true);
    const ts = gameSettings.tileSize;
    const footColor = hexToNumber(gameSettings.shop.worldFootprintColor);
    const footAlpha = gameSettings.shop.worldFootprintAlpha;
    const doorColor = hexToNumber(gameSettings.shop.worldDoorColor);

    for (const shop of this.shops) {
      const wx = (shop.worldX ?? 0) * ts;
      const wy = (shop.worldY ?? 0) * ts;
      const w = shop.width * ts;
      const h = shop.height * ts;
      const rect = this.scene.add
        .rectangle(wx + w / 2, wy + h / 2, w, h, footColor, footAlpha)
        .setOrigin(0.5)
        .setStrokeStyle(1, doorColor, 0.6);
      this.root.add(rect);

      for (const door of shop.doors ?? []) {
        const dx = (door.x + 0.5) * ts;
        const dy = (door.y + 0.5) * ts;
        const marker = this.scene.add
          .rectangle(dx, dy, ts * 0.7, ts * 0.7, doorColor, 0.85)
          .setOrigin(0.5);
        this.root.add(marker);
      }
    }
  }
}
