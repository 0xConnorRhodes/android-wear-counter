#!/usr/bin/env bash
# wear_counter launcher icon (v3), on the round Wear OS AVD.
#
# The v3 icon is an adaptive icon: solid blue (#1E6EDC) background
# masked to the Wear launcher's circle, white bold "+1" foreground.
# Asserted here:
# 1. The app drawer lists Wear Counter (label node present) after
#    swiping up from the watch face.
# 2. A screenshot of the drawer with the icon on screen is taken for
#    the visual pass (blue circle, white +1 at launcher size - read
#    by the run's screenshot check, never asserted here).
# 3. Tapping the drawer entry launches MainActivity (topResumedActivity
#    is this package) - the icon is a working launch target, not just
#    present.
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

# Counter screen (state carried over from earlier scenarios) -> home ->
# app drawer. Wear OS launcher: swipe up from the lower half of the
# watch face opens the all-apps drawer; retry, the injected gesture can
# lose a race against the system recognizers (see the round-AVD
# learning).
adb_e shell input keyevent KEYCODE_HOME >/dev/null 2>&1 || true
sleep 2

drawer_found=0
for i in 1 2 3 4; do
    size="$(adb_e shell wm size 2>/dev/null | grep -oE '[0-9]+x[0-9]+' | head -1)"
    sw="${size%x*}"; sh="${size#*x}"
    adb_e shell input swipe $((sw / 2)) $((sh * 90 / 100)) $((sw / 2)) $((sh * 30 / 100)) 400
    sleep 2
    if e2e_node_center "Wear Counter" >/dev/null 2>&1; then
        drawer_found=1
        break
    fi
done
[ "$drawer_found" = "1" ] || {
    echo "e2e: FAIL - Wear Counter never appeared in the app drawer" >&2
    e2e_screenshot 99-fail-drawer
    exit 1
}

# 1+2. The drawer entry is on screen; screenshot with the icon visible.
e2e_screenshot 01-launcher-icon
echo "e2e: Wear Counter listed in the app drawer (icon screenshot taken)"

# 3. Launch from the icon: tap the label, the app must come forward.
e2e_tap_text "Wear Counter"
wait_app_foreground "$PKG" || {
    echo "e2e: FAIL - tapping the launcher icon did not resume MainActivity" >&2
    e2e_screenshot 99-fail-launch
    exit 1
}
e2e_screenshot 02-launched-from-icon
echo "e2e: launcher icon tap resumed MainActivity"

echo "icon OK"
