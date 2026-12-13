# -*- coding: utf-8 -*-
"""生成课程设计报告插图：功能结构图、页面导航图。

运行：python tools/report/make_diagrams.py
输出：tools/report/assets/fig1_function.png、fig2_navigation.png
"""
from __future__ import annotations

import os

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch, FancyArrowPatch

plt.rcParams["font.sans-serif"] = ["Microsoft YaHei", "SimHei"]
plt.rcParams["axes.unicode_minus"] = False

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "assets")
os.makedirs(OUT, exist_ok=True)

MINT = "#6E9B7E"
DARK = "#23543F"
PAPER = "#FBF8EE"
MINT_LIGHT = "#E7F1EA"
GOLD = "#E9C77B"


def box(ax, x, y, w, h, title, body="", fc=PAPER, ec=MINT, tc=DARK, fs=10.5, bold=True):
    patch = FancyBboxPatch(
        (x - w / 2, y - h / 2), w, h,
        boxstyle="round,pad=0.012,rounding_size=0.08",
        linewidth=1.2, edgecolor=ec, facecolor=fc, zorder=2,
    )
    ax.add_patch(patch)
    if body:
        ax.text(x, y + h * 0.20, title, ha="center", va="center",
                fontsize=fs, color=tc, fontweight="bold" if bold else "normal", zorder=3)
        ax.text(x, y - h * 0.19, body, ha="center", va="center",
                fontsize=fs - 2.0, color=tc, linespacing=1.45, zorder=3)
    else:
        ax.text(x, y, title, ha="center", va="center",
                fontsize=fs, color=tc, fontweight="bold" if bold else "normal", zorder=3)


def arrow(ax, p1, p2, dashed=False, color=MINT):
    ax.add_patch(FancyArrowPatch(
        p1, p2, arrowstyle="-|>", mutation_scale=11,
        linewidth=1.2, color=color, zorder=1,
        linestyle=(0, (4, 3)) if dashed else "solid",
        shrinkA=2, shrinkB=2,
    ))


def fig_function():
    fig, ax = plt.subplots(figsize=(8.8, 6.6), dpi=240)
    ax.set_xlim(0, 10)
    ax.set_ylim(0, 7)
    ax.axis("off")

    box(ax, 5.0, 6.25, 3.6, 1.0, "日历花园", "Garden of Days", fc=MINT, ec=MINT, tc="white", fs=13)

    rows = [
        ("外壳与启动", "开屏 · 2 页引导 · 冷启动目标"),
        ("花园主视图", "31 槽 · 日期标签 · 空槽/补种/切月"),
        ("种花与生长", "四模式 · 日期花种 · 81 colorway · 3–5 s"),
        ("图鉴与补救", "9 种花三态 · 枯萎 · 花肥阶梯"),
        ("设置 / 备份 / 分享", "模式/习惯/心情/提醒 · ZIP/长图 · 2×2/2×4"),
        ("年份 / AI 回顾 / 记录", "12 月卡 · 历史月 · 月度/年度回顾 · 流水"),
    ]
    positions = [(2.6, 4.85), (7.4, 4.85), (2.6, 3.35), (7.4, 3.35), (2.6, 1.85), (7.4, 1.85)]
    for (title, body), (x, y) in zip(rows, positions):
        box(ax, x, y, 4.3, 1.05, title, body, fs=11)
        arrow(ax, (x, 5.55 if y > 5 else (4.0 if y > 2.5 else 2.5)), (x, y + 0.58))

    # 顶部总线
    ax.plot([5.0, 5.0], [5.75, 5.55], color=MINT, linewidth=1.2, zorder=1)
    ax.plot([2.6, 7.4], [5.55, 5.55], color=MINT, linewidth=1.2, zorder=1)
    ax.plot([2.6, 2.6], [5.55, 4.0], color=MINT, linewidth=1.2, zorder=1)
    ax.plot([7.4, 7.4], [5.55, 4.0], color=MINT, linewidth=1.2, zorder=1)
    ax.plot([2.6, 2.6], [4.0, 2.5], color=MINT, linewidth=1.2, zorder=1)
    ax.plot([7.4, 7.4], [4.0, 2.5], color=MINT, linewidth=1.2, zorder=1)

    ax.text(5.0, 6.95, "功能结构", ha="center", va="center",
            fontsize=13, color=DARK, fontweight="bold")
    fig.tight_layout(pad=0.2)
    path = os.path.join(OUT, "fig1_function.png")
    fig.savefig(path, bbox_inches="tight", facecolor="white")
    plt.close(fig)
    return path
    fig.tight_layout(pad=0.2)
    path = os.path.join(OUT, "fig1_function.png")
    fig.savefig(path, bbox_inches="tight", facecolor="white")
    plt.close(fig)
    return path


def fig_navigation():
    fig, ax = plt.subplots(figsize=(12.6, 7.2), dpi=220)
    ax.set_xlim(0, 16)
    ax.set_ylim(1.2, 9)
    ax.axis("off")

    box(ax, 1.6, 7.6, 2.4, 0.9, "开屏", "", fc=MINT_LIGHT)
    box(ax, 4.9, 7.6, 2.5, 0.9, "首次引导", "2 页 Swiper")
    box(ax, 9.4, 7.6, 3.1, 1.1, "花园主页", "根页 if/else 互斥渲染\nComponent3D", fc=MINT, ec=MINT, tc="white")
    box(ax, 14.0, 7.6, 3.0, 0.9, "年份总览", "12 个月卡 + 统计")

    arrow(ax, (2.8, 7.6), (3.65, 7.6))
    arrow(ax, (6.15, 7.6), (7.85, 7.6))
    arrow(ax, (10.95, 7.6), (12.5, 7.6))

    children = [
        ("种花页", "四模式 · 备注", 1.6),
        ("图鉴页", "9 种花 / 详情", 4.5),
        ("设置页", "模式 / 花肥 / 备份", 7.4),
        ("日期详情", "当日记录 / 补救", 10.3),
    ]
    for title, body, x in children:
        box(ax, x, 5.15, 2.45, 1.0, title, body)

    ax.plot([9.4, 9.4], [7.05, 6.35], color=MINT, linewidth=1.2, zorder=1)
    ax.plot([1.6, 10.3], [6.35, 6.35], color=MINT, linewidth=1.2, zorder=1)
    for _, _, x in children:
        arrow(ax, (x, 6.35), (x, 5.65))

    box(ax, 1.6, 3.25, 2.45, 0.95, "生长动画", "3–5 s · 不可跳过", fc="#FFF4DA", ec=GOLD)
    box(ax, 7.4, 3.25, 2.45, 0.95, "数据备份", "ZIP 导出 / 导入", fc="#FFF4DA", ec=GOLD)
    box(ax, 10.3, 3.25, 2.45, 0.95, "补救确认", "花肥阶梯扣减", fc="#FFF4DA", ec=GOLD)
    box(ax, 13.7, 5.15, 2.55, 0.95, "历史月花园", "只读 · 可补救", fc="#FFF4DA", ec=GOLD)

    arrow(ax, (1.6, 4.65), (1.6, 3.73))
    arrow(ax, (7.4, 4.65), (7.4, 3.73))
    arrow(ax, (10.3, 4.65), (10.3, 3.73))
    arrow(ax, (14.0, 7.15), (14.0, 5.63))

    # 生长完成回到花园
    ax.plot([0.35, 0.35], [3.25, 8.35], color=MINT, linewidth=1.0, linestyle=(0, (4, 3)), zorder=1)
    ax.plot([0.35, 7.85], [8.35, 8.35], color=MINT, linewidth=1.0, linestyle=(0, (4, 3)), zorder=1)
    arrow(ax, (7.85, 8.35), (7.85, 8.16), dashed=True)

    ax.text(0.55, 8.44, "生长结束回到花园", fontsize=8.2, color=DARK, va="bottom")
    ax.text(8.0, 1.5, "实线：Navigation 入栈 / replaceToRoot    虚线：完成后回到根页", ha="center", fontsize=8.2, color="#5A6B5F")
    ax.text(8.0, 1.03, "另有：记录/回顾、分享长图；桌面卡片/提醒为外部入口，卡片点击直达种花页。", ha="center", fontsize=8.2, color="#5A6B5F")
    ax.text(8.0, 8.7, "页面导航", ha="center", fontsize=12, color=DARK, fontweight="bold")
    fig.tight_layout(pad=0.2)
    path = os.path.join(OUT, "fig2_navigation.png")
    fig.savefig(path, bbox_inches="tight", facecolor="white")
    plt.close(fig)
    return path


if __name__ == "__main__":
    print(fig_function())
    print(fig_navigation())
