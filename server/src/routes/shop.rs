use axum::extract::State;
use axum::routing::get;
use axum::{Json, Router};

use crate::config::AppState;
use crate::models::ShopCatalog;

async fn shop_catalog(State(state): State<AppState>) -> Json<ShopCatalog> {
    Json(state.gameplay.shop_catalog.clone())
}

pub fn routes() -> Router<AppState> {
    Router::new()
        .route("/api/shop/catalog", get(shop_catalog))
        // 兼容旧路径：返回扁平 items
        .route("/api/shop/items", get(shop_items_flat))
}

async fn shop_items_flat(State(state): State<AppState>) -> Json<Vec<crate::models::ShopItem>> {
    let items: Vec<_> = state
        .gameplay
        .shop_catalog
        .zones
        .iter()
        .flat_map(|z| z.items.clone())
        .collect();
    Json(items)
}
