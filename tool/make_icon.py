"""Draws the IOU Tracker icon and writes every launcher size.

Usage: python make_icon.py <project_root> <preview_dir>
"""
import math
import os
import sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT, PREVIEW = sys.argv[1], sys.argv[2]
N = 2048  # master canvas
FONT = "C:/Windows/Fonts/segoeuib.ttf"
TOP_LEFT = (0x8A, 0x7C, 0xF8)
BOTTOM_RIGHT = (0x45, 0x30, 0xC9)
TEAL = (0x00, 0xE0, 0xD6, 255)
WHITE = (255, 255, 255, 255)


def gradient(size):
    img = Image.new("RGBA", (size, size))
    px = img.load()
    for y in range(size):
        for x in range(size):
            t = (x + y) / (2 * (size - 1))
            px[x, y] = tuple(round(a + (b - a) * t) for a, b in zip(TOP_LEFT, BOTTOM_RIGHT)) + (255,)
    # soft light in the top-left corner
    glow = Image.new("L", (size, size), 0)
    ImageDraw.Draw(glow).ellipse((-size * 0.35, -size * 0.45, size * 0.75, size * 0.55), fill=46)
    glow = glow.filter(ImageFilter.GaussianBlur(size * 0.12))
    white = Image.new("RGBA", (size, size), WHITE)
    img = Image.composite(white, img, glow)
    return img


def mark(size, scale, mono=False):
    """Two exchange arrows around a rupee sign; scale = mark radius / size."""
    s = size * 4
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    c = s / 2
    r = s * scale
    w = r * 0.24

    def arc(start, end, color):
        box = (c - r, c - r, c + r, c + r)
        d.arc(box, start, end, fill=color, width=round(w))
        for a in (start,):  # rounded tail
            x, y = c + (r - w / 2) * math.cos(math.radians(a)), c + (r - w / 2) * math.sin(math.radians(a))
            d.ellipse((x - w / 2, y - w / 2, x + w / 2, y + w / 2), fill=color)
        th = math.radians(end)
        rm = r - w / 2
        p = (c + rm * math.cos(th), c + rm * math.sin(th))
        t = (-math.sin(th), math.cos(th))
        n = (math.cos(th), math.sin(th))
        L, W = w * 1.25, w * 1.15
        tip = (p[0] + t[0] * L, p[1] + t[1] * L)
        d.polygon([tip, (p[0] + n[0] * W, p[1] + n[1] * W), (p[0] - n[0] * W, p[1] - n[1] * W)], fill=color)

    arc(196, 326, WHITE)
    arc(16, 146, WHITE if mono else TEAL)

    font = ImageFont.truetype(FONT, round(r * 1.25))
    d.text((c, c + r * 0.04), "\u20b9", font=font, fill=WHITE, anchor="mm")
    return img.resize((size, size), Image.LANCZOS)


def rounded(img, radius_frac):
    size = img.width
    m = Image.new("L", (size * 4, size * 4), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, size * 4 - 1, size * 4 - 1), radius=size * 4 * radius_frac, fill=255)
    m = m.resize((size, size), Image.LANCZOS)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(img, (0, 0), m)
    return out


def save(img, path, size):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.resize((size, size), Image.LANCZOS).save(path)


bg = gradient(N // 2).resize((N, N), Image.BICUBIC)
full = Image.alpha_composite(bg, mark(N, 0.30))           # square, mark large
adaptive_fg = mark(N, 0.205)                               # inside the 66/108 safe zone
mono_fg = mark(N, 0.205, mono=True)
legacy = rounded(full, 0.23)

res = os.path.join(ROOT, "android/app/src/main/res")
for name, k in {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}.items():
    folder = os.path.join(res, f"mipmap-{name}")
    save(legacy, f"{folder}/ic_launcher.png", round(48 * k))
    save(adaptive_fg, f"{folder}/ic_launcher_foreground.png", round(108 * k))
    save(mono_fg, f"{folder}/ic_launcher_monochrome.png", round(108 * k))
    save(bg, f"{folder}/ic_launcher_background.png", round(108 * k))
os.makedirs(f"{res}/mipmap-anydpi-v26", exist_ok=True)
with open(f"{res}/mipmap-anydpi-v26/ic_launcher.xml", "w", newline="\n") as f:
    f.write('<?xml version="1.0" encoding="utf-8"?>\n'
            '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
            '    <background android:drawable="@mipmap/ic_launcher_background" />\n'
            '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
            '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />\n'
            '</adaptive-icon>\n')

web = os.path.join(ROOT, "web")
maskable = Image.alpha_composite(bg, mark(N, 0.24))
save(full, f"{web}/icons/Icon-192.png", 192)
save(full, f"{web}/icons/Icon-512.png", 512)
save(maskable, f"{web}/icons/Icon-maskable-192.png", 192)
save(maskable, f"{web}/icons/Icon-maskable-512.png", 512)
save(legacy, f"{web}/favicon.png", 64)

ios = os.path.join(ROOT, "ios/Runner/Assets.xcassets/AppIcon.appiconset")
for fn in os.listdir(ios):
    if fn.endswith(".png"):
        w = Image.open(os.path.join(ios, fn)).width
        full.convert("RGB").resize((w, w), Image.LANCZOS).save(os.path.join(ios, fn))

# preview: legacy, adaptive in circle and squircle, themed, small sizes
os.makedirs(PREVIEW, exist_ok=True)
P = Image.new("RGBA", (1500, 420), (32, 33, 36, 255))
P.paste(legacy.resize((300, 300), Image.LANCZOS), (40, 60), legacy.resize((300, 300), Image.LANCZOS))
adaptive = Image.alpha_composite(bg, adaptive_fg).resize((300, 300), Image.LANCZOS)
# launchers show the central 72/108 of the adaptive layers
crop = Image.alpha_composite(bg, adaptive_fg)
o = round(N * 18 / 108)
crop = crop.crop((o, o, N - o, N - o)).resize((300, 300), Image.LANCZOS)
circ = Image.new("L", (300, 300), 0); ImageDraw.Draw(circ).ellipse((0, 0, 299, 299), fill=255)
P.paste(crop, (380, 60), circ)
P.paste(rounded(crop, 0.3), (720, 60), rounded(crop, 0.3))
themed = Image.new("RGBA", (N, N), (0xE8, 0xDE, 0xF8, 255))
tint = Image.new("RGBA", (N, N), (0x4A, 0x3A, 0x8C, 255))
themed.paste(tint, (0, 0), mono_fg)
themed = themed.crop((o, o, N - o, N - o)).resize((300, 300), Image.LANCZOS)
P.paste(themed, (1060, 60), circ)
for i, sz in enumerate((48, 72, 96)):
    small = legacy.resize((sz, sz), Image.LANCZOS)
    P.paste(small, (1380, 40 + i * 120), small)
P.save(os.path.join(PREVIEW, "icon_preview.png"))
print("done")
