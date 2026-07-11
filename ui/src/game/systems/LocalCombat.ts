import type { DropType, WeaponDef } from "../types";
import type { MapRenderer } from "./MapRenderer";
import type { MapRuntime } from "./MapRuntime";

export interface CombatResult {
  destroyed: boolean;
  x: number;
  y: number;
  dropType: DropType;
  dropAmount: number;
}

export type CellHitResult =
  | { kind: "pass" }
  | { kind: "stop" }
  | { kind: "damaged" }
  | ({ kind: "destroyed" } & CombatResult);

export class LocalCombat {
  private mapRuntime: MapRuntime;
  private mapRenderer: MapRenderer;
  private weapon: WeaponDef;
  private lastAttack = 0;

  constructor(mapRuntime: MapRuntime, mapRenderer: MapRenderer, weapon: WeaponDef) {
    this.mapRuntime = mapRuntime;
    this.mapRenderer = mapRenderer;
    this.weapon = weapon;
  }

  getMapRuntime(): MapRuntime {
    return this.mapRuntime;
  }

  getWeapon(): WeaponDef {
    return this.weapon;
  }

  canFire(now: number): boolean {
    return now - this.lastAttack >= 1000 / this.weapon.fireRate;
  }

  markFired(now: number): void {
    this.lastAttack = now;
  }

  hitCell(tileX: number, tileY: number): CellHitResult {
    const cell = this.mapRuntime.getCell(tileX, tileY);
    if (!cell) return { kind: "stop" };

    if (cell.destructible && cell.hp > 0) {
      const newHp = cell.hp - this.weapon.damage;
      if (newHp > 0) {
        this.mapRuntime.setHp(tileX, tileY, newHp);
        return { kind: "damaged" };
      }

      const dropType = cell.dropType;
      const dropAmount = cell.dropAmount;
      this.mapRuntime.markDestroyed(tileX, tileY);
      this.mapRenderer.updateCell(tileX, tileY);

      return {
        kind: "destroyed",
        destroyed: true,
        x: tileX,
        y: tileY,
        dropType,
        dropAmount,
      };
    }

    if (cell.blocksProjectile) return { kind: "stop" };
    return { kind: "pass" };
  }
}
