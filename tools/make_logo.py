# -*- coding: utf-8 -*-
"""Windynamic logo generator.

Draws a 1024 master and exports: assets/windynamic-512.png, assets/windynamic-256.png,
assets/windynamic.ico (multi-size), assets/windynamic.png (512), assets/windynamic.svg (hand-written).
"""
import os
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "assets")
S = 1024


def vgrad(w, h, top, bottom):
    img = Image.new("RGB", (1, h))
    px = img.load()
    for y in range(h):
        t = y / (h - 1)
        px[0, y] = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
    return img.resize((w, h))


def hgrad(w, h, left, right):
    img = Image.new("RGB", (w, 1))
    px = img.load()
    for x in range(w):
        t = x / (w - 1)
        px[x, 0] = tuple(int(left[i] + (right[i] - left[i]) * t) for i in range(3))
    return img.resize((w, h))


def rounded_mask(w, h, radius):
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, w - 1, h - 1], radius=radius, fill=255)
    return m


def main():
    os.makedirs(ASSETS, exist_ok=True)

    # ---- base rounded square ----
    base = vgrad(S, S, (18, 27, 46), (5, 7, 13)).convert("RGBA")
    # soft accent glow, top-left behind capsule
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([60, -120, 760, 580], fill=(56, 189, 248, 46))
    glow = glow.filter(ImageFilter.GaussianBlur(150))
    base = Image.alpha_composite(base, glow)
    mask = rounded_mask(S, S, 224)
    base.putalpha(mask)

    # ---- capsule glow + body ----
    cap_x, cap_y, cap_w, cap_h = 512 - 320, 512 - 144, 640, 288
    cap_r = 144

    cglow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(cglow).rounded_rectangle(
        [cap_x - 6, cap_y - 6, cap_x + cap_w + 6, cap_y + cap_h + 6], radius=cap_r + 6, fill=(56, 189, 248, 150)
    )
    cglow = cglow.filter(ImageFilter.GaussianBlur(42))
    cglow.putalpha(Image.composite(cglow.getchannel("A"), Image.new("L", (S, S), 0), mask))
    base = Image.alpha_composite(base, cglow)

    cap_fill = vgrad(cap_w, cap_h, (37, 51, 82), (10, 16, 30)).convert("RGBA")
    cap_fill.putalpha(rounded_mask(cap_w, cap_h, cap_r))
    base.alpha_composite(cap_fill, (cap_x, cap_y))

    cap_layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    cd = ImageDraw.Draw(cap_layer)
    cd.rounded_rectangle([cap_x, cap_y, cap_x + cap_w - 1, cap_y + cap_h - 1], radius=cap_r,
                         outline=(110, 190, 235, 170), width=3)
    # top inner highlight
    cd.rounded_rectangle([cap_x + 10, cap_y + 8, cap_x + cap_w - 10, cap_y + cap_h - 10], radius=cap_r - 8,
                         outline=(255, 255, 255, 22), width=2)
    base = Image.alpha_composite(base, cap_layer)

    # ---- accent dot ----
    dot_r = 44
    dot_cx, dot_cy = 512 - 252, 512
    dot_size = dot_r * 2
    dot = hgrad(dot_size, dot_size, (56, 189, 248), (99, 102, 241)).convert("RGBA")
    dot_px = dot.load()
    dmask = Image.new("L", (dot_size, dot_size), 0)
    ImageDraw.Draw(dmask).ellipse([0, 0, dot_size - 1, dot_size - 1], fill=255)
    dot.putalpha(dmask)
    # halo for dot
    dhalo = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(dhalo).ellipse([dot_cx - dot_r - 10, dot_cy - dot_r - 10, dot_cx + dot_r + 10, dot_cy + dot_r + 10],
                                  fill=(56, 189, 248, 90))
    dhalo = dhalo.filter(ImageFilter.GaussianBlur(30))
    base = Image.alpha_composite(base, dhalo)
    base.alpha_composite(dot, (dot_cx - dot_r, dot_cy - dot_r))

    # ---- wind bars (3 rounded gradient bars) ----
    bar_h = 40
    bars = [
        (512 - 176, 512 - 60, 300),   # y center 452
        (512 - 176, 512, 196),        # y center 512
        (512 - 176, 512 + 60, 248),   # y center 572
    ]
    for (bx, byc, bw) in bars:
        bg = hgrad(bw, bar_h, (56, 189, 248), (124, 108, 246)).convert("RGBA")
        bg.putalpha(rounded_mask(bw, bar_h, bar_h // 2))
        base.alpha_composite(bg, (bx, byc - bar_h // 2))

    # ---- export ----
    out = base
    p512 = os.path.join(ASSETS, "windynamic-512.png")
    out.resize((512, 512), Image.LANCZOS).save(p512)
    out.resize((256, 256), Image.LANCZOS).save(os.path.join(ASSETS, "windynamic-256.png"))
    out.resize((512, 512), Image.LANCZOS).save(os.path.join(ASSETS, "windynamic.png"))

    ico_sizes = [(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)]
    out.resize((256, 256), Image.LANCZOS).save(os.path.join(ASSETS, "windynamic.ico"), format="ICO", sizes=ico_sizes)

    svg = '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#121B2E"/><stop offset="1" stop-color="#05070D"/>
    </linearGradient>
    <radialGradient id="glow" cx="0.25" cy="0.15" r="0.75">
      <stop offset="0" stop-color="#38BDF8" stop-opacity="0.22"/><stop offset="1" stop-color="#38BDF8" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="cap" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#253352"/><stop offset="1" stop-color="#0A101E"/>
    </linearGradient>
    <linearGradient id="bar" x1="0" y1="0" x2="1" y2="0">
      <stop offset="0" stop-color="#38BDF8"/><stop offset="1" stop-color="#7C6CF6"/>
    </linearGradient>
    <filter id="blur" x="-30%" y="-30%" width="160%" height="160%">
      <feGaussianBlur stdDeviation="18"/>
    </filter>
  </defs>
  <rect width="512" height="512" rx="112" fill="url(#bg)"/>
  <rect width="512" height="512" rx="112" fill="url(#glow)"/>
  <rect x="98" y="188" width="316" height="140" rx="70" fill="#38BDF8" opacity="0.45" filter="url(#blur)"/>
  <rect x="102" y="190" width="308" height="140" rx="70" fill="url(#cap)" stroke="#6EBEEB" stroke-opacity="0.66" stroke-width="2"/>
  <circle cx="160" cy="260" r="22" fill="url(#bar)"/>
  <rect x="198" y="230" width="146" height="20" rx="10" fill="url(#bar)"/>
  <rect x="198" y="250" width="96" height="20" rx="10" fill="url(#bar)"/>
  <rect x="198" y="270" width="120" height="20" rx="10" fill="url(#bar)"/>
</svg>
'''
    with open(os.path.join(ASSETS, "windynamic.svg"), "w", encoding="utf-8") as f:
        f.write(svg)

    print("logo written:", ASSETS)


if __name__ == "__main__":
    main()
