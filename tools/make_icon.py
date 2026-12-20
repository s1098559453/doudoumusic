#!/usr/bin/env python3
"""豆豆音乐 App 图标生成器：深紫渐变 + 液态玻璃圆盘 + 白色音符，输出 1024x1024 PNG。"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SIZE = 1024
OUT = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
    "DouDouMusic", "Assets.xcassets", "AppIcon.appiconset", "AppIcon-1024.png",
)


def build_background():
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32) / (SIZE - 1)
    t = np.clip((xx * 0.9 + yy * 1.0) / 1.9, 0, 1)[..., None]

    c0 = np.array([0x12, 0x0A, 0x2E], dtype=np.float32)
    c1 = np.array([0x4B, 0x1F, 0xA8], dtype=np.float32)
    c2 = np.array([0xFF, 0x5C, 0xA8], dtype=np.float32)
    low = np.clip(t / 0.62, 0, 1)
    high = np.clip((t - 0.62) / 0.38, 0, 1)
    rgb = c0 + (c1 - c0) * low
    rgb = rgb + (c2 - rgb) * high

    def glow(color, cx, cy, radius, strength):
        nonlocal rgb
        d = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2) / radius
        falloff = (np.clip(1 - d, 0, 1) ** 2.2) * strength
        color_arr = np.array(color, dtype=np.float32)
        rgb = rgb + (color_arr - rgb) * falloff[..., None]

    glow((0x4F, 0xD8, 0xFF), 0.18, 0.16, 0.62, 0.72)   # 左上青
    glow((0xFF, 0x8A, 0xD0), 0.88, 0.90, 0.58, 0.62)   # 右下粉
    glow((0xFF, 0xFF, 0xFF), 0.38, 0.06, 0.30, 0.30)   # 顶部高光

    # 轻微噪点，避免渐变断层
    rng = np.random.default_rng(7)
    rgb += rng.normal(0, 1.6, rgb.shape).astype(np.float32)
    rgb = np.clip(rgb, 0, 255).astype(np.uint8)
    return Image.fromarray(rgb, "RGB").convert("RGBA")


def rounded_disc_layer():
    """半透明玻璃圆盘：柔光 + 描边 + 顶部高光弧。"""
    layer = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    cx, cy, r = SIZE // 2, SIZE // 2 + 6, 322
    draw.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(255, 255, 255, 34))
    layer = layer.filter(ImageFilter.GaussianBlur(6))

    shine = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shine)
    sd.ellipse((cx - r, cy - r, cx + r, cy + r), outline=(255, 255, 255, 150), width=7)
    # 左上高光弧
    sd.arc((cx - r + 30, cy - r + 30, cx + r - 30, cy + r - 30), 196, 268,
           fill=(255, 255, 255, 235), width=14)
    # 下方青色折射弧
    sd.arc((cx - r + 26, cy - r + 26, cx + r - 26, cy + r - 26), 20, 76,
           fill=(120, 230, 255, 170), width=10)
    shine = shine.filter(ImageFilter.GaussianBlur(2))

    layer.alpha_composite(shine)
    return layer


def paste_rotated_ellipse(base, box, angle, fill):
    w = box[2] - box[0]
    h = box[3] - box[1]
    pad = max(w, h)
    tile = Image.new("RGBA", (w + pad * 2, h + pad * 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(tile)
    d.ellipse((pad, pad, pad + w, pad + h), fill=fill)
    rotated = tile.rotate(angle, resample=Image.BICUBIC, expand=False)
    cx = (box[0] + box[2]) // 2
    cy = (box[1] + box[3]) // 2
    base.alpha_composite(rotated, (cx - rotated.width // 2, cy - rotated.height // 2))


def note_layer():
    """白色音符：符头 + 符干 + 符尾，整体带柔和投影。"""
    white = (255, 255, 255, 252)
    shadow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))

    # 符头（倾斜椭圆）
    paste_rotated_ellipse(shadow, (338, 588, 568, 744), 18, (10, 4, 40, 120))
    head = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    paste_rotated_ellipse(head, (338, 582, 568, 738), 18, white)

    draw = ImageDraw.Draw(head)
    # 符干
    stem_x = 548
    draw.rounded_rectangle((stem_x, 292, stem_x + 44, 690), radius=22, fill=white)

    # 符尾：两条二次贝塞尔围成的平滑旗面
    def bezier(p0, p1, p2, steps=48):
        pts = []
        for i in range(steps + 1):
            t = i / steps
            x = (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t ** 2 * p2[0]
            y = (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t ** 2 * p2[1]
            pts.append((x, y))
        return pts

    top_edge = bezier((stem_x + 8, 294), (stem_x + 210, 320), (stem_x + 176, 524))
    bottom_edge = bezier((stem_x + 176, 524), (stem_x + 118, 424), (stem_x + 8, 388))
    draw.polygon(top_edge + bottom_edge, fill=white)
    # 旗尖收圆
    for px, py in [(stem_x + 176, 524), (stem_x + 8, 294), (stem_x + 8, 388)]:
        draw.ellipse((px - 12, py - 12, px + 12, py + 12), fill=white)

    shadow = shadow.filter(ImageFilter.GaussianBlur(26))
    shadow.alpha_composite(head.filter(ImageFilter.SMOOTH))
    return shadow


def sparkles():
    layer = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    for cx, cy, r, a in [(790, 236, 15, 235), (232, 760, 11, 200), (836, 640, 7, 170), (196, 268, 6, 150)]:
        draw.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(255, 255, 255, a))
        draw.rectangle((cx - r * 2.6, cy - 2, cx + r * 2.6, cy + 2), fill=(255, 255, 255, a // 2))
        draw.rectangle((cx - 2, cy - r * 2.6, cx + 2, cy + r * 2.6), fill=(255, 255, 255, a // 2))
    return layer.filter(ImageFilter.GaussianBlur(1))


def main():
    img = build_background()
    img.alpha_composite(rounded_disc_layer())
    img.alpha_composite(note_layer())
    img.alpha_composite(sparkles())
    img = img.convert("RGB")
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    img.save(OUT, "PNG", optimize=True)
    print("icon ->", OUT, img.size)


if __name__ == "__main__":
    main()
