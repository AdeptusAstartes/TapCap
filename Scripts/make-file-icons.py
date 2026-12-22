#!/usr/bin/env python3
"""Draws the Finder icons of TapCap's files, from the layers of the app's icon.

    Scripts/make-file-icons.py

Writes App/FileIcons/TapCap-Project.icns (.tapcap) and TapCap-Preset.icns (.tapcappreset). Run it again if the
app's icon changes. Needs rsvg-convert (from librsvg).
"""

import base64
import json
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APP_ICON = ROOT / "App/TapCap-Icon.icon"
OUTPUT = ROOT / "App/FileIcons"

# A page with its top right corner folded down.
PAGE = "M196 48 H672 L872 248 V932 a44 44 0 0 1 -44 44 H196 a44 44 0 0 1 -44 -44 V92 a44 44 0 0 1 44 -44Z"

# Up to this many pixels across, the project's icon is drawn with less detail.
SMALL = 32


def render(svg: Path, png: Path, size: int):
    subprocess.run(["rsvg-convert", "--unlimited", "-w", str(size), "-h", str(size), svg, "-o", png], check=True)


def artwork(folder: Path, groups: list[str] | None = None) -> str:
    """The app icon's layers, or those of some of its groups, bottom first."""
    images = []

    for group in reversed(json.loads((APP_ICON / "icon.json").read_text())["groups"]):
        if groups is not None and group["name"] not in groups:
            continue

        for layer in reversed(group["layers"]):
            if layer.get("hidden"):
                continue

            source = APP_ICON / "Assets" / layer["image-name"]

            if source.suffix == ".svg":
                png = folder / f"{source.stem}.png"
                render(source, png, 1024)
                source = png

            data = base64.b64encode(source.read_bytes()).decode()
            images.append(f'<image width="1024" height="1024" opacity="{layer["opacity"]}" href="data:image/png;base64,{data}"/>')

    return "".join(images)


def page(colors: list[tuple[float, str]], fold: tuple[str, str], content: str) -> str:
    """A page filled with a gradient, with something drawn on it."""
    stops = "".join(f'<stop offset="{offset}" stop-color="{color}"/>' for offset, color in colors)
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
<defs>
<linearGradient id="fill" x1=".1" y1="0" x2=".9" y2="1">{stops}</linearGradient>
<linearGradient id="fold" x1="0" y1="1" x2="1" y2="0"><stop offset="0" stop-color="{fold[0]}"/><stop offset=".5" stop-color="{fold[1]}"/></linearGradient>
<clipPath id="page"><path d="{PAGE}"/></clipPath>
<filter id="blur" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="14"/></filter>
</defs>
<path d="{PAGE}" transform="translate(0 12)" opacity=".45" filter="url(#blur)"/>
<g clip-path="url(#page)">
<rect width="1024" height="1024" fill="url(#fill)"/>
{content}
<path d="M672 48 V204 a44 44 0 0 0 44 44 H872 L872 300 L620 48Z" opacity=".35" filter="url(#blur)"/>
</g>
<path d="M672 48 V204 a44 44 0 0 0 44 44 H872Z" fill="url(#fold)"/>
<path d="{PAGE}" fill="none" stroke="#fff" stroke-opacity=".22" stroke-width="5"/>
</svg>"""


def project_page(content: str) -> str:
    return page([(0, "#5a0a42"), (1, "#120216")], ("#a8206a", "#5a0a42"), content)


def project(folder: Path) -> str:
    """The app icon's layers, big enough to run off the page."""
    return project_page(f'<g transform="translate(30.72 128.72) scale(0.94)">{artwork(folder)}</g>')


def small_project(folder: Path) -> str:
    """Just the lower layer, and a bolder ring."""
    layer = artwork(folder, groups=["Recording"])
    ring = '<ellipse cx="512" cy="540" rx="215" ry="180" fill="#fff" fill-opacity=".3" stroke="#fff" stroke-width="64"/>'
    return project_page(f'<g transform="translate(-102.4 -140) scale(1.2)">{layer}</g>{ring}')


def preset() -> str:
    """One touch."""
    rings = """<circle cx="512" cy="560" r="290" fill="none" stroke="#fff" stroke-opacity=".38" stroke-width="20"/>
<circle cx="512" cy="560" r="190" fill="#fff" fill-opacity=".3" stroke="#fff" stroke-width="40"/>"""
    return page([(0, "#ff5a5f"), (0.42, "#e01e5a"), (1, "#7a0c52")], ("#ffc2c4", "#ff6f7c"), rings)


def write_icon(name: str, drawing: str, small: str, folder: Path):
    iconset = folder / f"{name}.iconset"
    iconset.mkdir()
    large_svg, small_svg = folder / f"{name}.svg", folder / f"{name}-small.svg"
    large_svg.write_text(drawing)
    small_svg.write_text(small)

    for points in (16, 32, 128, 256, 512):
        for scale in (1, 2):
            pixels = points * scale
            suffix = "@2x" if scale == 2 else ""
            render(small_svg if pixels <= SMALL else large_svg, iconset / f"icon_{points}x{points}{suffix}.png", pixels)

    subprocess.run(["iconutil", "-c", "icns", iconset, "-o", OUTPUT / f"{name}.icns"], check=True)


OUTPUT.mkdir(exist_ok=True)

with tempfile.TemporaryDirectory() as temporary:
    folder = Path(temporary)
    write_icon("TapCap-Project", project(folder), small_project(folder), folder)
    write_icon("TapCap-Preset", preset(), preset(), folder)
