import type { HudState, ShopItemDef } from "../game/types";
import { gameSettings } from "../game/config/gameConfig";
import "../styles/hud.css";
import "../styles/shopMenu.css";
import "../styles/inventory.css";

interface HudProps {
  state: HudState;
  onShopBuy?: (itemId: string) => void;
  onCloseShopMenu?: () => void;
  onUseFood?: () => void;
  onEquipAccessory?: (id: string) => void;
  onCloseInventory?: () => void;
}

const STATUS_LABEL: Record<NonNullable<HudState["connectionStatus"]>, string> = {
  connecting: "连接中…",
  connected: "已连接",
  disconnected: "已断开",
  error: "连接错误",
};

export function Hud({
  state,
  onShopBuy,
  onCloseShopMenu,
  onUseFood,
  onEquipAccessory,
  onCloseInventory,
}: HudProps) {
  const status = state.connectionStatus;
  const statusText = status ? STATUS_LABEL[status] : undefined;
  const inv = gameSettings.inventory;

  return (
    <>
      <div className="hud">
        <div className="hud-title">{gameSettings.hud.title}</div>
        {state.error ? (
          <div className="hud-error">{state.error}</div>
        ) : (
          <>
            {statusText && (
              <div className="hud-row">
                <span>连接</span>
                <span className={`hud-status hud-status--${status}`}>{statusText}</span>
              </div>
            )}
            {state.roomId && (
              <div className="hud-row">
                <span>房间</span>
                <span>{state.roomId}</span>
              </div>
            )}
            {state.playerId && (
              <div className="hud-row">
                <span>玩家</span>
                <span>{state.playerId}</span>
              </div>
            )}
            {state.onlineCount !== undefined && (
              <div className="hud-row">
                <span>在线</span>
                <span>{state.onlineCount}</span>
              </div>
            )}
            <div className="hud-row">
              <span>HP</span>
              <span>
                {state.hp}/{state.maxHp}
              </span>
            </div>
            <div className="hud-row">
              <span>金币</span>
              <span>{state.gold}</span>
            </div>
            <div className="hud-row">
              <span>食物</span>
              <span>{state.food}</span>
            </div>
            <div className="hud-row">
              <span>武器</span>
              <span>
                [{state.weaponSlot ?? 3}] {state.weaponName}
              </span>
            </div>
            {(state.killStreak ?? 0) > 0 && (
              <div className="hud-row">
                <span>连杀</span>
                <span>
                  {state.killStreak}
                  {(state.killBuffStacks ?? 0) > 0 ? ` · 热血${state.killBuffStacks}层` : ""}
                  {state.berserk ? " · 走火入魔" : ""}
                </span>
              </div>
            )}
            {state.weaponRanged && (
              <div className="hud-row">
                <span>弹药</span>
                <span>
                  {state.ammoInMag ?? 0}/{state.ammoReserve ?? 0}
                  {state.reloading ? " · 换弹中" : ""}
                </span>
              </div>
            )}
            {state.spawnCountdownSec !== undefined && state.spawnCountdownSec > 0 && (
              <div className="hud-row">
                <span>出生</span>
                <span>{state.spawnCountdownSec}s</span>
              </div>
            )}
            {state.shopChannelSec !== undefined && state.shopChannelSec > 0 && (
              <div className="hud-row">
                <span>进店</span>
                <span>{state.shopChannelSec}s</span>
              </div>
            )}
          </>
        )}
        <div className="hud-hint">{state.hint}</div>
      </div>

      {state.shopMenuOpen && (
        <ShopMenuPanel
          title={state.shopMenuTitle ?? "商店"}
          items={state.shopMenuItems ?? []}
          gold={state.gold}
          onBuy={(id) => onShopBuy?.(id)}
          onClose={() => onCloseShopMenu?.()}
        />
      )}

      {state.inventoryOpen && (
        <InventoryPanel
          title={inv.title}
          gold={state.gold}
          food={state.food}
          weaponName={state.weaponName}
          accessories={state.accessories ?? []}
          useFoodLabel={inv.useFoodLabel}
          equipAccessoryLabel={inv.equipAccessoryLabel}
          emptyFoodHint={inv.emptyFoodHint}
          foodBuffHint={inv.foodBuffHint}
          onUseFood={() => onUseFood?.()}
          onEquipAccessory={(id) => onEquipAccessory?.(id)}
          onClose={() => onCloseInventory?.()}
        />
      )}
    </>
  );
}

function ShopMenuPanel({
  title,
  items,
  gold,
  onBuy,
  onClose,
}: {
  title: string;
  items: ShopItemDef[];
  gold: number;
  onBuy: (id: string) => void;
  onClose: () => void;
}) {
  return (
    <div className="shop-menu">
      <div className="shop-menu-header">
        <h2>{title}</h2>
        <button type="button" className="shop-menu-close" onClick={onClose}>
          关闭
        </button>
      </div>
      <p className="shop-menu-gold">金币：{gold}</p>
      <ul className="shop-menu-list">
        {items.map((it) => (
          <li key={it.id} className="shop-menu-item">
            <div>
              <div className="shop-menu-name">{it.name}</div>
              <div className="shop-menu-desc">{it.description}</div>
            </div>
            <button
              type="button"
              className="shop-menu-buy"
              disabled={gold < it.priceGold}
              onClick={() => onBuy(it.id)}
            >
              {it.priceGold}G
            </button>
          </li>
        ))}
      </ul>
    </div>
  );
}

function InventoryPanel({
  title,
  gold,
  food,
  weaponName,
  accessories,
  useFoodLabel,
  equipAccessoryLabel,
  emptyFoodHint,
  foodBuffHint,
  onUseFood,
  onEquipAccessory,
  onClose,
}: {
  title: string;
  gold: number;
  food: number;
  weaponName: string;
  accessories: string[];
  useFoodLabel: string;
  equipAccessoryLabel: string;
  emptyFoodHint: string;
  foodBuffHint: string;
  onUseFood: () => void;
  onEquipAccessory: (id: string) => void;
  onClose: () => void;
}) {
  return (
    <div className="inventory-panel">
      <div className="inventory-header">
        <h2>{title}</h2>
        <button type="button" className="inventory-close" onClick={onClose}>
          关闭
        </button>
      </div>
      <ul className="inventory-list">
        <li className="inventory-item">
          <div>
            <div className="inventory-name">金币</div>
            <div className="inventory-desc">{gold}</div>
          </div>
        </li>
        <li className="inventory-item">
          <div>
            <div className="inventory-name">食物 × {food}</div>
            <div className="inventory-desc">{food > 0 ? foodBuffHint : emptyFoodHint}</div>
          </div>
          <button
            type="button"
            className="inventory-action"
            disabled={food <= 0}
            onClick={onUseFood}
          >
            {useFoodLabel}
          </button>
        </li>
        <li className="inventory-item">
          <div>
            <div className="inventory-name">武器</div>
            <div className="inventory-desc">{weaponName}</div>
          </div>
        </li>
        {accessories.length === 0 ? (
          <li className="inventory-item">
            <div>
              <div className="inventory-name">配件</div>
              <div className="inventory-desc">暂无</div>
            </div>
          </li>
        ) : (
          accessories.map((id) => (
            <li key={id} className="inventory-item">
              <div>
                <div className="inventory-name">{id}</div>
                <div className="inventory-desc">配件</div>
              </div>
              <button
                type="button"
                className="inventory-action"
                onClick={() => onEquipAccessory(id)}
              >
                {equipAccessoryLabel}
              </button>
            </li>
          ))
        )}
      </ul>
    </div>
  );
}
