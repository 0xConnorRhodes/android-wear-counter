package com.connor.wearcounter

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * Haptic cue shapes are data (pulses, length, gap) computed into
 * VibrationEffect waveforms. Pins the three cues the app uses:
 * Single for tap increment, Double for hold decrement, Triple for
 * reset - all 45 ms pulses with 60 ms gaps.
 */
class HapticsPatternTest {

    @Test
    fun singleIsOne45msPulse() {
        assertArrayEquals(
            longArrayOf(0, 45),
            HapticPatterns.SINGLE.waveformTimings(),
        )
        assertEquals(45L, HapticPatterns.SINGLE.totalMs())
    }

    @Test
    fun doubleIsTwo45msPulsesWith60msGap() {
        assertArrayEquals(
            longArrayOf(0, 45, 60, 45),
            HapticPatterns.DOUBLE.waveformTimings(),
        )
        assertEquals(150L, HapticPatterns.DOUBLE.totalMs())
    }

    @Test
    fun tripleIsThree45msPulsesWith60msGaps() {
        assertArrayEquals(
            longArrayOf(0, 45, 60, 45, 60, 45),
            HapticPatterns.TRIPLE.waveformTimings(),
        )
        assertEquals(255L, HapticPatterns.TRIPLE.totalMs())
    }

    @Test
    fun cueMappingIsPinned() {
        // The three cues must stay bound to their shapes.
        assertEquals(HapticPattern(1, 45, 60), HapticPatterns.SINGLE)
        assertEquals(HapticPattern(2, 45, 60), HapticPatterns.DOUBLE)
        assertEquals(HapticPattern(3, 45, 60), HapticPatterns.TRIPLE)
    }
}
