# -*- coding: utf-8 -*-
"""生成 75 秒核心流程备用演示视频（最终版本截图合成，非真机实时录屏）。

运行：python tools/ppt/make_video.py
输出：output/ppt/核心流程备用演示_截图合成_75s.mp4
"""
from __future__ import annotations

import os

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
ASSETS = os.path.join(HERE, "assets")
REPORT_ASSETS = os.path.join(ROOT, "tools", "report", "assets")
OUT = os.path.join(ROOT, "output", "ppt")
VIDEO = os.path.join(OUT, "核心流程备用演示_截图合成_75s.mp4")

W, H = 1280, 720
FPS = 24
FONT = r"C:\Windows\Fonts\msyh.ttc"
FONT_B = r"C:\Windows\Fonts\msyhbd.ttc"

CREAM = (255, 249, 235)
MINT = (110, 155, 126)
MINT_LIGHT = (231, 241, 234)
INK = (35, 84, 63)
TEXT = (74, 92, 79)
MUTED = (125, 140, 127)
GOLD = (233, 199, 123)
WHITE = (255, 255, 255)
BORDER = (241, 217, 184)


def font(size, bold=False):
    return ImageFont.truetype(FONT_B if bold else FONT, size)


def bg():
    im = Image.open(os.path.join(ASSETS, "bg_paper.png")).convert("RGB").resize((W, H))
    return im


def rounded_mask(size, radius):
    mask = Image.new("L", size, 0)
    d = ImageDraw.Draw(mask)
    d.rounded_rectangle((0, 0, size[0] - 1, size[1] - 1), radius=radius, fill=255)
    return mask


def paste_phone(base, shot_path, x, y, w, h):
    frame = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(frame)
    d.rounded_rectangle((0, 0, w - 1, h - 1), radius=26, fill=WHITE, outline=(241, 217, 184), width=3)
    # 阴影
    shadow = Image.new("RGBA", (w + 30, h + 30), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.rounded_rectangle((15, 15, w + 15, h + 15), radius=30, fill=(210, 195, 168, 120))
    shadow = shadow.filter(ImageFilter.GaussianBlur(12))
    base.alpha_composite(shadow, (x - 15, y - 10))
    base.alpha_composite(frame, (x, y))

    shot = Image.open(shot_path).convert("RGB")
    iw, ih = shot.size
    inner_w, inner_h = w - 20, h - 34
    scale = min(inner_w / iw, inner_h / ih)
    sw, sh = int(iw * scale), int(ih * scale)
    shot = shot.resize((sw, sh), Image.LANCZOS)
    mask = rounded_mask((sw, sh), 18)
    base.paste(shot, (x + (w - sw) // 2, y + 17 + (inner_h - sh) // 2), mask)

    # 刘海
    d2 = ImageDraw.Draw(base)
    d2.rounded_rectangle((x + w * 0.30, y + 8, x + w * 0.70, y + 16), radius=4, fill=(46, 59, 51))


def wrap(draw, text, fnt, max_width):
    lines = []
    for paragraph in text.split("\n"):
        line = ""
        for ch in paragraph:
            test = line + ch
            if draw.textlength(test, font=fnt) <= max_width:
                line = test
            else:
                if line:
                    lines.append(line)
                line = ch
        lines.append(line)
    return lines


def text_block(base, xy, text, fnt, fill, max_width=None, spacing=8):
    d = ImageDraw.Draw(base)
    lines = wrap(d, text, fnt, max_width) if max_width else text.split("\n")
    x, y = xy
    for line in lines:
        d.text((x, y), line, font=fnt, fill=fill)
        y += fnt.size + spacing
    return y


def scene_frame(scene):
    base = bg().convert("RGBA")
    d = ImageDraw.Draw(base)
    # 顶部品牌
    d.rounded_rectangle((50, 38, 74, 62), radius=12, fill=GOLD)
    d.text((86, 40), "日历花园 · 核心流程备用演示", font=font(20, True), fill=MINT)
    d.text((50, 672), "最终版本截图合成 · 非真机实时录屏 · M9 / ede79d4 / 2026-12-03",
           font=font(14), fill=MUTED)

    if scene["kind"] == "cover":
        d.text((68, 150), scene["title"], font=font(64, True), fill=INK)
        d.text((70, 240), scene["sub"], font=font(26), fill=MINT)
        text_block(base, (70, 320), scene["desc"], font(22), TEXT, max_width=560, spacing=10)
        island = Image.open(os.path.join(ASSETS, "island_trim.png")).convert("RGBA")
        iw, ih = island.size
        scale = min(540 / iw, 470 / ih)
        island = island.resize((int(iw * scale), int(ih * scale)), Image.LANCZOS)
        base.alpha_composite(island, (650, 120))
        d.rounded_rectangle((70, 590, 300, 638), radius=24, fill=MINT_LIGHT)
        d.text((94, 600), "75 秒 · 9 个场景", font=font(18, True), fill=INK)
    elif scene["kind"] == "end":
        d.text((100, 220), scene["title"], font=font(54, True), fill=INK)
        d.text((102, 305), scene["sub"], font=font(28), fill=MINT)
        text_block(base, (102, 380), scene["desc"], font(22), TEXT, max_width=900, spacing=12)
        d.rounded_rectangle((100, 545, 420, 595), radius=25, fill=MINT)
        d.text((124, 556), "完整材料见提交包 01—04", font=font(18, True), fill=WHITE)
        flower = Image.open(os.path.join(ASSETS, "flower_lavender.png")).convert("RGBA")
        fw, fh = flower.size
        s = 520 / fh
        flower = flower.resize((int(fw * s), int(fh * s)), Image.LANCZOS)
        base.alpha_composite(flower, (840, 90))
    elif scene["kind"] == "card":
        d.rounded_rectangle((90, 130, 610, 650), radius=32, fill=(255, 255, 255, 255),
                            outline=BORDER, width=4)
        card = Image.open(scene["shot"]).convert("RGB")
        cw, ch = card.size
        scale = min(470 / cw, 470 / ch)
        card = card.resize((int(cw * scale), int(ch * scale)), Image.LANCZOS)
        base.paste(card, (115, 170))
        d.rounded_rectangle((650, 145, 772, 235), radius=20, fill=MINT)
        d.text((682, 160), scene["num"], font=font(46, True), fill=WHITE)
        d.text((800, 150), scene["title"], font=font(40, True), fill=INK)
        d.text((802, 210), scene["sub"], font=font(24, True), fill=MINT)
        text_block(base, (802, 275), scene["desc"], font(20), TEXT, max_width=390, spacing=12)
        if scene.get("chip"):
            d.rounded_rectangle((802, 520, 802 + 250, 568), radius=24, fill=MINT_LIGHT)
            d.text((824, 530), scene["chip"], font=font(17, True), fill=INK)
    else:
        # 左：手机；右：步骤
        paste_phone(base, scene["shot"], 90, 105, 268, 530)
        d.rounded_rectangle((430, 145, 552, 235), radius=20, fill=MINT)
        d.text((462, 160), scene["num"], font=font(46, True), fill=WHITE)
        d.text((580, 150), scene["title"], font=font(40, True), fill=INK)
        d.text((582, 210), scene["sub"], font=font(24, True), fill=MINT)
        text_block(base, (582, 275), scene["desc"], font(20), TEXT, max_width=610, spacing=12)
        if scene.get("chip"):
            d.rounded_rectangle((582, 520, 582 + 250, 568), radius=24, fill=MINT_LIGHT)
            d.text((604, 530), scene["chip"], font=font(17, True), fill=INK)
    return base.convert("RGB")


def main():
    os.makedirs(OUT, exist_ok=True)
    scenes = [
        dict(kind="cover", duration=8, title="核心流程演示",
             sub="日历花园 · Garden of Days",
             desc="一次记录 = 一朵花。\n从种花页开始，走到花园、日期详情与年份总览。"),
        dict(kind="shot", duration=8, shot=os.path.join(REPORT_ASSETS, "shot_plant.jpg"),
             num="01", title="种花页", sub="选择模式 · 写下备注",
             desc="打卡 / 习惯 / 任务 / 心情四种模式；\n当天已种花时，可更新进度或补记备注。",
             chip="T02 · 种花提交"),
        dict(kind="shot", duration=9, shot=os.path.join(REPORT_ASSETS, "shot_home.jpg"),
             num="02", title="回到花园", sub="4.1—4.3 秒后绽放",
             desc="31 槽月度岛按“日号 = 槽号”落位；\n花肥 +1，图鉴可能新增解锁。",
             chip="T02 · 生长与绽放"),
        dict(kind="shot", duration=8, shot=os.path.join(REPORT_ASSETS, "shot_color.jpg"),
             num="03", title="日期详情", sub="花名 · 花色 · 备注",
             desc="历史月只读；白雏菊 · 蜜桃；\n备注可回查，状态与模式完整。",
             chip="T08 · T17"),
        dict(kind="card", duration=9, shot=os.path.join(REPORT_ASSETS, "shot_card.jpg"),
             num="04", title="桌面卡片", sub="2×2 / 2×4 · 点击进种花",
             desc="本月 3 朵、今天已绽放、连续 18 天；\n点击卡片冷启动直达种花页。",
             chip="T13 · M8 卡片"),
        dict(kind="shot", duration=10, shot=os.path.join(REPORT_ASSETS, "shot_share.jpg"),
             num="05", title="分享长图", sub="系统分享面板",
             desc="月度长图 + 三项统计；备注默认隐藏；\n可保存至图库或走 ShareKit 面板。",
             chip="T15 · 分享"),
        dict(kind="shot", duration=8, shot=os.path.join(REPORT_ASSETS, "shot_year.jpg"),
             num="06", title="年份总览", sub="2026 年 304 天",
             desc="12 个月卡 + 记录/绽放/枯萎/生长中统计；\n历史月只读，可补救。",
             chip="T08 · T09"),
        dict(kind="shot", duration=10, shot=os.path.join(REPORT_ASSETS, "shot_repair.jpg"),
             num="07", title="异常：断签枯萎", sub="缺口 1 天 · 花肥 4→3",
             desc="枯萎日详情主按钮变为“补救”；\n二次确认后状态 repaired，花恢复绽放。",
             chip="T07 · 花肥补救"),
        dict(kind="end", duration=5, title="完整工程 · 测试 · 证据",
             sub="见提交包 01—04",
             desc="01 项目工程 / 02 课程设计报告 / 03 答辩 PPT / 04 验证与过程材料\n18 条测试 · 579 个 Vitest 用例 · 28 页报告"),
    ]
    frames_total = sum(s["duration"] for s in scenes)
    print("duration", frames_total, "s")

    fourcc = cv2.VideoWriter_fourcc(*"mp4v")
    writer = cv2.VideoWriter(VIDEO, fourcc, FPS, (W, H))
    if not writer.isOpened():
        raise RuntimeError("VideoWriter 打开失败")

    for idx, scene in enumerate(scenes):
        frame = scene_frame(scene)
        arr = cv2.cvtColor(np.array(frame), cv2.COLOR_RGB2BGR)
        # 轻微推近：1.00 -> 1.025，避免完全静止
        for i in range(scene["duration"] * FPS):
            scale = 1.0 + 0.025 * (i / max(1, scene["duration"] * FPS - 1))
            nh, nw = int(H * scale), int(W * scale)
            big = cv2.resize(arr, (nw, nh), interpolation=cv2.INTER_LINEAR)
            x0 = (nw - W) // 2
            y0 = (nh - H) // 2
            crop = big[y0:y0 + H, x0:x0 + W]
            writer.write(crop)
    writer.release()
    print("VIDEO:", VIDEO, os.path.getsize(VIDEO) // 1024, "KB")


if __name__ == "__main__":
    main()
