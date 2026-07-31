use axum::extract::{Path, Query, State};
use axum::http::StatusCode;
use axum::routing::{get, put};
use axum::{Json, Router};
use serde::Deserialize;

use crate::config::AppState;
use crate::map::catalog;
use crate::models::{
    ColorsConfig, CreateMapRequest, CreateMapResponse, MapInfo, MapListResponse,
};

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
struct MapInfoQuery {
    map_id: Option<String>,
}

async fn map_info(
    State(state): State<AppState>,
    Query(q): Query<MapInfoQuery>,
) -> Result<Json<MapInfo>, (StatusCode, Json<serde_json::Value>)> {
    let map_id = q.map_id.as_deref().map(str::trim).filter(|s| !s.is_empty());
    let Some(map_id) = map_id else {
        return Err((
            StatusCode::BAD_REQUEST,
            Json(serde_json::json!({ "error": "缺少 mapId 查询参数" })),
        ));
    };

    let catalog = catalog::load_catalog(&catalog::catalog_path(
        &state.assets_root,
        &state.gameplay.maps_catalog,
    ))
    .map_err(|e| {
        (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(serde_json::json!({ "error": e })),
        )
    })?;

    let entry = catalog::find_entry(&catalog, map_id).ok_or_else(|| {
        (
            StatusCode::NOT_FOUND,
            Json(serde_json::json!({ "error": format!("地图不存在: {}", map_id) })),
        )
    })?;

    let shared = {
        let map = state.map_state.read().expect("map state lock");
        (map.colors.clone(), map.colors_config.clone())
    };

    let loaded = crate::map::load_map_by_entry(
        &state.assets_root,
        entry,
        state.gameplay.clone(),
        Some(shared),
    );

    if let Some(err) = &loaded.info.error {
        return Err((
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(serde_json::json!({ "error": err })),
        ));
    }

    Ok(Json(loaded.info))
}

async fn map_colors(State(state): State<AppState>) -> Json<ColorsConfig> {
    let map = state.map_state.read().expect("map state lock");
    Json((*map.colors_config).clone())
}

async fn list_maps(
    State(state): State<AppState>,
) -> Result<Json<MapListResponse>, (StatusCode, Json<serde_json::Value>)> {
    catalog::list_maps(&state.assets_root, &state.gameplay.maps_catalog)
        .map(Json)
        .map_err(|e| {
            (
                StatusCode::INTERNAL_SERVER_ERROR,
                Json(serde_json::json!({ "error": e })),
            )
        })
}

async fn create_map(
    State(state): State<AppState>,
    Json(req): Json<CreateMapRequest>,
) -> Result<Json<CreateMapResponse>, (StatusCode, Json<serde_json::Value>)> {
    let tiles = {
        let map = state.map_state.read().expect("map state lock");
        map.colors.clone()
    };
    match catalog::create_map(
        &state.assets_root,
        &state.gameplay.maps_catalog,
        tiles.as_ref(),
        req,
    ) {
        Ok(resp) => Ok(Json(resp)),
        Err(e) => Err((
            StatusCode::BAD_REQUEST,
            Json(serde_json::json!({ "error": e })),
        )),
    }
}

async fn update_map(
    State(state): State<AppState>,
    Path(map_id): Path<String>,
    Json(req): Json<CreateMapRequest>,
) -> Result<Json<CreateMapResponse>, (StatusCode, Json<serde_json::Value>)> {
    if state.room_manager.has_active_room(&map_id).await {
        return Err((
            StatusCode::CONFLICT,
            Json(serde_json::json!({
                "error": "该地图正在对局中，无法覆盖保存。请等房间空闲后再编辑。"
            })),
        ));
    }

    let tiles = {
        let map = state.map_state.read().expect("map state lock");
        map.colors.clone()
    };
    match catalog::update_map(
        &state.assets_root,
        &state.gameplay.maps_catalog,
        tiles.as_ref(),
        &map_id,
        req,
    ) {
        Ok(resp) => {
            state.room_manager.invalidate_map_cache(&map_id).await;
            Ok(Json(resp))
        }
        Err(e) => Err((
            StatusCode::BAD_REQUEST,
            Json(serde_json::json!({ "error": e })),
        )),
    }
}

pub fn routes() -> Router<AppState> {
    Router::new()
        .route("/api/map/info", get(map_info))
        .route("/api/map/colors", get(map_colors))
        .route("/api/maps", get(list_maps).post(create_map))
        .route("/api/maps/{map_id}", put(update_map))
}
