package com.connor.wearcounter

import android.content.Context
import java.io.File

/**
 * The rolling count, persisted to app-private storage on EVERY change
 * and restored on launch, so the count survives the app closing.
 *
 * A one-line text file in filesDir: writing is atomic enough for a
 * single-process UI app (writeText truncates and writes in one call),
 * and any read failure or garbage content falls back to 0 rather than
 * crashing the counter. Loading is synchronous: like the earlier wear app's
 * first-frame permission lookup, the read is a tiny local file read,
 * cheap enough to run during the first composition so the very first
 * frame already shows the restored count instead of a placeholder 0.
 */
internal object CountStore {

    private const val FILE_NAME = "count.txt"

    fun load(context: Context): Int = try {
        File(context.filesDir, FILE_NAME).readText().trim().toIntOrNull()
            ?.coerceAtLeast(0) ?: 0
    } catch (_: Exception) {
        0
    }

    fun save(context: Context, count: Int) {
        try {
            File(context.filesDir, FILE_NAME).writeText(count.toString())
        } catch (_: Exception) {
            // Persistence is best-effort: the count on screen is the
            // truth for this session even if the write failed.
        }
    }
}
