import { useCallback, useEffect, useRef } from "react";
import type { ColorDef } from "../game/types";
import type { EditorConfig } from "../game/types";
import { parseHexRgb } from "./exportPng";

export interface MapCanvasHandle {
  getImageData: () => ImageData;
  getWidth: () => number;
  getHeight: () => number;
}

interface MapCanvasProps {
  width: number;
  height: number;
  tiles: ColorDef[];
  selectedTileIndex: number;
  brushSize: number;
  config: EditorConfig;
  borderWallIndex: number;
  groundIndex: number;
  /** 二次编辑：已有地图 PNG URL，加载后按 colorKey 映射到 tile 索引 */
  initialMapUrl?: string | null;
  canvasRef?: React.MutableRefObject<MapCanvasHandle | null>;
}

function clamp(v: number, lo: number, hi: number): number {
  return Math.max(lo, Math.min(hi, v));
}

function rgbToTileIndex(
  r: number,
  g: number,
  b: number,
  tiles: ColorDef[],
  fallback: number,
): number {
  const hex = [r, g, b].map((n) => n.toString(16).padStart(2, "0")).join("").toUpperCase();
  const idx = tiles.findIndex((t) => t.colorKey.replace("#", "").toUpperCase() === hex);
  return idx >= 0 ? idx : fallback;
}

/**
 * 硬画笔地图画布：tile 索引缓冲 + 离屏 1px=1格 canvas + 视口缩放平移。
 * 边界一圈始终锁定为 borderWall。
 */
export function MapCanvas({
  width,
  height,
  tiles,
  selectedTileIndex,
  brushSize,
  config,
  borderWallIndex,
  groundIndex,
  initialMapUrl,
  canvasRef,
}: MapCanvasProps) {
  const viewRef = useRef<HTMLCanvasElement>(null);
  const offscreenRef = useRef<HTMLCanvasElement | null>(null);
  const gridRef = useRef<Uint16Array | null>(null);
  const panRef = useRef({ x: 0, y: 0, zoom: config.defaultZoom });
  const dragRef = useRef<{
    mode: "paint" | "pan" | null;
    lastX: number;
    lastY: number;
  }>({ mode: null, lastX: 0, lastY: 0 });
  const selectedRef = useRef(selectedTileIndex);
  const brushRef = useRef(brushSize);
  selectedRef.current = selectedTileIndex;
  brushRef.current = brushSize;

  const isBorder = useCallback(
    (x: number, y: number) => x === 0 || y === 0 || x === width - 1 || y === height - 1,
    [width, height],
  );

  const paintPixel = useCallback(
    (ox: HTMLCanvasElement, grid: Uint16Array, x: number, y: number, tileIdx: number) => {
      if (x < 0 || y < 0 || x >= width || y >= height) return;
      const idx = isBorder(x, y) ? borderWallIndex : tileIdx;
      grid[y * width + x] = idx;
      const tile = tiles[idx];
      if (!tile) return;
      const [r, g, b] = parseHexRgb(tile.colorKey);
      const ctx = ox.getContext("2d");
      if (!ctx) return;
      ctx.fillStyle = `rgb(${r},${g},${b})`;
      ctx.fillRect(x, y, 1, 1);
    },
    [width, height, isBorder, borderWallIndex, tiles],
  );

  const paintBrush = useCallback(
    (cx: number, cy: number) => {
      const ox = offscreenRef.current;
      const grid = gridRef.current;
      if (!ox || !grid) return;
      const radius = Math.floor((brushRef.current - 1) / 2);
      const tileIdx = selectedRef.current;
      for (let dy = -radius; dy <= radius; dy++) {
        for (let dx = -radius; dx <= radius; dx++) {
          paintPixel(ox, grid, cx + dx, cy + dy, tileIdx);
        }
      }
    },
    [paintPixel],
  );

  const redrawView = useCallback(() => {
    const view = viewRef.current;
    const ox = offscreenRef.current;
    if (!view || !ox) return;
    const ctx = view.getContext("2d");
    if (!ctx) return;
    const dpr = window.devicePixelRatio || 1;
    const cssW = view.clientWidth;
    const cssH = view.clientHeight;
    if (view.width !== Math.floor(cssW * dpr) || view.height !== Math.floor(cssH * dpr)) {
      view.width = Math.floor(cssW * dpr);
      view.height = Math.floor(cssH * dpr);
    }
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.imageSmoothingEnabled = false;
    ctx.fillStyle = "#0d0d18";
    ctx.fillRect(0, 0, cssW, cssH);

    const { x: panX, y: panY, zoom } = panRef.current;
    const scale = config.displayTileSize * zoom;
    ctx.save();
    ctx.translate(panX, panY);
    ctx.scale(scale, scale);
    ctx.drawImage(ox, 0, 0);
    ctx.restore();
  }, [config.displayTileSize]);

  // 初始化网格与离屏画布（新建填空地，或从已有 PNG 导入）
  useEffect(() => {
    let cancelled = false;

    const finishInit = (grid: Uint16Array, ox: HTMLCanvasElement) => {
      if (cancelled) return;
      gridRef.current = grid;
      offscreenRef.current = ox;

      const view = viewRef.current;
      if (view) {
        const cssW = view.clientWidth || 800;
        const cssH = view.clientHeight || 600;
        const fit = Math.min(
          cssW / (width * config.displayTileSize),
          cssH / (height * config.displayTileSize),
        );
        const zoom = clamp(fit * 0.9, config.zoomMin, config.zoomMax);
        const scale = config.displayTileSize * zoom;
        panRef.current = {
          zoom,
          x: (cssW - width * scale) / 2,
          y: (cssH - height * scale) / 2,
        };
      }
      redrawView();
    };

    const fillBlank = () => {
      const grid = new Uint16Array(width * height);
      const ox = document.createElement("canvas");
      ox.width = width;
      ox.height = height;
      const ctx = ox.getContext("2d");
      if (!ctx) return;

      const ground = tiles[groundIndex];
      const wall = tiles[borderWallIndex];
      const [gr, gg, gb] = ground ? parseHexRgb(ground.colorKey) : [128, 128, 128];
      const [wr, wg, wb] = wall ? parseHexRgb(wall.colorKey) : [0, 0, 0];

      for (let y = 0; y < height; y++) {
        for (let x = 0; x < width; x++) {
          const border = x === 0 || y === 0 || x === width - 1 || y === height - 1;
          const idx = border ? borderWallIndex : groundIndex;
          grid[y * width + x] = idx;
          ctx.fillStyle = border ? `rgb(${wr},${wg},${wb})` : `rgb(${gr},${gg},${gb})`;
          ctx.fillRect(x, y, 1, 1);
        }
      }
      finishInit(grid, ox);
    };

    const loadFromUrl = async (url: string) => {
      try {
        const img = new Image();
        img.crossOrigin = "anonymous";
        await new Promise<void>((resolve, reject) => {
          img.onload = () => resolve();
          img.onerror = () => reject(new Error("加载地图图片失败"));
          img.src = url;
        });
        if (cancelled) return;

        const src = document.createElement("canvas");
        src.width = width;
        src.height = height;
        const sctx = src.getContext("2d");
        if (!sctx) {
          fillBlank();
          return;
        }
        sctx.imageSmoothingEnabled = false;
        sctx.drawImage(img, 0, 0, width, height);
        const data = sctx.getImageData(0, 0, width, height);

        const grid = new Uint16Array(width * height);
        const ox = document.createElement("canvas");
        ox.width = width;
        ox.height = height;
        const ctx = ox.getContext("2d");
        if (!ctx) {
          fillBlank();
          return;
        }

        for (let y = 0; y < height; y++) {
          for (let x = 0; x < width; x++) {
            const border = x === 0 || y === 0 || x === width - 1 || y === height - 1;
            const i = (y * width + x) * 4;
            const r = data.data[i] ?? 0;
            const g = data.data[i + 1] ?? 0;
            const b = data.data[i + 2] ?? 0;
            let idx = border
              ? borderWallIndex
              : rgbToTileIndex(r, g, b, tiles, groundIndex);
            if (border) idx = borderWallIndex;
            grid[y * width + x] = idx;
            const tile = tiles[idx];
            const [tr, tg, tb] = tile
              ? parseHexRgb(tile.colorKey)
              : ([r, g, b] as [number, number, number]);
            ctx.fillStyle = `rgb(${tr},${tg},${tb})`;
            ctx.fillRect(x, y, 1, 1);
          }
        }
        finishInit(grid, ox);
      } catch {
        if (!cancelled) fillBlank();
      }
    };

    if (initialMapUrl) {
      void loadFromUrl(initialMapUrl);
    } else {
      fillBlank();
    }

    return () => {
      cancelled = true;
    };
  }, [
    width,
    height,
    tiles,
    borderWallIndex,
    groundIndex,
    config,
    redrawView,
    initialMapUrl,
  ]);

  useEffect(() => {
    const handle: MapCanvasHandle = {
      getImageData: () => {
        const ox = offscreenRef.current;
        if (!ox) throw new Error("画布未就绪");
        const ctx = ox.getContext("2d");
        if (!ctx) throw new Error("无法读取画布");
        // 保存前再刷一遍边界
        const grid = gridRef.current;
        if (grid) {
          for (let x = 0; x < width; x++) {
            paintPixel(ox, grid, x, 0, borderWallIndex);
            paintPixel(ox, grid, x, height - 1, borderWallIndex);
          }
          for (let y = 0; y < height; y++) {
            paintPixel(ox, grid, 0, y, borderWallIndex);
            paintPixel(ox, grid, width - 1, y, borderWallIndex);
          }
        }
        return ctx.getImageData(0, 0, width, height);
      },
      getWidth: () => width,
      getHeight: () => height,
    };
    if (canvasRef) canvasRef.current = handle;
    return () => {
      if (canvasRef) canvasRef.current = null;
    };
  }, [canvasRef, width, height, paintPixel, borderWallIndex]);

  useEffect(() => {
    const onResize = () => redrawView();
    window.addEventListener("resize", onResize);
    return () => window.removeEventListener("resize", onResize);
  }, [redrawView]);

  const screenToTile = (clientX: number, clientY: number) => {
    const view = viewRef.current;
    if (!view) return null;
    const rect = view.getBoundingClientRect();
    const sx = clientX - rect.left;
    const sy = clientY - rect.top;
    const { x: panX, y: panY, zoom } = panRef.current;
    const scale = config.displayTileSize * zoom;
    const tx = Math.floor((sx - panX) / scale);
    const ty = Math.floor((sy - panY) / scale);
    if (tx < 0 || ty < 0 || tx >= width || ty >= height) return null;
    return { tx, ty };
  };

  const onPointerDown = (e: React.PointerEvent) => {
    (e.target as HTMLElement).setPointerCapture?.(e.pointerId);
    if (e.button === 1 || e.button === 2 || e.shiftKey) {
      dragRef.current = { mode: "pan", lastX: e.clientX, lastY: e.clientY };
      return;
    }
    if (e.button === 0) {
      dragRef.current = { mode: "paint", lastX: e.clientX, lastY: e.clientY };
      const tile = screenToTile(e.clientX, e.clientY);
      if (tile) {
        paintBrush(tile.tx, tile.ty);
        redrawView();
      }
    }
  };

  const onPointerMove = (e: React.PointerEvent) => {
    const drag = dragRef.current;
    if (drag.mode === "pan") {
      panRef.current.x += e.clientX - drag.lastX;
      panRef.current.y += e.clientY - drag.lastY;
      drag.lastX = e.clientX;
      drag.lastY = e.clientY;
      redrawView();
      return;
    }
    if (drag.mode === "paint") {
      const tile = screenToTile(e.clientX, e.clientY);
      if (tile) {
        paintBrush(tile.tx, tile.ty);
        redrawView();
      }
    }
  };

  const onPointerUp = () => {
    dragRef.current.mode = null;
  };

  const onWheel = (e: React.WheelEvent) => {
    e.preventDefault();
    const view = viewRef.current;
    if (!view) return;
    const rect = view.getBoundingClientRect();
    const mx = e.clientX - rect.left;
    const my = e.clientY - rect.top;
    const oldZoom = panRef.current.zoom;
    const factor = e.deltaY < 0 ? 1 + config.wheelSensitivity : 1 / (1 + config.wheelSensitivity);
    const newZoom = clamp(oldZoom * factor, config.zoomMin, config.zoomMax);
    const ratio = newZoom / oldZoom;
    panRef.current.x = mx - (mx - panRef.current.x) * ratio;
    panRef.current.y = my - (my - panRef.current.y) * ratio;
    panRef.current.zoom = newZoom;
    redrawView();
  };

  return (
    <canvas
      ref={viewRef}
      className="map-editor-canvas"
      onPointerDown={onPointerDown}
      onPointerMove={onPointerMove}
      onPointerUp={onPointerUp}
      onPointerCancel={onPointerUp}
      onContextMenu={(e) => e.preventDefault()}
      onWheel={onWheel}
    />
  );
}
