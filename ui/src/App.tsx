import { useCallback, useEffect, useRef, useState } from "react";
import { GameHost } from "./game/GameHost";
import { Hud } from "./components/Hud";
import { MapSelectPage } from "./pages/MapSelectPage";
import { MapEditorPage } from "./editor/MapEditorPage";
import type { HudState } from "./game/types";
import { gameSettings } from "./game/config/gameConfig";
import "./styles/global.css";

type AppView = "select" | "editor" | "game";

function viewFromUrl(): { view: AppView; mapId: string | null; editMapId: string | null } {
  const params = new URLSearchParams(window.location.search);
  if (params.get("view") === "editor") {
    return { view: "editor", mapId: null, editMapId: params.get("edit") };
  }
  const mapId = params.get("map");
  if (mapId) {
    return { view: "game", mapId, editMapId: null };
  }
  return { view: "select", mapId: null, editMapId: null };
}

function setUrl(view: AppView, mapId?: string, editMapId?: string) {
  const url = new URL(window.location.href);
  url.search = "";
  if (view === "editor") {
    url.searchParams.set("view", "editor");
    if (editMapId) url.searchParams.set("edit", editMapId);
  } else if (view === "game" && mapId) {
    url.searchParams.set("map", mapId);
  }
  window.history.pushState({}, "", url);
}

const initialHud: HudState = {
  hp: 100,
  maxHp: 100,
  gold: 0,
  food: 0,
  weaponName: "刀",
  hint: "加载中…",
  connectionStatus: "connecting",
  inventoryOpen: false,
  accessories: [],
};

export default function App() {
  const initial = viewFromUrl();
  const [view, setView] = useState<AppView>(initial.view);
  const [mapId, setMapId] = useState<string | null>(initial.mapId);
  const [editMapId, setEditMapId] = useState<string | null>(initial.editMapId);
  const [hud, setHud] = useState<HudState>(initialHud);
  const buyRef = useRef<((itemId: string) => void) | null>(null);
  const closeMenuRef = useRef<(() => void) | null>(null);
  const useFoodRef = useRef<(() => void) | null>(null);
  const setInventoryOpenRef = useRef<((open: boolean) => void) | null>(null);

  const onHudUpdate = useCallback((partial: Partial<HudState>) => {
    setHud((prev) => ({ ...prev, ...partial }));
  }, []);

  useEffect(() => {
    const onPop = () => {
      const next = viewFromUrl();
      setView(next.view);
      setMapId(next.mapId);
      setEditMapId(next.editMapId);
      if (next.view !== "game") {
        setHud(initialHud);
      }
    };
    window.addEventListener("popstate", onPop);
    return () => window.removeEventListener("popstate", onPop);
  }, []);

  const goSelect = () => {
    setUrl("select");
    setView("select");
    setMapId(null);
    setEditMapId(null);
    setHud(initialHud);
  };

  const goEditor = (id?: string) => {
    setUrl("editor", undefined, id);
    setEditMapId(id ?? null);
    setView("editor");
  };

  const goPlay = (id: string) => {
    setUrl("game", id);
    setMapId(id);
    setEditMapId(null);
    setView("game");
    setHud(initialHud);
  };

  if (view === "select") {
    return (
      <MapSelectPage
        onPlay={goPlay}
        onOpenEditor={() => goEditor()}
        onEditMap={(id) => goEditor(id)}
      />
    );
  }

  if (view === "editor") {
    return <MapEditorPage key={editMapId ?? "new"} onBack={goSelect} editMapId={editMapId} />;
  }

  if (!mapId) {
    return (
      <MapSelectPage
        onPlay={goPlay}
        onOpenEditor={() => goEditor()}
        onEditMap={(id) => goEditor(id)}
      />
    );
  }

  return (
    <div className="app">
      <Hud
        state={hud}
        onShopBuy={(itemId) => buyRef.current?.(itemId)}
        onCloseShopMenu={() => closeMenuRef.current?.()}
        onUseFood={() => useFoodRef.current?.()}
        onEquipAccessory={() => {
          alert(gameSettings.inventory.accessoryStubHint);
        }}
        onCloseInventory={() => setInventoryOpenRef.current?.(false)}
      />
      <GameHost
        key={mapId}
        mapId={mapId}
        callbacks={{ onHudUpdate }}
        onReady={(api) => {
          buyRef.current = api.buyShopItem;
          closeMenuRef.current = api.closeShopMenu;
          useFoodRef.current = api.useFood;
          setInventoryOpenRef.current = api.setInventoryOpen;
        }}
      />
    </div>
  );
}
