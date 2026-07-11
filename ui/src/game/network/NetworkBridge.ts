import type { GameSocket } from "./ws";
import type { ServerMessage } from "../types";

export interface NetworkBridgeHandlers {
  onRoomState: (msg: Extract<ServerMessage, { type: "roomState" }>) => void;
  onPlayerJoin: (msg: Extract<ServerMessage, { type: "playerJoin" }>) => void;
  onPlayerLeave: (msg: Extract<ServerMessage, { type: "playerLeave" }>) => void;
  onPlayerState: (msg: Extract<ServerMessage, { type: "playerState" }>) => void;
  onMapCellDestroyed: (msg: Extract<ServerMessage, { type: "mapCellDestroyed" }>) => void;
  onDropSpawned: (msg: Extract<ServerMessage, { type: "dropSpawned" }>) => void;
  onDropRemoved: (msg: Extract<ServerMessage, { type: "dropRemoved" }>) => void;
  onDamageEvent: (msg: Extract<ServerMessage, { type: "damageEvent" }>) => void;
  onError: (msg: Extract<ServerMessage, { type: "error" }>) => void;
}

export class NetworkBridge {
  private socket: GameSocket;

  constructor(socket: GameSocket, handlers: NetworkBridgeHandlers) {
    this.socket = socket;
    const dispatch = (msg: ServerMessage) => {
      switch (msg.type) {
        case "roomState":
          handlers.onRoomState(msg);
          break;
        case "playerJoin":
          handlers.onPlayerJoin(msg);
          break;
        case "playerLeave":
          handlers.onPlayerLeave(msg);
          break;
        case "playerState":
          handlers.onPlayerState(msg);
          break;
        case "mapCellDestroyed":
          handlers.onMapCellDestroyed(msg);
          break;
        case "dropSpawned":
          handlers.onDropSpawned(msg);
          break;
        case "dropRemoved":
          handlers.onDropRemoved(msg);
          break;
        case "damageEvent":
          handlers.onDamageEvent(msg);
          break;
        case "error":
          handlers.onError(msg);
          break;
        default:
          break;
      }
    };

    const originalConnect = socket.connect.bind(socket);
    socket.connect = (roomId: string) => {
      originalConnect(roomId);
    };

    // Handlers wired via createGameSocket onMessage — store reference
    (this as { _dispatch?: (msg: ServerMessage) => void })._dispatch = dispatch;
  }

  getSocket(): GameSocket {
    return this.socket;
  }

  dispatch(msg: ServerMessage): void {
    (this as { _dispatch?: (msg: ServerMessage) => void })._dispatch?.(msg);
  }
}
