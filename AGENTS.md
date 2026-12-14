# wear-counter (Android, Kotlin + Compose)

Wear Counter: a standalone Wear OS tally counter (applicationId
`com.connor.wearcounter`, the on-device install identity; it must
never change, or installs stop being updates). One count on a black
surface; tap to increment, hold 600 ms to decrement, swipe down to
reset. The count is one line in app-private storage
(`files/count.txt`). The debug signing keystore is the machine-level
one, read from `~/.config/wear-counter/local.properties` (template:
`local.properties.example`); a different key breaks install-over
updates.

## Layout

```
app/src/main/java/com/connor/wearcounter/
  MainActivity.kt      # the two screens (Counter, Reset) and every
                       # gesture: tap / hold fill / swipe-down / swipe-right
  CountStore.kt        # the persisted count (files/count.txt, load/save
                       # on Dispatchers.IO, garbage falls back to 0)
  Haptics.kt           # the three cue shapes as plain data (single /
                       # double / triple 45 ms pulses, 60 ms gaps), logged
                       # under WearCounterHaptics for the e2e assertions
app/src/main/AndroidManifest.xml  # VIBRATE, standalone watch app
app/src/test/                    # Robolectric tests for the two stores
scripts/android-e2e/wear_counter/ # adb scenarios on a round Wear OS AVD
scripts/android-e2e/lib.sh       # shared scenario helpers
scripts/bin/run-checks           # push-gate pointer (see below)
```

No servers, no credentials, no sync, no telemetry, nothing baked
into the build.

## Build and verify

- Build: `./gradlew :app:assembleDebug` (or `nix-shell --run
  './gradlew :app:assembleDebug'`; the shell pins JDK 17, platform
  35, build-tools 35.0.0).
- Unit tests: `./gradlew testDebugUnitTest` (Robolectric).
- E2E scenarios: boot a round Wear OS emulator, install the APK, run
  the scripts under `scripts/android-e2e/wear_counter/` with
  `ANDROID_SERIAL` set (see README).
- The machine-local build config must exist before anything builds
  (`~/.config/wear-counter/local.properties`).

## Push gate

`scripts/bin/run-checks` is a thin pointer to the maintainer's
central pre-push check suite; the global git pre-push hook invokes
it on every push, and it can be run by hand for a full check. It
needs the machine-local build config to exist, same as the build.

## Release flow

Releases are stamped by the maintainer's release script, which
assigns the next version, builds the debug APK, verifies the signing
certificate matches the deployed build, commits the release
metadata, and ships the APK to the GitHub Releases of this repo.
`version.properties` is untracked and never dirties the tree.

## Gotchas

- `count.txt` only exists after the FIRST change: a fresh install
  has no file, and missing reads as 0 (the e2e fresh-state
  assertions rely on this).
- On a Wear OS emulator, injected swipes race the system's top-edge
  gesture zone: the reset-screen swipe starts at 1/3 screen height,
  never near the top edge, and retries up to 3 times.
- The watch/emulator screen times out fast; `input keyevent
  KEYCODE_WAKEUP` brings the app back before screenshots.
