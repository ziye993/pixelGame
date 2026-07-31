import { useEffect, useMemo, useRef, useState } from "react";
import {
  createMap,
  fetchEditorConfig,
  fetchMapColors,
  fetchMaps,
  updateMap,
} from "../game/network/api";
import type { ColorDef, EditorConfig, MapListItem } from "../game/types";
import { MapCanvas, type MapCanvasHandle } from "./MapCanvas";
import { imageDataToPngBase64 } from "./exportPng";
import "./editor.css";

interface MapEditorPageProps {
  onBack: () => void;
  /** 二次编辑：传入已有地图 id */
  editMapId?: string | null;
}

type Step = "size" | "paint";

function resolveTileIndex(tiles: ColorDef[], name: string, fallback: (t: ColorDef) => boolean): number {
  const byName = tiles.findIndex((t) => t.name === name);
  if (byName >= 0) return byName;
  const byProp = tiles.findIndex(fallback);
  return byProp >= 0 ? byProp : 0;
}

export function MapEditorPage({ onBack, editMapId }: MapEditorPageProps) {
  const [config, setConfig] = useState<EditorConfig | null>(null);
  const [tiles, setTiles] = useState<ColorDef[]>([]);
  const [error, setError] = useState<string | null>(null);
  const [step, setStep] = useState<Step>("size");
  const [size, setSize] = useState<number | null>(null);
  const [selectedTile, setSelectedTile] = useState(0);
  const [brushSize, setBrushSize] = useState(1);
  const [mapName, setMapName] = useState("");
  const [saving, setSaving] = useState(false);
  const [saveHint, setSaveHint] = useState<string | null>(null);
  const [editingEntry, setEditingEntry] = useState<MapListItem | null>(null);
  const [loadingEdit, setLoadingEdit] = useState(Boolean(editMapId));
  const canvasHandle = useRef<MapCanvasHandle | null>(null);

  const isEditMode = Boolean(editMapId && editingEntry);

  useEffect(() => {
    let cancelled = false;
    (async () => {
      try {
        const [ed, colors] = await Promise.all([fetchEditorConfig(), fetchMapColors()]);
        if (cancelled) return;
        setConfig(ed);
        setTiles(colors.tiles);
        setBrushSize(ed.defaultBrushSize);
        const groundIdx = resolveTileIndex(
          colors.tiles,
          ed.defaultGroundTileName,
          (t) => !t.blocksMovement,
        );
        setSelectedTile(groundIdx);

        if (editMapId) {
          const list = await fetchMaps();
          if (cancelled) return;
          const entry = list.maps.find((m) => m.id === editMapId);
          if (!entry) {
            setError(`地图不存在: ${editMapId}`);
            setLoadingEdit(false);
            return;
          }
          setEditingEntry(entry);
          setSize(entry.width);
          setMapName(entry.name);
          setStep("paint");
          setLoadingEdit(false);
        }
      } catch (e) {
        if (!cancelled) {
          setError(e instanceof Error ? e.message : "加载编辑器配置失败");
          setLoadingEdit(false);
        }
      }
    })();
    return () => {
      cancelled = true;
    };
  }, [editMapId]);

  const borderWallIndex = useMemo(() => {
    if (!config || tiles.length === 0) return 0;
    return resolveTileIndex(
      tiles,
      config.borderWallTileName,
      (t) => !t.destructible && t.blocksMovement,
    );
  }, [config, tiles]);

  const groundIndex = useMemo(() => {
    if (!config || tiles.length === 0) return 0;
    return resolveTileIndex(tiles, config.defaultGroundTileName, (t) => !t.blocksMovement);
  }, [config, tiles]);

  const onSave = async () => {
    if (!config || !size || !canvasHandle.current) return;
    setSaving(true);
    setSaveHint(null);
    setError(null);
    try {
      const imageData = canvasHandle.current.getImageData();
      const pngBase64 = await imageDataToPngBase64(imageData);
      const name = mapName.trim().slice(0, config.maxNameLength);
      if (isEditMode && editMapId) {
        await updateMap(editMapId, {
          name: name || undefined,
          width: size,
          height: size,
          pngBase64,
        });
        setSaveHint(config.saveUpdateSuccessHint ?? "已覆盖保存，刷新选地图页后可见");
      } else {
        await createMap({
          name: name || undefined,
          width: size,
          height: size,
          pngBase64,
        });
        setSaveHint(config.saveSuccessHint);
      }
    } catch (e) {
      setError(e instanceof Error ? e.message : "保存失败");
    } finally {
      setSaving(false);
    }
  };

  if (error && !config) {
    return (
      <div className="map-editor">
        <header className="map-editor-header">
          <button type="button" className="map-editor-back" onClick={onBack}>
            返回
          </button>
        </header>
        <p className="map-editor-error">{error}</p>
      </div>
    );
  }

  if (!config || loadingEdit) {
    return (
      <div className="map-editor">
        <p className="map-editor-loading">{loadingEdit ? "加载地图…" : "加载编辑器…"}</p>
      </div>
    );
  }

  const ui = config.ui;
  const title = isEditMode
    ? `${ui.editTitle ?? "编辑地图"} · ${editingEntry?.id ?? ""}`
    : ui.title;

  return (
    <div className="map-editor">
      <header className="map-editor-header">
        <button type="button" className="map-editor-back" onClick={onBack}>
          {ui.backLabel}
        </button>
        <h1 className="map-editor-title">{title}</h1>
        <div className="map-editor-header-spacer" />
      </header>

      {error && <p className="map-editor-error">{error}</p>}
      {saveHint && <p className="map-editor-success">{saveHint}</p>}

      {step === "size" && !isEditMode && (
        <section className="map-editor-size">
          <h2>{ui.sizeStepLabel}</h2>
          <div className="map-editor-size-grid">
            {config.sizePresets.map((s) => (
              <button
                key={s}
                type="button"
                className={`map-editor-size-btn${size === s ? " is-active" : ""}`}
                onClick={() => setSize(s)}
              >
                {s} × {s}
              </button>
            ))}
          </div>
          <button
            type="button"
            className="map-editor-primary"
            disabled={size == null}
            onClick={() => size != null && setStep("paint")}
          >
            开始绘制
          </button>
        </section>
      )}

      {step === "paint" && size != null && (
        <div className="map-editor-workspace">
          <aside className="map-editor-toolbar">
            <h2>{ui.brushStepLabel}</h2>
            {isEditMode && (
              <p className="map-editor-hint">
                二次编辑 · {size}×{size}（尺寸不可改）
              </p>
            )}
            <div className="map-editor-tiles">
              {tiles.map((tile, i) => (
                <button
                  key={`${tile.name}-${i}`}
                  type="button"
                  className={`map-editor-tile${selectedTile === i ? " is-active" : ""}`}
                  onClick={() => setSelectedTile(i)}
                  title={tile.name}
                >
                  <span
                    className="map-editor-swatch"
                    style={{ background: tile.colorKey, opacity: tile.opacity ?? 1 }}
                  />
                  <span className="map-editor-tile-name">{tile.name}</span>
                </button>
              ))}
            </div>
            <label className="map-editor-label">画笔大小</label>
            <div className="map-editor-brushes">
              {config.brushSizes.map((b) => (
                <button
                  key={b}
                  type="button"
                  className={`map-editor-brush${brushSize === b ? " is-active" : ""}`}
                  onClick={() => setBrushSize(b)}
                >
                  {b}
                </button>
              ))}
            </div>
            <p className="map-editor-hint">{ui.panHint}</p>
            <label className="map-editor-label" htmlFor="map-name">
              {ui.namePlaceholder}
            </label>
            <input
              id="map-name"
              className="map-editor-input"
              value={mapName}
              maxLength={config.maxNameLength}
              placeholder={config.autoIdPrefix + "…"}
              onChange={(e) => setMapName(e.target.value)}
            />
            <button
              type="button"
              className="map-editor-primary"
              disabled={saving}
              onClick={() => void onSave()}
            >
              {saving
                ? "保存中…"
                : isEditMode
                  ? (ui.updateLabel ?? "覆盖保存")
                  : ui.saveLabel}
            </button>
            {!isEditMode && (
              <button type="button" className="map-editor-secondary" onClick={() => setStep("size")}>
                重选尺寸
              </button>
            )}
          </aside>
          <div className="map-editor-canvas-wrap">
            <MapCanvas
              key={`${editMapId ?? "new"}-${size}`}
              width={size}
              height={size}
              tiles={tiles}
              selectedTileIndex={selectedTile}
              brushSize={brushSize}
              config={config}
              borderWallIndex={borderWallIndex}
              groundIndex={groundIndex}
              initialMapUrl={isEditMode ? editingEntry?.mapUrl : null}
              canvasRef={canvasHandle}
            />
          </div>
        </div>
      )}
    </div>
  );
}
