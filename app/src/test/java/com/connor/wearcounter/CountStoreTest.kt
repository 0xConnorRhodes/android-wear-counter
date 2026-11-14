package com.connor.wearcounter

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class CountStoreTest {

    private val context: Context = ApplicationProvider.getApplicationContext()

    @Test
    fun missingFileLoadsAsZero() {
        context.filesDir.resolve("count.txt").delete()
        assertEquals(0, CountStore.load(context))
    }

    @Test
    fun savedCountRoundTrips() {
        CountStore.save(context, 42)
        assertEquals(42, CountStore.load(context))
    }

    @Test
    fun zeroSavesAndRestores() {
        CountStore.save(context, 7)
        CountStore.save(context, 0)
        assertEquals(0, CountStore.load(context))
    }

    @Test
    fun corruptFileLoadsAsZero() {
        context.filesDir.resolve("count.txt").writeText("not a number")
        assertEquals(0, CountStore.load(context))
    }

    @Test
    fun negativeCountClampsToZeroOnLoad() {
        context.filesDir.resolve("count.txt").writeText("-5")
        assertEquals(0, CountStore.load(context))
    }

    @Test
    fun largeCountRoundTrips() {
        CountStore.save(context, 123456)
        assertEquals(123456, CountStore.load(context))
    }
}
