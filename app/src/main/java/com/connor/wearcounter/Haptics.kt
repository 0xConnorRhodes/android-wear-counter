package com.connor.wearcounter

import android.content.Context
import android.os.VibrationEffect
import android.os.Vibrator
import android.util.Log

/**
 * Haptic cues: the only feedback the app gives (no sound).
 *
 * Three fixed shapes, same VibrationEffect approach as the earlier wear app:
 * - Tap increments: Single, one 45 ms pulse.
 * - Hold complete (decrement): Double, two 45 ms pulses with a 60 ms
 *   gap between them.
 * - Reset: Triple, three 45 ms pulses with 60 ms gaps.
 *
 * The timings live as plain data so unit tests can pin the shapes
 * without a vibrator, and every cue logs under the WearCounterHaptics
 * tag at the moment the effect is handed to the Vibrator service
 * (the emulator has no physical vibrator, so e2e asserts the cues
 * through these logcat lines).
 */
internal data class HapticPattern(
    val pulses: Int,
    val lengthMs: Long,
    val gapMs: Long,
) {
    /** VibrationEffect waveform timings: delay 0, then pulse/gap pairs. */
    fun waveformTimings(): LongArray {
        val timings = LongArray(1 + pulses + (pulses - 1))
        timings[0] = 0L
        var i = 1
        repeat(pulses) { p ->
            timings[i++] = lengthMs
            if (p < pulses - 1) timings[i++] = gapMs
        }
        return timings
    }

    fun totalMs(): Long = waveformTimings().sum()

    /** Short human summary for the log line, e.g. "2 x 45 ms". */
    fun describe(): String = when {
        pulses == 1 -> "1 x $lengthMs ms"
        else -> "$pulses x $lengthMs ms, $gapMs ms gap"
    }
}

internal object HapticPatterns {
    /** Tap increment: one 45 ms pulse. */
    val SINGLE = HapticPattern(pulses = 1, lengthMs = 45, gapMs = 60)

    /** Hold complete (decrement): two 45 ms pulses, 60 ms gap. */
    val DOUBLE = HapticPattern(pulses = 2, lengthMs = 45, gapMs = 60)

    /** Reset: three 45 ms pulses, 60 ms gaps. */
    val TRIPLE = HapticPattern(pulses = 3, lengthMs = 45, gapMs = 60)
}

internal object Haptics {

    /** Tap registered: Single. */
    fun single(context: Context) {
        play(context, HapticPatterns.SINGLE, "tapIncrement")
    }

    /** Hold completed and decremented: Double. */
    fun double(context: Context) {
        play(context, HapticPatterns.DOUBLE, "holdDecrement")
    }

    /** Reset done: Triple. */
    fun triple(context: Context) {
        play(context, HapticPatterns.TRIPLE, "resetDone")
    }

    /**
     * Play a pattern, logging the effective shape under the
     * WearCounterHaptics tag at the moment the effect is handed to
     * the Vibrator service (this is what the emulator e2e asserts
     * on; the emulator has no physical vibrator).
     */
    fun play(context: Context, pattern: HapticPattern, label: String) {
        Log.i(
            "WearCounterHaptics",
            "$label: ${pattern.describe()} waveform=${pattern.waveformTimings().toList()}",
        )
        val effect = if (pattern.pulses == 1) {
            VibrationEffect.createOneShot(pattern.lengthMs, VibrationEffect.DEFAULT_AMPLITUDE)
        } else {
            VibrationEffect.createWaveform(pattern.waveformTimings(), -1)
        }
        vibrate(context, effect)
    }

    private fun vibrate(context: Context, effect: VibrationEffect) {
        try {
            @Suppress("DEPRECATION")
            val vibrator = context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                ?: return
            if (!vibrator.hasVibrator()) return
            vibrator.vibrate(effect)
        } catch (_: Exception) {
            // Haptics are a cue, never a blocker: a missing or failed
            // vibrator must not affect counting.
        }
    }
}
