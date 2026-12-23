#!/bin/bash
#
#  make-showcase.sh
#  TapCap
#
#  Created on 12/20/26.
#
#  Renders the showcase clips, like the app's Touch Preview: every preset of every style, and each effect on
#  the style and preset where it looks best. A tap, then a swipe, on a black stage; plus a long press where that
#  looks different. Each clip is a video and a still, in docs/Media, and docs/styles.html plays them (on GitHub
#  Pages: GitHub itself won't play a video in a README, which shows the stills and links to the page). Run it
#  again after changing a style or a default.
#
#  Usage: Scripts/make-showcase.sh [--page-only]
#
#  --page-only writes docs/styles.html again from the clips already in docs/Media, without rendering any: for
#  changes to the page itself, such as its header or wording.

set -eu

cd "$(dirname "$0")/.."

PAGE_ONLY=false

case "${1:-}" in
    "")
        ;;
    --page-only)
        PAGE_ONLY=true
        ;;
    *)
        echo "Usage: Scripts/make-showcase.sh [--page-only]" >&2
        exit 1
        ;;
esac

# The effects, each with the style and preset it's shown on. Change these to wherever each looks best.
LIGHTING=(
    "neon ring Filled Burst"
    "plasma ring Filled Burst"
    "radiant disc Soft"
    "prism ring Filled Burst"
    "sparks ring Filled Burst"
    "charge ring Filled Burst"
    "glint ring Filled Burst"
)
DISTORTIONS=(
    "ripple ring Filled Burst"
    "glass ring Filled Burst"
    "dent ring Filled Burst"
    "shockwave ring Filled Burst"
    "smear ring Filled Burst"
    "glitch ring Filled Burst"
)

swift build --product tapcap > /dev/null
TAPCAP=.build/debug/tapcap
PAGE=docs/styles.html

# A file name from its parts, such as ring-filled-burst from ring and Filled Burst.
name() {
    local IFS=-
    echo "$*" | sed -E 's/([a-z])([A-Z])/\1-\2/g' | tr '[:upper:]' '[:lower:]' | tr ' ' '-'
}

# A name to show, such as Ring from ring.
title() {
    echo "$1" | sed -E 's/([a-z])([A-Z])/\1 \2/g' | awk '{ for (i = 1; i <= NF; i++) { $i = toupper(substr($i, 1, 1)) substr($i, 2) } print }'
}

# The gestures a clip shows, for a style and preset or for an effect. A long press looks different from a tap
# only for these.
gestures() {
    case "$1${2:+ $2}" in
        "ring Pop"|"ring Shockwave"|"ring Snap"|"fire "*|charge|dent)
            echo "--gesture tap --gesture longPress --gesture swipe"
            ;;
        smear)
            # Swipes only: it smears what a finger drags across.
            echo "--gesture swipe"
            ;;
        *)
            echo "--gesture tap --gesture swipe"
            ;;
    esac
}

# What each style and effect does, shown under its name on the page.
describe() {
    case "$1" in
        ring) echo "A circle with an outline, filled or not. It's clear on any screen, and it's TapCap's default." ;;
        disc) echo "A solid shape with no outline, from a crisp disc to a soft glow." ;;
        fire) echo "A ring of fire that lights around the finger, smolders while it's down, then burns out. Fire burns in its own colors." ;;
        neon) echo "Tubes of light, white-hot in the middle, that flicker on like a neon sign." ;;
        plasma) echo "Turbulent energy flowing around the ring." ;;
        radiant) echo "A light source at the finger, with a slow shimmer." ;;
        prism) echo "The color turns through the rainbow, around the touch and over time." ;;
        sparks) echo "Sparks thrown out from the touch, slowing, dropping, and fading." ;;
        charge) echo "Light fills the touch while the finger is down, then flashes out: brighter the longer it was held." ;;
        glint) echo "A star twinkles on the ring's edge, like light catching glass." ;;
        ripple) echo "A water ripple spreads out through the app." ;;
        glass) echo "A lens under the finger that magnifies the app and bends it near its rim." ;;
        dent) echo "The screen sinks under the finger like a rubber sheet, then springs back." ;;
        shockwave) echo "One sharp ring of distortion races out from the touch." ;;
        smear) echo "The app is dragged along behind a swipe like wet paint, then settles back." ;;
        glitch) echo "Slices of the screen jump sideways and its colors split, for a moment." ;;
    esac
}

# The preset each style starts with, which gets a badge on the page: the one its code calls "tuned".
default_preset() {
    case "$1" in
        ring) echo "Filled Burst" ;;
        disc) echo "Subtle" ;;
        fire) echo "Collide" ;;
    esac
}

# The group a preset is in, as the app's Preset menu has them. Only Ring has groups.
group() {
    case "$1 $2" in
        "ring Filled"|"ring Outline"|"ring Bold"|"ring Halo") echo "Swell" ;;
        "ring Filled Burst"|"ring Outline Burst"|"ring Pop"|"ring Snap") echo "Burst" ;;
        "ring Shockwave"|"ring Ping"|"ring Radar"|"ring Echo") echo "Expansive" ;;
    esac
}

# Renders one clip and adds it to the page. Its id (the file name) is what the README's stills link to. With
# --page-only the clip must already be there, so the page never links to a video or still that's missing.
clip() {
    local file="$1" caption="$2" media
    shift 2

    if [ "$PAGE_ONLY" = true ]; then
        for media in "docs/$file.mp4" "docs/$file.png"; do
            if [ ! -f "$media" ]; then
                echo "Missing $media: run Scripts/make-showcase.sh without --page-only to render it." >&2
                exit 1
            fi
        done
    else
        "$TAPCAP" preview "$@" --output "docs/$file.mp4" --still "docs/$file.png" > /dev/null
    fi

    cat >> "$PAGE" <<EOF
<figure class="clip" id="$(basename "$file")"><div class="stage"><video src="$file.mp4" poster="$file.png" loop muted playsinline preload="none"></video></div><figcaption>$caption</figcaption></figure>
EOF
}

# Renders a list of effects as one grid of the page.
effects() {
    local entry effect style preset
    echo '<div class="clips">' >> "$PAGE"

    for entry in "$@"; do
        read -r effect style preset <<< "$entry"
        clip "Media/Effects/$(name "$effect" "$style" "$preset")" \
            "$(title "$effect")<small>$(describe "$effect") Shown on $(title "$style"), $preset.</small>" \
            --style "$style" --preset "$preset" --effect "$effect" $(gestures "$effect")
    done

    echo '</div>' >> "$PAGE"
}

mkdir -p docs/Media/Styles docs/Media/Effects
STYLES=$("$TAPCAP" preview --list)

cat > "$PAGE" <<'EOF'
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Styles and Effects · TapCap</title>
<link rel="icon" href="Media/Logo/icon.png">
<link rel="apple-touch-icon" href="Media/Logo/touch-icon.png">
<link rel="stylesheet" href="site.css">
<script>document.documentElement.dataset.theme = localStorage.getItem("theme") || (matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light");</script>
</head>
<body>
<header class="site-header"><nav><a class="name" href="index.html"><img class="for-light" src="Media/Logo/header-light.png" srcset="Media/Logo/header-light@2x.png 2x" width="110" height="32" alt="TapCap"><img class="for-dark" src="Media/Logo/header-dark.png" srcset="Media/Logo/header-dark@2x.png 2x" width="110" height="32" alt="TapCap"></a><a href="getting-started.html">Docs</a><a href="styles.html" aria-current="page">Styles</a><a href="https://github.com/AdeptusAstartes/TapCap">GitHub</a><button class="theme" title="Light or dark" aria-label="Switch between light and dark"><svg class="moon" viewBox="0 0 24 24" fill="currentColor"><path d="M21 12.8A9 9 0 1 1 11.2 3a7 7 0 0 0 9.8 9.8z"/></svg><svg class="sun" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="12" cy="12" r="4.5" fill="currentColor" stroke="none"/><path d="M12 2v2M12 20v2M2 12h2M20 12h2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/></svg></button></nav></header>
<div class="guide">
<aside class="toc" aria-label="Contents"></aside>
<main>
<h1>Styles and effects</h1>
<p class="lede">A style is the kind of touch: a ring, a disc, or fire. A preset is a finished look within a style, and effects go on top. Each clip shows a tap, then a swipe, and a long press where it looks different. Click one to play it.</p>
<p class="lede">They're on black here so they're easy to see. In a take they're drawn over your app, in the color you choose. These are the presets as they come. You can change their settings in the Style Editor, then save the result as <a href="customizing.html#your-presets">a preset of your own</a>.</p>
EOF

# Every preset of every style, a section per style, with a heading for each group of presets.
last=""
last_group=""

while IFS=$'\t' read -r style preset; do
    badge=""
    group="$(group "$style" "$preset")"

    if [ "$style" != "$last" ]; then
        if [ -n "$last" ]; then
            echo '</div></section>' >> "$PAGE"
        fi

        echo "<section id=\"$(name "$style")\"><h2>$(title "$style")</h2><p>$(describe "$style")</p>" >> "$PAGE"

        if [ -n "$group" ]; then
            echo "<h3>$group</h3>" >> "$PAGE"
        fi

        echo '<div class="clips">' >> "$PAGE"
    elif [ "$group" != "$last_group" ]; then
        echo "</div><h3>$group</h3><div class=\"clips\">" >> "$PAGE"
    fi

    last="$style"
    last_group="$group"

    if [ "$preset" = "$(default_preset "$style")" ]; then
        badge='<span class="badge">Default</span>'
    fi

    clip "Media/Styles/$(name "$style" "$preset")" "$preset$badge" --style "$style" --preset "$preset" $(gestures "$style" "$preset")
done <<< "$STYLES"

echo '</div></section>' >> "$PAGE"

cat >> "$PAGE" <<'EOF'
<section id="effects"><h2>Effects</h2><p>Effects add to a style, each on the styles it suits.</p>
<h3>Lighting</h3><p>Light added to the touch. Mix and match as many as you like.</p>
EOF
effects "${LIGHTING[@]}"
cat >> "$PAGE" <<'EOF'
<h3>Distortion</h3><p>The app's own pixels bent under the touch. Only one can be on at a time, along with any lighting effects.</p>
EOF
effects "${DISTORTIONS[@]}"
cat >> "$PAGE" <<'EOF'
</section>
</main>
</div>
<footer class="site-footer">TapCap is open source, under the MIT license.</footer>
<script src="site.js"></script>
</body>
</html>
EOF

if [ "$PAGE_ONLY" = true ]; then
    echo "Wrote $PAGE from the clips in docs/Media."
else
    echo "Wrote $PAGE and its clips in docs/Media."
fi
