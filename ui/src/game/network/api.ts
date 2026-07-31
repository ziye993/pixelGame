import type {
  MapInfo,
  ShopItem,
  ColorsConfig,
  GameConfig,
  WeaponDef,
  MapListResponse,
  CreateMapRequest,
  CreateMapResponse,
  EditorConfig,
} from "../types";

const getNetworkCfg = () => ({
  retryDelayMs: 1000,
  maxRetries: 120,
});

let networkCfg = getNetworkCfg();

export function setNetworkConfig(cfg: { retryDelayMs: number; maxRetries: number }): void {
  networkCfg = cfg;
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function isMapStillLoading(info: MapInfo): boolean {
  return info.width === 0 && !!info.error?.includes("加载");
}

async function fetchJson<T>(url: string): Promise<T> {
  const res = await fetch(url);
  if (!res.ok) {
    let detail = "";
    try {
      const body = (await res.json()) as { error?: string };
      detail = body.error ? `: ${body.error}` : "";
    } catch {
      /* ignore */
    }
    throw new Error(`HTTP ${res.status} for ${url}${detail}`);
  }
  return res.json() as Promise<T>;
}

async function fetchJsonWithRetry<T>(url: string): Promise<T> {
  let lastError: Error | null = null;
  for (let attempt = 0; attempt < networkCfg.maxRetries; attempt++) {
    try {
      return await fetchJson<T>(url);
    } catch (e) {
      lastError = e instanceof Error ? e : new Error(String(e));
      await sleep(networkCfg.retryDelayMs);
    }
  }
  throw lastError ?? new Error(`请求失败: ${url}`);
}

export async function fetchMapInfo(mapId: string): Promise<MapInfo> {
  const url = `/api/map/info?mapId=${encodeURIComponent(mapId)}`;
  for (let attempt = 0; attempt < networkCfg.maxRetries; attempt++) {
    try {
      const info = await fetchJson<MapInfo>(url);
      if (isMapStillLoading(info)) {
        await sleep(networkCfg.retryDelayMs);
        continue;
      }
      return info;
    } catch (e) {
      if (attempt === networkCfg.maxRetries - 1) {
        throw e instanceof Error ? e : new Error(String(e));
      }
      await sleep(networkCfg.retryDelayMs);
    }
  }
  throw new Error("地图信息加载超时，请确认服务端已启动");
}

export async function fetchMaps(): Promise<MapListResponse> {
  return fetchJsonWithRetry<MapListResponse>("/api/maps");
}

export async function createMap(body: CreateMapRequest): Promise<CreateMapResponse> {
  const res = await fetch("/api/maps", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  if (!res.ok) {
    let detail = `HTTP ${res.status}`;
    try {
      const err = (await res.json()) as { error?: string };
      if (err.error) detail = err.error;
    } catch {
      /* ignore */
    }
    throw new Error(detail);
  }
  return res.json() as Promise<CreateMapResponse>;
}

/** 二次编辑：覆盖已有地图 PNG / 名称 */
export async function updateMap(
  mapId: string,
  body: CreateMapRequest,
): Promise<CreateMapResponse> {
  const res = await fetch(`/api/maps/${encodeURIComponent(mapId)}`, {
    method: "PUT",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  if (!res.ok) {
    let detail = `HTTP ${res.status}`;
    try {
      const err = (await res.json()) as { error?: string };
      if (err.error) detail = err.error;
    } catch {
      /* ignore */
    }
    throw new Error(detail);
  }
  return res.json() as Promise<CreateMapResponse>;
}

export async function fetchMapColors(): Promise<ColorsConfig> {
  return fetchJsonWithRetry<ColorsConfig>("/api/map/colors");
}

export async function fetchEditorConfig(): Promise<EditorConfig> {
  return fetchJsonWithRetry<EditorConfig>("/api/config/editor");
}

export async function fetchShopItems(): Promise<ShopItem[]> {
  return fetchJsonWithRetry<ShopItem[]>("/api/shop/items");
}

export async function fetchShopCatalog(): Promise<import("../types").ShopCatalog> {
  return fetchJsonWithRetry("/api/shop/catalog");
}

export async function fetchHealth(): Promise<{ ok: boolean }> {
  return fetchJsonWithRetry<{ ok: boolean }>("/health");
}

export async function fetchGameConfig(): Promise<GameConfig> {
  return fetchJsonWithRetry<GameConfig>("/api/config/game");
}

export async function fetchWeapons(): Promise<WeaponDef[]> {
  return fetchJsonWithRetry<WeaponDef[]>("/api/weapons");
}
