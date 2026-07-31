import { useEffect, useState } from "react";
import { fetchGameConfig, fetchMaps } from "../game/network/api";
import { applyGameConfig, gameSettings } from "../game/config/gameConfig";
import type { MapListItem } from "../game/types";
import "./mapSelect.css";

interface MapSelectPageProps {
  onPlay: (mapId: string) => void;
  onOpenEditor: () => void;
  onEditMap: (mapId: string) => void;
}

export function MapSelectPage({ onPlay, onOpenEditor, onEditMap }: MapSelectPageProps) {
  const [maps, setMaps] = useState<MapListItem[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [ready, setReady] = useState(false);

  useEffect(() => {
    let cancelled = false;
    (async () => {
      try {
        const cfg = await fetchGameConfig();
        if (cancelled) return;
        applyGameConfig(cfg);
        setReady(true);
        const list = await fetchMaps();
        if (cancelled) return;
        setMaps(list.maps);
      } catch (e) {
        if (!cancelled) setError(e instanceof Error ? e.message : "加载失败");
      } finally {
        if (!cancelled) setLoading(false);
      }
    })();
    return () => {
      cancelled = true;
    };
  }, []);

  const ui = gameSettings.mapSelect;

  return (
    <div className="map-select">
      <header className="map-select-header">
        <h1 className="map-select-title">{ready ? ui.title : "选择地图"}</h1>
        <button type="button" className="map-select-editor-btn" onClick={onOpenEditor}>
          {ready ? ui.editorButtonLabel : "地图编辑器"}
        </button>
      </header>

      {loading && <p className="map-select-status">加载地图列表…</p>}
      {error && <p className="map-select-error">{error}</p>}

      {!loading && !error && maps.length === 0 && (
        <p className="map-select-empty">{ui.emptyHint}</p>
      )}

      {!loading && maps.length > 0 && (
        <>
          <p className="map-select-hint">{ui.playHint}</p>
          <div className="map-select-grid">
            {maps.map((m) => (
              <div key={m.id} className="map-select-card">
                <button
                  type="button"
                  className="map-select-card-main"
                  onClick={() => onPlay(m.id)}
                >
                  <div className="map-select-thumb-wrap">
                    <img
                      className="map-select-thumb"
                      src={m.thumbnailUrl}
                      alt={m.name}
                      loading="lazy"
                    />
                  </div>
                  <div className="map-select-meta">
                    <span className="map-select-name">{m.name}</span>
                    <span className="map-select-size">
                      {m.width}×{m.height}
                    </span>
                  </div>
                </button>
                <button
                  type="button"
                  className="map-select-edit-btn"
                  onClick={(e) => {
                    e.stopPropagation();
                    onEditMap(m.id);
                  }}
                >
                  {ui.editMapLabel ?? "编辑"}
                </button>
              </div>
            ))}
          </div>
        </>
      )}
    </div>
  );
}
