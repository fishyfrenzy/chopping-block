#!/usr/bin/env python3
"""Generate crisp PSX-style pixel-art custom cursors for CHOPPING BLOCK.

Outputs 48x48 RGBA PNGs (drawn on a chunky 24x24 pixel art canvas, 2x nearest):
  - assets/ui/cursor_finger.png   (default cursor: severed pointing finger)
  - assets/ui/cursor_cleaver.png  (chop-select cursor: bloody butcher's cleaver)
"""

from pathlib import Path
from PIL import Image

OUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "ui"


def render_grid(grid: list[str], palette: dict[str, tuple[int, int, int, int]], scale: int = 2) -> Image.Image:
    h = len(grid)
    w = len(grid[0])
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = img.load()
    for y, row in enumerate(grid):
        assert len(row) == w, f"Row {y} length {len(row)} != {w}"
        for x, ch in enumerate(row):
            if ch != ".":
                px[x, y] = palette[ch]
    return img.resize((w * scale, h * scale), Image.NEAREST)


def build_finger_cursor() -> Image.Image:
    # 24x24 pixel art: severed finger pointing up-left (tip at ~3,3; bloody stump at bottom-right)
    # Palette keys:
    #   O = dark outline
    #   N = fingernail light
    #   n = fingernail shadow
    #   H = skin highlight
    #   S = skin midtone
    #   s = skin shadow
    #   k = knuckle crease
    #   B = bright blood / flesh stump
    #   b = dark dried blood
    #   W = exposed bone cross-section
    palette = {
        "O": (18, 12, 12, 255),
        "N": (236, 224, 206, 255),
        "n": (186, 168, 152, 255),
        "H": (222, 186, 156, 255),
        "S": (186, 144, 118, 255),
        "s": (134, 96, 78, 255),
        "k": (104, 68, 56, 255),
        "B": (188, 28, 26, 255),
        "b": (112, 14, 16, 255),
        "W": (235, 226, 208, 255),
    }

    grid = [
        "........................",
        "...OOO..................",
        "..ONNNO.................",
        ".ONNNNNHO...............",
        ".ONNNnHHHO..............",
        ".ONnnHHHSHO.............",
        "..OOHHSSSHHO............",
        "...OHHSSSkHHO...........",
        "...OSHSSkHSHHO..........",
        "....OSSHSSSHHSO.........",
        ".....OSSsSHSSSHO........",
        "......OSssSkSSSHO.......",
        ".......OSsskSSsSHO......",
        "........OSssSSssSBO.....",
        ".........OSssSssbBBO....",
        "..........OSsssbbWBBO...",
        "...........OOsbbWWBBO...",
        "............ObbBWWBBO...",
        ".............ObbBBBBO...",
        "..............ObBbBO....",
        "...............OO.ObO...",
        "..................ObO...",
        "...................O....",
        "........................",
    ]
    return render_grid(grid, palette, scale=2)


def build_cleaver_cursor() -> Image.Image:
    # 24x24 pixel art: butcher's cleaver angled diagonally (sharp blade corner at top-left ~3,3)
    # Palette keys:
    #   O = dark outline
    #   E = razor edge glint (bright silver)
    #   M = steel midtone
    #   m = tarnished steel dark
    #   B = fresh blood on edge
    #   b = dark dried blood
    #   W = wood handle highlight
    #   w = wood handle shadow
    #   R = brass rivet
    palette = {
        "O": (16, 12, 12, 255),
        "E": (228, 232, 236, 255),
        "M": (152, 158, 164, 255),
        "m": (96, 100, 108, 255),
        "B": (186, 24, 24, 255),
        "b": (110, 14, 16, 255),
        "W": (146, 92, 54, 255),
        "w": (88, 52, 30, 255),
        "R": (212, 178, 96, 255),
    }

    grid = [
        "........................",
        "........OOO.............",
        ".......OmmMO............",
        "......OmMmMMO...........",
        ".....OmMOOmmMO..........",
        "....OmMO.OmMmMO.........",
        "...OmMMOOmMMmMMO........",
        "..OEmMMMMMMMmMMMO.......",
        ".OEBmMMMMMMMMmMMMO......",
        ".OEBbMMMMMMMmMMMMO......",
        "..OEBbMMMMMmMMMMMO......",
        "...OEBbMMMMMMMMmO.......",
        "....OEbBMMMMMMmO........",
        ".....OEBMMMMmmO.........",
        "......OEBmmWWwO.........",
        ".......OObWWwRwO........",
        "........OOWWwWwO........",
        ".........OOWWwWwO.......",
        "..........OOWwRwO.......",
        "...........OOWWwO.......",
        "............OOWwO.......",
        ".............OOO........",
        "........................",
        "........................",
    ]
    return render_grid(grid, palette, scale=2)


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    finger = build_finger_cursor()
    cleaver = build_cleaver_cursor()
    finger.save(OUT_DIR / "cursor_finger.png")
    cleaver.save(OUT_DIR / "cursor_cleaver.png")
    print(f"Generated cursors in {OUT_DIR}:")
    print("  - cursor_finger.png", finger.size)
    print("  - cursor_cleaver.png", cleaver.size)


if __name__ == "__main__":
    main()
