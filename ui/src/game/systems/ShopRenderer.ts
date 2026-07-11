import * as Phaser from "phaser";
import { gameSettings, hexToNumber } from "../config/gameConfig";
import type { ShopInstanceInfo } from "../types";

/** 口袋商店地板 + 对角线四区色带 */
export class ShopRenderer {
  private scene: Phaser.Scene;
  private root: Phaser.GameObjects.Container | null = null;
  private shop: ShopInstanceInfo | null = null;

  constructor(scene: Phaser.Scene) {
    this.scene = scene;
  }

  show(shop: ShopInstanceInfo): void {
    this.hide();
    this.shop = shop;
    const ts = gameSettings.tileSize;
    const colors = gameSettings.shop.regionColors.map(hexToNumber);
    const floor = hexToNumber(gameSettings.shop.floorColor);
    const w = shop.width * ts;
    let h = shop.height * ts;
    const container = this.scene.add.container(0, 0).setDepth(1);

    // 底
    container.add(this.scene.add.rectangle(w / 2, h / 2, w, h, floor).setOrigin(0.5));

    // 四三角形（上/左/右/下）
    const cx = w / 2;
    const cy = h / 2;
    const tris: [number, number][][] = [
      [
        [0, 0],
        [w, 0],
        [cx, cy],
      ],
      [
        [0, 0],
        [0, h],
        [cx, cy],
      ],
      [
        [w, 0],
        [w, h],
        [cx, cy],
      ],
      [
        [0, h],
        [w, h],
        [cx, cy],
      ],
    ];
    tris.forEach((pts, i) => {
      const g = this.scene.add.graphics();
      g.fillStyle(colors[i] ?? 0x888888, 0.45);
      g.beginPath();
      g.moveTo(pts[0][0], pts[0][1]);
      g.lineTo(pts[1][0], pts[1][1]);
      g.lineTo(pts[2][0], pts[2][1]);
      g.closePath();
      g.fillPath();
      container.add(g);
    });

    // 对角线
    const line = this.scene.add.graphics();
    line.lineStyle(2, 0x333333, 0.5);
    line.lineBetween(0, 0, w, h);
    line.lineBetween(w, 0, 0, h);
    container.add(line);

    this.root = container;
  }

  hide(): void {
    this.root?.destroy(true);
    this.root = null;
    this.shop = null;
  }

  getShop(): ShopInstanceInfo | null {
    return this.shop;
  }

  /** 0上 1左 2右 3下 */
  regionAt(tileX: number, tileY: number): number {
    if (!this.shop) return -1;
    const w = this.shop.width;
    const h = this.shop.height;
    const cx = w * 0.5;
    const cy = h * 0.5;
    const px = Math.min(Math.max(tileX, 0), w - 0.001);
    const py = Math.min(Math.max(tileY, 0), h - 0.001);

    const inTri = (ax: number, ay: number, bx: number, by: number, cx_: number, cy_: number) => {
      const sign = (p1x: number, p1y: number, p2x: number, p2y: number, p3x: number, p3y: number) =>
        (p1x - p3x) * (p2y - p3y) - (p2x - p3x) * (p1y - p3y);
      const b1 = sign(px, py, ax, ay, bx, by) < 0;
      const b2 = sign(px, py, bx, by, cx_, cy_) < 0;
      const b3 = sign(px, py, cx_, cy_, ax, ay) < 0;
      return b1 === b2 && b2 === b3;
    };

    if (inTri(0, 0, w, 0, cx, cy)) return 0;
    if (inTri(0, 0, 0, h, cx, cy)) return 1;
    if (inTri(w, 0, w, h, cx, cy)) return 2;
    return 3;
  }

  destroy(): void {
    this.hide();
  }
}
