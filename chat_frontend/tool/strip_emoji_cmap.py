"""Gỡ các codepoint emoji khỏi cmap của Inter.

Vì sao: Flutter chỉ dùng fontFamilyFallback khi font chính THIẾU glyph. Inter có
sẵn glyph đen-trắng cho ❤ ♥ ☀ ⚠ ... nên nó luôn thắng Apple Color Emoji và
emoji hiện ra màu đen. Gỡ mapping khỏi cmap = font "không biết" ký tự đó → engine
fallback sang font emoji màu của hệ điều hành.

Chỉ gỡ ký tự có Emoji_Presentation (biến thể màu khi kèm VS16). Giữ nguyên các
ký hiệu văn bản thuần: © ® ™ ✓ ✗ ★ ☆ → ← ≠ ≤ ₫ …
"""

import sys
from fontTools.ttLib import TTFont

EMOJI_CODEPOINTS = [
    0x203C,  # ‼️
    0x2049,  # ⁉️
    0x2194, 0x2195, 0x2196, 0x2197, 0x2198, 0x2199,  # ↔️ ↕️ ↖️ ↗️ ↘️ ↙️
    0x21A9, 0x21AA,  # ↩️ ↪️
    0x25AA,  # ▪️
    0x25B6, 0x25C0,  # ▶️ ◀️
    0x2600,  # ☀️
    0x2665,  # ♥️
    0x26A0,  # ⚠️
    0x2764,  # ❤️  ← thủ phạm chính
    0x2B06,  # ⬆️
    0x2B1C,  # ⬜
]


def strip_emoji_from_cmap(font_path):
    font = TTFont(font_path)
    removed = set()
    for subtable in font["cmap"].tables:
        for codepoint in EMOJI_CODEPOINTS:
            if codepoint in subtable.cmap:
                del subtable.cmap[codepoint]
                removed.add(codepoint)
    font.save(font_path)
    return removed


for path in sys.argv[1:]:
    removed = strip_emoji_from_cmap(path)
    chars = " ".join(chr(cp) for cp in sorted(removed))
    print(f"{path.split('/')[-1]}: gỡ {len(removed)} codepoint  {chars}")
