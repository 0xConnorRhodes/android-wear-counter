#!/usr/bin/env bash
# wear_counter counter-screen gestures (v1), on a round Wear OS AVD.
#
# Run standalone against a booted round Wear OS emulator with the app
# installed (build first: ./gradlew :app:assembleDebug):
#   ANDROID_SERIAL=emulator-5554 bash scripts/android-e2e/wear_counter/10-counter-gestures.sh
#
# Asserted here (count checked two ways: the exact uiautomator text
# node AND files/count.txt via run-as, so a dump false-positive can
# never pass; haptics via the app's WearCounterHaptics logcat lines -
# the emulator has no physical vibrator):
# 1. Fresh install shows 0; quick tap anywhere increments to 1 and
#    fires the Single haptic (one 45 ms pulse).
# 2. A medium press (released after the long-press point, before
#    HOLD_MS) does NOTHING: no increment, no haptic, count unchanged.
# 3. A 600 ms hold fires the Double haptic (two 45 ms pulses, 60 ms
#    gap) and decrements by exactly ONE while the finger is still
#    down (input swipe holds the finger down past the 600 ms fill). A screenshot
#    is taken mid-hold: gray disc expanding from the touch point under
#    the white number.
# 4. Floor at zero: holding at count 0 plays the fill but changes
#    nothing and fires no haptic.
#
# Holds are synthesized with `input swipe x y x y <ms>`: a
# zero-distance swipe is a stationary press for its duration.
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

PKG="com.connor.wearcounter"

assert_count() { # N - exact text node AND persisted file agree
    e2e_node_center "$1" >/dev/null || {
        echo "e2e: FAIL - count '$1' not on screen" >&2
        e2e_screenshot 99-fail-count-"$1"
        exit 1
    }
    # count.txt is written on every CHANGE, so a fresh install has no
    # file yet: missing reads as 0 (a non-zero expectation then fails
    # here, as it should).
    stored="$(adb_e shell run-as "$PKG" cat files/count.txt 2>/dev/null | tr -d '\r' || true)"
    if [ -z "$stored" ]; then stored=0; fi
    [ "$stored" = "$1" ] || {
        echo "e2e: FAIL - count.txt says '$stored', expected '$1'" >&2
        exit 1
    }
}

haptic_lines() { adb_e logcat -d 2>/dev/null | grep -c "WearCounterHaptics: $1" || true; }

# Fresh state: pm clear wipes files/ (count.txt) → the count starts 0.
adb_e shell pm clear "$PKG" >/dev/null 2>&1 || true
adb_e shell am force-stop "$PKG" >/dev/null 2>&1 || true
adb_e logcat -c >/dev/null 2>&1 || true

e2e_launch "$PKG/.MainActivity"
for i in $(seq 1 20); do
    if e2e_node_center "0" >/dev/null 2>&1; then break; fi
    if e2e_text_on_screen "isn't responding"; then
        e2e_tap_text "Wait" || true
    fi
    # Wear OS sysui can pop its quick-settings panel over a fresh
    # launch; when the app is not resumed, dismiss and relaunch.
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
assert_count 0
e2e_screenshot 01-counter-zero
echo "e2e: fresh install shows 0"

# Screen center from the live display size (round AVD, 384x384).
size="$(adb_e shell wm size 2>/dev/null | grep -oE '[0-9]+x[0-9]+' | head -1)"
sw="${size%x*}"; sh="${size#*x}"
cx=$((sw / 2)); cy=$((sh / 2))
echo "e2e: display ${sw}x${sh}, gesture point ${cx},${cy}"

# --- 1. Quick tap: +1 and the Single haptic. ---
adb_e logcat -c >/dev/null 2>&1 || true
adb_e shell input tap "$cx" "$cy"
sleep 1
assert_count 1
[ "$(haptic_lines tapIncrement)" = "1" ] || {
    echo "e2e: FAIL - tap did not fire exactly one tapIncrement haptic" >&2
    exit 1
}
adb_e logcat -d 2>/dev/null | grep "WearCounterHaptics: tapIncrement" | grep -q "waveform=\[0, 45\]" || {
    echo "e2e: FAIL - tapIncrement is not the Single shape (one 45 ms pulse)" >&2
    exit 1
}
e2e_screenshot 02-counter-one
echo "e2e: quick tap -> 1, Single haptic logged"

# Second quick tap: 1 -> 2, another Single.
adb_e shell input tap "$cx" "$cy"
sleep 1
assert_count 2
[ "$(haptic_lines tapIncrement)" = "2" ] || {
    echo "e2e: FAIL - expected two tapIncrement haptics after two taps" >&2
    exit 1
}
e2e_screenshot 02b-counter-two
echo "e2e: second tap -> 2"

# --- 2. Medium press (500 ms): nothing happens, must NOT increment. ---
# v4 hold window is 600 ms, so a medium press sits between the long-press
# point (~400 ms) and the fill (600 ms); 500 ms leaves margin on both
# sides.
adb_e logcat -c >/dev/null 2>&1 || true
adb_e shell input swipe "$cx" "$cy" "$cx" "$cy" 500
sleep 1
assert_count 2
[ "$(haptic_lines tapIncrement)" = "0" ] || {
    echo "e2e: FAIL - medium press incremented (fired tapIncrement)" >&2
    exit 1
}
[ "$(haptic_lines holdDecrement)" = "0" ] || {
    echo "e2e: FAIL - medium press decremented (fired holdDecrement)" >&2
    exit 1
}
e2e_screenshot 03-after-medium-press
echo "e2e: medium press left count at 2 with no haptic"

# --- 3. 600 ms hold: decrement exactly once, Double haptic, finger down. ---
# Hold in the background so we can screenshot the disc mid-fill.
adb_e logcat -c >/dev/null 2>&1 || true
adb_e shell input swipe "$cx" "$cy" "$cx" "$cy" 2000 &
swipe_pid=$!
sleep 0.3   # ~50% through the 600 ms fill
e2e_screenshot 04-fill-mid-hold
wait $swipe_pid
sleep 1
assert_count 1
[ "$(haptic_lines holdDecrement)" = "1" ] || {
    echo "e2e: FAIL - hold did not fire exactly one holdDecrement haptic" >&2
    exit 1
}
adb_e logcat -d 2>/dev/null | grep "WearCounterHaptics: holdDecrement" | grep -q "waveform=\[0, 45, 60, 45\]" || {
    echo "e2e: FAIL - holdDecrement is not the Double shape" >&2
    exit 1
}
echo "e2e: 600 ms hold -> 2 becomes 1, Double haptic logged, mid-hold disc screenshotted"

# --- 4. Hold down to 0, then floor at zero. ---
adb_e logcat -c >/dev/null 2>&1 || true
adb_e shell input swipe "$cx" "$cy" "$cx" "$cy" 2000
sleep 1
assert_count 0
echo "e2e: second hold -> 1 becomes 0"

adb_e logcat -c >/dev/null 2>&1 || true
adb_e shell input swipe "$cx" "$cy" "$cx" "$cy" 2000
sleep 1
assert_count 0
[ "$(haptic_lines holdDecrement)" = "0" ] || {
    echo "e2e: FAIL - hold at zero fired holdDecrement (floor violated)" >&2
    exit 1
}
e2e_screenshot 05-counter-floor-zero
echo "e2e: floor holds - hold at 0 changes nothing, fires no haptic"

echo "counter-gestures OK"
