#!/bin/sh
#
#  tapcap.sh
#  TapCap
#
#  Created on 12/22/26.
#
#  Claude Desktop runs this to use TapCap. It runs the tapcap inside TapCap.app, wherever that is now, so the
#  extension keeps working when TapCap is updated or moved.

set -u

# The copy in Applications comes first: the one that added the extension may have been a download that was moved there
# since, or a build from Xcode. TapCap writes that one's path beside this file.
ADDED_BY="$(cat "$(dirname "$0")/app-path" 2>/dev/null)"

for APP in "/Applications/TapCap.app" "${ADDED_BY}" "$(/usr/bin/mdfind "kMDItemCFBundleIdentifier == 'com.nativitymobile.tapcap'" | head -n 1)"; do
    if [ -n "${APP}" ] && [ -x "${APP}/Contents/Helpers/tapcap" ]; then
        exec "${APP}/Contents/Helpers/tapcap" "$@"
    fi
done

# Standard output belongs to the protocol.
echo "TapCap isn't on this Mac. Get it from https://github.com/AdeptusAstartes/TapCap/releases/latest" >&2
exit 1
