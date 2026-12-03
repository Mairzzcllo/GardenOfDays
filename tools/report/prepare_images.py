# -*- coding: utf-8 -*-
"""把报告用截图裁切、缩放后放到 tools/report/assets。

运行：python tools/report/prepare_images.py
"""
from __future__ import annotations

import os

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(HERE, "assets")
os.makedirs(OUT, exist_ok=True)

# (源文件, 输出名, 裁切框或 None, 最长边)
JOBS = [
    ("docs/evidence/M7-backup/import-2026-12-02/04-home-after-import.jpeg", "shot_home.jpg", None, 900),
    ("docs/evidence/M6-visual/soft3d-botanical-2026-11-30/plant.jpeg", "shot_plant.jpg", None, 900),
    ("docs/evidence/M6-visual/catalog-2p5d/catalog-unlocked-2026-11-29.jpeg", "shot_catalog.jpg", None, 900),
    ("docs/evidence/M7-backup/05-settings-backup.jpeg", "shot_settings.jpg", None, 900),
    ("docs/evidence/M7-backup/import-2026-12-02/05-year-2026.jpeg", "shot_year.jpg", None, 900),
    # 去掉调试 HUD（顶部统计）与底部调试按钮，只留日期详情弹窗
    ("docs/evidence/repair-2026-12-01/02-detail-withered.jpeg", "shot_repair.jpg", (0, 480, 1280, 2200), 900),
]


def main() -> None:
    for rel, name, crop, max_side in JOBS:
        src = os.path.join(ROOT, rel)
        im = Image.open(src).convert("RGB")
        if crop is not None:
            im = im.crop(crop)
        w, h = im.size
        scale = max_side / max(w, h)
        if scale < 1:
            im = im.resize((round(w * scale), round(h * scale)), Image.LANCZOS)
        dst = os.path.join(OUT, name)
        im.save(dst, quality=88, optimize=True)
        print("{}  {}x{}  {:.0f} KB".format(name, im.width, im.height, os.path.getsize(dst) / 1024))


if __name__ == "__main__":
    main()
