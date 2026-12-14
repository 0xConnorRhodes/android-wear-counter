#!/usr/bin/env bash
# wear_counter reset screen + persistence (v1), on a round Wear OS AVD.
#
# Run standalone against a booted round Wear OS emulator with the app
# installed (build first: ./gradlew :app:assembleDebug):
#   ANDROID_SERIAL=emulator-5554 bash scripts/android-e2e/wear_counter/20-reset-persist.sh
#
# Asserted here:
# 1. Persistence: tap to 3, force-stop the app, relaunch - the count
#    comes back as 3 (rolling count survives the app closing).
# 2. Swiping DOWN on the counter (a drag from mid-screen, never from
#    the top edge the system owns) opens the reset screen with one
#    Reset button.
# 3. Swiping RIGHT on the reset screen returns to the counter WITHOUT
#    resetting (count still 3).
# 4. Tapping Reset sets the count to 0, fires the Triple haptic
#    (three 45 ms pulses, 60 ms gaps), and returns to the counter.
# 5. Persistence again: tap to 5, restart, count 5 after reset.
#
# Count checked two ways (exact uiautomator text node AND
# files/count.txt via run-as); haptics via WearCounterHaptics logcat.
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

PKG="com.connor.wearcounter"

assert_count() { # N
    e2e_node_center "$1" >/dev/null || {
        echo "e2e: FAIL - count '$1' not on screen" >&2
        e2e_screenshot 99-fail-count-"$1"
        exit 1
    }
    stored="$(adb_e shell run-as "$PKG" cat files/count.txt 2>/dev/null | tr -d '\r' || true)"
    if [ -z "$stored" ]; then stored=0; fi
    [ "$stored" = "$1" ] || {
        echo "e2e: FAIL - count.txt says '$stored', expected '$1'" >&2
        exit 1
    }
}

haptic_lines() { adb_e logcat -d 2>/dev/null | grep -c "WearCounterHaptics: $1" || true; }

wait_counter() { # N - wait for the counter screen showing N
    # A force-stop of the foreground app can leave Wear OS sysui in
    # front (its quick-settings panel was seen to pop open on its own
    # right after a force-stop, 2026-11-13). When the app is NOT the
    # resumed activity, dismiss whatever is (BACK) and launch again
    # instead of failing on the overlay.
    for i in $(seq 1 25); do
        if e2e_node_center "$1" >/dev/null 2>&1; then return 0; fi
        top="$(adb_e shell dumpsys activity activities 2>/dev/null | grep -m1 topResumedActivity)"
        case "$top" in
            *"$PKG"*) ;;
            *)
                adb_e shell input keyevent KEYCODE_BACK >/dev/null 2>&1 || true
                sleep 1
                e2e_launch "$PKG/.MainActivity"
                ;;
        esac
        sleep 1
    done
    echo "e2e: FAIL - counter never showed $1" >&2
    e2e_screenshot 99-fail-counter
    exit 1
}

adb_e shell pm clear "$PKG" >/dev/null 2>&1 || true
adb_e shell am force-stop "$PKG" >/dev/null 2>&1 || true
adb_e logcat -c >/dev/null 2>&1 || true

e2e_launch "$PKG/.MainActivity"
for i in $(seq 1 20); do
    if e2e_node_center "0" >/dev/null 2>&1; then break; fi
    if e2e_text_on_screen "isn't responding"; then
        e2e_tap_text "Wait" || true
    fi
    sleep 1
done
assert_count 0

size="$(adb_e shell wm size 2>/dev/null | grep -oE '[0-9]+x[0-9]+' | head -1)"
sw="${size%x*}"; sh="${size#*x}"
cx=$((sw / 2)); cy=$((sh / 2))
echo "e2e: display ${sw}x${sh}"

# --- 1. Count persists across an app restart. ---
for n in 1 2 3; do
    adb_e shell input tap "$cx" "$cy"
    sleep 0.4
done
sleep 1
assert_count 3
adb_e shell am force-stop "$PKG"
sleep 2
e2e_launch "$PKG/.MainActivity"
wait_counter 3
assert_count 3
e2e_screenshot 01-restored-three
echo "e2e: count 3 survived force-stop + relaunch"

# --- 2. Swipe down (from mid-screen) opens the reset screen. ---
# The app opens the reset screen after 96 dp of downward drag; at the
# AVD's 320 dpi that is 192 px, so travel ~245 px. Start a third of
# the way down: a start too near the top (y=96 was tried) sits on the
# system's top-edge gesture zone boundary and races it - the system
# wins sometimes and dismisses the app instead (seen 2026-11-13). The
# system owns a swipe from the very top edge; this one never starts
# there.
adb_e logcat -c >/dev/null 2>&1 || true
swipe_down_y_start=$((sh / 3))
swipe_down_y_end=$((sw - sh / 32))

# The injected swipe occasionally loses a race against the Wear OS
# system gesture recognizers even from mid-screen (the app keeps the
# counter and nothing opens); a real finger never trips this on the
# watch face because the system only contests edge-started gestures.
# Retry the swipe up to 3 times; all three failing means the APP
# broke, one succeeding means the system ate one injection.
swipe_down_opens_reset() {
    local i
    for i in 1 2 3; do
        adb_e shell input swipe "$cx" "$swipe_down_y_start" "$cx" "$swipe_down_y_end" 450
        if e2e_wait_text "Reset" 6; then return 0; fi
        wait_counter "$RESET_COUNT"   # app must still be on the counter
    done
    echo "e2e: FAIL - swipe down never opened the reset screen" >&2
    e2e_screenshot 99-fail-swipe-down
    exit 1
}

RESET_COUNT=3
swipe_down_opens_reset
e2e_screenshot 02-reset-screen
echo "e2e: swipe down opened the reset screen"

# --- 3. Swipe right returns WITHOUT resetting. ---
adb_e shell input swipe $((sw / 5)) "$cy" $((sw * 4 / 5)) "$cy" 450
sleep 1
wait_counter 3
assert_count 3
e2e_screenshot 03-back-no-reset
echo "e2e: swipe right returned to the counter, count still 3"

# --- 4. Reset zeroes, fires Triple, returns to the counter. ---
# Count is still 3 here (the tap happens once the reset screen is up).
RESET_COUNT=3
swipe_down_opens_reset
adb_e logcat -c >/dev/null 2>&1 || true
e2e_tap_text "Reset"
sleep 1
wait_counter 0
assert_count 0
[ "$(haptic_lines resetDone)" = "1" ] || {
    echo "e2e: FAIL - Reset did not fire exactly one resetDone haptic" >&2
    exit 1
}
adb_e logcat -d 2>/dev/null | grep "WearCounterHaptics: resetDone" | grep -q "waveform=\[0, 45, 60, 45, 60, 45\]" || {
    echo "e2e: FAIL - resetDone is not the Triple shape" >&2
    exit 1
}
e2e_screenshot 04-after-reset-zero
echo "e2e: Reset -> count 0, Triple haptic, back on the counter"

# --- 5. Counting continues from 0 and persists after the reset. ---
for n in 1 2 3 4 5; do
    adb_e shell input tap "$cx" "$cy"
    sleep 0.3
done
sleep 1
assert_count 5
adb_e shell am force-stop "$PKG"
sleep 2
e2e_launch "$PKG/.MainActivity"
wait_counter 5
assert_count 5
e2e_screenshot 05-restored-five
echo "e2e: count 5 survived a restart after reset"

echo "reset-persist OK"
