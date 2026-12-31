# -*- coding: utf-8 -*-
"""Generate brand lockup assets + high-contrast tray icon for Windynamic."""
import os
from PIL import Image, ImageDraw, ImageFilter

ROOT = r'E:/data/workbuddy/windynamic'
ASSETS = os.path.join(ROOT, 'assets')
PHANT = r'E:/data/workbuddy/phantalcon/assets/brand-dev-dark.png'
BLADE = r'E:/data/workbuddy/phantalcon/assets/blade-black.png'


def make_phantalcon():
    im = Image.open(PHANT).convert('RGBA')
    # crop to main artwork bbox with small padding (content bbox: 71,36 - 1539,823)
    im = im.crop((58, 26, 1552, 834))
    # trim transparent fringe
    bbox = im.split()[3].getbbox()
    im = im.crop(bbox)
    h = 128
    w = max(1, round(im.width * h / im.height))
    im = im.resize((w, h), Image.LANCZOS)
    out = os.path.join(ASSETS, 'brand-phantalcon.png')
    im.save(out)
    print('phantalcon', im.size, os.path.getsize(out))


def make_blade():
    src = Image.open(BLADE).convert('L')
    # white glyph mask from luminance (black background -> transparent)
    alpha = src.point(lambda v: 0 if v < 24 else min(255, int((v - 24) * 255 / 210)))
    white = Image.new('RGBA', src.size, (255, 255, 255, 0))
    white.putalpha(alpha)
    bbox = alpha.point(lambda v: 255 if v > 8 else 0).getbbox()
    pad = 6
    crop = (max(0, bbox[0] - pad), max(0, bbox[1] - pad), min(src.width, bbox[2] + pad), min(src.height, bbox[3] + pad))
    im = white.crop(crop)
    h = 160
    w = max(1, round(im.width * h / im.height))
    im = im.resize((w, h), Image.LANCZOS)
    out = os.path.join(ASSETS, 'brand-blade.png')
    im.save(out)
    print('blade', im.size, os.path.getsize(out))


def make_tray_icon():
    # bold bright capsule on transparent background; readable at 16px on dark/light taskbars
    base = 256
    S = 8
    W = base * S
    canvas = Image.new('RGBA', (W, W), (0, 0, 0, 0))

    # outer glow (soft halo)
    glow = Image.new('RGBA', (W, W), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.rounded_rectangle([W * 0.14, W * 0.28, W * 0.86, W * 0.72], radius=W * 0.22, fill=(56, 189, 248, 200))
    glow = glow.filter(ImageFilter.GaussianBlur(W * 0.055))
    canvas.alpha_composite(glow)

    # capsule with cyan -> violet horizontal gradient
    cap_l, cap_t, cap_r, cap_b = int(W * 0.16), int(W * 0.31), int(W * 0.84), int(W * 0.69)
    grad = Image.new('RGBA', (W, W), (0, 0, 0, 0))
    px = grad.load()
    for x in range(cap_l, cap_r + 1):
        f = (x - cap_l) / float(cap_r - cap_l)
        r = int(56 + (139 - 56) * f)
        g = int(189 + (92 - 189) * f)
        b = int(248 + (246 - 248) * f)
        for y in range(cap_t, cap_b + 1):
            px[x, y] = (r, g, b, 255)
    mask = Image.new('L', (W, W), 0)
    ImageDraw.Draw(mask).rounded_rectangle([cap_l, cap_t, cap_r, cap_b], radius=(cap_b - cap_t) // 2, fill=255)
    canvas.paste(grad, (0, 0), mask)

    # white top highlight + bright dot (gives the "island" identity)
    d = ImageDraw.Draw(canvas)
    d.rounded_rectangle([W * 0.24, W * 0.345, W * 0.76, W * 0.375], radius=W * 0.015, fill=(255, 255, 255, 165))
    d.ellipse([W * 0.235, W * 0.52, W * 0.315, W * 0.60], fill=(255, 255, 255, 255))
    # thin white rim
    d.rounded_rectangle([cap_l, cap_t, cap_r, cap_b], radius=(cap_b - cap_t) // 2, outline=(255, 255, 255, 210), width=int(W * 0.018))

    canvas = canvas.resize((base, base), Image.LANCZOS)
    sizes = [(16, 16), (20, 20), (24, 24), (32, 32), (40, 40), (48, 48), (64, 64), (128, 128), (256, 256)]
    out = os.path.join(ASSETS, 'windynamic-tray.ico')
    canvas.save(out, format='ICO', sizes=sizes)
    # preview sheet: 16/24/32/48 on dark and light backgrounds, magnified
    sheet = Image.new('RGBA', (4 * 96 + 40, 2 * 112 + 24), (32, 34, 40, 255))
    sh = ImageDraw.Draw(sheet)
    sh.rectangle([0, 112 + 12, sheet.width, sheet.height], fill=(236, 238, 242, 255))
    ico = Image.open(out)
    xs = 20
    for sz in (16, 24, 32, 48):
        ico.size = (sz, sz)
        fr = ico.copy().convert('RGBA')
        big = fr.resize((96, 96), Image.NEAREST)
        sheet.alpha_composite(big, (xs, 8))
        sheet.alpha_composite(big, (xs, 112 + 20))
        xs += 96 + 10
    sheet.save(os.path.join(ROOT, 'tools', '_tray_preview.png'))
    print('tray ico', os.path.getsize(out))


if __name__ == '__main__':
    make_phantalcon()
    make_blade()
    make_tray_icon()
