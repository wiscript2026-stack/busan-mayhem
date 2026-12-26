"""Regenerate the two static Korean faces used by the port (requires fontTools)."""
from pathlib import Path
from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

ROOT = Path(__file__).resolve().parents[1]
NATIVE = ROOT.parent / "native"
OUT = ROOT / "SourceArt"


def fonts():
    # Keep every Hangul syllable for dynamic place names, as well as UI punctuation.
    codepoints = set(range(0x20, 0x100)) | set(range(0xac00, 0xd7a4))
    for src in NATIVE.rglob("*.gd"):
        codepoints.update(map(ord, src.read_text(encoding="utf-8")))
    for weight in (650, 900):
        face = TTFont(NATIVE / "art/Korean.ttf")
        keep = subset.Subsetter()
        keep.populate(unicodes=codepoints)
        keep.subset(face)
        instantiateVariableFont(face, {"wght": weight}, inplace=True)
        face.save(OUT / f"BusanUI{weight}.ttf")


if __name__ == "__main__":
    fonts()
