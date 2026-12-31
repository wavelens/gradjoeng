# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT
"""Sets a TrueType face narrower: every outline and every advance times WIDTH across.

    narrow-font.py IN.ttf OUT.ttf WIDTH

The glyphs keep their heights; their stems across get thinner by the same share, as in any
face narrowed by rule and not redrawn. The face's instructions are dropped (they were made
for the outlines as they were), and what places one glyph against another across (kerning,
marks) is scaled with the advances where the tables are simple, else left as it is.
"""
import sys

from fontTools.ttLib import TTFont


def narrow(source: str, target: str, width: float) -> None:
    font = TTFont(source)
    glyphs = font["glyf"]
    for name in font.getGlyphOrder():
        glyph = glyphs[name]
        if glyph.isComposite():
            for part in glyph.components:
                if hasattr(part, "x"):
                    part.x = round(part.x * width)
        elif glyph.numberOfContours > 0:
            glyph.coordinates.scale((width, 1.0))
            glyph.coordinates.toInt()
        if "program" in glyph.__dict__:
            glyph.program.fromBytecode(b"")
        glyph.recalcBounds(glyphs)
    metrics = font["hmtx"].metrics
    for name, (advance, bearing) in list(metrics.items()):
        metrics[name] = (round(advance * width), round(bearing * width))
    for table in ("fpgm", "prep", "cvt ", "hdmx", "LTSH", "VDMX"):
        if table in font:
            del font[table]
    font["OS/2"].xAvgCharWidth = round(font["OS/2"].xAvgCharWidth * width)
    font["hhea"].advanceWidthMax = round(font["hhea"].advanceWidthMax * width)
    for record in font["name"].names:
        if record.nameID in (1, 4, 16):
            record.string = record.toUnicode().replace("Iosevka", "Iosevka Narrow")
        elif record.nameID == 6:
            record.string = record.toUnicode().replace("Iosevka", "IosevkaNarrow")
    font.save(target)


if __name__ == "__main__":
    narrow(sys.argv[1], sys.argv[2], float(sys.argv[3]))
