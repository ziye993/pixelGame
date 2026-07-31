import * as Phaser from "phaser";
import { gameSettings } from "../config/gameConfig";

export class CameraController {
  private scene: Phaser.Scene;
  private camera: Phaser.Cameras.Scene2D.Camera;
  private mapWidth: number;
  private mapHeight: number;
  private edgeScrollEnabled = true;
  /** 指针是否仍在游戏画布可视区域内；离开后停止贴边平移 */
  private pointerOverGame = true;

  constructor(scene: Phaser.Scene, mapWidth: number, mapHeight: number) {
    this.scene = scene;
    this.camera = scene.cameras.main;
    this.mapWidth = mapWidth;
    this.mapHeight = mapHeight;
    this.camera.setZoom(gameSettings.camera.defaultZoom);
    this.applyBounds();
    this.bindInput();
  }

  setEdgeScrollEnabled(enabled: boolean): void {
    this.edgeScrollEnabled = enabled;
  }

  setMapSize(mapWidth: number, mapHeight: number): void {
    this.mapWidth = mapWidth;
    this.mapHeight = mapHeight;
    this.applyBounds();
  }

  fitToMap(): void {
    const ts = gameSettings.tileSize;
    const worldW = this.mapWidth * ts;
    const worldH = this.mapHeight * ts;
    const zoomX = this.camera.width / worldW;
    const zoomY = this.camera.height / worldH;
    const zoom = Math.min(zoomX, zoomY) * 0.95;
    this.camera.setZoom(
      Phaser.Math.Clamp(zoom, gameSettings.camera.zoomMin, gameSettings.camera.zoomMax),
    );
    this.centerOnWorldPoint(worldW / 2, worldH / 2);
  }

  getZoom(): number {
    return this.camera.zoom;
  }

  getTileScreenSize(): number {
    return gameSettings.tileSize * this.camera.zoom;
  }

  centerOnWorldPoint(worldX: number, worldY: number): void {
    this.clampCenterTo(worldX, worldY);
  }

  /**
   * 空格专用：立刻尽量把角色放到视角中心（无动画）。
   * 贴边时钳制在地图内；缩放后仍按当前 zoom 计算半屏，保证能拉到角色。
   */
  snapCenterOn(worldX: number, worldY: number): void {
    this.clampCenterTo(worldX, worldY);
  }

  update(dtSeconds: number): void {
    if (!this.edgeScrollEnabled || !this.pointerOverGame) return;
    const { edgeScrollMargin, edgeScrollSpeed } = gameSettings.camera;
    const pointer = this.scene.input.activePointer;
    const cam = this.camera;
    const w = cam.width;
    const h = cam.height;

    // 坐标越界时不平移
    if (pointer.x < 0 || pointer.y < 0 || pointer.x > w || pointer.y > h) {
      return;
    }

    let dirX = 0;
    let dirY = 0;

    if (pointer.x < edgeScrollMargin) dirX = -1;
    else if (pointer.x > w - edgeScrollMargin) dirX = 1;

    if (pointer.y < edgeScrollMargin) dirY = -1;
    else if (pointer.y > h - edgeScrollMargin) dirY = 1;

    if (dirX === 0 && dirY === 0) return;

    const len = Math.hypot(dirX, dirY);
    dirX /= len;
    dirY /= len;

    const speed = edgeScrollSpeed / cam.zoom;
    const { x, y } = this.viewCenterWorld();
    this.clampCenterTo(x + dirX * speed * dtSeconds, y + dirY * speed * dtSeconds);
  }

  private applyBounds(): void {
    const ts = gameSettings.tileSize;
    const w = this.mapWidth * ts;
    const h = this.mapHeight * ts;
    this.camera.setBounds(0, 0, w, h);
  }

  private halfViewWorldSize(): { halfW: number; halfH: number } {
    const cam = this.camera;
    return {
      halfW: cam.width / (2 * cam.zoom),
      halfH: cam.height / (2 * cam.zoom),
    };
  }

  /** Phaser：scroll 是视口左上角；视口中心 = scroll + 半屏世界尺寸 */
  private viewCenterWorld(): { x: number; y: number } {
    const { halfW, halfH } = this.halfViewWorldSize();
    return {
      x: this.camera.scrollX + halfW,
      y: this.camera.scrollY + halfH,
    };
  }

  /**
   * 把视口中心尽量移到 (centerX, centerY)。
   * scroll 按 Phaser 约定写左上角；地图比视口小时整图可见即可。
   */
  private clampCenterTo(centerX: number, centerY: number): void {
    const cam = this.camera;
    const { halfW, halfH } = this.halfViewWorldSize();
    const ts = gameSettings.tileSize;
    const worldW = this.mapWidth * ts;
    const worldH = this.mapHeight * ts;
    const viewW = halfW * 2;
    const viewH = halfH * 2;

    if (worldW <= viewW) {
      cam.scrollX = (worldW - viewW) / 2;
    } else {
      cam.scrollX = Phaser.Math.Clamp(centerX - halfW, 0, worldW - viewW);
    }

    if (worldH <= viewH) {
      cam.scrollY = (worldH - viewH) / 2;
    } else {
      cam.scrollY = Phaser.Math.Clamp(centerY - halfH, 0, worldH - viewH);
    }
  }

  private bindInput(): void {
    const { zoomMin, zoomMax, wheelSensitivity } = gameSettings.camera;
    // 离开画布时指针常被钉在边缘，必须用进出事件停掉贴边平移
    this.scene.input.on("gameout", () => {
      this.pointerOverGame = false;
    });
    this.scene.input.on("gameover", () => {
      this.pointerOverGame = true;
    });
    this.scene.input.on(
      "wheel",
      (
        _pointer: Phaser.Input.Pointer,
        _gos: unknown,
        _dx: number,
        dy: number,
        _dz: number,
        event?: WheelEvent,
      ) => {
        if (dy === 0) return;
        event?.preventDefault();

        const cam = this.camera;
        const factor = dy > 0 ? 1 - wheelSensitivity : 1 + wheelSensitivity;
        const newZoom = Phaser.Math.Clamp(cam.zoom * factor, zoomMin, zoomMax);
        if (newZoom === cam.zoom) return;

        // 缩放前记下世界中心，缩放后仍对准同一点
        const { x, y } = this.viewCenterWorld();
        cam.setZoom(newZoom);
        this.clampCenterTo(x, y);
      },
    );
  }
}
