#!/usr/bin/env bash
# wear_counter launcher icon (v3), on the round Wear OS AVD.
#
# Run standalone against a booted round Wear OS emulator with the app
# installed (build first: ./gradlew :app:assembleDebug):
#   ANDROID_SERIAL=emulator-5554 bash scripts/android-e2e/wear_counter/30-icon.sh
#
# The v3 icon is an adaptive icon: solid blue (#1E6EDC) background
# masked to the Wear launcher's circle, white bold "+1" foreground.
# Asserted here:
# 1. The app is reachable through the Wear launcher: crown button ->
#    All apps grid lists a "Wear Counter" entry (gridLauncherAppButton
#    with that content-desc).
# 2. A screenshot of the grid with the icon on screen is taken for the
#    visual pass (blue circle, white +1 at launcher size - read by the
#    run's screenshot check, never asserted here).
# 3. Tapping the grid entry launches MainActivity (topResumedActivity
#    is this package) - the icon is a working launch target.
#
# Gesture model (verified live on the Wear OS 5 round image,
# 2026-11-14): the crown is KEYCODE_STEM_PRIMARY; it opens the
# launcher's recents page, whose "All apps" button opens the app grid;
# the grid scrolls with vertical swipes until the app's row appears.
# Swiping up from the watch face is NOT the drawer (that wanders into
# recents/settings screens).
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

PKG="com.connor.wearcounter"

wait_app_foreground() { # PKG - until topResumedActivity is the package
    for i in $(seq 1 20); do
        top="$(adb_e shell dumpsys activity activities 2>/dev/null | grep -m1 topResumedActivity)"
        case "$top" in
            *"$1"*) return 0 ;;
        esac
        sleep 1
    done
    return 1
}

adb_e shell input keyevent KEYCODE_STEM_PRIMARY
sleep 2

# Crown -> launcher; get to the app grid and scroll until the Wear
# Counter entry is on screen. The loop adapts: on the recents page it
# taps "All apps"; on the grid it swipes up (W sorts late in the
# alphabet). A dump is checked between every step; the lib's dump
# helper owns the retry.
found=0
for i in $(seq 1 12); do
    if e2e_node_center "Wear Counter" >/dev/null 2>&1; then
        found=1
        break
    fi
    if e2e_text_on_screen "All apps"; then
        e2e_tap_text "All apps"
    else
        size="$(adb_e shell wm size 2>/dev/null | grep -oE '[0-9]+x[0-9]+' | head -1)"
        sw="${size%x*}"; sh="${size#*x}"
        adb_e shell input swipe $((sw / 2)) $((sh * 75 / 100)) $((sw / 2)) $((sh * 28 / 100)) 350
    fi
    sleep 1.5
done
[ "$found" = "1" ] || {
    echo "e2e: FAIL - Wear Counter never appeared in the app grid" >&2
    e2e_screenshot 99-fail-drawer
    exit 1
}

# 1+2. The grid entry is on screen; screenshot with the icon visible.
e2e_screenshot 01-launcher-icon
echo "e2e: Wear Counter listed in the app grid (icon screenshot taken)"

# 3. Launch from the icon: tap the grid entry, the app must come up.
e2e_tap_text "Wear Counter"
wait_app_foreground "$PKG" || {
    echo "e2e: FAIL - tapping the launcher icon did not resume MainActivity" >&2
    e2e_screenshot 99-fail-launch
    exit 1
}
e2e_screenshot 02-launched-from-icon
echo "e2e: launcher icon tap resumed MainActivity"

echo "icon OK"
