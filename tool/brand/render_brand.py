"""Renders the DevoArc IoT Hub brand assets (deterministic, no external files).

    python3 tool/brand/render_brand.py

Outputs (assets/brand/):
  app_icon.png            1024² full-bleed icon (iOS, legacy Android, stores)
  app_icon_foreground.png 1024² transparent foreground for Android adaptive icons (66 % safe zone)
  splash_logo.png         768² transparent mark for the native splash
And module icons for the devoarc-modules repository (../devoarc-modules/modules/<id>/icon.png).
"""
import math
import os

from PIL import Image, ImageDraw, ImageFilter

NAVY_TOP = (16, 34, 66)
NAVY_BOTTOM = (6, 13, 26)
TEAL = (28, 198, 180)
TEAL_DEEP = (14, 156, 142)
AMBER = (242, 163, 58)
WHITE = (244, 247, 250)
SS = 4  # supersampling


def gradient_bg(size, top, bottom, glow=None):
    img = Image.new("RGB", (size, size), bottom)
    px = img.load()
    for y in range(size):
        t = y / (size - 1)
        row = tuple(round(top[i] * (1 - t) + bottom[i] * t) for i in range(3))
        for x in range(size):
            px[x, y] = row
    if glow:
        g = Image.new("RGB", (size, size), (0, 0, 0))
        d = ImageDraw.Draw(g)
        r = size * 0.42
        c = size / 2
        d.ellipse([c - r, c - r * 1.02, c + r, c + r * 0.98], fill=glow)
        g = g.filter(ImageFilter.GaussianBlur(size * 0.12))
        img = Image.blend(img, Image.composite(g, img, g.convert("L")), 0.55)
    return img


def ring(d, c, r, w, color, start=0, end=360):
    d.arc([c[0] - r, c[1] - r, c[0] + r, c[1] + r], start, end, fill=color, width=round(w))


def dot(d, c, r, color):
    d.ellipse([c[0] - r, c[1] - r, c[0] + r, c[1] + r], fill=color)


def orbit_mark(size, scale=1.0, bg=None):
    """The hub mark: core + 3 satellites on an orbit, spokes, and an outer broken ring."""
    S = size * SS
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0)) if bg is None else bg.resize((S, S)).convert("RGBA")
    d = ImageDraw.Draw(img)
    c = (S / 2, S / 2)
    u = S * scale  # unit
    # outer broken ring (two arcs, gaps at the satellites' quadrants)
    ring(d, c, u * 0.40, u * 0.022, TEAL_DEEP + (255,), 200, 340)
    ring(d, c, u * 0.40, u * 0.022, TEAL_DEEP + (255,), 20, 160)
    # inner orbit
    ring(d, c, u * 0.27, u * 0.030, TEAL + (255,))
    # satellites + spokes
    sats = [-90, 30, 150]
    for a in sats:
        p = (c[0] + u * 0.27 * math.cos(math.radians(a)), c[1] + u * 0.27 * math.sin(math.radians(a)))
        d.line([c, p], fill=TEAL + (255,), width=round(u * 0.026))
    for a in sats:
        p = (c[0] + u * 0.27 * math.cos(math.radians(a)), c[1] + u * 0.27 * math.sin(math.radians(a)))
        dot(d, p, u * 0.062, NAVY_BOTTOM + (255,) if bg is not None else (0, 0, 0, 0))
        dot(d, p, u * 0.050, WHITE + (255,))
    # core: teal disc with navy inner and white centre
    dot(d, c, u * 0.115, TEAL + (255,))
    dot(d, c, u * 0.072, NAVY_BOTTOM + (255,))
    dot(d, c, u * 0.040, WHITE + (255,))
    return img.resize((size, size), Image.LANCZOS)


def module_icon_orbitdrive(size):
    S = size * SS
    img = gradient_bg(S, NAVY_TOP, NAVY_BOTTOM).convert("RGBA")
    d = ImageDraw.Draw(img)
    c = (S / 2, S / 2)
    ring(d, c, S * 0.34, S * 0.05, TEAL + (255,))
    ring(d, c, S * 0.25, S * 0.018, TEAL_DEEP + (255,), 140, 400)
    # speed needle
    a = math.radians(-35)
    d.line([c, (c[0] + S * 0.2 * math.cos(a), c[1] + S * 0.2 * math.sin(a))], fill=WHITE + (255,), width=round(S * 0.03))
    dot(d, c, S * 0.04, WHITE + (255,))
    return img.resize((size, size), Image.LANCZOS)


def module_icon_bodycam(size):
    S = size * SS
    img = gradient_bg(S, NAVY_TOP, NAVY_BOTTOM).convert("RGBA")
    d = ImageDraw.Draw(img)
    c = (S / 2, S / 2)
    d.rounded_rectangle([S * 0.20, S * 0.24, S * 0.80, S * 0.76], radius=S * 0.1, outline=AMBER + (255,), width=round(S * 0.04))
    ring(d, c, S * 0.15, S * 0.04, WHITE + (255,))
    dot(d, c, S * 0.06, AMBER + (255,))
    dot(d, (S * 0.69, S * 0.33), S * 0.025, (227, 93, 93, 255))  # REC light
    return img.resize((size, size), Image.LANCZOS)


VIOLET = (176, 124, 242)
VIOLET_DEEP = (120, 78, 196)


def module_icon_butterfly(size):
    S = size * SS
    img = gradient_bg(S, NAVY_TOP, NAVY_BOTTOM).convert("RGBA")
    c = (S / 2, S / 2)

    def wing(cx, cy, rx, ry, angle, color):
        layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        ImageDraw.Draw(layer).ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=color)
        return layer.rotate(angle, center=(cx, cy), resample=Image.BICUBIC)

    for side in (-1, 1):
        img = Image.alpha_composite(img, wing(c[0] + side * S * 0.17, c[1] - S * 0.09, S * 0.17, S * 0.12, side * 30, VIOLET + (255,)))
        img = Image.alpha_composite(img, wing(c[0] + side * S * 0.13, c[1] + S * 0.12, S * 0.11, S * 0.08, side * -35, VIOLET_DEEP + (255,)))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([c[0] - S * 0.025, c[1] - S * 0.2, c[0] + S * 0.025, c[1] + S * 0.22], radius=S * 0.025, fill=WHITE + (255,))
    for side in (-1, 1):  # antennae
        d.line([(c[0], c[1] - S * 0.19), (c[0] + side * S * 0.08, c[1] - S * 0.31)], fill=WHITE + (255,), width=round(S * 0.012))
        dot(d, (c[0] + side * S * 0.08, c[1] - S * 0.31), S * 0.018, TEAL + (255,))
    return img.resize((size, size), Image.LANCZOS)


def main():
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    out = os.path.join(root, "assets", "brand")
    os.makedirs(out, exist_ok=True)

    bg = gradient_bg(1024, NAVY_TOP, NAVY_BOTTOM, glow=(10, 70, 76))
    orbit_mark(1024, 0.9, bg).convert("RGB").save(os.path.join(out, "app_icon.png"))
    orbit_mark(1024, 0.62).save(os.path.join(out, "app_icon_foreground.png"))  # adaptive safe zone
    orbit_mark(768, 0.95).save(os.path.join(out, "splash_logo.png"))

    mods = os.path.join(os.path.dirname(root), "devoarc-modules", "modules")
    if os.path.isdir(mods):
        module_icon_orbitdrive(512).convert("RGB").save(os.path.join(mods, "devoarc.orbitdrive", "icon.png"), optimize=True)
        module_icon_bodycam(512).convert("RGB").save(os.path.join(mods, "devoarc.bodycam", "icon.png"), optimize=True)
        os.makedirs(os.path.join(mods, "devoarc.bionic_butterfly"), exist_ok=True)
        module_icon_butterfly(512).convert("RGB").save(os.path.join(mods, "devoarc.bionic_butterfly", "icon.png"), optimize=True)
    print("ok")


if __name__ == "__main__":
    main()
