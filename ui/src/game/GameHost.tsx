import { useEffect, useRef } from "react";
import * as Phaser from "phaser";
import { buildPhaserConfig } from "./config/gameConfig";
import { GameScene } from "./scenes/GameScene";
import type { GameCallbacks, HudState } from "./types";

export interface GameHostApi {
  buyShopItem: (itemId: string) => void;
  closeShopMenu: () => void;
  useFood: () => void;
  setInventoryOpen: (open: boolean) => void;
  toggleInventory: () => void;
}

interface GameHostProps {
  mapId: string;
  callbacks: GameCallbacks;
  onReady?: (api: GameHostApi) => void;
}

export function GameHost({ mapId, callbacks, onReady }: GameHostProps) {
  const containerRef = useRef<HTMLDivElement>(null);
  const gameRef = useRef<Phaser.Game | null>(null);
  const callbacksRef = useRef(callbacks);
  callbacksRef.current = callbacks;
  const onReadyRef = useRef(onReady);
  onReadyRef.current = onReady;

  useEffect(() => {
    if (!containerRef.current || gameRef.current) return;

    const game = new Phaser.Game({
      ...buildPhaserConfig(),
      parent: containerRef.current,
      scene: [],
    });

    game.scene.add("GameScene", GameScene, true, {
      mapId,
      callbacks: {
        onHudUpdate: (state: Partial<HudState>) => callbacksRef.current.onHudUpdate(state),
      },
    });

    gameRef.current = game;

    const getScene = () => game.scene.getScene("GameScene") as GameScene | null;
    onReadyRef.current?.({
      buyShopItem: (itemId) => getScene()?.buyShopItem(itemId),
      closeShopMenu: () => getScene()?.closeShopMenu(),
      useFood: () => getScene()?.useFood(),
      setInventoryOpen: (open) => getScene()?.setInventoryOpen(open),
      toggleInventory: () => getScene()?.toggleInventory(),
    });

    const preventContextMenu = (e: Event) => e.preventDefault();
    const preventWheel = (e: WheelEvent) => e.preventDefault();
    containerRef.current.addEventListener("contextmenu", preventContextMenu);
    containerRef.current.addEventListener("wheel", preventWheel, { passive: false });

    return () => {
      containerRef.current?.removeEventListener("contextmenu", preventContextMenu);
      containerRef.current?.removeEventListener("wheel", preventWheel);
      game.destroy(true);
      gameRef.current = null;
    };
  }, [mapId]);

  return <div ref={containerRef} className="phaser-root" />;
}
