#!/usr/bin/env python3
"""Baked art for KranKamp: the title backdrop (400x240: stars, a crescent
moon, the lettering, a row of pines, a tent with a lit door and a campfire),
the launcher card (350x155), icon (32x32) and launch image. Pure 1-bit. The
title leaves x>=196 for the live attract campsite that Ui.title draws.
    python3 make_art.py
"""
import os
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "source", "images", "launcher")
TITLE_FONT = "/System/Library/Fonts/Supplemental/Futura.ttc"
GLOW = [0x88, 0x00, 0x22, 0x00] * 2
GREY = [0xAA, 0x55] * 4


def pattern(img, mask, pat):
    px, mp = img.load(), mask.load()
    w, h = img.size
    for y in range(h):
        row = pat[y % 8]
        for x in range(w):
            if mp[x, y]:
                px[x, y] = 255 if (row >> (7 - x % 8)) & 1 else 0


def stars(d, x0, w, maxy, count=50):
    for i in range(1, count):
        x, y = x0 + (i * 89) % w, (i * 37 + i * i) % maxy
        d.point((x, y), fill=255)
        if i % 9 == 0:
            d.point([(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)], fill=255)


def moon(d, x, y, r):
    d.ellipse([x - r, y - r, x + r, y + r], fill=255)
    d.ellipse([x - r + r // 2, y - r - r // 4, x + r + r // 2, y + r - r // 4], fill=0)


def pine(d, x, base, h):
    w = h * 2 // 5
    d.rectangle([x - 2, base - h // 6, x + 1, base], fill=255)
    for k in range(3):
        top = base - h + k * h // 4
        half = w * (k + 2) // 4
        d.polygon([(x, top), (x - half, top + h // 3 + 2), (x + half, top + h // 3 + 2)], fill=255)


def tent(img, d, x, base, s, glow=True):
    if glow:
        m = Image.new("L", img.size, 0)
        ImageDraw.Draw(m).ellipse([x - s * 2, base - s * 2, x + s * 2, base + s // 2], fill=255)
        pattern(img, m, GLOW)
    d.polygon([(x, base - s), (x - s - 4, base), (x + s + 4, base)], fill=255)
    d.polygon([(x, base - s // 2), (x - s // 3, base), (x + s // 3, base)], fill=0)
    d.line([x, base - s, x, base - s - 9], fill=255, width=2)
    d.polygon([(x + 1, base - s - 9), (x + 1, base - s - 4), (x + 9, base - s - 6)], fill=255)
    d.line([x - s - 4, base, x - s - 12, base + 3], fill=255)
    d.line([x + s + 4, base, x + s + 12, base + 3], fill=255)


def fire(d, x, base):
    d.polygon([(x - 8, base), (x - 3, base - 14), (x, base - 7), (x + 3, base - 18), (x + 8, base)], fill=255)
    d.polygon([(x - 3, base), (x, base - 8), (x + 3, base)], fill=0)
    d.line([x - 10, base + 2, x + 10, base - 1], fill=255, width=2)
    d.line([x - 10, base - 1, x + 10, base + 2], fill=255, width=2)


def scene(img, d, x0, ground, scale=1.0):
    for (dx, h) in ((0, 54), (22, 70), (46, 46), (150, 62), (172, 44)):
        pine(d, x0 + int(dx * scale), ground, int(h * scale))
    tent(img, d, x0 + int(96 * scale), ground, int(26 * scale))
    fire(d, x0 + int(136 * scale), ground)
    d.rectangle([x0 - 20, ground + 1, x0 + int(200 * scale), ground + 3], fill=255)


def title():
    img = Image.new("L", (400, 240), 0)
    d = ImageDraw.Draw(img)
    stars(d, 0, 196, 150)
    moon(d, 172, 92, 10)
    d.text((14, 16), "KranKamp", font=ImageFont.truetype(TITLE_FONT, 38, index=4), fill=255)
    d.text((16, 62), "a tent for every tree", font=ImageFont.truetype(TITLE_FONT, 13), fill=255)
    scene(img, d, 12, 196, 0.9)
    return img.point(lambda v: 255 if v > 127 else 0).convert("1")


def card():
    img = Image.new("L", (350, 155), 0)
    d = ImageDraw.Draw(img)
    stars(d, 0, 350, 80, 40)
    moon(d, 320, 26, 12)
    scene(img, d, 140, 148, 1.0)
    d.text((14, 18), "KranKamp", font=ImageFont.truetype(TITLE_FONT, 44, index=4), fill=255)
    return img.point(lambda v: 255 if v > 127 else 0).convert("1")


def launch():
    img = title().convert("L")
    d = ImageDraw.Draw(img)
    stars(d, 200, 200, 120, 40)
    for (x, h) in ((236, 60), (262, 78), (350, 66), (376, 50)):
        pine(d, x, 200, h)
    tent(img, d, 312, 200, 30)
    d.rectangle([196, 201, 400, 203], fill=255)
    return img.point(lambda v: 255 if v > 127 else 0).convert("1")


def icon():
    img = Image.new("L", (32, 32), 255)
    d = ImageDraw.Draw(img)
    d.polygon([(16, 4), (2, 28), (30, 28)], fill=0)
    d.polygon([(16, 15), (11, 28), (21, 28)], fill=255)
    return img.convert("1")


def main():
    os.makedirs(OUT, exist_ok=True)
    title().save(os.path.join(HERE, "source", "images", "title.png"))
    card().save(os.path.join(OUT, "card.png"))
    launch().save(os.path.join(OUT, "launchImage.png"))
    icon().save(os.path.join(OUT, "icon.png"))
    print("art ->", OUT)


if __name__ == "__main__":
    main()
