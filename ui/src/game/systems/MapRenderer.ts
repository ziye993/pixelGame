import * as Phaser from "phaser";
import { gameSettings, hexToNumber } from "../config/gameConfig";
import type { ColorDef } from "../types";
import type { MapRuntime } from "./MapRuntime";

function tileAlpha(colorKey: string, colorMeta: Map<string, ColorDef>): number {
  return colorMeta.get(colorKey.toUpperCase())?.opacity ?? 1;
}

function chunkKey(cx: number, cy: number): string {
  return `${cx},${cy}`;
}

function parseChunkKey(key: string): { cx: number; cy: number } {
  const [cx, cy] = key.split(",").map(Number);
  return { cx, cy };
}

function chunkCenterWorld(cx: number, cy: number, tileSize: number): { x: number; y: number } {
  const chunkTiles = gameSettings.mapRendering.chunkTiles;
  return {
    x: (cx * chunkTiles + chunkTiles / 2) * tileSize,
    y: (cy * chunkTiles + chunkTiles / 2) * tileSize,
  };
}

export class MapRenderer {
  private scene: Phaser.Scene;
  private mapRuntime: MapRuntime;
  private tileSize: number;
  private mapWidth: number;
  private mapHeight: number;
  private colorMeta: Map<string, ColorDef>;
  private groundKey: string;
  private chunks = new Map<string, Phaser.GameObjects.Graphics>();

  constructor(
    scene: Phaser.Scene,
    mapRuntime: MapRuntime,
    mapWidth: number,
    mapHeight: number,
    colorDefs: ColorDef[],
    tileSize: number = gameSettings.tileSize,
  ) {
    this.scene = scene;
    this.mapRuntime = mapRuntime;
    this.mapWidth = mapWidth;
    this.mapHeight = mapHeight;
    this.tileSize = tileSize;
    this.colorMeta = new Map(colorDefs.map((c) => [c.colorKey.toUpperCase(), c]));
    const groundName = gameSettings.mapRendering.groundTileName;
    this.groundKey =
      colorDefs.find((c) => c.name === groundName)?.colorKey.toUpperCase() ??
      gameSettings.visuals.defaultGroundColor;
  }

  getGroundKey(): string {
    return this.groundKey;
  }

  getColorMeta(key: string): ColorDef | undefined {
    return this.colorMeta.get(key.toUpperCase());
  }

  setChunksVisible(visible: boolean): void {
    for (const g of this.chunks.values()) {
      g.setVisible(visible);
    }
  }

  updateVisible(camera: Phaser.Cameras.Scene2D.Camera): void {
    const needed = this.limitChunks(this.collectVisibleChunkKeys(camera), camera);

    for (const key of [...this.chunks.keys()]) {
      if (!needed.has(key)) this.unloadChunk(key);
    }

    for (const key of needed) {
      if (!this.chunks.has(key)) {
        const { cx, cy } = parseChunkKey(key);
        this.loadChunk(cx, cy);
      }
    }
  }

  updateCell(x: number, y: number): void {
    const chunkTiles = gameSettings.mapRendering.chunkTiles;
    const cx = Math.floor(x / chunkTiles);
    const cy = Math.floor(y / chunkTiles);
    this.rebuildChunk(cx, cy);
  }

  destroy(): void {
    for (const key of [...this.chunks.keys()]) this.unloadChunk(key);
  }

  private collectVisibleChunkKeys(camera: Phaser.Cameras.Scene2D.Camera): Set<string> {
    const { chunkTiles, chunkPaddingTiles } = gameSettings.mapRendering;
    const view = camera.worldView;
    const pad = chunkPaddingTiles * chunkTiles * this.tileSize;
    const minTX = Math.max(0, Math.floor((view.x - pad) / this.tileSize));
    const maxTX = Math.min(
      this.mapWidth - 1,
      Math.ceil((view.right + pad) / this.tileSize),
    );
    const minTY = Math.max(0, Math.floor((view.y - pad) / this.tileSize));
    const maxTY = Math.min(
      this.mapHeight - 1,
      Math.ceil((view.bottom + pad) / this.tileSize),
    );

    const minCX = Math.floor(minTX / chunkTiles);
    const maxCX = Math.floor(maxTX / chunkTiles);
    const minCY = Math.floor(minTY / chunkTiles);
    const maxCY = Math.floor(maxTY / chunkTiles);

    const needed = new Set<string>();
    for (let cy = minCY; cy <= maxCY; cy++) {
      for (let cx = minCX; cx <= maxCX; cx++) {
        needed.add(chunkKey(cx, cy));
      }
    }
    return needed;
  }

  private limitChunks(
    needed: Set<string>,
    camera: Phaser.Cameras.Scene2D.Camera,
  ): Set<string> {
    const maxActive = gameSettings.mapRendering.maxActiveChunks;
    if (needed.size <= maxActive) return needed;

    const focusX = camera.scrollX + camera.width / (2 * camera.zoom);
    const focusY = camera.scrollY + camera.height / (2 * camera.zoom);

    const sorted = [...needed].sort((a, b) => {
      const ca = chunkCenterWorld(parseChunkKey(a).cx, parseChunkKey(a).cy, this.tileSize);
      const cb = chunkCenterWorld(parseChunkKey(b).cx, parseChunkKey(b).cy, this.tileSize);
      const da = (ca.x - focusX) ** 2 + (ca.y - focusY) ** 2;
      const db = (cb.x - focusX) ** 2 + (cb.y - focusY) ** 2;
      return da - db;
    });

    return new Set(sorted.slice(0, maxActive));
  }

  private loadChunk(cx: number, cy: number): void {
    const key = chunkKey(cx, cy);
    if (this.chunks.has(key)) return;
    this.chunks.set(key, this.buildChunkGraphics(cx, cy));
  }

  private unloadChunk(key: string): void {
    this.chunks.get(key)?.destroy();
    this.chunks.delete(key);
  }

  private rebuildChunk(cx: number, cy: number): void {
    const key = chunkKey(cx, cy);
    if (!this.chunks.has(key)) return;
    this.chunks.get(key)?.destroy();
    this.chunks.set(key, this.buildChunkGraphics(cx, cy));
  }

  private buildChunkGraphics(cx: number, cy: number): Phaser.GameObjects.Graphics {
    const chunkTiles = gameSettings.mapRendering.chunkTiles;
    const g = this.scene.add.graphics().setDepth(0);
    const ts = this.tileSize;
    const startX = cx * chunkTiles;
    const startY = cy * chunkTiles;

    for (let dy = 0; dy < chunkTiles; dy++) {
      for (let dx = 0; dx < chunkTiles; dx++) {
        const tx = startX + dx;
        const ty = startY + dy;
        if (tx >= this.mapWidth || ty >= this.mapHeight) continue;

        const colorKey = this.mapRuntime.getRenderColorKey(tx, ty);
        const color = hexToNumber(colorKey);
        const alpha = tileAlpha(colorKey, this.colorMeta);
        g.fillStyle(color, alpha);
        g.fillRect(tx * ts, ty * ts, ts, ts);
      }
    }
    return g;
  }
}
