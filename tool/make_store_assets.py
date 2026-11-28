#!/usr/bin/env python3
"""Builds the Google Play listing images into fastlane/metadata/android/<locale>/images/.

Inputs: store/raw/<locale>/{1_home,2_viewer,3_encoding,4_create,5_files}.png, made by
        tool/store_screenshots_test.dart (real app screens, 1080x1920);
        assets/icon/play_store_512.png (from tool/make_icon.py).
Needs:  Pillow. Fonts: Roboto from the Flutter SDK (en), WenQuanYi Zen Hei (ko).

  python3 tool/make_store_assets.py
"""
import os
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
FLUTTER = os.environ.get('FLUTTER_ROOT', '/opt/flutter')
ROBOTO = lambda w: f'{FLUTTER}/bin/cache/artifacts/material_fonts/Roboto-{w}.ttf'
WQY = os.environ.get('STORE_CJK_FONT', '/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc')

INDIGO_TOP, INDIGO_BOTTOM = (99, 102, 241), (55, 48, 163)

LOCALES = {
    'en-US': {
        'font': lambda size, bold=True: ImageFont.truetype(ROBOTO('Bold' if bold else 'Medium'), size),
        'bold_stroke': 0,
        'captions': [
            'Open ZIP, RAR, 7Z\nand more',
            'Preview inside,\nextract only what you need',
            'Fix garbled\nfile names',
            'Create ZIP, 7Z, TAR.GZ\nwith AES-256 passwords',
            'Manage, share and\nsave your files',
        ],
        'tagline': 'Open ZIP, RAR, 7Z & more',
        'badges': ['No fullscreen ads', 'Works offline'],
    },
    'ko-KR': {
        'font': lambda size, bold=True: ImageFont.truetype(WQY, size, index=0),
        'bold_stroke': 2,  # the CJK font has no bold face: thicken the outline instead
        'captions': [
            'ZIP, RAR, 7Z 등\n모든 압축 파일 풀기',
            '풀지 않고 미리보고\n필요한 파일만 추출',
            '깨진 파일명을\n한 번에 복구',
            'ZIP, 7Z, TAR.GZ 만들기\nAES-256 암호 지원',
            '파일 관리, 공유,\n원하는 폴더에 저장',
        ],
        'tagline': 'ZIP·RAR·7Z 압축 풀기',
        'badges': ['전면 광고 없음', '오프라인 사용'],
    },
}


def gradient(w, h, top=INDIGO_TOP, bottom=INDIGO_BOTTOM):
    base = Image.new('RGB', (1, h))
    px = base.load()
    for y in range(h):
        t = y / max(h - 1, 1)
        px[0, y] = tuple(int(top[i] * (1 - t) + bottom[i] * t) for i in range(3))
    return base.resize((w, h))


def rounded(img, radius):
    mask = Image.new('L', img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, img.width - 1, img.height - 1], radius=radius, fill=255)
    out = img.convert('RGBA')
    out.putalpha(mask)
    return out


def phone(shot, width):
    """The screenshot in a dark rounded bezel with a soft shadow."""
    h = round(shot.height * width / shot.width)
    screen = rounded(shot.resize((width, h), Image.LANCZOS), radius=round(width * 0.085))
    bezel = max(8, round(width * 0.017))
    frame = Image.new('RGBA', (width + 2 * bezel, h + 2 * bezel), (0, 0, 0, 0))
    ImageDraw.Draw(frame).rounded_rectangle([0, 0, frame.width - 1, frame.height - 1],
                                            radius=round(width * 0.085) + bezel, fill=(15, 23, 42, 255))
    frame.alpha_composite(screen, (bezel, bezel))
    return frame


def with_shadow(layer, canvas_size, pos, blur=28, offset=(0, 18), opacity=110):
    shadow = Image.new('RGBA', canvas_size, (0, 0, 0, 0))
    alpha = layer.split()[-1].point(lambda a: a * opacity // 255)
    tint = Image.new('RGBA', layer.size, (10, 8, 60, 255))
    tint.putalpha(alpha)
    shadow.alpha_composite(tint, (pos[0] + offset[0], pos[1] + offset[1]))
    return shadow.filter(ImageFilter.GaussianBlur(blur))


def text_centered(draw, cx, y, text, font, fill, stroke):
    for i, line in enumerate(text.split('\n')):
        w = draw.textlength(line, font=font)
        draw.text((cx - w / 2, y + i * round(font.size * 1.22)), line, font=font, fill=fill,
                  stroke_width=stroke, stroke_fill=fill)


def screenshots(loc, cfg, out):
    names = ['1_home', '2_viewer', '3_encoding', '4_create', '5_files']
    os.makedirs(out, exist_ok=True)
    for i, name in enumerate(names, 1):
        shot = Image.open(os.path.join(ROOT, 'store', 'raw', loc, name + '.png')).convert('RGB')
        canvas = gradient(1080, 1920).convert('RGBA')
        draw = ImageDraw.Draw(canvas)
        text_centered(draw, 540, 70, cfg['captions'][i - 1], cfg['font'](78), (255, 255, 255, 255), cfg['bold_stroke'])
        ph = phone(shot, 800)
        pos = ((1080 - ph.width) // 2, 392)
        canvas.alpha_composite(with_shadow(ph, canvas.size, pos))
        canvas.alpha_composite(ph, pos)
        canvas.convert('RGB').save(os.path.join(out, f'{i}.png'), optimize=True)


def feature_graphic(loc, cfg, out):
    w, h = 1024, 500
    canvas = gradient(w, h).convert('RGBA')
    # soft light blobs for depth
    glow = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([-150, -200, 420, 330], fill=(255, 255, 255, 34))
    gd.ellipse([560, 220, 1180, 760], fill=(129, 140, 248, 70))
    canvas.alpha_composite(glow.filter(ImageFilter.GaussianBlur(60)))

    icon = Image.open(os.path.join(ROOT, 'assets', 'icon', 'play_store_512.png')).convert('RGBA').resize((132, 132), Image.LANCZOS)
    icon = rounded(icon, 30)
    canvas.alpha_composite(with_shadow(icon, canvas.size, (64, 78), blur=14, offset=(0, 8), opacity=120))
    canvas.alpha_composite(icon, (64, 78))

    d = ImageDraw.Draw(canvas)
    d.text((222, 84), 'ZipFast', font=cfg['font'](96), fill=(255, 255, 255, 255),
           stroke_width=cfg['bold_stroke'], stroke_fill=(255, 255, 255, 255))
    d.text((66, 248), cfg['tagline'], font=cfg['font'](46, bold=False), fill=(232, 233, 255, 255))
    # badges: drawn on their own layer so the translucent fill is blended, not overwritten
    overlay = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    od = ImageDraw.Draw(overlay)
    x = 66
    f = cfg['font'](28, bold=False)
    for label in cfg['badges']:
        tw = od.textlength(label, font=f)
        od.rounded_rectangle([x, 342, x + tw + 44, 342 + 56], radius=28, fill=(255, 255, 255, 46), outline=(255, 255, 255, 120), width=2)
        od.text((x + 22, 352), label, font=f, fill=(255, 255, 255, 255))
        x += tw + 44 + 16
    canvas.alpha_composite(overlay)

    # two phones bleeding off the bottom edge
    for name, px_, py, width, angle in [('2_viewer', 800, 118, 232, 6), ('1_home', 598, 78, 252, -6)]:
        shot = Image.open(os.path.join(ROOT, 'store', 'raw', loc, name + '.png')).convert('RGB')
        ph = phone(shot, width).rotate(angle, resample=Image.BICUBIC, expand=True)
        canvas.alpha_composite(with_shadow(ph, canvas.size, (px_, py), blur=20, offset=(0, 14)), (0, 0))
        canvas.alpha_composite(ph, (px_, py))
    os.makedirs(out, exist_ok=True)
    canvas.convert('RGB').save(os.path.join(out, 'featureGraphic.png'), optimize=True)


def icon(out):
    os.makedirs(out, exist_ok=True)
    Image.open(os.path.join(ROOT, 'assets', 'icon', 'play_store_512.png')).convert('RGBA').save(os.path.join(out, 'icon.png'), optimize=True)


for loc, cfg in LOCALES.items():
    images = os.path.join(ROOT, 'fastlane', 'metadata', 'android', loc, 'images')
    icon(images)
    feature_graphic(loc, cfg, images)
    screenshots(loc, cfg, os.path.join(images, 'phoneScreenshots'))
    print(loc, 'ok')
