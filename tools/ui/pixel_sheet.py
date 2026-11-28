# Draws the Pixel Arcade UI images (client/Style) as PNGs, no libraries needed:
#   pixel_sheet.png  every 12 x 12 pixel icon, 4 texels per art pixel, in 48 px cells on a 64 px pitch
#                    (one-colour icons are white so the game tints them; their "p" pixels are 55 % white and
#                    their "o" pixels are holes; "carGlass" is the car's windows alone)
#   pixel_dots.png   the dot grid tile laid over sky panels (one white dot per 12 x 12 layout px)
#   pixel_bulbs.png  the event sign's bulb row tile (one white bulb per 18 x 6 layout px, tinted yellow)
# The cell order here must match src/shared/Config/Icons.luau (PixelCells): the script prints that table.
#   python3 tools/ui/pixel_sheet.py <out_dir>
import pathlib
import struct
import sys
import zlib

TEXELS = 4  # per art pixel
CELL = 12 * TEXELS
PITCH = 64
COLUMNS = 8
SHEET = 512

# fixed colours of the full-colour icons
PAL = {
    "k": 0x16161C, "w": 0xFFFFFF, "y": 0xFFE066, "Y": 0xC9A400, "r": 0xF0475A, "R": 0x9C1D2C,
    "g": 0x55CC3A, "G": 0x2F8A1C, "b": 0x2FB2F2, "B": 0x1A6FA8, "n": 0xFFAE1F, "N": 0xB86A00,
    "c": 0xC9CDD8, "C": 0x7F869A, "s": 0xFFCC99, "v": 0x9B6BFF,
}

# "." empty, "#" the tint colour, "o" a hole (the surface behind shows), "p" the tint at 55 %; other letters are PAL
ICONS = {
    "car": [
        "............", "............", "...#####....", "..#o#oo#....",
        ".#########..", "###########.", "############", "############",
        "..##....##..", "..##....##..", "............", "............",
    ],
    "bag": [
        "....####....", "...#....#...", "...#....#...", ".##########.",
        ".##########.", ".##########.", ".####oo####.", ".####oo####.",
        ".##########.", ".##########.", "..########..", "............",
    ],
    "flag": [
        ".########...", ".#########..", ".##########.", ".#########..",
        ".########...", ".#..........", ".#..........", ".#..........",
        ".#..........", ".#..........", "###.........", "............",
    ],
    "map": [
        "............", "####pppp####", "####pppp##o#", "####pppp#o##",
        "####poop####", "###opppp####", "##o#pppp####", "#o##pppp####",
        "####pppp####", "####pppp####", "............", "............",
    ],
    "people": [
        "..##....pp..", ".####..pppp.", ".####..pppp.", "..##....pp..",
        "............", ".####..pppp.", "######pppppp", "######pppppp",
        "######pppppp", "............", "............", "............",
    ],
    "gear": [
        ".....##.....", ".#..####..#.", ".##########.", "..###..###..",
        ".###....###.", "####....####", "####....####", ".###....###.",
        "..###..###..", ".##########.", ".#..####..#.", ".....##.....",
    ],
    "check": [
        "............", "..........##", ".........###", "........###.",
        "##.....###..", "###...###...", ".###.###....", "..#####.....",
        "...###......", "....#.......", "............", "............",
    ],
    "x": [
        "............", ".##......##.", ".###....###.", "..###..###..",
        "...######...", "....####....", "....####....", "...######...",
        "..###..###..", ".###....###.", ".##......##.", "............",
    ],
    "lock": [
        "....####....", "...#....#...", "..#......#..", "..#......#..",
        ".##########.", ".##########.", ".####oo####.", ".####oo####.",
        ".#####o####.", ".##########.", ".##########.", "............",
    ],
    "horn": [
        "............", "......#.....", ".....##..#..", "..#####...#.",
        "..#####.#.#.", "..#####.#.#.", "..#####.#.#.", "..#####...#.",
        ".....##..#..", "......#.....", "............", "............",
    ],
    "eye": [
        "............", "............", "...######...", "..##....##..",
        ".##..##..##.", "##..####..##", "##..####..##", ".##..##..##.",
        "..##....##..", "...######...", "............", "............",
    ],
    "play": [
        "............", "...#........", "...##.......", "...###......",
        "...####.....", "...#####....", "...#####....", "...####.....",
        "...###......", "...##.......", "...#........", "............",
    ],
    "plus": [
        "............", "....####....", "....####....", "....####....",
        ".##########.", ".##########.", ".##########.", ".##########.",
        "....####....", "....####....", "....####....", "............",
    ],
    "minus": [
        "............", "............", "............", "............",
        ".##########.", ".##########.", ".##########.", ".##########.",
        "............", "............", "............", "............",
    ],
    "music": [
        "....######..", "....######..", "....#....#..", "....#....#..",
        "....#....#..", "....#....#..", "..###..###..", ".####.####..",
        ".####.####..", "..##...##...", "............", "............",
    ],
    "pin": [
        "....####....", "...######...", "..###oo###..", "..##oooo##..",
        "..###oo###..", "...######...", "...######...", "....####....",
        "....####....", ".....##.....", ".....##.....", "............",
    ],
    "up": [
        "............", ".....##.....", "....####....", "...######...",
        "..########..", ".....##.....", ".....##.....", ".....##.....",
        ".....##.....", ".....##.....", ".....##.....", "............",
    ],
    "drop": [
        ".....##.....", ".....##.....", "....####....", "....####....",
        "...######...", "..########..", "..###o####..", "..##oo####..",
        "..########..", "...######...", "....####....", "............",
    ],
    "star": [
        ".....##.....", ".....##.....", "....####....", "############",
        ".##########.", "..########..", "...######...", "...######...",
        "..###..###..", "..##....##..", ".##......##.", "............",
    ],
    "person": [
        "....####....", "....####....", "....####....", "............",
        "...######...", "..########..", "..#.####.#..", "....####....",
        "....#..#....", "...##..##...", "...#....#...", "............",
    ],
    "boom": [
        "#....#....#.", ".#...#...#..", "..#.###.#...", "...#####....",
        "#.#######.#.", "..#######...", "..#######...", "...#####....",
        "..#.###.#...", ".#...#...#..", "#....#....#.", "............",
    ],
    "bolt": [
        ".....####...", "....####....", "...####.....", "..########..",
        ".....####...", "....####....", "...####.....", "..###.......",
        ".##.........", "#...........", "............", "............",
    ],
    "clock": [
        "...######...", "..##....##..", ".##...#..##.", "##....#...##",
        "#.....#....#", "#.....####.#", "#..........#", "##........##",
        ".##......##.", "..##....##..", "...######...", "............",
    ],
    "cup": [
        ".##########.", "############", "#.########.#", "#.########.#",
        ".##########.", "..########..", "....####....", ".....##.....",
        ".....##.....", "...######...", "...######...", "............",
    ],
    "stuck": [
        "............", "..#######...", ".##.....##..", ".#..###..#..",
        "....###.##..", "...###..#...", "...##.......", "...##.......",
        "............", "...##.......", "...##.......", "............",
    ],
    "left": [
        "............", "........#...", ".......##...", "......###...",
        ".....####...", "....#####...", "....#####...", ".....####...",
        "......###...", ".......##...", "........#...", "............",
    ],
    "coin": [
        "...kkkkkk...", "..kyyyyyyk..", ".kyywyyyyYk.", "kyywyyyyyyYk",
        "kyyyyYYyyyYk", "kyyyyYYyyyYk", "kyyyyYYyyyYk", "kyyyyYYyyyYk",
        "kyyyyyyyyyYk", ".kyyyyyyYYk.", "..kYYYYYYk..", "...kkkkkk...",
    ],
    "cash": [
        "............", "............", "kkkkkkkkkkkk", "kggggggggggk",
        "kgGggGGggGgk", "kggggGGggggk", "kgGggGGggGgk", "kggggggggggk",
        "kGGGGGGGGGGk", "kkkkkkkkkkkk", "............", "............",
    ],
    "gift": [
        "...yy..yy...", "....yyyy....", "kkkkkyykkkkk", "krrrryyrrrrk",
        "kkkkkyykkkkk", ".krrryyrrrk.", ".krrryyrrrk.", ".krrryyrrrk.",
        ".kRRRyyRRRk.", ".kkkkkkkkkk.", "............", "............",
    ],
    "chest": [
        "............", "..kkkkkkkk..", ".kNNNNNNNNk.", "kNnnnnnnnnNk",
        "kkkkkyykkkkk", "kNnnnyynnnNk", "kNnnnkknnnNk", "kNnnnnnnnnNk",
        "kNNNNNNNNNNk", "kkkkkkkkkkkk", "............", "............",
    ],
    "trophy": [
        ".yyyyyyyyyy.", "yyyyyyyyyyyy", "y.yywyyyyy.y", "y.yywyyyyy.y",
        ".yyyyyyyyyy.", "..yyyyyyYY..", "....yyYY....", ".....YY.....",
        ".....YY.....", "...kkkkkk...", "...kCCCCk...", "...kkkkkk...",
    ],
    "crown": [
        "............", "............", "y....yy....y", "yy..yyyy..yy",
        "yyyyyyyyyyyy", "yyyyyyyyyyyy", "yyryyyyyyryy", "yyyyyyyyyyyy",
        "YYYYYYYYYYYY", "............", "............", "............",
    ],
    "cstar": [
        ".....yy.....", ".....yy.....", "....yyyy....", "yyyyyyyyyyyy",
        ".yyyywyyyyy.", "..yyyyyyyY..", "...yyyyyY...", "...yyyyyY...",
        "..yyY..yyY..", "..yY....yY..", ".yY......yY.", "............",
    ],
    "arrowme": [
        ".....nn.....", "....nnnn....", "....nnnn....", "...nnnnnn...",
        "...nnnnnn...", "..nnnnnnnn..", "..nnnnnnnn..", ".nnnnnnnnnn.",
        ".nnnn..nnnn.", "nnn......nnn", "nn........nn", "............",
    ],
    "pinf": [
        "....kkkk....", "...kyyyyk...", "..kyywyyyk..", "..kyyyyyyk..",
        "..kyyyyyyk..", "...kyyyyk...", "....kyyk....", "....kyyk....",
        ".....kk.....", ".....kk.....", "............", "............",
    ],
    "pinw": [
        "............", "............", "....kkkk....", "...kwwwwk...",
        "...kwwwwk...", "...kwwwwk...", "....kwwk....", ".....kk.....",
        "............", "............", "............", "............",
    ],
    "head": [
        "..kkkkkkkk..", ".kssssssssk.", ".kskkssskks.", ".kskkssskks.",
        ".kssssssssk.", ".kssskksssk.", ".ksssssssk..", ".kkkkkkkkkk.",
        "............", "............", "............", "............",
    ],
}


def png(path: pathlib.Path, width: int, height: int, pixels: list) -> None:
    """Write RGBA rows (lists of (r, g, b, a)) as a PNG."""
    raw = bytearray()
    for row in pixels:
        raw.append(0)
        for px in row:
            raw.extend(px)

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    head = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", head) + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
                     + chunk(b"IEND", b""))


def blank(width: int, height: int) -> list:
    return [[(0, 0, 0, 0)] * width for _ in range(height)]


def texel(ch: str):
    if ch == "#":
        return (255, 255, 255, 255)
    if ch == "p":
        return (255, 255, 255, 140)
    if ch in PAL:
        c = PAL[ch]
        return (c >> 16 & 255, c >> 8 & 255, c & 255, 255)
    return None


def main() -> None:
    out = pathlib.Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    cells = dict(ICONS)
    cells["carGlass"] = ["".join("#" if ch == "o" else "." for ch in row) for row in ICONS["car"]]
    sheet = blank(SHEET, SHEET)
    lines = []
    mono = []
    for i, (name, rows) in enumerate(cells.items()):
        col, row = i % COLUMNS, i // COLUMNS
        if all(ch in ".#op" for r in rows for ch in r):
            mono.append(name)
        for y, r in enumerate(rows):
            for x, ch in enumerate(r):
                px = texel(ch)
                if px is None:
                    continue
                for dy in range(TEXELS):
                    for dx in range(TEXELS):
                        sheet[row * PITCH + y * TEXELS + dy][col * PITCH + x * TEXELS + dx] = px
        lines.append(f"\t\t{name} = {{ {col}, {row} }},")
    png(out / "pixel_sheet.png", SHEET, SHEET, sheet)

    dots = blank(12 * TEXELS, 12 * TEXELS)
    for y in range(TEXELS):
        for x in range(TEXELS):
            dots[TEXELS + y][TEXELS + x] = (255, 255, 255, 255)
    png(out / "pixel_dots.png", 12 * TEXELS, 12 * TEXELS, dots)

    bulbs = blank(18 * TEXELS, 6 * TEXELS)
    for y in range(6 * TEXELS):
        for x in range(6 * TEXELS):
            bulbs[y][x] = (255, 255, 255, 255)
    png(out / "pixel_bulbs.png", 18 * TEXELS, 6 * TEXELS, bulbs)

    print("\tPixelCells = table.freeze({")
    print("\n".join(lines))
    print("\t} :: { [string]: { number } }),")
    print("\tPixelTint = table.freeze({ " + ", ".join(f"{n} = true" for n in mono) + " }),")


if __name__ == "__main__":
    main()
