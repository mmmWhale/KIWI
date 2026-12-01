"""Generate Duo's paired TrueType layers and embed them in the offline preview.

Run with Python and fonttools installed. Both targets bundle the generated
fonts so that WidgetKit can render changing dates and timers as native Text.
"""

from base64 import b64encode
from pathlib import Path
import re

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen


ROOT = Path(__file__).resolve().parents[1]
PITCH = 120
SIDE = 90
RADIUS = 19
# A digit has five columns and two blank columns between adjacent cell banks.
ROWS = {
    "0": (14, 17, 17, 17, 17, 17, 14),
    "1": (4, 12, 4, 4, 4, 4, 14),
    "2": (14, 17, 1, 2, 4, 8, 31),
    "3": (30, 1, 1, 14, 1, 1, 30),
    "4": (2, 6, 10, 18, 31, 2, 2),
    "5": (31, 16, 16, 30, 1, 1, 30),
    "6": (14, 16, 16, 30, 17, 17, 14),
    "7": (31, 1, 2, 4, 8, 8, 8),
    "8": (14, 17, 17, 14, 17, 17, 14),
    "9": (14, 17, 17, 15, 1, 1, 14),
    ":": (0, 0, 1, 0, 1, 0, 0),
    "%": (25, 26, 2, 4, 8, 11, 19),
    "°": (6, 9, 9, 6, 0, 0, 0),
    "-": (0, 0, 0, 14, 0, 0, 0),
    "—": (0, 0, 0, 31, 0, 0, 0),
    ".": (0, 0, 0, 0, 0, 0, 1),
    ",": (0, 0, 0, 0, 0, 1, 2),
    " ": (0,) * 7,
}
WIDTHS = {":": 1, ".": 1, ",": 2, " ": 2, "°": 4}


def cell(pen, x, y):
    right, top = x + SIDE, y + SIDE
    pen.moveTo((x + RADIUS, top))
    pen.lineTo((right - RADIUS, top))
    pen.qCurveTo((right, top), (right, top - RADIUS))
    pen.lineTo((right, y + RADIUS))
    pen.qCurveTo((right, y), (right - RADIUS, y))
    pen.lineTo((x + RADIUS, y))
    pen.qCurveTo((x, y), (x, y + RADIUS))
    pen.lineTo((x, top - RADIUS))
    pen.qCurveTo((x, top), (x + RADIUS, top))
    pen.closePath()


def build(grid):
    family = "Duo Matrix Grid" if grid else "Duo Matrix"
    basename = family.replace(" ", "")
    names = {ord(ch): f"uni{ord(ch):04X}" for ch in ROWS}
    font = FontBuilder(1000, isTTF=True)
    font.setupGlyphOrder([".notdef", *names.values()])
    font.setupCharacterMap(names)
    glyphs = {".notdef": TTGlyphPen(None).glyph()}
    metrics = {".notdef": (600, 0)}
    for ch, rows in ROWS.items():
        pen = TTGlyphPen(None)
        cols = WIDTHS.get(ch, 5)
        # Punctuation has a narrower side bearing to keep HH:mm together.
        gap = PITCH * 2 if cols >= 4 else PITCH
        left = (PITCH - SIDE + gap) // 2
        xs = []
        for row_index, bits in enumerate(rows):
            for col in range(cols):
                if (grid and ch != " ") or bits & (1 << (cols - col - 1)):
                    x = left + PITCH * col
                    cell(pen, x, 70 + PITCH * (6 - row_index))
                    xs.append(x)
        name = names[ord(ch)]
        glyphs[name] = pen.glyph()
        metrics[name] = (cols * PITCH + gap, min(xs, default=0))
    font.setupGlyf(glyphs)
    font.setupHorizontalMetrics(metrics)
    font.setupHorizontalHeader(ascent=910, descent=-90)
    font.setupNameTable(dict(familyName=family, styleName="Regular",
                             uniqueFontIdentifier=f"{basename}-Regular-2.0",
                             fullName=f"{family} Regular", psName=f"{basename}-Regular",
                             version="Version 2.000"))
    font.setupOS2(sTypoAscender=910, sTypoDescender=-90, usWinAscent=910, usWinDescent=90)
    font.setupPost()
    font.setupMaxp()
    font.font["head"].fontRevision = 2.0
    font.font.recalcTimestamp = False
    font.font["head"].created = font.font["head"].modified = 3857846400
    path = ROOT / "Resources" / f"{basename}.ttf"
    font.save(path)
    return path


if __name__ == "__main__":
    preview = ROOT / "Duo-Simulator.html"
    html = preview.read_text(encoding="utf-8")
    for grid, alias in [(False, "Matrix"), (True, "MatrixGrid")]:
        data = b64encode(build(grid).read_bytes()).decode("ascii")
        pattern = rf'(font-family:{alias};src:url\(")[^"]+("\))'
        html, replaced = re.subn(pattern, rf"\g<1>data:font/ttf;base64,{data}\2", html)
        if replaced != 1:
            raise ValueError(f"Expected one {alias} face in {preview.name}")
    preview.write_text(html, encoding="utf-8")
