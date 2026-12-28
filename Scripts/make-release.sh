#!/bin/sh
#
#  make-release.sh
#  TapCap
#
#  Created on 12/22/26.
#
#  Builds TapCap for release, signs it, and puts it in a disk image: .build/distribution/TapCap-<version>.dmg.
#  The version is the one set in Xcode. The build number is BUILD_NUMBER, which the workflow sets, or 1.
#  The release workflow (.github/workflows/release.yml) runs this, then has Apple notarize the disk image.
#
#    SIGNING_IDENTITY="Developer ID Application" Scripts/make-release.sh
#
#  `make-release.sh build` and then `make-release.sh sign` do the same in two steps, for the workflow, so the
#  certificate isn't there during the build.
#
#  To try it without that certificate, use any identity `security find-identity -v -p codesigning` lists. What it
#  makes then runs on this Mac, but macOS stops other people from opening it.

set -eu

STEP="${1:-all}"

if [ "${STEP}" != "build" ]; then
    IDENTITY="${SIGNING_IDENTITY:?Set SIGNING_IDENTITY to the certificate to sign with}"
fi

cd "$(dirname "$0")/.."

# Not .build/release: that's SwiftPM's, and it replaces what's there.
OUTPUT="$PWD/.build/distribution"
APP="${OUTPUT}/DiskImage/TapCap.app"

if [ "${STEP}" != "sign" ]; then
    # Built to run on this Mac only (ad hoc), and signed below.
    xcodebuild -project TapCap.xcodeproj -scheme TapCap -configuration Release -destination "generic/platform=macOS" \
        -derivedDataPath "${OUTPUT}/DerivedData" -quiet build \
        CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= CURRENT_PROJECT_VERSION="${BUILD_NUMBER:-1}"
fi

if [ "${STEP}" = "build" ]; then
    exit 0
fi

rm -rf "${OUTPUT}/DiskImage"
mkdir -p "${OUTPUT}/DiskImage"
/usr/bin/ditto "${OUTPUT}/DerivedData/Build/Products/Release/TapCap.app" "${APP}"

# Everything is signed from the inside out: signing something seals what's in it. Notarization needs the hardened
# runtime and a timestamp on all of it. Sparkle says to sign its parts one by one, never with --deep:
# https://sparkle-project.org/documentation/sandboxing/#code-signing
sign() {
    /usr/bin/codesign --force --options runtime --timestamp --sign "${IDENTITY}" "$@"
}

SPARKLE="${APP}/Contents/Frameworks/Sparkle.framework"
sign "${SPARKLE}/Versions/B/XPCServices/Installer.xpc"
sign --preserve-metadata=entitlements "${SPARKLE}/Versions/B/XPCServices/Downloader.xpc"
sign "${SPARKLE}/Versions/B/Autoupdate"
sign "${SPARKLE}/Versions/B/Updater.app"
sign "${SPARKLE}"
sign "${APP}/Contents/Helpers/tapcap"
sign "${APP}"
/usr/bin/codesign --verify --deep --strict "${APP}"

# People drag the app onto the Applications folder beside it. make-disk-image-layout.py makes the window's layout.
ln -s /Applications "${OUTPUT}/DiskImage/Applications"
mkdir "${OUTPUT}/DiskImage/.background"
cp Scripts/DiskImage/Background.tiff "${OUTPUT}/DiskImage/.background/"
cp Scripts/DiskImage/DS_Store "${OUTPUT}/DiskImage/.DS_Store"
cp "${APP}/Contents/Resources/TapCap-Icon.icns" "${OUTPUT}/DiskImage/.VolumeIcon.icns"

VERSION="$(/usr/bin/plutil -extract CFBundleShortVersionString raw "${APP}/Contents/Info.plist")"
DISK_IMAGE="${OUTPUT}/TapCap-${VERSION}.dmg"
WRITABLE="${OUTPUT}/Writable.dmg"
MOUNT="${OUTPUT}/Mount"
/usr/bin/hdiutil create -volname TapCap -srcfolder "${OUTPUT}/DiskImage" -format UDRW -ov -quiet "${WRITABLE}"

# The disk only shows its icon once it's marked as having one, which can only be done while it's open.
mkdir -p "${MOUNT}"
/usr/bin/hdiutil attach "${WRITABLE}" -nobrowse -mountpoint "${MOUNT}" -quiet
/usr/bin/xcrun SetFile -a C "${MOUNT}"
/usr/bin/hdiutil detach "${MOUNT}" -quiet

/usr/bin/hdiutil convert "${WRITABLE}" -format UDZO -ov -quiet -o "${DISK_IMAGE}"
rm "${WRITABLE}"
/usr/bin/codesign --force --timestamp --sign "${IDENTITY}" "${DISK_IMAGE}"

echo "${DISK_IMAGE}"
