# -*- coding: utf-8 -*-
"""生成《日历花园》课程设计答辩 PPT（Mint Sunshine / Soft 3D Botanical 风格）。

运行：python tools/ppt/build_ppt.py
输出：output/ppt/日历花园_答辩PPT_马铭泽_250410117.pptx / .pdf + preview/*.png
"""
from __future__ import annotations

import os
import sys

from PIL import Image
from pptx import Presentation
from pptx.dml.color import RGBColor
from pptx.enum.shapes import MSO_SHAPE
from pptx.enum.text import MSO_ANCHOR, PP_ALIGN
from pptx.util import Inches, Pt

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
ASSETS = os.path.join(HERE, "assets")
REPORT_ASSETS = os.path.join(ROOT, "tools", "report", "assets")
OUT_DIR = os.path.join(ROOT, "output", "ppt")
PPTX_PATH = os.path.join(OUT_DIR, "日历花园_答辩PPT_马铭泽_250410117.pptx")
PDF_PATH = os.path.join(OUT_DIR, "日历花园_答辩PPT_马铭泽_250410117.pdf")
PREVIEW = os.path.join(OUT_DIR, "preview")

# 色板：与 App / Mint Sunshine 设计系统一致
CREAM = RGBColor(0xFF, 0xF9, 0xEB)
PAPER = RGBColor(0xFB, 0xF8, 0xEE)
MINT = RGBColor(0x91, 0xB7, 0x7F)
MINT_DEEP = RGBColor(0x6E, 0x9B, 0x7E)
MINT_LIGHT = RGBColor(0xE7, 0xF1, 0xEA)
INK = RGBColor(0x23, 0x54, 0x3F)
TEXT = RGBColor(0x4A, 0x5C, 0x4F)
MUTED = RGBColor(0x7D, 0x8C, 0x7F)
BORDER = RGBColor(0xF1, 0xD9, 0xB8)
GOLD = RGBColor(0xE9, 0xC7, 0x7B)
SAKURA = RGBColor(0xF3, 0xAA, 0xA3)
WHITE = RGBColor(0xFF, 0xFF, 0xFF)
SHADOW = RGBColor(0xEA, 0xDF, 0xC8)

FONT = "Microsoft YaHei"
SW, SH = 13.333, 7.5

SMALL = 10.5
BODY = 13
LEAD = 15


def img(path: str):
    return Image.open(path)


def add_pic(slide, path, x, y, w=None, h=None):
    kw = {}
    if w is not None:
        kw["width"] = Inches(w)
    if h is not None:
        kw["height"] = Inches(h)
    return slide.shapes.add_picture(path, Inches(x), Inches(y), **kw)


def add_text(slide, x, y, w, h, text, size=BODY, color=TEXT, bold=False,
             align=PP_ALIGN.LEFT, anchor=MSO_ANCHOR.TOP, spacing=1.08,
             font=FONT, italic=False):
    tb = slide.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h))
    tf = tb.text_frame
    tf.word_wrap = True
    tf.margin_left = 0
    tf.margin_right = 0
    tf.margin_top = 0
    tf.margin_bottom = 0
    tf.vertical_anchor = anchor
    lines = text.split("\n")
    for i, line in enumerate(lines):
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        p.alignment = align
        p.line_spacing = spacing
        p.space_after = Pt(0)
        r = p.add_run()
        r.text = line
        r.font.name = font
        r.font.size = Pt(size)
        r.font.bold = bold
        r.font.italic = italic
        r.font.color.rgb = color
    return tb


def add_card(slide, x, y, w, h, fill=PAPER, line=BORDER, radius=0.10, shadow=True):
    if shadow:
        sh = slide.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE,
                                    Inches(x + 0.045), Inches(y + 0.05),
                                    Inches(w), Inches(h))
        sh.adjustments[0] = radius
        sh.fill.solid()
        sh.fill.fore_color.rgb = SHADOW
        sh.line.fill.background()
        sh.shadow.inherit = False
    shp = slide.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE,
                                 Inches(x), Inches(y), Inches(w), Inches(h))
    shp.adjustments[0] = radius
    shp.fill.solid()
    shp.fill.fore_color.rgb = fill
    shp.line.color.rgb = line
    shp.line.width = Pt(1)
    shp.shadow.inherit = False
    return shp


def add_outline(slide, x, y, w, h, color=CREAM, line_w=4.0, radius=0.10):
    shp = slide.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE,
                                 Inches(x), Inches(y), Inches(w), Inches(h))
    shp.adjustments[0] = radius
    shp.fill.background()
    shp.line.color.rgb = color
    shp.line.width = Pt(line_w)
    shp.shadow.inherit = False
    return shp


def add_pill(slide, x, y, w, h, text, fill=MINT_LIGHT, color=INK, size=10.5, bold=True,
             line=None):
    shp = slide.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE, Inches(x), Inches(y),
                                 Inches(w), Inches(h))
    shp.adjustments[0] = 0.5
    shp.fill.solid()
    shp.fill.fore_color.rgb = fill
    if line is None:
        shp.line.fill.background()
    else:
        shp.line.color.rgb = line
        shp.line.width = Pt(1)
    shp.shadow.inherit = False
    tf = shp.text_frame
    tf.word_wrap = False
    tf.margin_left = 0
    tf.margin_right = 0
    tf.margin_top = 0
    tf.margin_bottom = 0
    tf.vertical_anchor = MSO_ANCHOR.MIDDLE
    p = tf.paragraphs[0]
    p.alignment = PP_ALIGN.CENTER
    r = p.add_run()
    r.text = text
    r.font.name = FONT
    r.font.size = Pt(size)
    r.font.bold = bold
    r.font.color.rgb = color
    return shp


def add_circle_num(slide, x, y, d, n, fill=MINT, color=WHITE, size=13):
    shp = slide.shapes.add_shape(MSO_SHAPE.OVAL, Inches(x), Inches(y), Inches(d), Inches(d))
    shp.fill.solid()
    shp.fill.fore_color.rgb = fill
    shp.line.fill.background()
    shp.shadow.inherit = False
    tf = shp.text_frame
    tf.margin_left = 0
    tf.margin_right = 0
    tf.margin_top = 0
    tf.margin_bottom = 0
    tf.vertical_anchor = MSO_ANCHOR.MIDDLE
    p = tf.paragraphs[0]
    p.alignment = PP_ALIGN.CENTER
    r = p.add_run()
    r.text = str(n)
    r.font.name = FONT
    r.font.size = Pt(size)
    r.font.bold = True
    r.font.color.rgb = color
    return shp


def add_arrow(slide, x, y, w=0.35, h=0.22, color=MINT_DEEP):
    shp = slide.shapes.add_shape(MSO_SHAPE.RIGHT_ARROW, Inches(x), Inches(y),
                                 Inches(w), Inches(h))
    shp.fill.solid()
    shp.fill.fore_color.rgb = color
    shp.line.fill.background()
    shp.shadow.inherit = False
    return shp


def add_bg(slide, name="bg_paper.png"):
    slide.shapes.add_picture(os.path.join(ASSETS, name), 0, 0,
                             width=Inches(SW), height=Inches(SH))


def header(slide, kicker, title, page):
    add_text(slide, 0.78, 0.52, 10.8, 0.28, kicker, SMALL, MINT_DEEP, True)
    add_text(slide, 0.75, 0.82, 11.8, 0.62, title, 27, INK, True, spacing=1.0)
    line = slide.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE, Inches(0.78), Inches(1.53),
                                  Inches(0.72), Inches(0.055))
    line.fill.solid()
    line.fill.fore_color.rgb = GOLD
    line.line.fill.background()
    line.shadow.inherit = False
    # 页脚
    add_text(slide, 0.78, 7.08, 5.5, 0.22,
             "日历花园 · Garden of Days  |  马铭泽 · 250410117", 8.5, MUTED)
    add_text(slide, 12.0, 7.05, 0.55, 0.25, f"{page:02d}", 10, MUTED, True,
             PP_ALIGN.RIGHT)


def add_phone(slide, path, x, y, w, h, caption="", rotate=0):
    frame = add_card(slide, x, y, w, h, fill=WHITE, line=BORDER, radius=0.14, shadow=True)
    frame.rotation = rotate
    iw, ih = img(path).size
    inner_w = w - 0.20
    inner_h = h - 0.34
    scale = min(inner_w / iw, inner_h / ih)
    pw, ph = iw * scale, ih * scale
    px = x + (w - pw) / 2
    py = y + 0.17 + (inner_h - ph) / 2
    pic = add_pic(slide, path, px, py, w=pw)
    pic.rotation = rotate
    # 刘海
    notch = slide.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE,
                                   Inches(x + w * 0.30), Inches(y + 0.07),
                                   Inches(w * 0.40), Inches(0.055))
    notch.adjustments[0] = 0.5
    notch.fill.solid()
    notch.fill.fore_color.rgb = RGBColor(0x2E, 0x3B, 0x33)
    notch.line.fill.background()
    notch.shadow.inherit = False
    if caption:
        add_text(slide, x - 0.05, y + h + 0.10, w + 0.1, 0.30, caption,
                 9.5, TEXT, False, PP_ALIGN.CENTER)


def add_notes(slide, text):
    slide.notes_slide.notes_text_frame.text = text


def slide_cover(prs):
    s = prs.slides.add_slide(prs.slide_layouts[6])
    add_bg(s, "bg_cover.png")
    add_pic(s, os.path.join(ASSETS, "leaf_mint.png"), -1.35, -1.75, h=3.6)
    add_pic(s, os.path.join(ASSETS, "leaf_sage.png"), 11.55, 5.35, h=3.4)

    add_text(s, 0.86, 0.72, 6.2, 0.28, "2026—2027  ·  移动应用开发课程设计", 11, MINT_DEEP, True)
    add_text(s, 0.82, 1.28, 6.2, 0.92, "日历花园", 48, INK, True, spacing=0.95)
    add_text(s, 0.86, 2.20, 6.2, 0.42, "Garden of Days", 21, MINT_DEEP, False, spacing=1.0)
    add_text(s, 0.86, 3.02, 5.9, 0.62, "把每一天，种成一座\n会开花的 3D 花园。", 20, TEXT, False, spacing=1.25)

    add_card(s, 0.82, 4.45, 5.9, 1.32, fill=PAPER, line=BORDER)
    add_text(s, 1.05, 4.64, 2.2, 0.28, "答辩人", 10, MUTED, True)
    add_text(s, 1.05, 4.92, 3.4, 0.36, "马铭泽  ·  250410117", 16, INK, True)
    add_text(s, 1.05, 5.30, 4.8, 0.24, "25软件2班 · 深圳职业技术大学", 10.5, TEXT)
    add_text(s, 1.05, 5.55, 4.8, 0.20, "2026-12-03", 9, MUTED)
    add_pill(s, 4.95, 4.63, 1.35, 0.34, "课程设计答辩", fill=MINT, color=WHITE, size=9.5)

    add_pill(s, 0.85, 6.18, 1.28, 0.38, "现场演示", fill=MINT_LIGHT)
    add_pill(s, 2.25, 6.18, 1.05, 0.38, "3 分钟", fill=MINT_LIGHT)
    add_pill(s, 3.42, 6.18, 1.55, 0.38, "备用视频 75s", fill=MINT_LIGHT)
    add_text(s, 5.25, 6.25, 3.0, 0.24, "M9 · 42 文件 / 579 用例", 9, MUTED)

    # 右侧：花园渲染 + 手机 UI
    add_pic(s, os.path.join(ASSETS, "island_trim.png"), 6.55, 1.18, w=6.15)
    add_phone(s, os.path.join(REPORT_ASSETS, "shot_home.jpg"), 10.15, 3.95, 1.65, 3.25)
    add_text(s, 6.85, 5.55, 3.6, 0.32, "31 槽月度岛 · 81 colorway · 四模式", 10.5, MINT_DEEP, True)
    add_pill(s, 11.95, 1.15, 0.86, 0.86, "3D", fill=GOLD, color=INK, size=14)
    add_notes(s, "各位老师好，我是马铭泽。我的作品是日历花园：把每天的打卡、习惯、任务或心情记录，种成 3D 花园里的一朵花。今天用 3 分钟说明用户问题、完成情况、一条核心流程、一个真实技术问题，以及我的取舍。")


def slide_user(prs):
    s = prs.slides.add_slide(prs.slide_layouts[6])
    add_bg(s)
    header(s, "01  ·  作品与用户", "谁，在什么场景，需要一座花园？", 2)

    cards = [
        ("目标用户", "18—35 岁学生与年轻职场人", "重视视觉与情绪体验，偏好轻量记录"),
        ("典型场景", "睡前 30 秒", "一次打卡或一句心情，回看本月花园"),
        ("真实痛点", "打卡像填表 · 断签就放弃", "文字日记门槛高，纯打卡太空洞"),
    ]
    y = 1.78
    for title, big, sub in cards:
        add_card(s, 0.78, y, 4.35, 1.28)
        add_text(s, 1.02, y + 0.18, 3.9, 0.24, title, 10, MINT_DEEP, True)
        add_text(s, 1.02, y + 0.46, 3.95, 0.32, big, 14, INK, True)
        add_text(s, 1.02, y + 0.86, 3.9, 0.24, sub, 9.5, TEXT)
        y += 1.43

    add_card(s, 5.55, 1.78, 7.0, 2.12, fill=MINT_LIGHT, line=MINT_LIGHT)
    add_text(s, 5.85, 1.98, 0.55, 0.55, "“", 34, MINT_DEEP, True)
    add_text(s, 6.30, 2.05, 5.95, 0.62, "打卡太枯燥，\n断签就想放弃。", 20, INK, True, spacing=1.22)
    add_text(s, 6.30, 3.28, 5.9, 0.28, "— 立项访谈 U1，22 岁女大学生", 10.5, MUTED)

    stats = [("4", "种记录模式"), ("81", "colorway"), ("31", "个日槽")]
    x = 5.55
    for num, label in stats:
        add_card(s, x, 4.18, 2.18, 1.18, fill=PAPER, line=BORDER)
        add_text(s, x + 0.20, 4.34, 0.9, 0.42, num, 24, MINT_DEEP, True)
        add_text(s, x + 0.20, 4.86, 1.8, 0.24, label, 10, TEXT)
        x += 2.38

    add_text(s, 5.58, 5.75, 7.0, 0.34, "一次记录 = 一朵花；坚持 = 一片花园。", 14, INK, True)
    add_text(s, 5.58, 6.16, 7.0, 0.5, "桌面卡片 / 晚间提醒降低打开成本；月度回顾把记录写成一段可读小结。", 10.5, TEXT)
    add_notes(s, "目标用户是 18 到 35 岁、重视视觉和情绪体验的学生与年轻职场人。典型场景是睡前 30 秒记录当天。立项访谈里最集中的痛点是：打卡像填表、断签就想放弃、文字日记门槛高。所以产品把反馈做成花园，并加了卡片、提醒和 AI 回顾，降低打开与回看的成本。")


def slide_requirements(prs):
    s = prs.slides.add_slide(prs.slide_layouts[6])
    add_bg(s)
    header(s, "02  ·  需求与完成情况", "3 个核心需求，做到什么程度？", 3)

    reqs = [
        ("R1", "每次记录都要有即时反馈", "四模式种花 + 3—5 s 生长动画",
         "模拟器实测 4.1—4.3 s，花肥 +1", "T02", "100%"),
        ("R2", "看见时间沉淀与坚持成果", "31 槽月度岛 + 年份总览 + 历史月",
         "419 天数据：2026 年 304 天、2025 年 115 天", "T08 · T09", "100%"),
        ("R3", "断签后不因一次失误放弃", "枯萎 + 花肥阶梯 + 次日宽限补种",
         "缺口 1 天：花肥 4→3；空槽次日 12:00 可补", "T07", "100%"),
    ]
    x = 0.78
    for rid, need, func, result, test, pct in reqs:
        add_card(s, x, 1.78, 3.92, 3.28)
        add_circle_num(s, x + 0.22, 2.00, 0.42, rid[1], fill=MINT, size=12)
        add_text(s, x + 0.76, 1.98, 2.9, 0.26, "核心需求", 9.5, MUTED, True)
        add_text(s, x + 0.22, 2.48, 3.5, 0.56, need, 14.5, INK, True, spacing=1.15)
        add_text(s, x + 0.22, 3.14, 3.48, 0.54, func, 10.5, MINT_DEEP, True, spacing=1.2)
        add_text(s, x + 0.22, 3.80, 3.48, 0.52, result, 9.5, TEXT, spacing=1.2)
        add_pill(s, x + 0.22, 4.44, 0.62, 0.30, pct, fill=MINT, color=WHITE, size=9)
        add_text(s, x + 0.94, 4.47, 2.4, 0.24, test, 9, MUTED)
        x += 4.12

    add_card(s, 0.78, 5.30, 12.0, 1.10, fill=MINT_LIGHT, line=MINT_LIGHT)
    add_text(s, 1.02, 5.42, 1.9, 0.24, "完成情况", 10, MINT_DEEP, True)
    add_text(s, 1.02, 5.68, 11.0, 0.30,
             "M8 卡片 2×2/2×4 · M9 AI 回顾 · 81 colorway · 分享长图 · 月度流水　均已接入 V1",
             9.5, MINT_DEEP, True)
    add_text(s, 1.02, 6.02, 11.0, 0.30,
             "已完成：四模式/3D/生长/图鉴/补救/年份/备份/卡片/提醒/AI/分享　|　部分：真机/API24/提醒到达/音效/idle；用户样本 2 名",
             9.2, INK, False, spacing=1.2)
    add_text(s, 0.80, 6.62, 12.0, 0.26,
             "口径：模拟器 x86_64 / API 26；42 文件 / 579 用例 / 88.65%；真机/提醒到达未完成；用户样本 2 名，报告第 5、6 章已列明。",
             9, MUTED)
    add_notes(s, "三个核心需求都跑通了：R1 是即时反馈，四模式种花加 3 到 5 秒生长；R2 是时间沉淀，31 槽月度岛加年份总览；R3 是断签补救加次日宽限。M8 卡片/提醒、M9 AI 回顾、81 colorway、分享长图和月度流水也已接入 V1。模拟器 42 文件 579 用例通过；真机、API 24、提醒到达、音效、idle 还没完成；用户样本 2 名，报告里如实写了。")


def slide_flow(prs):
    s = prs.slides.add_slide(prs.slide_layouts[6])
    add_bg(s)
    header(s, "03  ·  系统与数据流", "一朵花，怎样从点击走到花园？", 4)

    steps = [
        ("种花页", "四模式 + 备注"),
        ("planPlantSubmit", "纯函数组装"),
        ("plantDay", "每日唯一"),
        ("Repository", "god:days / wallet / catalog"),
        ("GardenPage", "推近 + 隐藏槽位"),
        ("3D + 生长", "品种 GLB + 3—5 s"),
    ]
    x = 0.78
    for i, (title, sub) in enumerate(steps):
        add_card(s, x, 1.82, 1.76, 1.18, fill=PAPER if i < 4 else MINT_LIGHT, line=BORDER)
        add_circle_num(s, x + 0.14, 1.96, 0.34, i + 1, fill=MINT if i < 4 else GOLD,
                       color=WHITE if i < 4 else INK, size=10)
        add_text(s, x + 0.14, 2.38, 1.5, 0.24, title, 10, INK, True)
        add_text(s, x + 0.14, 2.66, 1.5, 0.24, sub, 7.8, TEXT)
        if i < len(steps) - 1:
            add_arrow(s, x + 1.80, 2.29, 0.26, 0.20)
        x += 2.08

    layers = [
        ("UI", "ArkUI 页面 / Navigation / DialogManager", MINT_LIGHT),
        ("domain", "日期 / 种植 / 补救 / 解锁（纯 TS + Vitest）", PAPER),
        ("data", "Repository 唯一入口 / 200 ms 防抖 / flush", PAPER),
        ("three", "ArkGraphics3D / 槽位 / 生长时钟 / 拾取", MINT_LIGHT),
    ]
    y = 3.40
    for i, (name, desc, fill) in enumerate(layers):
        add_card(s, 0.78 if i % 2 == 0 else 6.65, y, 5.70, 0.86, fill=fill, line=BORDER)
        add_text(s, 1.00 if i % 2 == 0 else 6.87, y + 0.14, 1.0, 0.24, name, 10, MINT_DEEP, True)
        add_text(s, 1.00 if i % 2 == 0 else 6.87, y + 0.42, 5.2, 0.24, desc, 9.5, TEXT)
        if i % 2 == 1:
            y += 1.02

    add_pill(s, 0.80, 6.28, 1.45, 0.38, "每日唯一", fill=MINT, color=WHITE, size=9.5)
    add_pill(s, 2.38, 6.28, 1.75, 0.38, "阶段只增不减", fill=MINT_LIGHT, size=9.5)
    add_pill(s, 4.26, 6.28, 1.55, 0.38, "幂等奖励", fill=MINT_LIGHT, size=9.5)
    add_pill(s, 5.94, 6.28, 1.55, 0.38, "不可跳过", fill=MINT_LIGHT, size=9.5)
    add_text(s, 7.75, 6.28, 4.9, 0.30, "M8 卡片/提醒与 M9 回顾只读派生数据，不新增主存储分区。",
             9.0, TEXT)
    add_notes(s, "一条主流程：种花页提交后，planPlantSubmit 组装输入，pickFlower 选日期花种和模式颜色，plantDay 保证每日唯一、阶段只增不减，Repository 写 god:days、god:wallet、god:catalog，GardenPage 先推近再播放，最后 3D 层用品种 GLB 和 3 到 5 秒时钟完成生长。M8 卡片和 M9 回顾都只读这些派生数据。")


def slide_demo(prs):
    s = prs.slides.add_slide(prs.slide_layouts[6])
    add_bg(s)
    header(s, "04  ·  核心流程演示", "打卡 → 生长 → 日期详情 → 年份", 5)

    shots = [
        ("shot_plant.jpg", "① 种花页", "选模式 · 写备注"),
        ("shot_home.jpg", "② 花园", "4.1—4.3 s 后绽放"),
        ("shot_color.jpg", "③ 日期详情", "花名 · 花色 · 备注"),
        ("shot_year.jpg", "④ 年份", "2026 年 304 天"),
    ]
    x = 0.85
    for i, (name, title, sub) in enumerate(shots):
        add_phone(s, os.path.join(REPORT_ASSETS, name), x, 1.72, 1.95, 3.95)
        add_text(s, x - 0.12, 5.78, 2.2, 0.28, title, 11.5, INK, True, PP_ALIGN.CENTER)
        add_text(s, x - 0.12, 6.08, 2.2, 0.24, sub, 8.8, MUTED, False, PP_ALIGN.CENTER)
        if i < 3:
            add_arrow(s, x + 2.02, 3.55, 0.30, 0.20)
        x += 2.38

    add_card(s, 10.45, 1.80, 2.35, 3.85, fill=MINT_LIGHT, line=MINT_LIGHT)
    add_text(s, 10.68, 2.00, 1.9, 0.26, "演示口径", 10, MINT_DEEP, True)
    add_text(s, 10.68, 2.38, 1.9, 2.9,
             "现场：模拟器实操\n\n备用：75 s 视频\n（最终版本截图合成，\n已标注）\n\nM8 卡片 2×2/2×4\nM9 AI 回顾 / 分享长图\n见第 3 页与 04 目录\n\nT02·T08·T09",
             9.0, TEXT, spacing=1.3)
    add_text(s, 0.82, 6.50, 11.8, 0.28,
             "核心结果：种下一朵花 → 花园可见 → 详情可回看 → 年份总览可看；异常状态见“断签枯萎/补救”。",
             9.5, MUTED)
    add_notes(s, "现场演示一条完整主流程：种花页选打卡、写备注，提交后回到花园，4 秒左右绽放；点花看日期详情（花名·花色·备注）；最后进年份总览看 304 天。M8 卡片和 M9 AI 回顾在第 3 页和 04 目录展示。")


def slide_problem(prs):
    s = prs.slides.add_slide(prs.slide_layouts[6])
    add_bg(s)
    header(s, "05  ·  真实技术问题", "薰衣草生长，先开出一朵白雏菊", 6)

    add_card(s, 0.78, 1.72, 7.25, 4.95)
    rows = [
        ("现象", "接入九种真实花后，薰衣草生长时先出现白色雏菊，再变成薰衣草。"),
        ("定位", "playGrow() 只播放主场景固定的雏菊 clip，真实花 GLB 的 Animation 没有进入主场景。"),
        ("修改", "ensureSpeciesGrowClip() 用 Scene.importScene() 导入品种 GLB 及 120 帧 Animation，按品种缓存；40 ms 定时 seek 校正，失败回退 growPose。"),
        ("复测", "薰衣草 0%→33%→70%→100%，约 4.1—4.3 s，完成不换花；回归 T11 通过。"),
    ]
    y = 1.98
    for label, text in rows:
        add_pill(s, 1.02, y + 0.02, 0.62, 0.28, label, fill=MINT_LIGHT, size=8.8)
        add_text(s, 1.80, y, 5.95, 0.62, text, 9.6, TEXT, spacing=1.22)
        y += 0.78

    code = add_card(s, 1.02, 5.22, 6.72, 0.98, fill=RGBColor(0xF3, 0xF6, 0xF3), line=RGBColor(0xDD, 0xE7, 0xDD), shadow=False)
    add_text(s, 1.22, 5.36, 6.3, 0.26, "const node = scene.importScene(`grow_${flowerId}`, source, anchor);", 8.6,
             INK, False, font="Consolas")
    add_text(s, 1.22, 5.66, 6.3, 0.26, "// 40 ms seek · 120 帧 Animation · 按品种缓存", 8.6,
             MINT_DEEP, False, font="Consolas")
    add_text(s, 1.02, 6.35, 6.7, 0.24, "源文件：three/ArkGarden3D.ets · ensureSpeciesGrowClip() / playGrow()", 8.2, MUTED)

    # 右侧 Before / After
    add_card(s, 8.35, 1.72, 4.20, 4.95, fill=MINT_LIGHT, line=MINT_LIGHT)
    add_text(s, 8.58, 1.92, 3.7, 0.26, "同一株花：从错位到正确", 10, MINT_DEEP, True)
    add_pic(s, os.path.join(ASSETS, "flower_daisy.png"), 8.62, 2.30, h=1.62)
    add_outline(s, 8.62, 2.30, 1.03, 1.62, color=CREAM, line_w=4.0)
    add_pic(s, os.path.join(ASSETS, "flower_lavender.png"), 10.72, 2.30, h=1.62)
    add_outline(s, 10.72, 2.30, 1.03, 1.62, color=CREAM, line_w=4.0)
    add_arrow(s, 10.18, 3.02, 0.42, 0.24, color=GOLD)
    add_text(s, 8.55, 3.98, 1.7, 0.24, "Before · 白雏菊 clip", 8.6, MUTED, False, PP_ALIGN.CENTER)
    add_text(s, 10.55, 3.98, 1.9, 0.24, "After · 品种 GLB", 8.6, MINT_DEEP, True, PP_ALIGN.CENTER)
    add_pill(s, 8.60, 4.48, 1.05, 0.34, "4.1—4.3s", fill=WHITE, size=8.8)
    add_pill(s, 9.78, 4.48, 1.02, 0.34, "0→100%", fill=WHITE, size=8.8)
    add_pill(s, 10.93, 4.48, 0.95, 0.34, "T11", fill=GOLD, color=INK, size=8.8)
    add_text(s, 8.58, 5.10, 3.65, 0.90,
             "同类问题：3D 与 Navigation 同页黑屏（P1）、统计条切年不刷新（P3）、顶部按钮被长提示条挤出（P4）、AI 回顾缺 INTERNET 权限（P5）。",
             8.8, TEXT, spacing=1.25)
    add_notes(s, "真实问题是：接入九种真实花后，薰衣草生长时先出现旧雏菊。定位到 playGrow 只播固定雏菊 clip。改法是 importScene 把品种 GLB 和自带 120 帧动画一起导入，按品种缓存，40 毫秒 seek 校正。复测 0 到 100% 约 4.2 秒，T11 通过。同类还修了黑屏、统计条、顶部按钮和 AI 网络权限。")


def slide_contribution(prs):
    s = prs.slides.add_slide(prs.slide_layouts[6])
    add_bg(s)
    header(s, "06  ·  本人贡献与反思", "我做的三个取舍，和一个还没补上的缺口", 7)

    decisions = [
        ("J1", "原生 3D", "ArkGraphics3D\n而不是游戏引擎", "单 UIAbility · 全 ArkUI\n无第二套 UI/生命周期"),
        ("J2", "月度岛", "31 槽月度岛\n而不是 365 动态", "日期可辨 · 取景稳定\n365 仅调试演示"),
        ("J3", "品种 GLB", "importScene\n而不是共用雏菊", "每朵花有自己的\n120 帧生长动画"),
    ]
    x = 0.78
    for jid, title, choice, why in decisions:
        add_card(s, x, 1.78, 3.92, 2.85)
        add_pill(s, x + 0.22, 1.98, 0.56, 0.30, jid, fill=MINT, color=WHITE, size=9)
        add_text(s, x + 0.22, 2.42, 3.4, 0.30, title, 16, INK, True)
        add_text(s, x + 0.22, 2.82, 3.4, 0.62, choice, 10.5, MINT_DEEP, True, spacing=1.22)
        add_text(s, x + 0.22, 3.58, 3.4, 0.62, why, 9.2, TEXT, spacing=1.25)
        if jid == "J1":
            add_pill(s, x + 0.22, 4.03, 0.95, 0.30, "M3 spike", fill=MINT_LIGHT, size=8)
            add_text(s, x + 1.26, 4.08, 1.0, 0.22, "T01", 8.2, MUTED)
        elif jid == "J2":
            add_pill(s, x + 0.22, 4.03, 0.72, 0.30, "T08", fill=MINT_LIGHT, size=8)
            add_text(s, x + 1.02, 4.08, 1.4, 0.22, "月份视图", 8.2, MUTED)
        else:
            add_pill(s, x + 0.22, 4.03, 0.72, 0.30, "T11", fill=MINT_LIGHT, size=8)
            add_text(s, x + 1.02, 4.08, 1.7, 0.22, "生长回归", 8.2, MUTED)
        x += 4.12

    add_card(s, 0.78, 4.90, 6.25, 1.68, fill=PAPER, line=BORDER)
    add_text(s, 1.02, 5.08, 5.7, 0.26, "AI 与第三方参与", 10, MINT_DEEP, True)
    add_text(s, 1.02, 5.40, 5.75, 1.0,
             "AI 参与代码生成、重构、文档与测试补全；不生成测试结果，不替代模拟器运行。\nM9 AI 回顾的 Key 只存本机；M8 卡片只读快照；证据来自 docs/evidence/。",
             9.2, TEXT, spacing=1.35)

    add_card(s, 7.25, 4.90, 5.50, 1.68, fill=RGBColor(0xFD, 0xEC, 0xE8), line=RGBColor(0xF3, 0xC9, 0xC2))
    add_text(s, 7.48, 5.08, 5.0, 0.26, "最大缺口", 10, RGBColor(0xB5, 0x5A, 0x4E), True)
    add_text(s, 7.48, 5.40, 5.0, 0.92,
             "真机缺席 + 提醒到达待真机 + 用户样本仅 2 名。\n下一步：补真机/API 24、提醒与 colorway 预算，再扩大用户样本。",
             9.2, RGBColor(0x8A, 0x4A, 0x42), spacing=1.3)
    add_text(s, 0.82, 6.82, 12.0, 0.22, "决策详情见根目录 prompt.md（J1—J8）；报告附录 B 为索引。", 8.5, MUTED)
    add_notes(s, "我的三个关键取舍：J1 用 ArkGraphics3D 原生，不引入游戏引擎；J2 用 31 槽月度岛，365 只做调试；J3 真实花用品种 GLB 的 importScene。后面还加了 J6 卡片只读快照、J7 AI 本地事实+模型叙述、J8 日期花种+81 colorway。AI 参与代码和文档，但不生成测试结果。最大缺口是真机、提醒到达；用户样本仅 2 名。")


def slide_code_map(prs):
    s = prs.slides.add_slide(prs.slide_layouts[6])
    add_bg(s)
    header(s, "技术备查 A", "代码定位地图（答辩可查）", 8)

    items = [
        ("外壳", "pages/Index.ets", "openRoute / enterGarden / restoreGardenHome", "T01"),
        ("种花", "features/plant/pure/plantFlow.ts", "planPlantSubmit / colorIdForPlant", "T02·T05"),
        ("领域", "domain/planting.ts", "plantDay / advanceDay / mapStageByRatio", "T04·T05"),
        ("3D", "three/ArkGarden3D.ets", "ensureSpeciesGrowClip / playGrow / focusDayCloseup", "T11"),
        ("生长", "three/GrowthAnimator.ets", "begin / pause / resume / tick", "T11"),
        ("数据", "data/BackupPack.ts + data/BackupService.ets", "parseBackup / replaceAll", "T09·T10"),
        ("月份", "three/pure/monthlySlots.ts + features/garden/pure/monthView.ts", "buildMonthlyLayout / buildMonthView", "T08"),
        ("卡片", "features/card/pure/cardModel.ts + GardenFormAbility.ets", "CardView / 只读快照 / updateForm", "T13"),
        ("AI 回顾", "domain/aiReview.ts + core/AiReviewService.ets", "buildMonthFacts / parseAiReview", "T14"),
    ]
    y = 1.66
    for i, (mod, file, method, test) in enumerate(items):
        add_card(s, 0.78, y, 11.95, 0.50, fill=PAPER if i % 2 == 0 else MINT_LIGHT,
                 line=BORDER, shadow=False, radius=0.08)
        add_text(s, 1.00, y + 0.11, 0.72, 0.22, mod, 9.0, MINT_DEEP, True)
        add_text(s, 1.78, y + 0.07, 4.55, 0.20, file, 7.8, INK, False, font="Consolas")
        add_text(s, 1.78, y + 0.28, 7.9, 0.18, method, 7.4, TEXT, False, font="Consolas")
        add_pill(s, 11.45, y + 0.10, 0.92, 0.25, test, fill=WHITE, size=7.2)
        y += 0.55

    add_text(s, 0.80, 6.72, 12.0, 0.24,
             "路径相对 entry/src/main/ets/；测试编号与报告表 4 一致。", 8.5, MUTED)
    add_notes(s, "技术备查页：老师如果问到具体实现，可以从这张图定位。外壳在 Index，种花在 plantFlow 和 planting，3D 在 ArkGarden3D，生长在 GrowthAnimator，数据在 BackupPack，月份在 monthlySlots。")


def slide_tests(prs):
    s = prs.slides.add_slide(prs.slide_layouts[6])
    add_bg(s)
    header(s, "技术备查 B", "验证与数据：18 条测试，覆盖 M1—M9", 9)

    groups = [
        ("正常业务", "T01—T04", "启动 / 打卡 / 心情 / 习惯", MINT),
        ("异常与边界", "T05—T08", "同日重复 / 花肥不足 / 枯萎 / 历史月", GOLD),
        ("规则", "T09—T10", "419 天导入 / 损坏包拒绝", MINT_DEEP),
        ("回归", "T11—T12", "换花修复 / 统计条刷新", SAKURA),
        ("M8/M9", "T13—T18", "卡片 / AI 回顾 / 分享 / 顶部栏 / colorway / 提醒", MINT),
    ]
    y = 1.76
    for name, ids, desc, color in groups:
        add_card(s, 0.78, y, 6.35, 0.72, fill=MINT_LIGHT, line=MINT_LIGHT, shadow=False)
        add_pill(s, 1.00, y + 0.20, 0.96, 0.30, name, fill=color, color=WHITE if color != GOLD else INK, size=8.0)
        add_text(s, 2.10, y + 0.10, 1.55, 0.24, ids, 9.5, INK, True)
        add_text(s, 2.10, y + 0.36, 4.8, 0.22, desc, 8.2, TEXT)
        y += 0.82

    add_pill(s, 0.80, 5.95, 1.85, 0.38, "17 / 18 通过", fill=MINT, color=WHITE, size=9.5)
    add_text(s, 2.80, 6.00, 4.2, 0.26, "T18 提醒真实到达待真机；T10 的 50MB 未实测。", 8.2, MUTED)

    stats = [("42", "测试文件"), ("579", "用例"), ("88.65%", "覆盖率"), ("BUILD", "SUCCESSFUL")]
    positions = [(7.45, 1.76), (10.10, 1.76), (7.45, 2.98), (10.10, 2.98)]
    for (num, label), (x, y) in zip(stats, positions):
        add_card(s, x, y, 2.45, 1.02, fill=PAPER, line=BORDER)
        add_text(s, x + 0.18, y + 0.13, 2.1, 0.36, num, 18, MINT_DEEP, True)
        add_text(s, x + 0.18, y + 0.58, 2.1, 0.22, label, 8.5, TEXT)

    add_card(s, 7.45, 4.30, 5.10, 1.35, fill=MINT_LIGHT, line=MINT_LIGHT, shadow=False)
    add_text(s, 7.68, 4.46, 4.7, 0.24, "数据契约（schema v2）", 9.5, MINT_DEEP, True)
    add_text(s, 7.68, 4.74, 4.7, 0.74,
             "god:meta / days / settings / wallet / catalog / ai_settings / ai_reviews\n备份 v2：manifest + days/YYYY-MM.json + days.csv（兼容 v1）",
             8.2, TEXT, spacing=1.3)
    add_notes(s, "验证口径：Vitest 42 个文件、579 个用例、约 88.65% 覆盖率；assembleHap 构建成功。18 条测试覆盖 M1—M9；T18 提醒真实到达待真机，T10 的 50MB 上限没有构造超大文件，报告里如实标注。")


def slide_art(prs):
    s = prs.slides.add_slide(prs.slide_layouts[6])
    add_bg(s)
    header(s, "技术备查 C", "美术管线：Blender 自制，一套资产两种用法", 10)

    steps = [
        ("01", "Blender 建模", "低模花 / 月度岛 / 围栏"),
        ("02", "材质与重着色", "Mint Sunshine 色板"),
        ("03", "glTF / GLB", "单 LOD 品种 + grow clip"),
        ("04", "双端使用", "3D 花园 / 2.5D 图鉴"),
    ]
    y = 1.78
    for i, (n, title, sub) in enumerate(steps):
        add_circle_num(s, 0.88, y + 0.10, 0.38, n, fill=MINT if i < 3 else GOLD,
                       color=WHITE if i < 3 else INK, size=9)
        add_text(s, 1.40, y + 0.05, 2.2, 0.26, title, 11, INK, True)
        add_text(s, 1.40, y + 0.34, 2.2, 0.22, sub, 8.5, TEXT)
        if i < 3:
            ln = s.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE, Inches(1.07), Inches(y + 0.50),
                                    Inches(0.025), Inches(0.34))
            ln.fill.solid()
            ln.fill.fore_color.rgb = BORDER
            ln.line.fill.background()
            ln.shadow.inherit = False
        y += 0.90

    add_card(s, 0.78, 5.55, 3.35, 0.92, fill=MINT_LIGHT, line=MINT_LIGHT, shadow=False)
    add_text(s, 0.98, 5.70, 3.0, 0.24, "9 品种 × 9 色 = 81 GLB", 10, INK, True)
    add_text(s, 0.98, 5.98, 3.0, 0.24, "31 槽 · 月度岛 152 节点 / 14472 tris", 8.2, TEXT)

    add_pic(s, os.path.join(ASSETS, "ninegrid.png"), 4.35, 1.62, w=8.25)
    add_text(s, 4.40, 6.28, 8.1, 0.24,
             "全部模型、贴图、图鉴图、81 colorway 自制；脚本在 tools/blender/，无来源不明素材。", 8.5, MUTED)
    add_notes(s, "美术全部由 Blender 自制：9 个品种 × 9 个颜色 = 81 个 colorway GLB，另有月度岛、围栏和 2.5D 图鉴。导出 glTF/GLB 后一套资产同时用于 3D 花园和 2.5D 图鉴；同 colorway 的 LOD1/2 复用 LOD0 模板。没有使用来源不明的模型或贴图。")


def export_preview(pptx_path: str, pdf_path: str):
    import win32com.client as win32
    os.makedirs(PREVIEW, exist_ok=True)
    app = win32.DispatchEx("PowerPoint.Application")
    app.Visible = True
    pres = app.Presentations.Open(pptx_path, WithWindow=False)
    pres.SaveAs(pdf_path, 32)  # ppSaveAsPDF
    for i in range(1, pres.Slides.Count + 1):
        out = os.path.join(PREVIEW, f"slide{i:02d}.png")
        pres.Slides(i).Export(out, "PNG", 1600, 900)
    pres.Close()
    app.Quit()
    print("PDF:", pdf_path)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    prs = Presentation()
    prs.slide_width = Inches(SW)
    prs.slide_height = Inches(SH)

    slide_cover(prs)
    slide_user(prs)
    slide_requirements(prs)
    slide_flow(prs)
    slide_demo(prs)
    slide_problem(prs)
    slide_contribution(prs)
    slide_code_map(prs)
    slide_tests(prs)
    slide_art(prs)

    prs.save(PPTX_PATH)
    print("PPTX:", PPTX_PATH)
    export_preview(PPTX_PATH, PDF_PATH)


if __name__ == "__main__":
    main()
