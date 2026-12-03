# -*- coding: utf-8 -*-
"""生成答辩 PPT 的视觉资产（不依赖第三方图标库）。"""
from __future__ import annotations

import os
import random
import shutil

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(HERE, "assets")
os.makedirs(OUT, exist_ok=True)

CREAM = (255, 249, 235)
MINT = (145, 183, 127)
DEEP = (85, 116, 90)
GOLD = (233, 199, 123)
SAKURA = (243, 170, 163)
SAGE = (164, 189, 130)


def hex_rgb(value: str) -> tuple[int, int, int]:
    value = value.lstrip("#")
    return tuple(int(value[i:i + 2], 16) for i in (0, 2, 4))


def paper(size, tint=CREAM, seed=7):
    w, h = size
    random.seed(seed)
    base = Image.new("RGB", size, tint)
    noise = Image.effect_noise(size, 8).convert("L")
    noise = noise.filter(ImageFilter.GaussianBlur(0.4))
    overlay = Image.new("RGB", size, (255, 255, 255))
    base = Image.composite(overlay, base, noise.point(lambda v: int(v * 0.06)))
    return base


def soft_blob(size, color, alpha=40, blur=90):
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    w, h = size
    d.ellipse((int(w * 0.55), int(-h * 0.25), int(w * 1.15), int(h * 0.65)),
              fill=color + (alpha,))
    d.ellipse((int(-w * 0.15), int(h * 0.55), int(w * 0.45), int(h * 1.2)),
              fill=SAGE + (alpha - 10,))
    return layer.filter(ImageFilter.GaussianBlur(blur))


def leaf(size, color, angle=0):
    w, h = size
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    # 叶片轮廓：两条对称的正弦边
    left = []
    right = []
    steps = 60
    for i in range(steps + 1):
        t = i / steps
        y = h * (0.08 + 0.84 * t)
        width = w * 0.34 * (0.15 + 0.85 * (1 - abs(2 * t - 1)) ** 0.7)
        left.append((w * 0.5 - width, y))
        right.append((w * 0.5 + width, y))
    d.polygon(left + right[::-1], fill=color + (255,))
    # 叶脉
    d.line([(w * 0.5, h * 0.1), (w * 0.5, h * 0.92)], fill=(255, 255, 255, 120), width=max(2, w // 80))
    for i in range(3):
        yy = h * (0.3 + i * 0.18)
        d.line([(w * 0.5, yy), (w * 0.28, yy + h * 0.08)], fill=(255, 255, 255, 100), width=2)
        d.line([(w * 0.5, yy), (w * 0.72, yy + h * 0.08)], fill=(255, 255, 255, 100), width=2)
    if angle:
        layer = layer.rotate(angle, expand=True, resample=Image.BICUBIC)
    return layer


def flower_mark(size=220):
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx, cy = size / 2, size / 2
    for i in range(6):
        import math
        a = math.radians(i * 60)
        px = cx + math.cos(a) * size * 0.20
        py = cy + math.sin(a) * size * 0.20
        d.ellipse((px - size * 0.13, py - size * 0.19, px + size * 0.13, py + size * 0.19),
                  fill=(255, 255, 255, 235))
    d.ellipse((cx - size * 0.11, cy - size * 0.11, cx + size * 0.11, cy + size * 0.11),
              fill=GOLD + (255,))
    return layer


def main():
    # 通用背景
    bg = paper((2000, 1125), CREAM, 11)
    bg = Image.alpha_composite(bg.convert("RGBA"), soft_blob((2000, 1125), MINT, 30, 120))
    bg.convert("RGB").save(os.path.join(OUT, "bg_paper.png"))

    # 封面背景：右侧更明显的薄荷光晕
    cover = paper((2000, 1125), CREAM, 19)
    glow = Image.new("RGBA", (2000, 1125), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse((1050, -250, 2100, 1000), fill=MINT + (46,))
    gd.ellipse((1250, 500, 2200, 1400), fill=GOLD + (28,))
    glow = glow.filter(ImageFilter.GaussianBlur(110))
    cover = Image.alpha_composite(cover.convert("RGBA"), glow)
    cover.convert("RGB").save(os.path.join(OUT, "bg_cover.png"))

    # 叶片
    leaf((360, 700), MINT, 18).save(os.path.join(OUT, "leaf_mint.png"))
    leaf((300, 580), SAGE, -32).save(os.path.join(OUT, "leaf_sage.png"))
    leaf((220, 420), GOLD, 70).save(os.path.join(OUT, "leaf_gold.png"))

    # 花标
    flower_mark(240).save(os.path.join(OUT, "flower_mark.png"))

    # 图鉴裁切：雏菊 / 薰衣草（原图 1280x2832）
    src = Image.open(os.path.join(ROOT, "docs", "evidence", "M6-visual", "catalog-2p5d", "catalog-unlocked-2026-11-29.jpeg")).convert("RGB")
    crops = {
        "flower_daisy.png": (250, 370, 470, 760),
        "flower_lavender.png": (850, 1040, 1060, 1420),
    }
    for name, box in crops.items():
        im = src.crop(box)
        im.save(os.path.join(OUT, name))
        print(name, im.size)

    # Blender 渲染：月度岛 + 九种花接触表
    blender = r"E:\AI\mcp\blender\output"
    copies = {
        "lawn_iso.png": os.path.join(blender, "GardenOfDays_MonthlyGarden", "renders", "lawn_iso.png"),
        "ninegrid.png": os.path.join(blender, "_2p5d_audit", "GardenOfDays_NineGrid_16x9_1920.png"),
        "lavender_render.png": os.path.join(blender, "_2p5d_audit", "04_lavender.png"),
        "daisy_render.png": os.path.join(blender, "_2p5d_audit", "01_daisy.png"),
        "island_src.png": os.path.join(blender, "GardenOfDays_MonthlyGarden", "renders", "ortho_transparent", "iso_ortho_transparent.png"),
    }
    for name, src_path in copies.items():
        if os.path.exists(src_path):
            shutil.copy2(src_path, os.path.join(OUT, name))
            print("copied", name)

    # 去掉透明岛渲染的空白边，封面用
    island_src = os.path.join(OUT, "island_src.png")
    if os.path.exists(island_src):
        im = Image.open(island_src).convert("RGBA")
        bbox = im.getbbox()
        if bbox:
            im.crop(bbox).save(os.path.join(OUT, "island_trim.png"))
            print("island_trim", im.crop(bbox).size)


if __name__ == "__main__":
    main()
    print("assets:", OUT)
