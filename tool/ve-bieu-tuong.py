#!/usr/bin/env python3
"""Vẽ các biểu tượng ứng dụng để người dùng chọn, từ logo có sẵn ở assets/icon. Cần Pillow.

Ra ba nơi: Android (res/), iOS (Assets.xcassets/) và ảnh xem trước trong Cài đặt (assets/app-icons/).
Biểu tượng gốc vẫn do flutter_launcher_icons làm. Thêm một màu thì khai ở KINDS, rồi khai tên ở
AndroidManifest.xml và lib/src/ui/app_icon_tile.dart.
"""
import json, pathlib
from PIL import Image, ImageChops, ImageDraw

root = pathlib.Path(__file__).resolve().parent.parent
res, ios = root / 'android/app/src/main/res', root / 'ios/Runner/Assets.xcassets'
N = 1024
foreground = Image.open(root / 'assets/icon/foreground.png').convert('RGBA')
mono = Image.open(root / 'assets/icon/monochrome.png').convert('RGBA').getchannel('A')
rgb = lambda h: tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


def gradient(top, bottom):
    """Chéo từ góc trên trái, khớp android:angle="315"."""
    a, b = rgb(top), rgb(bottom)
    im = Image.new('RGB', (128, 128))
    im.putdata([tuple(round(p + (q - p) * (x + y) / 254) for p, q in zip(a, b)) for y in range(128) for x in range(128)])
    return im.resize((N, N), Image.BICUBIC)


def ring(color, alpha):
    """Vòng tròn mờ nằm dưới vòng đếm giờ."""
    k = 4
    im = Image.new('L', (N * k, N * k))
    ImageDraw.Draw(im).ellipse([k * v for v in (242, 242, 782, 782)], outline=alpha, width=36 * k)
    out = Image.new('RGBA', (N, N), rgb(color) + (0,))
    out.putalpha(im.resize((N, N), Image.LANCZOS))
    return out


def white():
    out = ring('#FFFFFF', 76)
    ink = Image.new('RGBA', (N, N), (255, 255, 255, 0))
    ink.putalpha(mono)
    out.alpha_composite(ink)
    return out


def night():
    out = ring('#8FB4EE', 50)
    # Nét của logo gốc trên nền tối: phần xám sáng lên, vòng xanh đậm sáng lên, dải xanh giữ nguyên.
    px = foreground.load()
    top = Image.new('RGBA', (N, N))
    to = top.load()
    for y in range(N):
        for x in range(N):
            r, g, b, a = px[x, y]
            if not mono.getpixel((x, y)):
                continue
            a = min(a, mono.getpixel((x, y)))
            if max(r, g, b) - min(r, g, b) < 24:
                r, g, b = 214, 224, 240
            elif r < 60 and b > 235 and g < 140:
                r, g, b = 92, 160, 255
            to[x, y] = (r, g, b, a)
    out.alpha_composite(top)
    return out


def key():
    k = 4
    m = Image.new('L', (N * k, N * k))
    d = ImageDraw.Draw(m)
    s = lambda *v: [k * x for x in v]
    d.ellipse(s(372, 262, 652, 542), fill=255)
    d.rounded_rectangle(s(478, 500, 546, 790), 34 * k, fill=255)
    d.rounded_rectangle(s(512, 626, 634, 682), 20 * k, fill=255)
    d.rounded_rectangle(s(512, 716, 606, 772), 20 * k, fill=255)
    d.ellipse(s(446, 326, 578, 458), fill=0)
    m = m.resize((N, N), Image.LANCZOS)
    out = gradient('#5C6B84', '#36435A').convert('RGBA')
    out.putalpha(m)
    return out


KINDS = {
    'night': (('#1A2B4A', '#0A1222'), night),
    'ocean': (('#2F86FF', '#0A47C2'), white),
    'jade': (('#19B39C', '#0A6A5C'), white),
    'key': (('#FBFCFE', '#DFE6F0'), key),
}
SHARED = {'ocean': 'white', 'jade': 'white'}


def save(im, path, **x):
    path.parent.mkdir(parents=True, exist_ok=True)
    im.save(path, optimize=True, **x)


def rounded(im, size, radius):
    k = 4
    m = Image.new('L', (size * k, size * k))
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size * k - 1, size * k - 1], radius * size * k, fill=255)
    out = im.convert('RGBA').resize((size, size), Image.LANCZOS)
    out.putalpha(ImageChops.multiply(out.getchannel('A'), m.resize((size, size), Image.LANCZOS)))
    return out


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text('<?xml version="1.0" encoding="utf-8"?>\n' + text, 'utf8')


for name, ((a, b), draw) in KINDS.items():
    front, layer = draw(), SHARED.get(name, name)
    whole = gradient(a, b).convert('RGBA')
    # Lớp trên của Android thu vào 16% mỗi bên, xem ic_launcher.xml. Hai hệ kia thì logo to hơn một chút.
    whole.alpha_composite(front.resize((1420, 1420), Image.LANCZOS).crop((198, 198, 1222, 1222)))
    save(front.resize((288, 288), Image.LANCZOS), res / f'drawable-xxhdpi/ic_front_{layer}.png')
    if name == 'key':
        ink = Image.new('RGBA', (N, N), (0, 0, 0, 0))
        ink.putalpha(front.getchannel('A'))
        save(ink.resize((288, 288), Image.LANCZOS), res / 'drawable-xxhdpi/ic_mono_key.png')
    write(res / f'drawable/ic_back_{name}.xml', f'''<shape xmlns:android="http://schemas.android.com/apk/res/android">
    <gradient android:angle="315" android:startColor="{a}" android:endColor="{b}" />
</shape>
''')
    write(res / f'mipmap-anydpi-v26/ic_{name}.xml', f'''<!-- Vẽ bằng tool/ve-bieu-tuong.py. -->
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@drawable/ic_back_{name}" />
    <foreground>
        <inset android:drawable="@drawable/ic_front_{layer}" android:inset="16%" />
    </foreground>
    <monochrome>
        <inset android:drawable="@drawable/{'ic_mono_key' if name == 'key' else 'ic_launcher_monochrome'}" android:inset="16%" />
    </monochrome>
</adaptive-icon>
''')
    save(rounded(whole, 144, .22), res / f'mipmap-xxhdpi/ic_{name}.png')
    save(rounded(whole, 192, .24), root / f'assets/app-icons/{name}.png')
    folder = ios / f'AppIcon-{name.capitalize()}.appiconset'
    save(whole.convert('RGB'), folder / 'icon.png')
    (folder / 'Contents.json').write_text(json.dumps({
        'images': [{'filename': 'icon.png', 'idiom': 'universal', 'platform': 'ios', 'size': '1024x1024'}],
        'info': {'author': 'xcode', 'version': 1}}, indent=2) + '\n')
save(rounded(Image.open(root / 'assets/icon/icon.png'), 192, .24), root / 'assets/app-icons/white.png')
