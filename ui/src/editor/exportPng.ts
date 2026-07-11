/** ImageData / 离屏 canvas → PNG base64（无 data: 前缀） */

export function canvasToPngBase64(canvas: HTMLCanvasElement): Promise<string> {
  return new Promise((resolve, reject) => {
    canvas.toBlob(
      (blob) => {
        if (!blob) {
          reject(new Error("导出 PNG 失败"));
          return;
        }
        const reader = new FileReader();
        reader.onload = () => {
          const result = reader.result as string;
          const idx = result.indexOf("base64,");
          resolve(idx >= 0 ? result.slice(idx + "base64,".length) : result);
        };
        reader.onerror = () => reject(new Error("读取 PNG 失败"));
        reader.readAsDataURL(blob);
      },
      "image/png",
    );
  });
}

export function imageDataToPngBase64(imageData: ImageData): Promise<string> {
  const canvas = document.createElement("canvas");
  canvas.width = imageData.width;
  canvas.height = imageData.height;
  const ctx = canvas.getContext("2d");
  if (!ctx) return Promise.reject(new Error("无法创建 canvas"));
  ctx.putImageData(imageData, 0, 0);
  return canvasToPngBase64(canvas);
}

export function parseHexRgb(hex: string): [number, number, number] {
  const s = hex.replace("#", "");
  return [
    parseInt(s.slice(0, 2), 16),
    parseInt(s.slice(2, 4), 16),
    parseInt(s.slice(4, 6), 16),
  ];
}
