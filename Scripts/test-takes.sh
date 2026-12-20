#!/bin/sh
#
#  test-takes.sh
#  TapCap
#
#  Created on 12/17/26.
#
#  Records real takes of the apps in TestBed/, on a simulator and an emulator that are already running,
#  and checks every touch against what the apps say they got. It takes a few minutes.
#
#  Scripts/test-takes.sh                        everything
#  Scripts/test-takes.sh AndroidTakeTests       only Android (or IOSTakeTests)
#  Scripts/test-takes.sh IOSTakeTests/maestro   one test
#
#  With more than one device of a kind running, say which: --simulator <UDID>, --emulator <serial>.
#  iOS and Android run at the same time.

set -eu
cd "$(dirname "$0")/.."

FILTER="^DeviceTests\."
export TAPCAP_TEST_TAKES=1

while [ $# -gt 0 ]; do
    case "$1" in
        --simulator) export TAPCAP_TEST_SIMULATOR="$2"; shift 2 ;;
        --emulator) export TAPCAP_TEST_EMULATOR="$2"; shift 2 ;;
        *) FILTER="^DeviceTests\.$1"; shift ;;
    esac
done

#  The takes are kept in .build/TakeTests until the next run, to look at when something fails.
rm -rf .build/TakeTests

# A build folder of its own: the package's usual one is locked while the tests run, which would hold up
# Xcode's builds of the app (Scripts/embed-cli.sh builds there).
swift test --scratch-path .build/take-tests --filter "$FILTER"
