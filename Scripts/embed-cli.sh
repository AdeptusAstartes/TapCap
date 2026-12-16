#!/bin/sh
#
#  embed-cli.sh
#  Adept
#
#  Created on 12/15/26.
#
#  Xcode runs this while building Adept.app: it builds the `adept` command-line tool with
#  SwiftPM and copies it into the app as Contents/Helpers/adept, where the app runs it and the
#  first launch links /usr/local/bin/adept to it. Not Contents/MacOS: on a case-insensitive disk
#  "adept" would replace the app's own executable, "Adept".

set -eu

if [ "${CONFIGURATION}" = "Release" ]; then
    SWIFT_CONFIGURATION=release
else
    SWIFT_CONFIGURATION=debug
fi

# Xcode's build settings (SDKROOT, toolchain paths and so on) confuse SwiftPM, so it gets a
# clean environment.
env -i HOME="${HOME}" PATH="/usr/bin:/bin:/usr/sbin:/sbin" DEVELOPER_DIR="${DEVELOPER_DIR}" \
    /usr/bin/xcrun swift build --package-path "${SRCROOT}" --configuration "${SWIFT_CONFIGURATION}" --product adept

BUILT="$(env -i HOME="${HOME}" PATH="/usr/bin:/bin" DEVELOPER_DIR="${DEVELOPER_DIR}" \
    /usr/bin/xcrun swift build --package-path "${SRCROOT}" --configuration "${SWIFT_CONFIGURATION}" --show-bin-path)/adept"
DESTINATION="${TARGET_BUILD_DIR}/${CONTENTS_FOLDER_PATH}/Helpers/adept"
STAGED="${DERIVED_FILE_DIR}/adept"

# Signed like the app (hardened runtime) before it goes in: signing it inside the half-built
# app makes codesign check the whole app, which isn't signed yet.
mkdir -p "${DERIVED_FILE_DIR}"
cp -f "${BUILT}" "${STAGED}"

if [ -n "${EXPANDED_CODE_SIGN_IDENTITY:-}" ]; then
    /usr/bin/codesign --force --options runtime --timestamp=none --sign "${EXPANDED_CODE_SIGN_IDENTITY}" "${STAGED}"
fi

# Replaced with a new file, not overwritten in place: a copy of adept that's still running (a
# render, say) would otherwise find its code changed under it, and macOS kills it.
mkdir -p "$(dirname "${DESTINATION}")"
cp -f "${STAGED}" "${DESTINATION}.new"
mv -f "${DESTINATION}.new" "${DESTINATION}"
