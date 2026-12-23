#!/usr/bin/env python3
"""Draws the window people see when they open TapCap's disk image, and saves how Finder lays it out.

    Scripts/make-disk-image-layout.py

Writes Background.tiff and DS_Store in Scripts/DiskImage, which make-release.sh puts in the disk image. Run it again
to change the window. Needs rsvg-convert (from librsvg), and no disk image named TapCap open.

Finder saves a window's layout in a file named .DS_Store. This writes that file itself, so it doesn't need permission
to control Finder. The format isn't documented by Apple; this one worked out what's in it:
https://metacpan.org/dist/Mac-Finder-DSStore/view/DSStoreFormat.pod
"""

import ctypes
import plistlib
import struct
import subprocess
import tempfile
from pathlib import Path

OUTPUT = Path(__file__).resolve().parent / "DiskImage"
VOLUME = Path("/Volumes/TapCap")

WINDOW = (660, 400)
ICON_SIZE = 128

# The middle of each icon. The hidden ones are far below the window, for people whose Finder shows hidden files.
ICONS = {
    "TapCap.app": (180, 180),
    "Applications": (480, 180),
    ".background": (180, 900),
    ".fseventsd": (330, 900),
    ".VolumeIcon.icns": (480, 900),
    ".DS_Store": (630, 900),
}

# Much larger than the window: when Finder opens it as a tab, it's as large as the window it's in.
# Finder writes the names in black on a picture, in light and dark mode, so each has something light behind it.
BACKGROUND = """<svg xmlns="http://www.w3.org/2000/svg" width="2560" height="1600" viewBox="0 0 2560 1600">
<defs>
<linearGradient id="fill" gradientUnits="userSpaceOnUse" x1="66" y1="20" x2="594" y2="500">
<stop offset="0" stop-color="#450232"/><stop offset="1" stop-color="#0e0112"/>
</linearGradient>
</defs>
<rect width="2560" height="1600" fill="url(#fill)"/>
<path d="M286 180 H374 M358 164 L374 180 L358 196" fill="none" stroke="#ffb27a" stroke-opacity=".85"
 stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>
<g fill="#ffd9c2">
<rect x="144" y="252" width="72" height="23" rx="11.5"/>
<rect x="429" y="252" width="102" height="23" rx="11.5"/>
</g>
</svg>"""


def run(*command):
    subprocess.run(command, check=True, stdout=subprocess.DEVNULL)


def draw_background(folder: Path):
    """One picture, with a version for Retina screens in it."""
    svg, normal, retina, both = (folder / name for name in ("b.svg", "b.png", "b@2x.png", "b.tiff"))
    svg.write_text(BACKGROUND)
    run("rsvg-convert", "-w", "2560", svg, "-o", normal)
    run("rsvg-convert", "-w", "5120", svg, "-o", retina)
    run("sips", "-s", "dpiWidth", "144", "-s", "dpiHeight", "144", retina)
    run("tiffutil", "-cathidpicheck", normal, retina, "-out", both)
    run("tiffutil", "-lzw", both, "-out", OUTPUT / "Background.tiff")


def alias(path: Path) -> bytes:
    """A classic Mac alias to a file on the disk image, which is how Finder remembers the background."""
    services = ctypes.CDLL("/System/Library/Frameworks/CoreServices.framework/CoreServices")
    services.GetHandleSize.restype = ctypes.c_long
    services.GetHandleSize.argtypes = [ctypes.c_void_p]
    volume_ref, file_ref = (ctypes.c_uint8 * 80)(), (ctypes.c_uint8 * 80)()
    handle = ctypes.c_void_p()

    for status in (
        services.FSPathMakeRef(str(VOLUME).encode(), volume_ref, None),
        services.FSPathMakeRef(str(path).encode(), file_ref, None),
        services.FSNewAlias(volume_ref, file_ref, ctypes.byref(handle)),
    ):
        if status != 0:
            raise OSError(f"Couldn't make an alias to {path} ({status}).")

    data = ctypes.cast(handle, ctypes.POINTER(ctypes.c_void_p))[0]
    return ctypes.string_at(data, services.GetHandleSize(handle))


def blob(data: bytes) -> bytes:
    return b"blob" + struct.pack(">I", len(data)) + data


def settings(values: dict) -> bytes:
    return blob(plistlib.dumps(values, fmt=plistlib.FMT_BINARY))


def layout() -> bytes:
    """The .DS_Store file: a list of records, each a file's name ("." is the window), a code, and a value."""
    records = [
        (".", "bwsp", settings({
            # 28 more, for the title bar.
            "WindowBounds": f"{{{{300, 300}}, {{{WINDOW[0]}, {WINDOW[1] + 28}}}}}",
            "ShowStatusBar": False, "ShowToolbar": False, "ShowTabView": False, "ShowPathbar": False,
            "ShowSidebar": False, "ContainerShowSidebar": False, "PreviewPaneVisibility": False, "SidebarWidth": 0,
        })),
        (".", "icvp", settings({
            "viewOptionsVersion": 1, "arrangeBy": "none", "iconSize": float(ICON_SIZE), "textSize": 13.0,
            "backgroundType": 2, "backgroundImageAlias": alias(VOLUME / ".background/Background.tiff"),
            "backgroundColorRed": 1.0, "backgroundColorGreen": 1.0, "backgroundColorBlue": 1.0,
            "gridOffsetX": 0.0, "gridOffsetY": 0.0, "gridSpacing": 100.0, "labelOnBottom": True,
            "showIconPreview": False, "showItemInfo": False, "scrollPositionX": 0.0, "scrollPositionY": 0.0,
        })),
        (".", "vSrn", b"long" + struct.pack(">I", 1)),
        (".", "icvl", b"type" + b"icnv"),
    ]

    for name, (x, y) in ICONS.items():
        records.append((name, "Iloc", blob(struct.pack(">IIII", x, y, 0xFFFFFFFF, 0xFFFF0000))))

    # Finder looks them up by name, then code, so they have to be in order.
    records.sort(key=lambda record: (record[0].lower(), record[1]))
    leaf = struct.pack(">II", 0, len(records))

    for name, code, value in records:
        leaf += struct.pack(">I", len(name)) + name.encode("utf-16-be") + code.encode() + value

    if len(leaf) > 0x1000:
        raise ValueError("The layout doesn't fit in one block of the file.")

    # The file is divided into blocks whose sizes are powers of 2. There are three: the root of the tree of records
    # (at 0x20), the table of blocks (0x800), and the records (0x1000). An address is an offset plus its size's power.
    root = struct.pack(">IIIII", 2, 0, len(records), 1, 0x1000)
    table = struct.pack(">II", 3, 0) + struct.pack(">256I", 0x800 | 11, 0x20 | 5, 0x1000 | 12, *[0] * 253)
    table += struct.pack(">I", 1) + b"\x04DSDB" + struct.pack(">I", 1)

    # What's free, for each power of 2: everything between those blocks, and after them.
    for power in range(32):
        is_free = 6 <= power <= 10 or 13 <= power <= 30
        table += struct.pack(">II", 1, 1 << power) if is_free else struct.pack(">I", 0)

    blocks = bytearray(0x2000)

    for offset, data in (
        (0, b"Bud1" + struct.pack(">III", 0x800, 0x800, 0x800)),
        (0x20, root),
        (0x800, table),
        (0x1000, leaf),
    ):
        blocks[offset:offset + len(data)] = data

    return struct.pack(">I", 1) + bytes(blocks)


if VOLUME.exists():
    raise SystemExit("Eject the disk image named TapCap first.")

OUTPUT.mkdir(exist_ok=True)

with tempfile.TemporaryDirectory() as temporary:
    folder = Path(temporary)
    draw_background(folder)

    # The alias has to be made on a disk with the same name as the real one.
    contents = folder / "contents"
    (contents / ".background").mkdir(parents=True)
    run("cp", OUTPUT / "Background.tiff", contents / ".background")
    run("hdiutil", "create", "-volname", "TapCap", "-srcfolder", contents, "-quiet", folder / "layout.dmg")
    run("hdiutil", "attach", "-nobrowse", "-readonly", "-quiet", folder / "layout.dmg")

    try:
        (OUTPUT / "DS_Store").write_bytes(layout())
    finally:
        run("hdiutil", "detach", "-quiet", VOLUME)
