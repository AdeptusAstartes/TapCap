#!/bin/sh
#
#  embed-cli.sh
#  TapCap
#
#  Created on 12/15/26.
#
#  Xcode runs this while building TapCap.app: it builds the `tapcap` command-line tool with
#  SwiftPM and copies it into the app as Contents/Helpers/tapcap, where the app runs it and the
#  first launch links /usr/local/bin/tapcap to it. Not Contents/MacOS: on a case-insensitive disk
#  "tapcap" would replace the app's own executable, "TapCap".
#
#  It also copies in what the app gives AI agents: the skill that teaches agents to use tapcap, and the extension for
#  Claude Desktop.

set -eu

if [ "${CONFIGURATION}" = "Release" ]; then
    SWIFT_CONFIGURATION=release
else
    SWIFT_CONFIGURATION=debug
fi

# Xcode's build settings (SDKROOT, toolchain paths, and so on) confuse SwiftPM, so it gets a
# clean environment.
env -i HOME="${HOME}" PATH="/usr/bin:/bin:/usr/sbin:/sbin" DEVELOPER_DIR="${DEVELOPER_DIR}" \
    /usr/bin/xcrun swift build --package-path "${SRCROOT}" --configuration "${SWIFT_CONFIGURATION}" --product tapcap

BUILT="$(env -i HOME="${HOME}" PATH="/usr/bin:/bin" DEVELOPER_DIR="${DEVELOPER_DIR}" \
    /usr/bin/xcrun swift build --package-path "${SRCROOT}" --configuration "${SWIFT_CONFIGURATION}" --show-bin-path)/tapcap"
DESTINATION="${TARGET_BUILD_DIR}/${CONTENTS_FOLDER_PATH}/Helpers/tapcap"
STAGED="${DERIVED_FILE_DIR}/tapcap"

# Signed like the app (hardened runtime) before it goes in: signing it inside the half-built
# app makes codesign check the whole app, which isn't signed yet.
mkdir -p "${DERIVED_FILE_DIR}"
cp -f "${BUILT}" "${STAGED}"

if [ -n "${EXPANDED_CODE_SIGN_IDENTITY:-}" ]; then
    /usr/bin/codesign --force --options runtime --timestamp=none --sign "${EXPANDED_CODE_SIGN_IDENTITY}" "${STAGED}"
fi

# Replaced with a new file, not overwritten in place: a copy of tapcap that's still running (a
# render, say) would otherwise find its code changed under it, and macOS kills it.
mkdir -p "$(dirname "${DESTINATION}")"
cp -f "${STAGED}" "${DESTINATION}.new"
mv -f "${DESTINATION}.new" "${DESTINATION}"

/usr/bin/ditto "${SRCROOT}/skills/tapcap" "${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/Skills/tapcap"
/usr/bin/ditto "${SRCROOT}/claude-extension" "${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/ClaudeExtension"
