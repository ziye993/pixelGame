"""Generate sample map PNG using only Python stdlib."""
import struct
import zlib
from pathlib import Path


def write_png(path: Path, width: int, height: int, rgb_rows: list[list[tuple[int, int, int]]]) -> None:
    raw = b"".join(
        b"\x00" + bytes(row[x][0] for x in range(width))  # wrong - need full RGB
        for row in rgb_rows
    )
    # Fix: each scanline is filter byte + RGB bytes
    scanlines = []
    for row in rgb_rows:
        line = b"\x00"
        for r, g, b in row:
            line += bytes((r, g, b))
        scanlines.append(line)
    raw = b"".join(scanlines)
    compressed = zlib.compress(raw, 9)

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", compressed) + chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def main() -> None:
    w, h = 64, 64
    ground = (128, 128, 128)
    wall = (0, 0, 0)
    brick = (0, 0, 255)
    grass = (34, 139, 34)

    rows: list[list[tuple[int, int, int]]] = [[ground for _ in range(w)] for _ in range(h)]
    for x in range(w):
        rows[0][x] = wall
        rows[h - 1][x] = wall
    for y in range(h):
        rows[y][0] = wall
        rows[y][w - 1] = wall
    for y in range(10, 20):
        for x in range(10, 30):
            rows[y][x] = brick
    for y in range(15, 35):
        for x in range(35, 55):
            rows[y][x] = grass

    out = Path(__file__).resolve().parent.parent / "assets" / "maps" / "default.png"
    write_png(out, w, h, rows)
    print(f"Wrote {out} ({w}x{h})")


if __name__ == "__main__":
    main()
