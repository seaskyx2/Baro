#!/usr/bin/env python3
"""
生成 Baro iOS/iPadOS 1024x1024 满幅无透明背景 AppIcon PNG。
沿用 macOS Baro 的深邃海蓝-石青液态玻璃与渐变晴雨表表盘视觉。
"""
import math
import os
import struct
import subprocess
import tempfile
import zlib


def write_rgb_png(path: str, width: int, height: int, rgb_bytes: bytearray) -> None:
    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack("!I", len(data)) + tag + data + struct.pack("!I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    raw_rows = bytearray()
    stride = width * 3
    for y in range(height):
        raw_rows.append(0)
        start = y * stride
        raw_rows.extend(rgb_bytes[start : start + stride])

    # color type 2 = RGB (无 Alpha 通道，完全符合 iOS App Store 图标规范)
    ihdr = struct.pack("!IIBBBBB", width, height, 8, 2, 0, 0, 0)
    idat = zlib.compress(bytes(raw_rows), 9)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(png)


def clamp01(v: float) -> float:
    return 0.0 if v < 0.0 else (1.0 if v > 1.0 else v)


def smoothstep(edge0: float, edge1: float, x: float) -> float:
    t = clamp01((x - edge0) / (edge1 - edge0))
    return t * t * (3.0 - 2.0 * t)


def mix(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def blend_rgb(dst_r: float, dst_g: float, dst_b: float, src_r: float, src_g: float, src_b: float, src_a: float):
    inv = 1.0 - src_a
    return (
        src_r * src_a + dst_r * inv,
        src_g * src_a + dst_g * inv,
        src_b * src_a + dst_b * inv,
    )


def dist_segment(px: float, py: float, ax: float, ay: float, bx: float, by: float) -> float:
    vx, vy = bx - ax, by - ay
    wx, wy = px - ax, py - ay
    vv = vx * vx + vy * vy
    if vv <= 1e-9:
        return math.hypot(px - ax, py - ay)
    t = clamp01((wx * vx + wy * vy) / vv)
    return math.hypot(px - (ax + t * vx), py - (ay + t * vy))


def render_ios_icon(size: int = 512) -> bytearray:
    buf = bytearray(size * size * 3)
    cx = size * 0.5
    dial_cx = cx
    dial_cy = size * 0.54
    arc_r = size * 0.305
    arc_thickness = size * 0.044

    start_deg = 145.0
    end_deg = 395.0
    needle_angle = math.radians(312.0)
    nx = dial_cx + math.cos(needle_angle) * (arc_r * 0.85)
    ny = dial_cy + math.sin(needle_angle) * (arc_r * 0.85)
    tail_x = dial_cx - math.cos(needle_angle) * (size * 0.068)
    tail_y = dial_cy - math.sin(needle_angle) * (size * 0.068)

    for y in range(size):
        ny_norm = y / float(size - 1)
        for x in range(size):
            px = x + 0.5
            py = y + 0.5
            nx_norm = x / float(size - 1)

            # 满幅深邃海蓝-石青渐变背景
            bg_r = mix(12.0, 24.0, ny_norm) + 12.0 * (1.0 - nx_norm) * (1.0 - ny_norm)
            bg_g = mix(40.0, 88.0, 1.0 - ny_norm * 0.65) + 16.0 * nx_norm * (1.0 - ny_norm)
            bg_b = mix(76.0, 150.0, 1.0 - ny_norm * 0.4)

            # 顶部液态玻璃光晕
            glow = math.exp(-((px - cx) ** 2 / (size * 0.34) ** 2 + (py - size * 0.22) ** 2 / (size * 0.22) ** 2))
            r = min(1.0, (bg_r + glow * 34.0) / 255.0)
            g = min(1.0, (bg_g + glow * 50.0) / 255.0)
            b = min(1.0, (bg_b + glow * 56.0) / 255.0)

            dx = px - dial_cx
            dy = py - dial_cy
            dist_c = math.hypot(dx, dy)

            # 柔和内圆表盘底影
            if dist_c < arc_r + arc_thickness * 0.9:
                ring_glow = math.exp(-((dist_c - arc_r * 0.6) ** 2) / (size * 0.25) ** 2) * 0.08
                r, g, b = blend_rgb(r, g, b, 1.0, 1.0, 1.0, ring_glow)

            ang = math.degrees(math.atan2(dy, dx))
            if ang < 100.0:
                ang += 360.0

            # 晴雨表渐变刻度弧
            if start_deg - 4.0 <= ang <= end_deg + 4.0:
                d_arc = abs(dist_c - arc_r) - arc_thickness * 0.5
                if d_arc < 1.5:
                    arc_a = 1.0 - smoothstep(-0.8, 0.9, d_arc)
                    t_ang = clamp01((ang - start_deg) / (end_deg - start_deg))
                    if t_ang < 0.55:
                        k = t_ang / 0.55
                        ar, ag, ab = mix(0.24, 0.30, k), mix(0.84, 0.92, k), mix(0.96, 0.62, k)
                    else:
                        k = (t_ang - 0.55) / 0.45
                        ar, ag, ab = mix(0.30, 1.00, k), mix(0.92, 0.66, k), mix(0.62, 0.24, k)
                    r, g, b = blend_rgb(r, g, b, ar, ag, ab, arc_a * 0.96)

            # 极简表盘指针
            d_needle = dist_segment(px, py, tail_x, tail_y, nx, ny) - size * 0.021
            if d_needle < 1.5:
                na = 1.0 - smoothstep(-0.8, 0.9, d_needle)
                r, g, b = blend_rgb(r, g, b, 0.98, 0.99, 1.0, na)

            # 中心枢纽圆点
            d_hub = dist_c - size * 0.044
            if d_hub < 1.5:
                ha = 1.0 - smoothstep(-0.8, 0.9, d_hub)
                r, g, b = blend_rgb(r, g, b, 1.0, 1.0, 1.0, ha)

            idx = (y * size + x) * 3
            buf[idx] = int(clamp01(r) * 255)
            buf[idx + 1] = int(clamp01(g) * 255)
            buf[idx + 2] = int(clamp01(b) * 255)

    return buf


def main() -> None:
    mobile_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_png = os.path.join(mobile_root, "App", "Assets.xcassets", "AppIcon.appiconset", "AppIcon.png")

    rgb = render_ios_icon(512)
    os.makedirs(os.path.dirname(out_png), exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="baro_ios_icon_") as tmp_dir:
        tmp_512 = os.path.join(tmp_dir, "baro_ios_icon_512.png")
        write_rgb_png(tmp_512, 512, 512, rgb)
        subprocess.run(
            ["/usr/bin/sips", "-z", "1024", "1024", tmp_512, "--out", out_png],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    print(f"Generated {out_png} (1024x1024 RGB)")


if __name__ == "__main__":
    main()
