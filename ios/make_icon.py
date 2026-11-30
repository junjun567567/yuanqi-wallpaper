"""生成 1024×1024 App 图标。没有设计资源时用来占位，保证 actool 不报空图标集。

    python make_icon.py
输出 YuanqiWallpaper/Assets.xcassets/AppIcon.appiconset/AppIcon.png
"""
import math
import pathlib

from PIL import Image, ImageDraw, ImageFilter

SIZE = 1024
OUT = (pathlib.Path(__file__).resolve().parent
       / "YuanqiWallpaper/Assets.xcassets/AppIcon.appiconset/AppIcon.png")


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def main():
    img = Image.new("RGB", (SIZE, SIZE), (14, 18, 32))
    px = img.load()

    # 对角渐变：深靛蓝 → 青绿
    top = (22, 32, 66)
    bottom = (10, 150, 140)
    for y in range(SIZE):
        for x in range(SIZE):
            t = (x / SIZE * 0.45 + y / SIZE * 0.55)
            px[x, y] = lerp(top, bottom, t ** 0.85)

    # 极光光带
    glow = Image.new("RGB", (SIZE, SIZE), (0, 0, 0))
    gd = ImageDraw.Draw(glow)
    for i in range(6):
        amp = 120 + i * 26
        phase = i * 0.9
        pts = []
        for x in range(0, SIZE + 8, 8):
            t = x / SIZE * math.tau
            y = SIZE * 0.46 + math.sin(t * 1.1 + phase) * amp + math.sin(t * 2.7 + phase) * (amp * 0.28)
            pts.append((x, y))
        width = 26 - i * 3
        gd.line(pts, fill=(90, 255, 210), width=max(6, width), joint="curve")

    glow = glow.filter(ImageFilter.GaussianBlur(26))
    img = Image.blend(img, Image.blend(img, glow, 0.55), 0.5)

    # 中央圆角卡片，暗示“壁纸画框”
    d = ImageDraw.Draw(img, "RGBA")
    pad = 250
    d.rounded_rectangle([pad, pad + 40, SIZE - pad, SIZE - pad - 40],
                        radius=86, outline=(255, 255, 255, 120), width=16)
    # 播放三角
    cx, cy, r = SIZE / 2, SIZE / 2 + 40, 78
    d.polygon([(cx - r * 0.55, cy - r), (cx - r * 0.55, cy + r), (cx + r * 0.95, cy)],
              fill=(255, 255, 255, 235))

    # 顶部柔光
    sheen = Image.new("L", (SIZE, SIZE), 0)
    sd = ImageDraw.Draw(sheen)
    sd.ellipse([-SIZE * 0.25, -SIZE * 0.75, SIZE * 1.25, SIZE * 0.40], fill=90)
    sheen = sheen.filter(ImageFilter.GaussianBlur(90))
    img = Image.composite(Image.new("RGB", (SIZE, SIZE), (255, 255, 255)), img, sheen.point(lambda v: int(v * 0.35)))

    OUT.parent.mkdir(parents=True, exist_ok=True)
    img.save(OUT, "PNG", optimize=True)
    print(f"wrote {OUT} ({OUT.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
