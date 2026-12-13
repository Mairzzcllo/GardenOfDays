# -*- coding: utf-8 -*-
"""按课程模板生成《日历花园》课程设计报告 DOCX，并调用 Word 更新目录/导出 PDF。

运行：python tools/report/build_report.py
输出：output/course-report/日历花园_课程设计报告_马铭泽_250410117.docx / .pdf
"""
from __future__ import annotations

import os
import sys

import docx
from docx.enum.section import WD_SECTION
from docx.enum.table import WD_ALIGN_VERTICAL, WD_TABLE_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Cm, Pt
from docx.text.paragraph import Paragraph

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
TEMPLATE = os.path.join(os.path.expanduser("~"), "Desktop", "03_本科课程设计报告模板.docx")
ASSETS = os.path.join(HERE, "assets")
OUT_DIR = os.path.join(ROOT, "output", "course-report")
DOCX_PATH = os.path.join(OUT_DIR, "日历花园_课程设计报告_马铭泽_250410117.docx")
PDF_PATH = os.path.join(OUT_DIR, "日历花园_课程设计报告_马铭泽_250410117.pdf")

STUDENT = "马铭泽"
STUDENT_ID = "250410117"
VERSION = "M9 / commit ede79d4（v1.0.0，2026-12-03）"
DATE_CN = "2026年12月3日"

# 正文插图：文件名、宽度（厘米）、图题、说明段落
FIGURES = [
    ("shot_home.jpg", 7.4, "图3 花园主页（M9 最终版：连续 18 天、花肥 431）",
     "页面职责：展示当月 31 槽花园、花肥、连续天数、设置/图鉴/月份/记录入口和“今日种花”。操作条件：导入当前 schema 的 419 天数据后进入 12 月。运行结果：花肥 431、连续 18 天，顶部提示“再 12 天 · 山茶…”，右侧四个入口保持 16vp 边距；对应 T09、T16。"),
    ("shot_color.jpg", 7.4, "图4 日期详情：花名·花色与历史月",
     "页面职责：展示某日花朵、花色、花语、模式、心情、备注和状态；历史月顶部标注“仅查看”。操作条件：2026 年 5 月历史月点花。运行结果：显示“白雏菊 · 蜜桃”、备注“今天只上了一节课，剩下时间都在图书馆”，底部“回到本月”；对应 T08、T17。"),
    ("shot_settings.jpg", 7.4, "图5 设置页：导出并分享 ZIP",
     "页面职责：设置音效/省电/引导、数据备份与数据清除。操作条件：滚动到“数据备份”卡片。运行结果：按钮为“导出并分享 ZIP”，可拉起系统分享面板；另有“导入数据（ZIP）”和二次确认清除；对应 T09、T10、T15。"),
    ("shot_year.jpg", 7.4, "图6 年份总览（2026 年 304 天）",
     "页面职责：按年展示 12 个月卡和记录/绽放/枯萎/生长中统计，点击月卡进入该月花园。操作条件：导入 419 天数据后打开年份总览。运行结果：2026 年 304 天、304 绽放、0 枯萎、0 生长中，月卡数字与统计一致；对应 T09、T12。"),
    ("shot_card.jpg", 5.6, "图7 2×2 桌面卡片",
     "页面职责：在桌面只读展示今日状态、本月朵数、连续天数和 CTA；点击卡片拉起种花页，不直接种花。操作条件：桌面添加 2×2 卡片。运行结果：12 月 3 日、本月 3 朵、今天已绽放（波斯菊）、连续 18 天、按钮“去看看”；对应 T13。"),
    ("shot_repair.jpg", 8.0, "图8 断签枯萎的日期详情（异常状态）",
     "页面职责：展示某日花朵、模式、心情、备注和状态；枯萎日的主按钮变为“补救”。操作条件：调试注入 2026-12-04 枯萎记录后点花。运行结果：详情显示“已枯萎 · 长叶”，点“补救”进入二次确认“缺口 1 天 · 消耗花肥 1 个”，确认后花肥 4→3、状态变为 repaired；对应 T07。"),
]


# --------------------------------------------------------------------------- #
# 基础工具
# --------------------------------------------------------------------------- #
def set_paragraph_text(p: Paragraph, text: str, size: float | None = None) -> None:
    for run in list(p.runs):
        run._element.getparent().remove(run._element)
    run = p.add_run(text)
    run.font.name = "Times New Roman"
    run._element.get_or_add_rPr().rFonts.set(qn("w:eastAsia"), "宋体")
    if size is not None:
        run.font.size = Pt(size)


def add_run(p: Paragraph, text: str, bold: bool = False, size: float | None = None,
            east: str = "宋体", ascii_font: str = "Times New Roman") -> None:
    run = p.add_run(text)
    run.bold = bold
    run.font.name = ascii_font
    run._element.get_or_add_rPr().rFonts.set(qn("w:eastAsia"), east)
    if size is not None:
        run.font.size = Pt(size)


def add_numbering(p: Paragraph, level: int, numbered: bool = True) -> None:
    pPr = p._p.get_or_add_pPr()
    old = pPr.find(qn("w:numPr"))
    if old is not None:
        pPr.remove(old)
    numPr = OxmlElement("w:numPr")
    ilvl = OxmlElement("w:ilvl")
    ilvl.set(qn("w:val"), str(level))
    numId = OxmlElement("w:numId")
    numId.set(qn("w:val"), "7" if numbered else "0")
    numPr.append(ilvl)
    numPr.append(numId)
    spacing = pPr.find(qn("w:spacing"))
    if spacing is not None:
        spacing.addprevious(numPr)
    else:
        pPr.append(numPr)


def h1(text: str, numbered: bool = True) -> Paragraph:
    p = doc.add_paragraph(style="Heading 1")
    add_numbering(p, 0, numbered)
    add_run(p, text, bold=True, east="黑体")
    return p


def h2(text: str, numbered: bool = True) -> Paragraph:
    p = doc.add_paragraph(style="Heading 2")
    add_numbering(p, 1, numbered)
    add_run(p, text, bold=True, east="黑体")
    return p


def h3(text: str, numbered: bool = True) -> Paragraph:
    p = doc.add_paragraph(style="Heading 3")
    add_numbering(p, 2, numbered)
    add_run(p, text, bold=True, east="黑体")
    return p


def add_inline(p: Paragraph, text: str) -> None:
    parts = text.split("`")
    for i, part in enumerate(parts):
        if not part:
            continue
        if i % 2 == 1:
            add_run(p, part, size=10.5, east="宋体", ascii_font="Consolas")
        else:
            add_run(p, part)


def body(text: str) -> Paragraph:
    p = doc.add_paragraph(style="Normal")
    add_inline(p, text)
    return p


def body_runs(parts: list[tuple[str, bool]]) -> Paragraph:
    p = doc.add_paragraph(style="Normal")
    for text, bold in parts:
        add_run(p, text, bold=bold)
    return p


def caption(text: str, keep_next: bool = False) -> Paragraph:
    p = doc.add_paragraph(style="Caption")
    add_run(p, text, size=10.5)
    p.paragraph_format.keep_with_next = keep_next
    return p


def figure(filename: str, width_cm: float, cap: str, desc: str) -> None:
    path = os.path.join(ASSETS, filename)
    if not os.path.exists(path):
        raise FileNotFoundError(path)
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.first_line_indent = Cm(0)
    p.paragraph_format.space_before = Pt(6)
    p.paragraph_format.space_after = Pt(0)
    p.paragraph_format.keep_with_next = True
    p.add_run().add_picture(path, width=Cm(width_cm))
    caption(cap, keep_next=True)
    body(desc)


def code_block(code: str, source: str) -> None:
    p = doc.add_paragraph(style="Code")
    p.alignment = WD_ALIGN_PARAGRAPH.LEFT
    p.paragraph_format.first_line_indent = Cm(0)
    p.paragraph_format.keep_together = True
    p.paragraph_format.left_indent = Cm(0.3)
    p.paragraph_format.space_before = Pt(3)
    p.paragraph_format.space_after = Pt(3)
    p.paragraph_format.line_spacing = 1.0
    pPr = p._p.get_or_add_pPr()
    shd = OxmlElement("w:shd")
    shd.set(qn("w:val"), "clear")
    shd.set(qn("w:color"), "auto")
    shd.set(qn("w:fill"), "F3F6F3")
    pPr.append(shd)
    add_run(p, code, size=10.0, east="宋体", ascii_font="Consolas")
    note = doc.add_paragraph(style="Normal")
    note.paragraph_format.first_line_indent = Cm(0)
    note.paragraph_format.space_after = Pt(6)
    add_run(note, source, size=9)


def set_cell_margins(table, top=40, bottom=40, left=80, right=80) -> None:
    tblPr = table._tbl.tblPr
    mar = OxmlElement("w:tblCellMar")
    for key, value in (("top", top), ("left", left), ("bottom", bottom), ("right", right)):
        el = OxmlElement(f"w:{key}")
        el.set(qn("w:w"), str(value))
        el.set(qn("w:type"), "dxa")
        mar.append(el)
    tblPr.append(mar)


def set_table_borders(table) -> None:
    tblPr = table._tbl.tblPr
    borders = OxmlElement("w:tblBorders")
    for edge in ("top", "left", "bottom", "right", "insideH", "insideV"):
        el = OxmlElement(f"w:{edge}")
        el.set(qn("w:val"), "single")
        el.set(qn("w:sz"), "4")
        el.set(qn("w:space"), "0")
        el.set(qn("w:color"), "7A7A7A")
        borders.append(el)
    tblPr.append(borders)


def style_cell(cell, text: str, bold: bool = False, align=WD_ALIGN_PARAGRAPH.LEFT) -> None:
    cell.vertical_alignment = WD_ALIGN_VERTICAL.CENTER
    p = cell.paragraphs[0]
    p.alignment = align
    p.paragraph_format.first_line_indent = Cm(0)
    p.paragraph_format.space_before = Pt(0)
    p.paragraph_format.space_after = Pt(0)
    p.paragraph_format.line_spacing = 1.0
    for run in list(p.runs):
        run._element.getparent().remove(run._element)
    add_run(p, text, bold=bold, size=10.5)


def table(cap: str, headers: list[str], rows: list[list[str]], widths: list[float],
          first_col_center: bool = False, keep_together: bool = True) -> None:
    caption(cap, keep_next=True)
    t = doc.add_table(rows=1, cols=len(headers))
    t.alignment = WD_TABLE_ALIGNMENT.CENTER
    t.autofit = False
    set_table_borders(t)
    set_cell_margins(t)
    tblPr = t._tbl.tblPr
    layout = OxmlElement("w:tblLayout")
    layout.set(qn("w:type"), "fixed")
    tblPr.append(layout)
    total = sum(widths)
    tblW = OxmlElement("w:tblW")
    tblW.set(qn("w:w"), str(int(total * 567)))
    tblW.set(qn("w:type"), "dxa")
    tblPr.append(tblW)

    # 表头
    hdr = t.rows[0]
    trPr = hdr._tr.get_or_add_trPr()
    tblHeader = OxmlElement("w:tblHeader")
    tblHeader.set(qn("w:val"), "true")
    trPr.append(tblHeader)
    cantSplit = OxmlElement("w:cantSplit")
    trPr.append(cantSplit)
    for i, head in enumerate(headers):
        cell = hdr.cells[i]
        cell.width = Cm(widths[i])
        tcPr = cell._tc.get_or_add_tcPr()
        shd = OxmlElement("w:shd")
        shd.set(qn("w:val"), "clear")
        shd.set(qn("w:color"), "auto")
        shd.set(qn("w:fill"), "E8EFE9")
        tcPr.append(shd)
        style_cell(cell, head, bold=True, align=WD_ALIGN_PARAGRAPH.CENTER)

    for row in rows:
        tr = t.add_row()
        trPr = tr._tr.get_or_add_trPr()
        trPr.append(OxmlElement("w:cantSplit"))
        for i, value in enumerate(row):
            cell = tr.cells[i]
            cell.width = Cm(widths[i])
            align = WD_ALIGN_PARAGRAPH.CENTER if (i == 0 and first_col_center) else WD_ALIGN_PARAGRAPH.LEFT
            style_cell(cell, value, align=align)
    if keep_together:
        for idx, tr in enumerate(t.rows):
            if idx >= len(t.rows) - 1:
                break
            for cell in tr.cells:
                for p in cell.paragraphs:
                    p.paragraph_format.keep_with_next = True
    # 表格后留一点空
    spacer = doc.add_paragraph(style="Normal")
    spacer.paragraph_format.first_line_indent = Cm(0)
    spacer.paragraph_format.space_after = Pt(0)
    add_run(spacer, "", size=6)


# --------------------------------------------------------------------------- #
# 模板清理与前置部分
# --------------------------------------------------------------------------- #
def clean_template() -> None:
    # 封面
    set_paragraph_text(doc.paragraphs[4], "日历花园（Garden of Days）")
    set_paragraph_text(doc.paragraphs[5], "学校名称：\t深圳职业技术大学")
    set_paragraph_text(doc.paragraphs[6], "班级：\t25软件2班")
    set_paragraph_text(doc.paragraphs[7], f"学号：\t{STUDENT_ID}")
    set_paragraph_text(doc.paragraphs[8], f"姓名：\t{STUDENT}")
    set_paragraph_text(doc.paragraphs[10], f"完成日期：\t{DATE_CN}")
    for idx in (5, 6, 7, 8, 9, 10):
        doc.paragraphs[idx].paragraph_format.tab_stops.add_tab_stop(Cm(5.5))

    # 删除“模板使用与排版说明”整页（第12—17段及其中的格式要求表）
    for p in doc.paragraphs[12:18]:
        p._element.getparent().remove(p._element)
    for t in list(doc.tables):
        if t.rows and t.rows[0].cells[0].text.strip() == "项目":
            t._element.getparent().remove(t._element)

    # 本人声明
    set_paragraph_text(doc.paragraphs[14], f"本人签名：{STUDENT}    日期：{DATE_CN}")
    set_paragraph_text(doc.paragraphs[15], f"工程最终版本标识：{VERSION}")

    # 目录：删除静态条目，插入 TOC 域
    toc_title = doc.paragraphs[18]  # “目录”
    for p in doc.paragraphs[19:]:
        if p.style.name.startswith("TOC"):
            p._element.getparent().remove(p._element)
        else:
            break
    p = OxmlElement("w:p")
    toc_title._p.addnext(p)
    para = Paragraph(p, toc_title._parent)
    para.style = doc.styles["Normal"]
    para.paragraph_format.first_line_indent = Cm(0)
    run = para.add_run()
    fld_begin = OxmlElement("w:fldChar")
    fld_begin.set(qn("w:fldCharType"), "begin")
    run._r.append(fld_begin)
    instr = OxmlElement("w:instrText")
    instr.set(qn("xml:space"), "preserve")
    instr.text = ' TOC \\o "1-2" \\h \\z \\u '
    run._r.append(instr)
    fld_sep = OxmlElement("w:fldChar")
    fld_sep.set(qn("w:fldCharType"), "separate")
    run._r.append(fld_sep)
    add_run(para, "（目录将在 Word 中自动更新）", size=10.5)
    run_end = para.add_run()
    fld_end = OxmlElement("w:fldChar")
    fld_end.set(qn("w:fldCharType"), "end")
    run_end._r.append(fld_end)

    # 删除正文旧内容（保留正文节的 sectPr）
    body = doc.element.body
    start = None
    for i, el in enumerate(body):
        if el.tag == qn("w:p"):
            texts = "".join(node.text or "" for node in el.iter(qn("w:t")))
            if texts.strip() == "选题背景与需求分析":
                start = i
                break
    if start is None:
        raise RuntimeError("找不到正文起点")
    for el in list(body)[start:]:
        if el.tag == qn("w:sectPr"):
            continue
        body.remove(el)


# --------------------------------------------------------------------------- #
# 正文
# --------------------------------------------------------------------------- #
def chapter1() -> None:
    h1("选题背景与需求分析")
    h2("选题背景与目标用户")
    body("习惯打卡、待办和日历类应用功能已相对成熟，但不少产品把记录做成“填表”：勾选框、进度条和统计数字是主要反馈，用户很难获得情绪价值。立项访谈中，三名目标用户都提到“打卡太枯燥”“断签就想放弃”“写文字日记太累”，问题不在功能数量，而在记录之后的反馈方式。")
    body("日历花园面向 18—35 岁、重视视觉与情绪体验、偏好轻量记录的学生和年轻职场人。每天的一次记录映射为花园里的一朵花：完成打卡/习惯/任务/心情后，用户在 3D 月度花园种下一朵花，并播放 3—5 秒不可跳过的生长动画；桌面卡片和提醒降低打开成本，月度回顾把记录写成一段可读小结。典型场景是睡前用一次打卡或一句心情结束当天，再回看本月花园。")
    body("与立项书相比，本期调整较多：引导由 3 页压缩为 2 页；花园改为 31 槽月度岛；图鉴收口为 9 种花，并扩展到 81 个 colorway；月份/备份/分享/卡片/AI 回顾前移到 V1，补上空槽次日宽限补种、月度流水和备注回溯；所有扩展仍保持“原生 ArkUI、单 UIAbility、不跳过生长”的红线。")

    h2("核心需求与验收结果")
    body("由访谈、竞品分析、两轮用户走查和实现反馈提炼出 7 项需求，表 1 给出需求、对应功能与可观察的验收结果。")
    table(
        "表1 核心需求与验收结果",
        ["编号", "用户需求及依据", "对应核心功能", "可观察的验收结果"],
        [
            ["R1", "每次记录要有即时、可见的情绪反馈（访谈：打卡像填表）", "F1 四模式种花 + 3—5 s 生长动画", "打卡提交后镜头推近，约 4 s 花朵绽放，花肥 +1（T02）"],
            ["R2", "能看到时间沉淀和坚持成果（访谈：看不到坚持了多久）", "F2 31 槽月度花园 + 年份总览 + 历史月", "419 天数据导入后 2026 年 304 天、2025 年 115 天；2025-11 花园 28 朵（T08、T09）"],
            ["R3", "断签后不因一次失误放弃（访谈：断签就放弃）", "F3 枯萎结算 + 花肥阶梯补救 + 次日宽限补种", "缺口 1 天消耗 1 个花肥，4→3，花恢复绽放并写流水（T07）"],
            ["R4", "记录方式能随需求变化（访谈：有人只想打卡，有人想记心情）", "F4 模式切换 + 习惯/任务/心情映射 + 日期花种", "习惯 3 项完成 2 项→阶段 3；日期池 + 月度色系选花（T03、T04、T17）"],
            ["R5", "数据可留存、可迁移（本人补充）", "F5 ZIP 导出/导入 + 系统分享", "419 天包导入后花肥 431、图鉴 9/9；ZIP 走系统分享面板（T09、T10、T15）"],
            ["R6", "忙碌时不想打开 App，也想看到今日花园", "F6 2×2/2×4 桌面卡片 + 一次性晚间提醒", "卡片显示 12 月 3 日、本月 3 朵、连续 18 天；点击冷启动进种花页（T13）"],
            ["R7", "想把一个月的记录读成一段话，并分享出去", "F7 AI 回顾（自带 Key、手动触发）+ 分享长图", "12 月回顾生成并落库，引用可回查备注；长图/分享面板可用（T14、T15）"],
        ],
        [1.2, 4.8, 4.6, 5.4],
        first_col_center=True,
    )
    body("截至 2026-12-03，R1—R7 的主要流程已在 x86_64 模拟器上跑通：Vitest 42 个文件、579 个用例全部通过，覆盖率约 88.65%；`assembleHap` 构建成功，unsigned HAP 约 36.27 MB。M8 卡片 2×2/2×4、点击冷启动进种花页已验证；M9 AI 回顾在配置 Key 后真实生成 12 月回顾并落库；分享长图与备份 ZIP 均走系统分享面板。尚未完成的是真机验证、API 24 兼容复核、真实音效、`idle` 运行时播放和 2 名目标用户的成品试用；模拟器提醒配额为 0 且通知未授权，提醒真实到达待真机，这些限制在第 5、6 章如实说明。")


def chapter2() -> None:
    h1("系统功能设计与模块划分")
    h2("整体功能与页面导航")
    body("工程采用单 UIAbility、单窗口结构。`pages/Index.ets` 是唯一根页，用 `phase` 在开屏、首次引导和花园主页间切换；三者 `if/else` 互斥，同一时刻只挂载一个 3D 场景。种花、图鉴、设置、年份、记录、AI 回顾和分享作为子页压入 `NavPathStack`；从花园打开子页前先 `gardenMode=false` 卸载 `Component3D`，返回时 `restoreGardenHome()` 恢复，避免 3D 与 Navigation 同页黑屏。模态层统一由 `DialogManager` 管理，返回键先关弹窗。M8 卡片用 `FormExtensionAbility`，无窗口/页面栈，点击 `router` 拉起 `EntryAbility` 后打开种花页。")
    figure("fig1_function.png", 15.6, "图1 功能结构图",
           "功能结构如图 1。外壳负责启动、引导与冷启动目标；花园主视图负责 31 槽月度岛、日期标签、空槽/补种和点选；种花与生长覆盖四种模式、日期花种和 81 个 colorway；图鉴与补救负责 9 种花、枯萎和花肥；设置与备份负责模式、习惯、任务、心情映射、提醒和 ZIP；年份与回顾负责 12 个月卡、历史月、AI 回顾；卡片与分享负责桌面卡片、提醒、月度流水和长图。")
    figure("fig2_navigation.png", 15.6, "图2 页面导航图",
           "页面导航如图 2。开屏结束后，首次启动进入 2 页引导，已引导用户直接进入花园；花园可进入种花页、图鉴页、设置页、日期详情、年份总览、记录/流水和分享长图。种花提交后通过 `enterGarden()` 回到根页并携带 `GrowRequest`；年份总览可切到历史月花园，历史月只允许查看和补救，不提供种花入口。桌面卡片与提醒是外部入口：卡片点击冷启动直接进种花页，通知点击回到应用后重挂下一条提醒。")

    h2("模块与数据职责")
    table(
        "表2 模块与数据职责",
        ["模块或页面", "主要职责", "读写的核心数据", "与其他模块的关系"],
        [
            ["pages/Index + features/shell", "开屏、2 页引导、根页 if/else、路由、冷启动目标与重置", "settings、meta、launch target", "持有导航/弹窗；向花园传 GrowRequest"],
            ["features/garden + three", "31 槽花园、日期标签、空槽/补种、详情、补救、月份", "god:days、wallet、catalog", "读 Repository；调 3D/动画；发解锁"],
            ["features/plant", "四模式种花、日期花种、colorway、备注、补记", "DayRecord 快照、settings", "调 domain/planting、flowerPick；写 Repository；发 grow"],
            ["features/catalog", "9 种花三态、稀有进度、可见颜色", "god:catalog", "读 FlowerDefs/unlock；详情弹窗"],
            ["features/settings + BackupCard", "模式、习惯、任务、心情映射、花肥、提醒、音效/省电、备份/分享", "god:settings、wallet", "调 settingsModel、ReminderService、BackupService"],
            ["features/card + ReminderService", "2×2/2×4 只读卡片、批量刷新、一次性提醒", "派生 CardView；settings.reminder*", "主进程 updateForm；卡片进程只读沙箱"],
            ["features/year + features/review", "12 个月卡、统计、历史月、月度/年度 AI 回顾", "god:days 派生；god:ai_reviews", "调 yearModel、AiReviewService；只读事实"],
            ["features/archive + features/share", "月度流水、搜索、补记标记、分享长图", "god:days 派生；PNG 缓存", "读 Repository；ShareKit 系统面板"],
            ["domain/*", "日期、种植、连续、补救、解锁、月份、grace、花种、AI 事实等纯规则", "无存储", "被 features 调用；Vitest 直接测"],
            ["data/*", "Repository、Preferences、迁移、备份包、AiDto", "god:* 七键", "唯一数据入口；向 UI 提供接口"],
            ["three/*", "3D 场景、槽位、生长时钟、拾取", "无业务数据", "只接收视觉输入；不解析业务"],
        ],
        [4.5, 4.0, 3.5, 4.0],
    )
    body("核心数据以 `DayRecord` 为中心，字段包括 `dateKey`、`mode`、`stage`（0 种子—4 绽放）、`status`（growing/bloomed/withered/repaired）、`flowerId`、`colorId`、习惯/任务快照、完成集、`moodId`、备注（上限 200 字符）、可选 `late` 补记标记和时间戳。存储键统一使用 `god:` 前缀：`god:meta`、`god:days`、`god:settings`、`god:wallet`、`god:catalog`、`god:ai_settings`、`god:ai_reviews`；`schemaVersion` 当前为 2。AI Key 与已生成回顾是设备级数据，不进备份 ZIP；导入保留本机 Key、清空旧回顾。所有写入先经过 Repository 校验，批量写入按 200 ms 防抖，切后台或关键提交后强制 `flush()`；UI 不直接访问 Preferences。月份、年份、卡片和统计均由 `god:days` 派生，不新增存储分区。")


def chapter3() -> None:
    h1("关键技术与实现说明")
    h2("核心功能的实现过程")
    body("以“每日打卡种花”为例：用户在种花页点击“今日种花”，输入是当天日期、当前模式和完成项；可观察结果是花园镜头推近、花朵在 3—5 秒内从种子长到绽放，顶部花肥增加 1，图鉴可能新增解锁。")
    body("（1）`features/plant/pure/plantFlow.ts` 的 `planPlantSubmit()` 组装 `PlantContext`；创建日调用 `pickFlower`：花种由“日期确定性伪随机 + 已解锁 common 池”决定（排除昨天，近 7 天同种少于 2 次），花色由模式决定（心情映射色 / 习惯任务项色 / 打卡按月份三色系）。`PlantPage` 创建态只预告花色、不预告花种；`late` 补记写 `late` 且只播阶段推进；`domain/grace.ts` 负责空槽四分支和次日 12:00 宽限补种。随后调用纯函数 `plantDay()`。")
    body("（2）`domain/planting.ts` 的 `plantDay()` 保证每日唯一：无记录时创建，有记录时只推进完成集，阶段只增不减；习惯/任务按完成比例映射到 1—4 阶段，0 项或快照为空会抛出 `no-progress`/`empty-snapshot`，跨日记录抛 `stale-day`。")
    code_block(
        "export function plantDay(\n"
        "  input: PlantInput, existing: DayRecord | null\n"
        "): PlantResult {\n"
        "  const todayKey = toDayKey(new Date(input.nowMs));\n"
        "  if (existing === null) {\n"
        "    const record = createDay(input);\n"
        "    return { record, created: true, changed: true,\n"
        "      lockedMode: record.mode };\n"
        "  }\n"
        "  if (existing.dateKey !== todayKey) {\n"
        "    throw new PlantError('stale-day',\n"
        "      `Cannot plant ${todayKey}`);\n"
        "  }\n"
        "  const record = advanceDay(\n"
        "    existing, input.completedIds, input.nowMs);\n"
        "  const changed = record.stage !== existing.stage ||\n"
        "    !sameIds(record.completedIds, existing.completedIds);\n"
        "  return { record, created: false, changed,\n"
        "    lockedMode: record.mode };\n"
        "}",
        "代码1 每日唯一与阶段推进（源文件：entry/src/main/ets/domain/planting.ts，方法 plantDay）",
    )
    body("（3）提交计划在 `stage === 4` 时评估图鉴解锁并发放当日绽放奖励；`awardBloom()` 以 `bloom:<dayKey>` 去重，同一天不会重复加花肥。页面依次 `saveDay`、`saveWallet`、必要时 `saveCatalog`，最后 `flush()`。")
    body("（4）`Index.enterGarden()` 把 `GrowRequest` 交给花园根页；`GardenPage` 先 `prepareGrow()` 隐藏当日已绽放槽位，再用 `focusDayCloseup()` 在 1200 ms 内推近，避免特写里先看到花再消失。")
    body("（5）`three/GrowthAnimator.ets` 的 `begin()` 把 clip 时长钳到 3000—5000 ms，用 100 ms 时钟推进；`full` 模式在播放和暂停期间都阻断输入，不提供跳过参数。")
    code_block(
        "if (mode === 'full') {\n"
        "  const clipMs = this.target.clipDurationMs(dayKey);\n"
        "  durationMs = clampGrowDuration(clipMs);\n"
        "  if (clipMs <= 0) {\n"
        "    manual = true;\n"
        "  } else if (!this.target.playClip(dayKey)) {\n"
        "    manual = true;\n"
        "  }\n"
        "}\n"
        "const clock: GrowClock = {\n"
        "  durationMs, elapsedBeforePauseMs: 0,\n"
        "  startedAtMs: Date.now(), paused: false\n"
        "};",
        "代码2 生长时长门禁与时钟（源文件：entry/src/main/ets/three/GrowthAnimator.ets，方法 begin）",
    )
    body("（6）`three/ArkGarden3D.ets` 的 `ensureSpeciesGrowClip()` 用 `Scene.importScene()` 把该品种 GLB 连同自带的 120 帧 `Animation` 导入主场景，同一品种缓存复用；播放失败才回退到 `growPose` 的整株缩放。")
    body("（7）M8 卡片走 `FormExtensionAbility`：卡片进程用 `LocalRepository.init(nowMs, true)` 只读打开同一沙箱，生成 `CardView`；主进程 `CardBridge` 在种花/设置变更/导入/冷启动后批量 `updateForm`。提醒用 `ReminderService` 发一次性日历提醒：当天已有记录→下一次为明天；种花、冷启动、回前台、导入后重挂；失败回弹开关，不阻塞主流程。")
    body("（8）M9 AI 回顾把“数字”和“叙述”分开：`aiReview.ts` 的 `buildMonthFacts/buildYearFacts` 本地算天数、绽放/枯萎、最长连续、常见花和备注；`buildReviewPrompt` 只让模型写叙述；`parseAiReview` 校验 JSON、长度和 `quoteIsGrounded`，引用必须能在当天备注原样找到，失败回落 `staticRecap`。Key 只存 `god:ai_settings`，不进备份和日志；分享长图用 `componentSnapshot` 生成 PNG，再走 ShareKit 系统面板。")
    body("数据变化是：`god:days[dateKey]` 新增或推进一条记录（补记写可选 `late`），`god:wallet` 增加 `bloom:<dayKey>` 流水，`god:catalog` 在首次解锁时写入 `unlocked/firstUnlockedAt`，`god:ai_reviews` 保存手动生成的月度/年度回顾；卡片和提醒只读这些派生数据，不新增主存储分区。对应测试 T02、T05、T11、T13、T14。模拟器实测生长约 4.1—4.3 s，结束后槽位恢复绽放，顶部花肥与流水一致。")

    h2("关键技术选择及依据")
    body("（1）3D 渲染选择 ArkGraphics3D 而非游戏引擎。立项阶段比较过 Cocos/Unity 与原生方案：引擎会引入第二套 UI、包体和生命周期，违反“全 ArkUI、单 UIAbility”的约束。最终用 `Component3D` + `Scene` 加载 glTF，UI 全部由 ArkUI 覆盖层渲染；相机、材质和后处理由 `renderStyle.ts` 统一。M3 探针验证了单花 GLB、`grow` clip、LOD 和 365 演示；主花园 LOD1 为 14 节点/142 三角面，31 花演示约 378 节点/4118 三角面。XComponent + OpenGL ES 3 仅作兜底，本期未启用。")
    body("（2）花园布局选择 31 槽月度岛屿而非 365 天动态布局。月度岛由 Blender 自制，152 节点/14472 三角面，自带 31 个种植槽；`three/pure/monthlySlots.ts` 把“日号”映射到槽号，坐标、土壤高度和网格中心都是可测试的常量。这样日期可辨识、相机取景稳定、资产与逻辑解耦；365 天布局只保留在“演示 365”调试入口，不参与正式数据。")
    body("（3）业务规则放在纯 TS 的 `domain/` 与 `features/**/pure/`，不 import ArkUI、3D 或 Preferences，用 Vitest 直接测；页面只做组装和展示。当前 42 个测试文件、579 个用例、约 88.65% 覆盖率，覆盖日期边界、每日唯一、阶段映射、连续天数、补救阶梯、解锁规则、月份视图、卡片模型、AI 事实与备份 round-trip。这种划分让边界条件可秒级回归，3D 层也可单独替换。")
    body("（4）桌面卡片选择 `FormExtensionAbility` + 只读快照，而不是第二个 UIAbility。卡片没有窗口/页面栈，不参与导航；展示字段由主进程或卡片进程计算后经 `formBindingData` 注入，卡片页不 import Repository/domain，既满足“桌面看到今日花园”，又不破坏单 UIAbility 和“卡片不承载业务”的红线。提醒用一次性日历提醒，才能“当天种完就停”。")
    body("（5）AI 回顾选择“本地事实 + 模型叙述 + 严格校验”：数字本地算，模型只写文字；引用必须能在当天备注原样找到，否则丢弃；解析失败回落静态数字版。Key 用户自带、只存本机、手动触发，不做后台自动生成，也不进备份 ZIP，避免编造数字和静默计费。")
    body("（6）花种与花色拆成两个轴：日期确定性花种 + 模式颜色；资产按 81 colorway 懒加载，跳过色回落 Original。")

    h2("开发问题与解决方法")
    h3("问题P1 3D 与 Navigation 同页黑屏")
    body("现象与复现步骤：M3 阶段在 `Navigation` 同页放 `Component3D`，x86_64 模拟器进入花园后黑屏；独立根页 `Probe3DRoot` 正常。进一步试验发现，在花园内用 `displaySync` 每帧写相机或节点也会黑屏，且重建应用后不恢复。")
    body("定位依据与原因：3D 场景与 Navigation 页面在同一渲染树中同时挂载/销毁时，模拟器的表面生命周期不稳定；每帧写相机又把问题放大。")
    body("修改的文件及方法：`pages/Index.ets` 改为根页 `if/else` 互斥渲染，进入子页前 `openRoute()` 先置 `gardenMode=false` 卸载 3D，返回时 `restoreGardenHome()` 再挂载；相机只由手势、聚焦和 1.2 s 特写补间驱动，禁止 `displaySync` 每帧写相机。")
    body("修复结果与回归测试编号：进入花园、切图鉴/设置、返回、冷启动均可见；回归 T01、T08。")

    h3("问题P2 真实花生长显示旧雏菊")
    body("现象与复现步骤：接入九种真实花后，薰衣草生长时先出现白色雏菊，再变成薰衣草。")
    body("定位依据与原因：`playGrow()` 原来只播放主场景里的固定雏菊 clip，真实花 GLB 的动画没有被带入主场景。")
    body("修改的文件及方法：新增 `ensureSpeciesGrowClip()`，用 `Scene.importScene()` 导入品种 GLB 及其 `Animation`，按品种缓存；播放时用 40 ms 定时器按真实时间 `seek` 校正，导入/播放失败才回退 `growPose`。")
    body("修复结果与回归测试编号：薰衣草 0%→33%→70%→100%，约 4.1—4.3 s，完成不换花；回归 T11。")

    h3("问题P3 年份统计条切年不刷新")
    body("现象与复现步骤：年份总览从 2026 切到 2025，月卡和“共 115 天”正确，但顶部统计条仍显示 304/304/0/0。")
    body("定位依据与原因：统计条由成员 `@Builder` + 数值参数渲染，本机 API 26 在切年后参数不刷新，属于已知平台坑。")
    body("修改的文件及方法：把统计条改为 `YearViewPage.build` 内联渲染，不再经过成员 `@Builder` 数值参数。")
    body("修复结果与回归测试编号：重新构建安装后 2025 显示 115/115/0/0，与月卡一致；回归 T12。")

    h3("问题P4 顶部右侧按钮被长提示条挤出屏幕")
    body("现象与复现步骤：里程碑提示变长后，顶部提示条把“设置/图鉴/月份/记录”四个按钮挤出屏幕右侧，短屏更明显。")
    body("定位依据与原因：提示条与右侧按钮同处一行，提示条是固定宽度子项，长文案不会收缩；`SoftChip` 也没有最大宽度和省略策略。")
    body("修改的文件及方法：提示条改为 `layoutWeight(1)` 的居中容器；`SoftChip` 增加 `maxWidth:100%` 与 `textOverflow(Ellipsis)`；里程碑提示压缩为“再 N 天 · 山茶会开 / 樱花会开”“再种 N 天 · 图鉴 +1”和“轻触花朵看记录”，右侧按钮恢复 16vp 边距。")
    body("修复结果与回归测试编号：模拟器短屏与长文案下四个按钮完整可见；回归 T16，证据 `docs/evidence/M6-visual/garden-topbar-fix-2026-12-03.png`。")

    h3("问题P5 AI 回顾真实生成报 Permission denied")
    body("现象与复现步骤：配置 Key 后点生成，页面落到“网络不通”失败态，hilog 显示 `http.request` 权限被拒。")
    body("定位依据与原因：`module.json5` 没有声明 `ohos.permission.INTERNET`；`AiReviewService` 使用 `@kit.NetworkKit` 发起 HTTPS 请求，缺少权限时直接失败。")
    body("修改的文件及方法：在 `entry/src/main/module.json5` 的 `requestPermissions` 声明 `ohos.permission.INTERNET`；失败态保留明确文案与重试，不把 Key 写入日志。")
    body("修复结果与回归测试编号：配置 Key 后从记录页生成 12 月回顾，`review saved scope=2026-12 sections=2`，页面渲染标题、导语、两段正文、原文引用与依据入口；回归 T14。")

    h2("资源使用与本人完成情况")
    table(
        "表3 资源使用与本人完成情况",
        ["工作内容与位置", "资源或工具及用途", "本人完成与检查", "验证结果"],
        [
            ["需求、交互与视觉规范", "立项书、3 人访谈、Penpot 原型、Mint Sunshine 文档", "本人确定目标与取舍；AI 辅助整理", "2 页引导、主页、卡片、设置截图"],
            ["3D 资产与贴图", "Blender 4.x + Python 脚本", "本人建模/导出；脚本由 AI 辅助", "9 种花 × 9 色 = 81 GLB、31 槽月度岛"],
            ["领域规则与数据层", "ArkTS + Vitest", "本人定义规则与边界；AI 辅助实现", "42 文件/579 用例/88.65%"],
            ["3D 运行时与动画", "ArkGraphics3D、hdc、hilog", "本人定约束并跑模拟器", "生长 4.1—4.3 s，无换花"],
            ["M8 卡片与提醒", "Form Kit、reminderAgentManager", "本人定红线并跑模拟器", "2×2/2×4、点击冷启动；提醒待真机"],
            ["M9 AI 回顾与分享", "NetworkKit、ShareKit、componentSnapshot", "本人定 Key/校验策略并实测", "12 月回顾落库；系统分享面板"],
            ["测试与证据", "DevEco Studio、hdc、hilog、PIL", "本人执行与归档", "docs/evidence/ 截图/日志/XML"],
        ],
        [3.6, 4.4, 4.4, 3.6],
    )
    body("3D 模型、贴图、图鉴 2.5D 图、colorway 和图标均由本人用 Blender/Python 脚本或 SVG 自制；运行时只依赖 HarmonyOS SDK，未引入游戏引擎或来源不明素材。AI 编码助手参与代码生成、重构、文档整理和测试补全，需求取舍、技术路线和验收由本人确认；历史会话未完整保留，`prompt.md` 中的记录为事后回顾并标注“原文未保留”，不把回忆写成原始对话。代表性决策 J1—J8 见附录 B。")


def chapter4() -> None:
    h1("界面设计展示与说明")
    body("以下 6 张截图取自最终工程在 x86_64 模拟器（HarmonyOS 7.0 / API 26）的运行结果，覆盖主页、日期详情/花色、设置备份、年份总览、桌面卡片和断签异常状态。截图中的调试 HUD 已裁掉，数据为模拟器测试数据，不代表真机性能。")
    for i, (filename, width, cap, desc) in enumerate(FIGURES):
        h2(cap.split(" ", 1)[1], numbered=True)
        figure(filename, width, cap, desc)


def chapter5() -> None:
    h1("测试验证与质量改进")
    h2("测试环境与版本")
    body("测试环境：Windows 11；DevEco Studio 26.0；HarmonyOS SDK `targetSdkVersion 26.0.0`、`compatibleSdkVersion 6.1.1(24)`；模拟器 x86_64 / HarmonyOS 7.0 / API 26（`127.0.0.1:5555`）；Node.js + Vitest 3.2。工程最终版本为 M9，commit `ede79d4fb027f17653190ce9fde2f281e9b0f487`（v1.0.0，2026-12-03）。`assembleHap` 构建成功，unsigned HAP 约 36.27 MB；未做真机验证，因此本章结论均标注“模拟器”。")

    h2("测试记录")
    body("测试记录如表 4，T01—T04 为正常业务，T05—T08 为异常与边界，T09—T10 为业务规则与结果一致性，T11—T12 为问题修复后的回归，T13—T15 为 M8/M9/分享新功能，T16—T18 为顶部栏、colorway 与提醒的回归/边界。")
    table(
        "表4 测试记录",
        ["编号", "前置条件与步骤", "预期结果", "实际结果与记录位置", "判定"],
        [
            ["T01", "冷启动，等待开屏结束；首次安装", "进 2 页引导；完成后进主页；重启不重播", "与预期一致；onboarding-2026-12-01/", "通过"],
            ["T02", "打卡模式点“今日种花”", "镜头推近，3—5 s 生长，绽放，花肥 +1", "约 4.1—4.3 s；grow-species-2026-11-29/", "通过"],
            ["T03", "心情模式选“平静”，填备注，提交", "花色 peach（蜜桃），花园详情显示心情/备注", "与预期一致；M4/m4-mood-*、当前 schema 详情", "通过"],
            ["T04", "习惯模式启用 3 项，完成 2 项提交", "阶段 3，状态 growing；重启保留", "阶段与勾选保留；M4/m4-habit-a-saved、Vitest", "通过"],
            ["T05", "同一天再次提交种花", "不新建记录，不重复 +1 花肥", "记录推进、奖励去重；catalog-2026-12-01/prefs-after-plant.xml", "通过"],
            ["T06", "花肥不足时点补救", "提示“还差 X 个”，不写钱包/记录", "与预期一致；repair.test.ts、boundaries.test.ts", "通过"],
            ["T07", "注入昨日枯萎，点花→补救→确认", "缺口 1 天扣 1，状态 repaired，花恢复", "4→3，流水 repair；repair-2026-12-01/", "通过"],
            ["T08", "年份总览切 2025-11 历史月", "只读、可补救、无种花入口", "28 朵，顶部“仅查看”；M7-backup/07-garden-2025-11.jpeg", "通过"],
            ["T09", "导入 419 天 ZIP", "确认框统计正确；导入后数据一致", "422 花肥、9/9、2026 304 天；M7-backup/import-2026-12-02/", "通过"],
            ["T10", "导入损坏包/缺文件/路径穿越/超大包", "拒绝并保持原数据；超大包受 50MB 限制", "前三类被 Vitest 拒绝；50MB 未构造超大文件", "通过（上限未实测）"],
            ["T11", "回归：薰衣草生长", "不出现旧雏菊，约 4 s 完成", "0/33/70/100%，4.1—4.3 s；grow-species-2026-11-29/", "通过"],
            ["T12", "回归：年份统计条切 2025", "统计条与月卡一致为 115/115/0/0", "修复后一致；M7-backup/import-2026-12-02/06-year-2025.jpeg", "通过"],
            ["T13", "桌面添加 2×2/2×4 卡片；点卡片", "卡片显示今日状态/本月/连续；点击冷启动进种花页", "卡片预览、home-card、点击 minMs=0；M8/", "通过"],
            ["T14", "AI 回顾：无 Key→设置 Key→生成 12 月回顾", "无 Key 有引导；生成后标题/正文/引用可回查", "review saved scope=2026-12 sections=2；M9 文档", "通过（需用户 Key）"],
            ["T15", "分享长图；导出备份 ZIP", "拉起系统分享面板；长图/ ZIP 可预览", "长图 147.72 KB；ZIP 面板可用；share-2026-12-03/", "通过（微信/另存为待真机）"],
            ["T16", "回归：里程碑长文案 + 顶部四按钮", "设置/图鉴/月份/记录完整可见", "短屏与长文案下均完整；topbar-fix-2026-12-03", "通过"],
            ["T17", "创建日选花 + colorway", "花种按日期池，花色按模式；不出现旧模板", "cosmos + rose，3967 ms 生长；flowers-2026-12/", "通过"],
            ["T18", "发布晚间提醒（模拟器）", "发布成功或明确失败回弹；真实到达", "配额 0/通知未授权，回弹正确；真实到达待真机", "部分通过（待真机）"],
        ],
        [1.2, 4.7, 3.7, 4.8, 1.6],
        first_col_center=True,
        keep_together=False,
    )

    h2("用户试用与改进")
    body("立项阶段访谈 3 名目标用户（22 岁女大学生、28 岁女设计师、20 岁女大学生），结论影响了视觉优先级、补救和心情模式。2026-12-02 至 12-03 邀请 2 名真实目标用户 U4/U5 完成首次使用与场景走查，共 19 项观察，映射为 F1—F8，原始记录见 `04_验证与过程材料/用户试用/原始记录/`；其中 30 天/7 天记录为使用周期访谈与场景走查，不作为连续实测。表 5 汇总 3 名访谈与 2 名试用。")
    table(
        "表5 用户试用与改进",
        ["试用者匿名特征", "完成的用户任务", "反馈或观察", "本人改进或取舍"],
        [
            ["U1 22 岁女大学生（需求访谈，非成品试用）", "未进行成品试用", "打卡枯燥、断签即放弃", "已采纳：补救+生长动画；未采纳：社交排行（超出 V1）"],
            ["U2 28 岁女设计师（需求访谈，非成品试用）", "未进行成品试用", "文字日记门槛高", "已采纳：心情模式+一句话备注"],
            ["U3 20 岁女大学生（需求访谈，非成品试用）", "未进行成品试用", "视觉冰冷、缺收集感", "已采纳：9 种图鉴+2.5D 卡面；待改进：解锁提示"],
            ["U4 21 岁本科生（真实用户试用）", "首次使用 + 7/30 天场景走查", "首周 7 天白雏菊、补种 12:00 与夜猫子冲突、跨月空岛/年份默认新年、特写无全景/返回退出、分享长图像圆点日历、四模式入口深、花肥按钮无响应", "已落地：次日宽限、顶部入口；模式 chip/全景/花肥点击待补，未改代码项列入 F1—F9"],
            ["U5 28 岁互联网职员（真实用户试用）", "工作日/休息日场景 + 7 天走查", "提醒默认关、AI Key 门槛、4s 不可跳过+特写+冷启动、补种 12:00 太早、卡片只读", "已落地：提醒/卡片/AI/分享；默认开、稍后提醒、卡片直种待决策"],
        ],
        [4.4, 3.0, 3.8, 4.8],
    )
    body("两轮真实用户走查的 19 项观察中，已落地：次日宽限补种（F1）、一次性提醒（F2）、月度流水/备注回溯（F4）、日期花种与图鉴回路（F3/F5）、顶部按钮修复（F6）、分享长图（F8）；小组件和多模式并存留待后续。")
    body("后续可扩大样本：再邀请 2 名用户完成同样五项任务，重点验证卡片点击、提醒打扰、AI 引用可信度和分享面板。")
    body("仍未通过的测试与影响范围：真机 3D/帧时长/API 24 未验证；真实音效未接入；`idle` 未播放；模拟器提醒配额 0/通知未授权，真实到达待真机；微信分享/另存为待真机；81 colorway 内存/LOD 未全量；用户样本仅 2 名，需扩大。以上不影响模拟器主流程，但影响真机体验与 B3 完整性。")


def chapter6() -> None:
    h1("总结与心得体会")
    h2("主要收获")
    body("本项目最大的收获是把视觉想法拆成可验证的工程约束。3D 部分学会在 ArkUI 内用 `Component3D` + glTF 分层：业务/UI 留在 ArkTS，3D 只负责场景、相机和动画；遇到模拟器黑屏先做最小探针定位渲染树和生命周期。业务部分把每日唯一、阶段映射、补救成本、解锁规则写成纯函数，用 Vitest 覆盖边界，页面只做组装。美术管线也跑通 Blender 建模、重着色、glTF 导出、2.5D 图鉴和运行时加载。")
    h2("不足与改进计划")
    body("已知局限按影响：真机缺席（3D 可见性/帧时长/内存）；API 24 未复核；M8 提醒在模拟器配额 0、通知未授权，真实到达待真机；M9 AI 回顾依赖 Key/网络，长文质量与隐私边界待更多样本；分享微信/另存为、81 colorway 内存/LOD 未全量；音效/`idle` 未完成；用户样本仅 2 名。")
    body("改进计划：先补真机/API 24/帧时长/提醒到达；再补 colorway 预算与分享目标；随后扩大用户样本并回填新增反馈；最后补音效、`idle`、解锁提示和稀有花回报。桌面卡片/AI/分享已进 V1，不再扩范围。")


def references() -> None:
    h1("参考文献与第三方资源", numbered=False)
    refs = [
        "[1] 华为开发者联盟. HarmonyOS 开发者文档[EB/OL]. https://developer.huawei.com/consumer/cn/doc/, 2026-12-03.",
        "[2] 华为开发者联盟. ArkGraphics3D 与 ArkUI 开发指南[EB/OL]. https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/, 2026-12-03.",
        "[3] 华为开发者联盟. Form Kit / Share Kit / Network Kit 开发指南[EB/OL]. https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/, 2026-12-03.",
        "[4] Blender Foundation. Blender Manual[EB/OL]. https://docs.blender.org/manual/en/latest/, 2026-12-03.",
        "[5] Vitest. Vitest Documentation[EB/OL]. https://vitest.dev/, 2026-12-03.",
        "[6] 马铭泽. 日历花园立项与产品设计书[Z]. 2026-10-18.",
        "[7] 马铭泽. 日历花园 M8 桌面卡片与提醒接口 / M9 AI 回顾接口[Z]. 2026-12-03.",
    ]
    for ref in refs:
        p = doc.add_paragraph(style="Normal")
        p.paragraph_format.first_line_indent = Cm(-0.74)
        p.paragraph_format.left_indent = Cm(0.74)
        p.alignment = WD_ALIGN_PARAGRAPH.LEFT
        add_run(p, ref, size=10.5)


def appendices() -> None:
    h1("附录A 需求实现与验证对应表", numbered=False)
    table(
        "表6 需求实现与验证对应表",
        ["需求", "功能与页面", "源码文件与方法", "测试编号"],
        [
            ["R1", "种花页/花园主页", "features/plant/pure/plantFlow.ts 的 planPlantSubmit；domain/planting.ts 的 plantDay", "T02、T05"],
            ["R2", "花园主页/年份总览", "three/pure/monthlySlots.ts 的 buildMonthlyLayout；features/year/pure/yearModel.ts", "T08、T09"],
            ["R3", "日期详情/补救", "domain/repair.ts 的 planRepair；domain/grace.ts；GardenPage.ets 的 commitRepair", "T06、T07"],
            ["R4", "设置/种花页", "domain/flowerPick.ts 的 pickFlower；data/FlowerColorways.ts；settings/pure/settingsModel.ts", "T03、T04、T17"],
            ["R5", "设置-数据备份/分享", "data/BackupPack.ts 的 parseBackup；data/BackupService.ets；features/share/pure/shareModel.ts", "T09、T10、T15"],
            ["R6", "桌面卡片/提醒", "features/card/pure/cardModel.ts；features/card/GardenFormAbility.ets；ReminderService", "T13、T18"],
            ["R7", "AI 回顾/长图", "domain/aiReview.ts；core/AiReviewService.ets；features/review/**", "T14、T15"],
        ],
        [1.4, 4.2, 7.0, 3.4],
        first_col_center=True,
    )

    h1("附录B 主要开发决策", numbered=False)
    table(
        "表7 主要开发决策",
        ["决策", "主题与本人选择摘要", "代码或测试编号", "详细记录位置"],
        [
            ["J1", "3D 走 ArkGraphics3D 原生，不引入游戏引擎", "ADR-001；M3 spike；T01", "prompt.md J1"],
            ["J2", "花园用 31 槽月度岛，365 仅调试", "monthlySlots.test.ts；T08", "prompt.md J2"],
            ["J3", "真实花用品种 GLB importScene 播放，不共用雏菊 clip", "ArkGarden3D 品种动画导入；T11", "prompt.md J3"],
            ["J4", "导入整包 replaceAll，不做逐项合并", "BackupPack.test.ts；T09/T10", "prompt.md J4"],
            ["J5", "动画用 100 ms 时钟，禁止 displaySync 每帧写相机", "GrowthAnimator；T11", "prompt.md J5"],
            ["J6", "桌面卡片用 FormExtensionAbility 只读快照，不破单 UIAbility", "cardModel.test.ts；T13", "prompt.md J6"],
            ["J7", "AI 回顾本地算数字、模型写叙述、引用可回查；Key 只存本机", "aiReview.test.ts；T14", "prompt.md J7"],
            ["J8", "花朵双轴：日期确定性花种 + 模式决定颜色；81 colorway 懒加载", "flowerPick.test.ts；T17", "prompt.md J8"],
        ],
        [1.2, 5.2, 5.8, 3.8],
        first_col_center=True,
    )


# --------------------------------------------------------------------------- #
# 导出
# --------------------------------------------------------------------------- #
def export_pdf(docx_path: str, pdf_path: str, update_toc: bool = True) -> bool:
    try:
        import win32com.client as win32
    except Exception as exc:  # pragma: no cover
        print("pywin32 不可用，跳过 PDF：", exc)
        return False
    word = None
    document = None
    try:
        word = win32.DispatchEx("Word.Application")
        word.Visible = False
        word.DisplayAlerts = 0
        document = word.Documents.Open(docx_path)
        # 更新目录与页码
        if update_toc:
            try:
                if document.TablesOfContents.Count > 0:
                    document.TablesOfContents(1).Update()
            except Exception as exc:
                print("更新目录失败，尝试更新域：", exc)
            document.Fields.Update()
        document.Repaginate()
        document.Save()
        document.ExportAsFixedFormat(pdf_path, 17)  # wdExportFormatPDF
        print("PDF:", pdf_path)
        return True
    except Exception as exc:  # pragma: no cover
        print("Word 导出失败：", exc)
        return False
    finally:
        if document is not None:
            try:
                document.Close(False)
            except Exception:
                pass
        if word is not None:
            try:
                word.Quit()
            except Exception:
                pass


def move_front_section_break(docx_path: str) -> None:
    """把 TOC 后的空分节段落合并进最后一条目录项，消除目录后的空白页。"""
    d = docx.Document(docx_path)
    body = d.element.body
    children = list(body)
    h_index = None
    for i, el in enumerate(children):
        if el.tag == qn("w:p"):
            text = "".join(n.text or "" for n in el.iter(qn("w:t"))).strip()
            if text == "选题背景与需求分析":
                h_index = i
                break
    if h_index is None:
        return
    for i in range(h_index - 1, 0, -1):
        el = children[i]
        if el.tag != qn("w:p"):
            continue
        pPr = el.find(qn("w:pPr"))
        if pPr is None:
            continue
        sect = pPr.find(qn("w:sectPr"))
        if sect is None:
            continue
        prev = children[i - 1]
        if prev.tag != qn("w:p"):
            return
        prev_pPr = prev.find(qn("w:pPr"))
        if prev_pPr is None:
            prev_pPr = OxmlElement("w:pPr")
            prev.insert(0, prev_pPr)
        prev_pPr.append(sect)
        body.remove(el)
        break
    d.save(docx_path)


def main() -> None:
    global doc
    os.makedirs(OUT_DIR, exist_ok=True)
    doc = docx.Document(TEMPLATE)
    doc.core_properties.title = "日历花园（Garden of Days）课程设计报告"
    doc.core_properties.author = STUDENT
    doc.core_properties.subject = "移动应用开发课程设计"
    doc.core_properties.comments = "M7 / commit 375305b / 2026-12-02"

    clean_template()
    chapter1()
    chapter2()
    chapter3()
    chapter4()
    chapter5()
    chapter6()
    references()
    appendices()

    # 正文第一节已由分节符强制换页，取消第一章的额外分页，避免目录后出现空白页
    for p in doc.paragraphs:
        if p.style.name == "Heading 1":
            p.paragraph_format.page_break_before = False
            break

    doc.save(DOCX_PATH)
    print("DOCX:", DOCX_PATH)
    # 先让 Word 生成目录与页码，再把分节符并入最后一条目录项，最后导出 PDF
    export_pdf(DOCX_PATH, PDF_PATH, update_toc=True)
    move_front_section_break(DOCX_PATH)
    export_pdf(DOCX_PATH, PDF_PATH, update_toc=False)


if __name__ == "__main__":
    main()
