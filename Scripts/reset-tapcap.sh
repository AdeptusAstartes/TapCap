#!/bin/bash
#
#  reset-tapcap.sh
#  TapCap
#
#  Created on 12/20/26.
#
#  Puts this Mac back to where TapCap has never been launched: its preferences, its saved window state, its
#  privacy permissions, macOS's record of its builds, the folders it keeps (recent projects, saved test lists,
#  and the presets you've saved), and the `tapcap` command if it was installed. Your project files and takes are
#  never touched. To keep your presets, choose File ▸ Export Presets… first.
#
#  Quit TapCap first (and stop it in Xcode). Usage: Scripts/reset-tapcap.sh

set -u

cd "$(dirname "$0")/.."

LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

# The app's bundle ID in the Debug build, as Xcode works it out (asked of Xcode, not read from the project file,
# whose settings can vary by build configuration).
BUNDLE_ID=$(xcodebuild -project TapCap.xcodeproj -target TapCap -configuration Debug -showBuildSettings 2>/dev/null | awk '$1 == "PRODUCT_BUNDLE_IDENTIFIER" { print $3 }')

if [ -z "$BUNDLE_ID" ]; then
    echo "Couldn't read TapCap's bundle ID from TapCap.xcodeproj." >&2
    exit 1
fi

if pgrep -x TapCap > /dev/null; then
    echo "TapCap is running. Quit it (and stop it in Xcode), then run this again." >&2
    exit 1
fi

# Removes a file or folder if it's there, and says so.
remove() {
    if [ -e "$1" ] || [ -L "$1" ]; then
        # -f: build folders hold read-only files (Xcode's package checkouts), which plain rm stops to ask about.
        rm -rf "$1" && echo "Removed $1"
    fi
}

# Removes a preferences domain through cfprefsd, which caches preferences: deleting the file alone isn't enough.
forget_preferences() {
    if defaults read "$1" > /dev/null 2>&1; then
        defaults delete "$1" && echo "Removed the preferences of $1"
    fi
}

# Everything macOS keeps for a bundle ID.
forget_bundle() {
    forget_preferences "$1"
    remove "$HOME/Library/Saved Application State/$1.savedState"
    remove "$HOME/Library/Caches/$1"
    remove "$HOME/Library/HTTPStorages/$1"
    remove "$HOME/Library/HTTPStorages/$1.binarycookies"
    remove "$HOME/Library/WebKit/$1"
    tccutil reset All "$1" > /dev/null 2>&1 && echo "Reset the privacy permissions of $1"
}

# Unregisters every build of an app that Launch Services knows about (that's how macOS picks the app that opens a
# file type), by the app's file name.
forget_builds() {
    "$LSREGISTER" -dump 2>/dev/null | grep -E "^path: +.*/$1 \(0x[0-9a-f]+\)$" | sed -E 's/^path: +//; s/ \(0x[0-9a-f]+\)$//' | sort -u |
        while read -r app; do
            "$LSREGISTER" -u "$app" 2> /dev/null && echo "Unregistered $app"
        done
}

# MARK: - TapCap
forget_bundle "$BUNDLE_ID"
forget_builds TapCap.app

# Named for the app rather than its bundle ID, because the `tapcap` command shares them. The first holds the
# presets people save, in Presets.
remove "$HOME/Library/Application Support/TapCap"
remove "$HOME/Library/Caches/TapCap"

# Installed from the Welcome screen as a link into the app, so it needs an administrator to remove.
if [ -L /usr/local/bin/tapcap ]; then
    sudo rm /usr/local/bin/tapcap && echo "Removed /usr/local/bin/tapcap"
fi

echo "TapCap ($BUNDLE_ID) is reset: its next launch is a first launch. Your saved presets are gone; your project files and takes are untouched."
