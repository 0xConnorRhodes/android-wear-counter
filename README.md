# Wear Counter

A Wear OS tally counter: tap anywhere to add one, hold to take one
back, swipe down to reset.

## What it does

One count on a fully black (AMOLED-friendly) screen, Wear OS round or
square:

- A quick tap anywhere adds 1, with a short single haptic pulse.
- Pressing and holding grows a gray disc from the exact touch point;
  when it fills the screen (600 ms) the count decrements by exactly
  1, with a double pulse. Releasing early retracts the fill without
  changing anything, and an empty counter never drops below zero.
- Swiping down opens a reset screen with one Reset button; Reset
  zeroes the count with a triple pulse. Swiping right on that screen
  returns without resetting.
- The count is saved to app-private storage on every change and
  restored on launch, so it rolls across app restarts.
- Haptics are the only feedback (no sound), and the screen stays on
  while the app is open.

Standalone watch app: no phone companion, no network, no accounts.

## Build

JDK 17, Android Gradle Plugin 8.7.3, compileSdk 35, Kotlin +
Compose. With a local SDK:

    ./gradlew :app:assembleDebug

Or with Nix, which pins the JDK and the SDK pieces:

    nix-shell --run './gradlew :app:assembleDebug'

APK out: `app/build/outputs/apk/debug/app-debug.apk`. Install it on
the watch with `adb install` (Wear OS developer options, Wireless
debugging):

    adb install app/build/outputs/apk/debug/app-debug.apk

### Signing

The APK's signing key is the app's install identity: Android refuses
an update signed with a different key. The build reads the keystore
path from a machine-local config that is never committed, so every
build on a machine signs the same way:

1. Copy `local.properties.example` to
   `~/.config/wear-counter/local.properties`.
2. Set `wearcounter.debugKeystore` to your debug keystore (the
   default `~/.android/debug.keystore` is what Android Studio uses).
   The build fails while the file is missing, so a checkout can
   never silently build with the wrong identity.

The version lives in `version.properties` (`versionCode` /
`versionName`), which is deliberately untracked: fresh checkouts
build as version 1, which is fine for local use.

## Tests

    ./gradlew testDebugUnitTest

Robolectric unit tests cover the count persistence (missing file,
round trip, corrupt content, negative clamp) and the haptic shapes
(pulse counts and gaps as plain data).

## E2E scenarios

`scripts/android-e2e/wear_counter/` holds adb-driven scenarios for a
round Wear OS emulator (Wear OS 5, `wearos_small_round`): counter
gestures (tap, medium press, hold fill, floor at zero), reset
persistence (force-stop and relaunch, swipe-down reset, swipe-right
cancel), and launcher icon + launch. Each script sources the shared
`scripts/android-e2e/lib.sh` helpers (dump-based taps, screenshots,
haptic assertions over logcat).

Run one against a booted emulator, with the APK installed:

    ANDROID_SERIAL=emulator-5554 \
      bash scripts/android-e2e/wear_counter/10-counter-gestures.sh

## Licence

MIT. See [LICENSE](LICENSE).
