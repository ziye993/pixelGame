use axum::{
    extract::{
        ws::{Message, WebSocket, WebSocketUpgrade},
        Path, State,
    },
    response::Response,
};
use futures_util::{SinkExt, StreamExt};
use tokio::sync::mpsc;
use uuid::Uuid;

use crate::protocol::{ClientMessage, ServerMessage};
use crate::AppState;

pub fn routes() -> axum::Router<AppState> {
    axum::Router::new().route("/ws/room/{room_id}", axum::routing::get(ws_handler))
}

async fn ws_handler(
    ws: WebSocketUpgrade,
    Path(room_id): Path<String>,
    State(state): State<AppState>,
) -> Response {
    ws.on_upgrade(move |socket| handle_socket(socket, room_id, state))
}

async fn handle_socket(socket: WebSocket, room_id: String, state: AppState) {
    let (mut ws_tx, mut ws_rx) = socket.split();
    let (msg_tx, mut msg_rx) = mpsc::unbounded_channel::<ServerMessage>();
    let player_id = Uuid::new_v4().to_string();
    let mut joined = false;
    let room_mgr = state.room_manager.clone();

    let send_task = tokio::spawn(async move {
        while let Some(msg) = msg_rx.recv().await {
            let json = match serde_json::to_string(&msg) {
                Ok(j) => j,
                Err(e) => {
                    tracing::warn!("serialize error: {}", e);
                    continue;
                }
            };
            if ws_tx.send(Message::Text(json.into())).await.is_err() {
                break;
            }
        }
    });

    while let Some(result) = ws_rx.next().await {
        let msg = match result {
            Ok(m) => m,
            Err(_) => break,
        };

        match msg {
            Message::Text(text) => {
                let parsed: Result<ClientMessage, _> = serde_json::from_str(&text);
                match parsed {
                    Ok(client_msg) => match client_msg {
                        ClientMessage::JoinRoom { .. } if !joined => {
                            match room_mgr
                                .join_room(&room_id, player_id.clone(), msg_tx.clone())
                                .await
                            {
                                Ok(()) => joined = true,
                                Err(err) => {
                                    let _json = serde_json::to_string(&err).unwrap_or_default();
                                    if send_task.is_finished() {
                                        break;
                                    }
                                    // Error sent via join_room reply channel
                                    let _ = msg_tx.send(err);
                                }
                            }
                        }
                        ClientMessage::LeaveRoom => {
                            if joined {
                                room_mgr.leave_room(&room_id, &player_id).await;
                            }
                            break;
                        }
                        ClientMessage::JoinRoom { .. } => {}
                        other if joined => {
                            if let Err(err) = room_mgr
                                .send_message(&room_id, &player_id, other)
                                .await
                            {
                                let _ = msg_tx.send(err);
                            }
                        }
                        _ => {
                            let _ = msg_tx.send(ServerMessage::Error {
                                code: "not_joined".to_string(),
                                message: "Send joinRoom first".to_string(),
                            });
                        }
                    },
                    Err(e) => {
                        tracing::warn!("Invalid client message: {}", e);
                    }
                }
            }
            Message::Close(_) => break,
            _ => {}
        }
    }

    if joined {
        room_mgr.leave_room(&room_id, &player_id).await;
    }
    send_task.abort();
}
