#!/bin/bash
#
#  select-xcode.sh
#  TapCap
#
#  Created on 12/23/26.
#
#  For GitHub's machines: uses the newest released Xcode on them, and leaves out betas and release candidates. The
#  workflows run this.

set -euo pipefail

# A release candidate is there under a plain name too, like Xcode_27.3.app, which is a link to
# Xcode_27.3_Release_Candidate.app. So it's the name a link leads to that counts.
newest=$(for app in /Applications/Xcode_*.app; do
    realpath "$app"
done | grep -viE 'beta|release_candidate' | sed -nE 's#.*/Xcode_([0-9.]+)\.app$#\1#p' | sort -t. -k1,1n -k2,2n -k3,3n | tail -1)

sudo xcode-select --switch "/Applications/Xcode_${newest}.app"
echo "XCODE=$newest" >> "$GITHUB_ENV"
xcodebuild -version
