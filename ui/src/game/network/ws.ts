import type { ClientMessage, ConnectionStatus, ServerMessage } from "../types";

export interface GameSocketHandlers {
  onMessage: (msg: ServerMessage) => void;
  onConnectionChange: (status: ConnectionStatus, detail?: string) => void;
}

export interface GameSocket {
  connect(roomId: string): void;
  disconnect(): void;
  send(msg: ClientMessage): void;
  sendInput(moveX: number, moveY: number, aimAngle: number): void;
  sendAttack(aimAngle: number): void;
  sendReload(): void;
  sendUseItem(itemType: string): void;
  sendSelectSpawn(x: number, y: number): void;
  sendShopToggle(): void;
  sendShopDoorEnter(shopId: string): void;
  sendShopBuy(itemId: string): void;
  sendSelectWeaponSlot(slot: number): void;
  getStatus(): ConnectionStatus;
}

function wsUrl(roomId: string): string {
  const proto = window.location.protocol === "https:" ? "wss:" : "ws:";
  const host = window.location.host;
  return `${proto}//${host}/ws/room/${encodeURIComponent(roomId)}`;
}

export function createGameSocket(handlers: GameSocketHandlers): GameSocket {
  let socket: WebSocket | null = null;
  let status: ConnectionStatus = "disconnected";
  let roomId = "default";
  let seq = 0;

  const setStatus = (next: ConnectionStatus, detail?: string) => {
    status = next;
    handlers.onConnectionChange(status, detail);
  };

  const connect = (rid: string) => {
    roomId = rid;
    socket?.close();
    setStatus("connecting");

    const ws = new WebSocket(wsUrl(roomId));
    socket = ws;

    ws.onopen = () => {
      setStatus("connected");
      ws.send(JSON.stringify({ type: "joinRoom", roomId }));
    };

    ws.onmessage = (ev) => {
      try {
        const msg = JSON.parse(String(ev.data)) as ServerMessage;
        handlers.onMessage(msg);
      } catch {
        handlers.onMessage({
          type: "error",
          code: "parse_error",
          message: "Invalid server message",
        });
      }
    };

    ws.onerror = () => {
      setStatus("error", "WebSocket connection failed");
    };

    ws.onclose = () => {
      if (socket === ws) {
        setStatus("disconnected", "Disconnected from server");
        socket = null;
      }
    };
  };

  const disconnect = () => {
    if (socket?.readyState === WebSocket.OPEN) {
      socket.send(JSON.stringify({ type: "leaveRoom" }));
    }
    socket?.close();
    socket = null;
    setStatus("disconnected");
  };

  const send = (msg: ClientMessage) => {
    if (socket?.readyState !== WebSocket.OPEN) return;
    socket.send(JSON.stringify(msg));
  };

  return {
    connect,
    disconnect,
    send,
    sendInput(moveX, moveY, aimAngle) {
      seq += 1;
      send({ type: "input", seq, moveX, moveY, aimAngle });
    },
    sendAttack(aimAngle) {
      seq += 1;
      send({ type: "attack", seq, aimAngle });
    },
    sendReload() {
      send({ type: "reload" });
    },
    sendUseItem(itemType: string) {
      send({ type: "useItem", itemType });
    },
    sendSelectSpawn(x: number, y: number) {
      send({ type: "selectSpawn", x, y });
    },
    sendShopToggle() {
      send({ type: "shopToggle" });
    },
    sendShopDoorEnter(shopId: string) {
      send({ type: "shopDoorEnter", shopId });
    },
    sendShopBuy(itemId: string) {
      send({ type: "shopBuy", itemId });
    },
    sendSelectWeaponSlot(slot: number) {
      send({ type: "selectWeaponSlot", slot });
    },
    getStatus: () => status,
  };
}
