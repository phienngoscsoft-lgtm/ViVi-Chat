#!/usr/bin/env python3
"""Sinh toàn bộ logo / icon ViVi Chat cho mọi nền tảng từ một nguồn hình học.

Vì sao là script thay vì file thiết kế: máy dev không có sẵn trình render SVG,
và logo chỉ gồm vài hình cơ bản (bong bóng chat + chữ "Vi"), nên vẽ thẳng bằng
Pillow ở độ phân giải cao rồi thu nhỏ cho từng kích thước. Muốn chỉnh logo →
sửa hằng số bên dưới rồi chạy lại:

    cd chat_frontend && python3 tool/generate_brand_assets.py
"""

import math
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent

# Vẽ ở 4096px rồi thu nhỏ (LANCZOS) để mép tròn mượt, không răng cưa.
MASTER_SIZE = 4096

# Màu thương hiệu — trùng AppColors.brandBlue (#0077C3).
BRAND_BLUE = (0, 119, 195)
GRADIENT_TOP = (34, 160, 235)
GRADIENT_BOTTOM = (0, 92, 168)
ACCENT_AMBER = (255, 184, 28)
WHITE = (255, 255, 255)
BLACK = (0, 0, 0)

# Hình học logo, toạ độ chuẩn hoá trong khung vuông 0..1.
BUBBLE_CENTER = (0.5, 0.48)
BUBBLE_RADIUS = 0.30
BUBBLE_TAIL = [(0.39, 0.75), (0.20, 0.80), (0.235, 0.62)]
GLYPH_STROKE = 0.068
GLYPH_V = [(0.355, 0.375), (0.445, 0.585), (0.535, 0.375)]
GLYPH_I_STEM = [(0.645, 0.475), (0.645, 0.585)]
GLYPH_I_DOT = (0.645, 0.375)
# Khung bao của bong bóng (kể cả đuôi) — dùng để căn giữa khi chỉ cần dấu logo.
MARK_BOUNDS = (0.20, 0.18, 0.80, 0.80)


def _px(point, size, scale=1.0, offset=(0.0, 0.0)):
    x, y = point
    return ((x * scale + offset[0]) * size, (y * scale + offset[1]) * size)


def _thick_polyline(draw, points, width, fill):
    """Nét dày bo tròn hai đầu và các góc gãy.

    Không dùng draw.line(width=...) vì nét rộng của Pillow lệch vài px so với đầu
    tròn, lòi mấu ở mép; dựng mỗi đoạn thành hình chữ nhật xoay cho khớp tuyệt đối.
    """
    radius = width / 2
    for (x1, y1), (x2, y2) in zip(points, points[1:]):
        length = math.hypot(x2 - x1, y2 - y1)
        nx, ny = -(y2 - y1) / length * radius, (x2 - x1) / length * radius
        draw.polygon(
            [(x1 + nx, y1 + ny), (x2 + nx, y2 + ny), (x2 - nx, y2 - ny), (x1 - nx, y1 - ny)],
            fill=fill,
        )
    for x, y in points:
        draw.ellipse((x - radius, y - radius, x + radius, y + radius), fill=fill)


def _draw_mark(image, bubble_fill, glyph_fill, dot_fill, scale=1.0, offset=(0, 0)):
    """Bong bóng chat + chữ "Vi" bên trong.

    glyph_fill/dot_fill = None nghĩa là đục trong suốt (bản đơn sắc cho splash/tray).
    """
    size = image.width
    draw = ImageDraw.Draw(image)
    cx, cy = _px(BUBBLE_CENTER, size, scale, offset)
    radius = BUBBLE_RADIUS * scale * size
    draw.ellipse((cx - radius, cy - radius, cx + radius, cy + radius), fill=bubble_fill)
    draw.polygon([_px(p, size, scale, offset) for p in BUBBLE_TAIL], fill=bubble_fill)

    glyph = Image.new("L", image.size, 0)
    glyph_draw = ImageDraw.Draw(glyph)
    dot = Image.new("L", image.size, 0)
    dot_draw = ImageDraw.Draw(dot)
    stroke = GLYPH_STROKE * scale * size
    _thick_polyline(glyph_draw, [_px(p, size, scale, offset) for p in GLYPH_V], stroke, 255)
    _thick_polyline(glyph_draw, [_px(p, size, scale, offset) for p in GLYPH_I_STEM], stroke, 255)
    dx, dy = _px(GLYPH_I_DOT, size, scale, offset)
    dot_radius = stroke * 0.6
    dot_draw.ellipse((dx - dot_radius, dy - dot_radius, dx + dot_radius, dy + dot_radius), fill=255)

    for mask, fill in ((glyph, glyph_fill), (dot, dot_fill)):
        if fill is None:
            image.putalpha(Image.composite(Image.new("L", image.size, 0), image.getchannel("A"), mask))
        else:
            image.paste(Image.new("RGBA", image.size, fill + (255,)), (0, 0), mask)


def _gradient_background(size):
    top = Image.new("RGBA", (size, size), GRADIENT_TOP + (255,))
    bottom = Image.new("RGBA", (size, size), GRADIENT_BOTTOM + (255,))
    ramp = Image.linear_gradient("L").resize((size, size))
    return Image.composite(bottom, top, ramp)


def _rounded_mask(size, inset_ratio, corner_ratio):
    mask = Image.new("L", (size, size), 0)
    inset = size * inset_ratio
    ImageDraw.Draw(mask).rounded_rectangle(
        (inset, inset, size - inset, size - inset), radius=size * corner_ratio, fill=255
    )
    return mask


def _clip(image, mask):
    clipped = Image.new("RGBA", image.size, (0, 0, 0, 0))
    clipped.paste(image, (0, 0), mask)
    return clipped


def _mark_fitting(fill_ratio):
    """scale/offset để khung MARK_BOUNDS chiếm fill_ratio cạnh khung và nằm giữa."""
    left, top, right, bottom = MARK_BOUNDS
    scale = fill_ratio / max(right - left, bottom - top)
    offset_x = 0.5 - (left + right) / 2 * scale
    offset_y = 0.5 - (top + bottom) / 2 * scale
    return scale, (offset_x, offset_y)


def build_full_bleed_icon(mark_scale=1.0):
    """Icon vuông kín nền xanh — iOS, Android, web, logo trong app."""
    image = _gradient_background(MASTER_SIZE)
    offset = ((1 - mark_scale) / 2, (1 - mark_scale) / 2)
    _draw_mark(image, WHITE, BRAND_BLUE, ACCENT_AMBER, scale=mark_scale, offset=offset)
    return image


def build_round_icon():
    return _clip(build_full_bleed_icon(mark_scale=0.92), _circle_mask(MASTER_SIZE))


def _circle_mask(size):
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, size, size), fill=255)
    return mask


def build_rounded_icon(inset_ratio, corner_ratio):
    """Icon bo góc có lề trong suốt — macOS (theo lưới Big Sur), Windows, favicon."""
    content = 1 - 2 * inset_ratio
    icon = build_full_bleed_icon(mark_scale=content)
    return _clip(icon, _rounded_mask(MASTER_SIZE, inset_ratio, corner_ratio))


def build_mono_mark(color, fill_ratio):
    """Bong bóng một màu, chữ đục trong suốt — splash (trắng) và tray (đen)."""
    image = Image.new("RGBA", (MASTER_SIZE, MASTER_SIZE), (0, 0, 0, 0))
    scale, offset = _mark_fitting(fill_ratio)
    _draw_mark(image, color, None, None, scale=scale, offset=offset)
    return image


def build_color_mark():
    """Bong bóng xanh, chữ trắng, nền trong suốt — logo rời (assets/app_logo.png)."""
    image = Image.new("RGBA", (MASTER_SIZE, MASTER_SIZE), (0, 0, 0, 0))
    scale, offset = _mark_fitting(0.96)
    _draw_mark(image, BRAND_BLUE, WHITE, ACCENT_AMBER, scale=scale, offset=offset)
    return image


def save(image, relative_path, size, opaque=False):
    path = ROOT / relative_path
    path.parent.mkdir(parents=True, exist_ok=True)
    resized = image.resize((size, size), Image.LANCZOS)
    if opaque:
        resized = resized.convert("RGB")
    resized.save(path, optimize=True)


def save_ico(image, relative_path):
    sizes = [16, 24, 32, 48, 64, 128, 256]
    base = image.resize((256, 256), Image.LANCZOS)
    base.save(ROOT / relative_path, sizes=[(s, s) for s in sizes])


def main():
    full = build_full_bleed_icon()
    maskable = build_full_bleed_icon(mark_scale=0.80)  # vùng an toàn maskable = 80%
    round_icon = build_round_icon()
    macos = build_rounded_icon(inset_ratio=100 / 1024, corner_ratio=185 / 1024)
    windows = build_rounded_icon(inset_ratio=0.03, corner_ratio=0.22)
    splash = build_mono_mark(WHITE, fill_ratio=0.82)
    tray = build_mono_mark(BLACK, fill_ratio=0.96)

    save(full, "assets/app_icon.png", 1024)
    save(build_color_mark(), "assets/app_logo.png", 1024)
    save(splash, "assets/splash_logo.png", 480)
    save(tray, "assets/tray_icon.png", 64)
    save_ico(windows, "assets/app_icon.ico")
    save_ico(windows, "windows/runner/resources/app_icon.ico")

    # Web
    save(windows, "web/favicon.png", 64)
    save(full, "web/icons/Icon-192.png", 192)
    save(full, "web/icons/Icon-512.png", 512)
    save(maskable, "web/icons/Icon-maskable-192.png", 192)
    save(maskable, "web/icons/Icon-maskable-512.png", 512)
    save(splash, "web/splash/splash_logo.png", 360)

    # Android — launcher + splash (Android 12 chỉ hiện phần giữa 2/3 của icon).
    android_res = "android/app/src/main/res"
    densities = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
    android12_splash = Image.new("RGBA", (MASTER_SIZE, MASTER_SIZE), (0, 0, 0, 0))
    inner = MASTER_SIZE * 720 // 1152
    android12_splash.paste(
        splash.resize((inner, inner), Image.LANCZOS),
        ((MASTER_SIZE - inner) // 2, (MASTER_SIZE - inner) // 2),
    )
    for name, factor in densities.items():
        save(full, f"{android_res}/mipmap-{name}/ic_launcher.png", round(48 * factor))
        save(round_icon, f"{android_res}/mipmap-{name}/ic_launcher_round.png", round(48 * factor))
        save(splash, f"{android_res}/drawable-{name}/splash_logo.png", round(120 * factor))
        save(android12_splash, f"{android_res}/drawable-{name}/splash_logo_android12.png", round(288 * factor))

    # iOS — App Store không nhận icon có kênh alpha.
    ios_icons = "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    for points, scales in {
        20: (1, 2, 3), 29: (1, 2, 3), 40: (1, 2, 3), 50: (1, 2), 57: (1, 2),
        60: (2, 3), 72: (1, 2), 76: (1, 2), 83.5: (2,), 1024: (1,),
    }.items():
        label = f"{points:g}x{points:g}"
        for factor in scales:
            save(full, f"{ios_icons}/Icon-App-{label}@{factor}x.png", round(points * factor), opaque=True)
    launch = "ios/Runner/Assets.xcassets/LaunchImage.imageset"
    save(splash, f"{launch}/LaunchImage.png", 120)
    save(splash, f"{launch}/LaunchImage@2x.png", 240)
    save(splash, f"{launch}/LaunchImage@3x.png", 360)

    # macOS
    for folder in ("AppIcon.appiconset", "AppIcon.appiconset.backup"):
        for size in (16, 32, 64, 128, 256, 512, 1024):
            save(macos, f"macos/Runner/Assets.xcassets/{folder}/app_icon_{size}.png", size)


if __name__ == "__main__":
    main()
