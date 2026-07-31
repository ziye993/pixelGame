import type { ColorDef, DropType, RuntimeCell } from "../types";
import { gameSettings } from "../config/gameConfig";

interface CellTemplate {
  colorKey: string;
  maxHp: number;
  destructible: boolean;
  dropType: DropType;
  dropAmount: number;
  blocksMovement: boolean;
  blocksProjectile: boolean;
}

function rgbKey(r: number, g: number, b: number): number {
  return (r << 16) | (g << 8) | b;
}

function templateFromDef(def: ColorDef): CellTemplate {
  return {
    colorKey: def.colorKey.toUpperCase(),
    maxHp: def.maxHp,
    destructible: def.destructible,
    dropType: def.dropType,
    dropAmount: def.dropAmount,
    blocksMovement: def.blocksMovement,
    blocksProjectile: def.blocksProjectile,
  };
}

function templateToCell(tpl: CellTemplate, hp?: number): RuntimeCell {
  const resolvedHp = hp ?? (tpl.destructible ? tpl.maxHp : 0);
  return {
    colorKey: tpl.colorKey,
    hp: resolvedHp,
    destructible: tpl.destructible && resolvedHp > 0,
    dropType: tpl.dropType,
    dropAmount: tpl.dropAmount,
    blocksMovement: tpl.blocksMovement,
    blocksProjectile: tpl.blocksProjectile,
  };
}

export async function loadMapImage(url: string): Promise<HTMLImageElement> {
  return new Promise((resolve, reject) => {
    const img = new Image();
    img.crossOrigin = "anonymous";
    img.onload = () => resolve(img);
    img.onerror = () => reject(new Error("地图图片加载失败"));
    img.src = url;
  });
}

/** Compact map state — one byte per tile, built via safe strip reads. */
export class MapRuntime {
  readonly width: number;
  readonly height: number;
  readonly groundKey: string;

  private typeIdx: Uint8Array;
  private typeTemplates: CellTemplate[];
  private ground: CellTemplate;
  private destroyed = new Set<number>();
  private hpOverrides = new Map<number, number>();
  /** 商店占地挡移动（门格除外） */
  private shopBlocked = new Set<number>();

  constructor(width: number, height: number, typeIdx: Uint8Array, colorDefs: ColorDef[]) {
    this.width = width;
    this.height = height;
    this.typeIdx = typeIdx;
    this.typeTemplates = colorDefs.map(templateFromDef);
    const groundName = gameSettings.mapRendering.groundTileName;
    const groundDef =
      colorDefs.find((c) => c.name === groundName) ??
      colorDefs.find((c) => !c.destructible && !c.blocksMovement) ??
      colorDefs[0];
    this.ground = templateFromDef(groundDef);
    this.groundKey = this.ground.colorKey;
  }

  inBounds(x: number, y: number): boolean {
    return x >= 0 && y >= 0 && x < this.width && y < this.height;
  }

  getCell(x: number, y: number): RuntimeCell | undefined {
    if (!this.inBounds(x, y)) return undefined;
    const idx = y * this.width + x;
    if (this.destroyed.has(idx)) {
      return templateToCell(this.ground, 0);
    }
    const tpl = this.typeTemplates[this.typeIdx[idx]] ?? this.ground;
    const hpOverride = this.hpOverrides.get(idx);
    return templateToCell(tpl, hpOverride);
  }

  blocksMovement(x: number, y: number): boolean {
    if (!this.inBounds(x, y)) return true;
    const idx = y * this.width + x;
    if (this.shopBlocked.has(idx)) return true;
    return this.getCell(x, y)?.blocksMovement ?? false;
  }

  blocksProjectile(x: number, y: number): boolean {
    return this.getCell(x, y)?.blocksProjectile ?? false;
  }

  /** 商店占地碰撞：矩形内非门格不可走（与服务端 shop_footprint_blocks 对齐） */
  setShopFootprints(shops: { worldX: number; worldY: number; width: number; height: number; doors: { x: number; y: number }[] }[]): void {
    this.shopBlocked.clear();
    for (const s of shops) {
      for (let dy = 0; dy < s.height; dy++) {
        for (let dx = 0; dx < s.width; dx++) {
          const x = s.worldX + dx;
          const y = s.worldY + dy;
          if (!this.inBounds(x, y)) continue;
          const isDoor = s.doors.some((d) => d.x === x && d.y === y);
          if (!isDoor) {
            this.shopBlocked.add(y * this.width + x);
          }
        }
      }
    }
  }

  markDestroyed(x: number, y: number): void {
    if (!this.inBounds(x, y)) return;
    const idx = y * this.width + x;
    this.destroyed.add(idx);
    this.hpOverrides.delete(idx);
  }

  /** 经济再生：在空地恢复/放置资源格 */
  restoreCell(x: number, y: number, colorKey: string): void {
    if (!this.inBounds(x, y)) return;
    const idx = y * this.width + x;
    this.destroyed.delete(idx);
    this.hpOverrides.delete(idx);
    const key = colorKey.toUpperCase();
    const ti = this.typeTemplates.findIndex((t) => t.colorKey.toUpperCase() === key);
    if (ti >= 0) {
      this.typeIdx[idx] = ti;
    }
  }

  setHp(x: number, y: number, hp: number): void {
    if (!this.inBounds(x, y)) return;
    const idx = y * this.width + x;
    if (hp <= 0) {
      this.hpOverrides.delete(idx);
    } else {
      this.hpOverrides.set(idx, hp);
    }
  }

  getRenderColorKey(x: number, y: number): string {
    return this.getCell(x, y)?.colorKey ?? this.groundKey;
  }
}

export async function createMapRuntimeFromImage(
  mapWidth: number,
  mapHeight: number,
  img: HTMLImageElement,
  colorDefs: ColorDef[],
  onProgress?: (pct: number) => void,
): Promise<MapRuntime> {
  const rgbToType = new Map<number, number>();
  colorDefs.forEach((def, i) => {
    if (i > 255) return;
    const key = rgbKey(
      parseInt(def.colorKey.slice(1, 3), 16),
      parseInt(def.colorKey.slice(3, 5), 16),
      parseInt(def.colorKey.slice(5, 7), 16),
    );
    if (!rgbToType.has(key)) rgbToType.set(key, i);
  });

  const { alphaGroundThreshold, parseStripSize, groundTileName } = gameSettings.mapRendering;
  const groundDef =
    colorDefs.find((c) => c.name === groundTileName) ??
    colorDefs.find((c) => !c.destructible && !c.blocksMovement) ??
    colorDefs[0];
  const groundIndex = colorDefs.findIndex(
    (c) => c.colorKey.toUpperCase() === groundDef.colorKey.toUpperCase(),
  );
  const groundIdx = groundIndex >= 0 ? groundIndex : 0;

  const typeIdx = new Uint8Array(mapWidth * mapHeight);
  const canvas = document.createElement("canvas");
  const ctx = canvas.getContext("2d", { willReadFrequently: true });
  if (!ctx) throw new Error("Canvas 不可用");

  const xSteps = Math.ceil(mapWidth / parseStripSize);
  const ySteps = Math.ceil(mapHeight / parseStripSize);
  let step = 0;

  for (let y0 = 0; y0 < mapHeight; y0 += parseStripSize) {
    const sh = Math.min(parseStripSize, mapHeight - y0);
    for (let x0 = 0; x0 < mapWidth; x0 += parseStripSize) {
      const sw = Math.min(parseStripSize, mapWidth - x0);
      canvas.width = sw;
      canvas.height = sh;
      ctx.clearRect(0, 0, sw, sh);
      ctx.drawImage(img, x0, y0, sw, sh, 0, 0, sw, sh);
      const data = ctx.getImageData(0, 0, sw, sh).data;

      for (let dy = 0; dy < sh; dy++) {
        const rowBase = (y0 + dy) * mapWidth + x0;
        for (let dx = 0; dx < sw; dx++) {
          const i = (dy * sw + dx) * 4;
          const alpha = data[i + 3];
          if (alpha < alphaGroundThreshold) {
            typeIdx[rowBase + dx] = groundIdx;
          } else {
            const key = rgbKey(data[i], data[i + 1], data[i + 2]);
            typeIdx[rowBase + dx] = rgbToType.get(key) ?? groundIdx;
          }
        }
      }

      step += 1;
      onProgress?.(Math.round((step / (xSteps * ySteps)) * 100));
      if (step % 4 === 0) {
        await new Promise<void>((r) => setTimeout(r, 0));
      }
    }
  }

  return new MapRuntime(mapWidth, mapHeight, typeIdx, colorDefs);
}
