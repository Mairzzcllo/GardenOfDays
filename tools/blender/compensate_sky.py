"""Pre-compensate the garden sky for the camera post-process.

ArkGraphics3D has no per-layer post-process: ACES/Bloom apply to the whole
camera output, including the environment image. This script brightens the
shared cloud artwork so the final screen result stays close to the unfiltered
UI background used by splash/onboarding.

    python tools/blender/compensate_sky.py
"""

import argparse
from pathlib import Path

from PIL import Image, ImageEnhance

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_SOURCE = REPO_ROOT / "entry/src/main/resources/base/media/god_cloud_bg.png"
DEFAULT_TARGET = REPO_ROOT / "entry/src/main/resources/rawfile/textures/garden_sky.png"


def main():
    parser = argparse.ArgumentParser(prog="compensate_sky.py")
    parser.add_argument("--source", default=str(DEFAULT_SOURCE))
    parser.add_argument("--target", default=str(DEFAULT_TARGET))
    parser.add_argument("--brightness", type=float, default=1.06)
    parser.add_argument("--saturation", type=float, default=1.25)
    parser.add_argument("--contrast", type=float, default=1.06)
    args = parser.parse_args()

    source = Path(args.source)
    target = Path(args.target)
    image = Image.open(source).convert("RGB")
    image = ImageEnhance.Brightness(image).enhance(args.brightness)
    image = ImageEnhance.Color(image).enhance(args.saturation)
    image = ImageEnhance.Contrast(image).enhance(args.contrast)
    target.parent.mkdir(parents=True, exist_ok=True)
    image.save(target, format="PNG", optimize=True)
    print("[sky] source=%s" % source)
    print("[sky] target=%s brightness=%.2f saturation=%.2f contrast=%.2f"
          % (target, args.brightness, args.saturation, args.contrast))
    print("[sky] size=%dx%d bytes=%d" % (image.width, image.height, target.stat().st_size))


if __name__ == "__main__":
    main()
