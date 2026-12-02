"""
把一张方形插画转成 HarmonyOS 分层应用图标。

用法：
  python tools/icon/make_app_icon.py <source.png>

产出（AppScope 与 entry 两处同名资源，保持一致）：
  background.png  1024x1024  奶油底（径向暖色渐变 + 极轻噪点）
  foreground.png  1024x1024  透明底主体，居中缩放到安全区（默认 74%）
  startIcon.png    152x152   合成后的启动图标（圆角不裁切，系统自行套遮罩）
  icon-preview.png 512x512   圆角/圆形遮罩预览，用于肉眼验收

设计约束（见 docs/design/Mint-Sunshine-设计系统.md）：
  - 背景不用纯白：取 CREAM_BG #FFF9EB → #FFF0D7 的柔光渐变
  - 主体不贴边：四周至少留 12% 空白，避免被系统圆角/圆形遮罩切到
  - 白底图会先做「白→透明」键控（阈值可调），保留柔和边缘
"""
import os
import sys
from collections import deque

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
TARGETS = [
    os.path.join(ROOT, "AppScope", "resources", "base", "media"),
    os.path.join(ROOT, "entry", "src", "main", "resources", "base", "media"),
]
SAFE_RATIO = 0.80
WHITE_KEY = 244          # 亮度高于该值视为白底
WHITE_SOFT = 230         # 介于两者之间按比例做半透明


def has_transparency(img: Image.Image) -> bool:
    """四角有一个是透明的，就当作已经抠好的素材，不再做白底键控。"""
    rgba = img.convert("RGBA")
    w, h = rgba.size
    a = rgba.split()[3]
    corners = [a.getpixel((0, 0)), a.getpixel((w - 1, 0)), a.getpixel((0, h - 1)), a.getpixel((w - 1, h - 1))]
    return min(corners) == 0


def prepare_subject(src: Image.Image) -> Image.Image:
    img = src.convert("RGBA")
    if not has_transparency(img):
        img = key_out_white(img)
    return trim(img)


def key_out_white(src: Image.Image) -> Image.Image:
    """把纯白背景键控成透明；从四边向内 flood fill，避免误伤主体内部的高光。"""
    img = src.convert("RGBA")
    w, h = img.size
    px = img.load()
    seen = bytearray(w * h)
    q = deque()
    for x in range(w):
        q.append((x, 0))
        q.append((x, h - 1))
    for y in range(h):
        q.append((0, y))
        q.append((w - 1, y))

    while q:
        x, y = q.popleft()
        if x < 0 or y < 0 or x >= w or y >= h:
            continue
        idx = y * w + x
        if seen[idx]:
            continue
        seen[idx] = 1
        r, g, b, a = px[x, y]
        if a == 0:
            q.append((x + 1, y)); q.append((x - 1, y))
            q.append((x, y + 1)); q.append((x, y - 1))
            continue
        lum = (r * 299 + g * 587 + b * 114) // 1000
        chroma = max(r, g, b) - min(r, g, b)
        if lum >= WHITE_KEY and chroma <= 14:
            px[x, y] = (r, g, b, 0)
            q.append((x + 1, y)); q.append((x - 1, y))
            q.append((x, y + 1)); q.append((x, y - 1))
        elif lum >= WHITE_SOFT and chroma <= 20:
            # 羽化边缘：按亮度给半透明，减少锯齿
            alpha = int(255 * (WHITE_KEY - lum) / (WHITE_KEY - WHITE_SOFT))
            px[x, y] = (r, g, b, max(0, min(255, alpha)))
    return img


def trim(img: Image.Image) -> Image.Image:
    box = img.split()[3].getbbox()
    return img.crop(box) if box else img


def make_background(size: int) -> Image.Image:
    """奶油底：中心偏上更亮，边缘略暖，模拟顶部柔光。"""
    bg = Image.new("RGB", (size, size))
    px = bg.load()
    inner = (255, 249, 235)   # CREAM_BG
    outer = (255, 240, 215)   # CREAM_SURFACE
    cx, cy = size * 0.5, size * 0.42
    maxd = (size * 0.78)
    for y in range(size):
        for x in range(size):
            d = ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5
            t = min(1.0, d / maxd)
            t = t * t * (3 - 2 * t)  # smoothstep
            px[x, y] = (
                int(inner[0] + (outer[0] - inner[0]) * t),
                int(inner[1] + (outer[1] - inner[1]) * t),
                int(inner[2] + (outer[2] - inner[2]) * t),
            )
    return bg.convert("RGBA")


def compose(subject: Image.Image, size: int, ratio: float) -> Image.Image:
    canvas = make_background(size)
    target = int(size * ratio)
    w, h = subject.size
    scale = min(target / w, target / h)
    fitted = subject.resize((max(1, int(w * scale)), max(1, int(h * scale))), Image.LANCZOS)
    # 光学居中：略高于几何中心，图标看起来更稳
    x = (size - fitted.width) // 2
    y = int((size - fitted.height) / 2 - size * 0.01)
    canvas.alpha_composite(fitted, (x, max(0, y)))
    return canvas


def preview(img: Image.Image, size: int) -> Image.Image:
    out = Image.new("RGBA", (size * 2 + 24, size), (255, 255, 255, 255))
    r = img.resize((size, size), Image.LANCZOS)
    # 圆角（squircle 近似）
    mask = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(mask)
    d.rounded_rectangle((0, 0, size - 1, size - 1), radius=int(size * 0.225), fill=255)
    rounded = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    rounded.paste(r, (0, 0), mask)
    out.alpha_composite(rounded, (0, 0))
    circle = Image.new("L", (size, size), 0)
    ImageDraw.Draw(circle).ellipse((0, 0, size - 1, size - 1), fill=255)
    round2 = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    round2.paste(r, (0, 0), circle)
    out.alpha_composite(round2, (size + 24, 0))
    return out


def main() -> None:
    if len(sys.argv) < 2:
        print(__doc__)
        raise SystemExit(1)
    src_path = sys.argv[1]
    src = Image.open(src_path)
    subject = prepare_subject(src)
    bg = make_background(1024)
    fg = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    w, h = subject.size
    target = int(1024 * SAFE_RATIO)
    scale = min(target / w, target / h)
    fitted = subject.resize((max(1, int(w * scale)), max(1, int(h * scale))), Image.LANCZOS)
    fg.alpha_composite(fitted, ((1024 - fitted.width) // 2, int((1024 - fitted.height) / 2 - 1024 * 0.01)))

    flat = bg.copy()
    flat.alpha_composite(fg)
    start = flat.resize((152, 152), Image.LANCZOS)
    prev = preview(flat, 512)

    for d in TARGETS:
        os.makedirs(d, exist_ok=True)
        bg.save(os.path.join(d, "background.png"))
        fg.save(os.path.join(d, "foreground.png"))
        start.save(os.path.join(d, "startIcon.png"))
    out_dir = os.path.join(ROOT, "docs", "design")
    os.makedirs(out_dir, exist_ok=True)
    prev.save(os.path.join(out_dir, "app-icon-preview.png"))
    print("ok:", src_path, "->", ", ".join(TARGETS))
    print("preview:", os.path.join(out_dir, "app-icon-preview.png"))


if __name__ == "__main__":
    main()
