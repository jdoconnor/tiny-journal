#!/usr/bin/env python3
"""Draws the app icon and writes AppIcon.icns (needs Pillow; no macOS tools). Run: python3 tools/make_icon.py"""
import struct, io
from PIL import Image, ImageDraw

S = 1024  # drawn at 1024, scaled down for the smaller sizes

def lerp(a, b, t): return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))

def draw():
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    # Background: macOS-style rounded square (824px body inside the 1024 canvas), indigo gradient.
    m, body = 100, 824
    grad = Image.new("RGBA", (body, body))
    gp = grad.load()
    for y in range(body):
        c = lerp((99, 102, 241), (49, 46, 129), y / body)
        for x in range(body): gp[x, y] = c + (255,)
    mask = Image.new("L", (body, body), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, body - 1, body - 1), radius=185, fill=255)
    img.paste(grad, (m, m), mask)
    d = ImageDraw.Draw(img)
    # Paper page with a soft shadow.
    shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle((290, 250, 770, 790), radius=40, fill=(0, 0, 0, 90))
    from PIL import ImageFilter
    img.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(18)).transform(shadow.size, Image.AFFINE, (1, 0, 0, 0, 1, -14)))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((280, 226, 760, 766), radius=40, fill=(250, 250, 252))
    # Binding strip on the left edge of the page.
    d.rounded_rectangle((280, 226, 340, 766), radius=40, fill=(224, 231, 255))
    d.rectangle((310, 226, 340, 766), fill=(224, 231, 255))
    # Header bar, then checklist rows: a checked item and open items.
    d.rounded_rectangle((385, 290, 665, 322), radius=16, fill=(99, 102, 241))
    rows = [(405, True), (515, False), (625, False)]
    for y, done in rows:
        if done:
            d.rounded_rectangle((385, y, 435, y + 50), radius=12, fill=(34, 197, 94))
            d.line([(396, y + 26), (408, y + 38), (426, y + 14)], fill="white", width=8, joint="curve")
            d.rounded_rectangle((460, y + 14, 650, y + 36), radius=11, fill=(203, 213, 225))
        else:
            d.rounded_rectangle((385, y, 435, y + 50), radius=12, outline=(239, 68, 68), width=7)
            d.rounded_rectangle((460, y + 14, 700, y + 36), radius=11, fill=(148, 163, 184))
    return img

def icns(img):
    chunks = b""
    for tag, size in [(b"ic07", 128), (b"ic08", 256), (b"ic09", 512), (b"ic10", 1024)]:
        buf = io.BytesIO(); img.resize((size, size), Image.LANCZOS).save(buf, "PNG")
        chunks += tag + struct.pack(">I", len(buf.getvalue()) + 8) + buf.getvalue()
    return b"icns" + struct.pack(">I", len(chunks) + 8) + chunks

if __name__ == "__main__":
    img = draw()
    img.save("assets/icon-1024.png")
    open("assets/AppIcon.icns", "wb").write(icns(img))
