package com.connor.wearcounter

import android.os.Bundle
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Hold time on the counter screen that decrements the count (hold to
 * confirm, copied from the earlier wear app's hold-to-confirm fill). 600 ms
 * as of v4 (was 1 s in v3, 1.5 s in v1/v2).
 */
const val HOLD_MS = 600L

/** How fast the hold fill pulls back when the press ends early. */
const val RETRACT_MS = 180L

/** Medium gray for the hold fill, over the black background. */
private val HoldFillColor = Color(0xFF808080)

/** Downward drag (px) past which the counter opens the reset screen. */
private val RESET_SWIPE_DP = 96.dp

private enum class Screen { Counter, Reset }

/**
 * One counter, two screens. The counter screen is a fully black
 * (AMOLED) surface with one large white number: a quick tap anywhere
 * increments; a press and hold grows a gray disc from the touch point
 * and, at full fill (600 ms), decrements by exactly 1 (floor at zero).
 * Swiping down opens a reset screen with one Reset button; swiping
 * right on it returns without resetting. The count is saved to
 * app-private storage on every change and restored on launch.
 * Haptics are the only feedback.
 */
class MainActivity : ComponentActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Debug builds only: flag main-thread disk IO in logcat
        // (StrictMode) - the cold-start e2e scenario asserts on these.
        // See learnings/cold-start-main-thread-io.md.
        if (BuildConfig.DEBUG) {
            android.os.StrictMode.setThreadPolicy(
                android.os.StrictMode.ThreadPolicy.Builder().detectAll().penaltyLog().build()
            )
            android.os.StrictMode.setVmPolicy(
                android.os.StrictMode.VmPolicy.Builder().detectAll().penaltyLog().build()
            )
        }
        // The screen must not sleep while the app is open.
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        setContent { WearCounterScreen() }
    }
}

@Composable
private fun WearCounterScreen() {
    val context = LocalContext.current
    // Restored on Dispatchers.IO (cold-start gardening, cold-start gardening):
    // the file read used to run inside this remember block on the main
    // thread. The screen renders black (its normal background) until the
    // restore lands, so no placeholder count is ever shown or tapped.
    var count by remember { mutableStateOf(0) }
    var restored by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(Unit) {
        count = withContext(Dispatchers.IO) { CountStore.load(context) }
        restored = true
    }
    fun persist(value: Int) {
        scope.launch(Dispatchers.IO) { CountStore.save(context, value) }
    }
    var screen by remember { mutableStateOf(Screen.Counter) }

    // Hold-to-confirm fill state (counter screen only), same shape as
    // the earlier wear app: the disc grows from the exact press offset.
    var pressOffset by remember { mutableStateOf(Offset.Zero) }
    var pressStartMs by remember { mutableStateOf(0L) }
    var isPressing by remember { mutableStateOf(false) }
    var holdProgress by remember { mutableStateOf(0f) }

    // Accumulated drag distances (px), one per gesture detector.
    var counterDragPx by remember { mutableStateOf(0f) }
    var resetDragPx by remember { mutableStateOf(0f) }

    val resetSwipePx = with(LocalDensity.current) { RESET_SWIPE_DP.toPx() }

    fun openReset() {
        counterDragPx = 0f
        screen = Screen.Reset
    }

    fun resetCount() {
        // Set to 0, Triple cue, back to the counter screen.
        count = 0
        persist(count)
        Haptics.triple(context)
        screen = Screen.Counter
    }

    fun holdCompleted() {
        // Full fill reached while the finger is still down: decrement
        // by exactly 1, ONCE per press. Floor at zero: an empty count
        // changes nothing and fires no haptic (the fill itself still
        // played). No auto-repeat: keeping the finger down after this
        // fires nothing more, and the eventual release fires nothing.
        if (count > 0) {
            count -= 1
            persist(count)
            Haptics.double(context)
        }
    }

    // Hold progress: while a press is down on the counter screen the
    // gray disc grows linearly with elapsed hold time; reaching
    // HOLD_MS fires the decrement. A press released early retracts
    // the fill over RETRACT_MS and leaves the count untouched. The
    // 16 ms poll of elapsed press time is the the earlier wear app mechanism.
    LaunchedEffect(isPressing) {
        if (isPressing) {
            val start = pressStartMs
            while (true) {
                val elapsed = System.currentTimeMillis() - start
                holdProgress = (elapsed.toFloat() / HOLD_MS).coerceIn(0f, 1f)
                if (elapsed >= HOLD_MS) {
                    holdCompleted()
                    break
                }
                delay(16)
            }
        } else if (holdProgress > 0f) {
            val from = holdProgress
            val t0 = System.currentTimeMillis()
            while (true) {
                val k = (System.currentTimeMillis() - t0).toFloat() / RETRACT_MS
                if (k >= 1f) {
                    holdProgress = 0f
                    break
                }
                holdProgress = from * (1f - k)
                delay(16)
            }
        }
    }

    when (screen) {
        Screen.Counter -> CounterScreen(
            count = count,
            holdProgress = holdProgress,
            pressOffset = pressOffset,
            resetSwipePx = resetSwipePx,
            onPressStart = { offset ->
                pressOffset = offset
                pressStartMs = System.currentTimeMillis()
                isPressing = true
            },
            onPressEnd = { isPressing = false },
            onTap = {
                count += 1
                persist(count)
                Haptics.single(context)
            },
            onDragDelta = { px -> counterDragPx += px },
            onDragReset = { counterDragPx = 0f },
            onSwipeDown = {
                if (counterDragPx >= resetSwipePx) openReset()
                counterDragPx = 0f
            },
        )

        Screen.Reset -> ResetScreen(
            resetSwipePx = resetSwipePx,
            onDragDelta = { px -> resetDragPx += px },
            onDragReset = { resetDragPx = 0f },
            onSwipeRight = {
                // Swipe right returns to the counter WITHOUT resetting.
                if (resetDragPx >= resetSwipePx) screen = Screen.Counter
                resetDragPx = 0f
            },
            onReset = { resetCount() },
        )
    }
}

@Composable
private fun CounterScreen(
    count: Int,
    holdProgress: Float,
    pressOffset: Offset,
    resetSwipePx: Float,
    onPressStart: (Offset) -> Unit,
    onPressEnd: () -> Unit,
    onTap: () -> Unit,
    onDragDelta: (Float) -> Unit,
    onDragReset: () -> Unit,
    onSwipeDown: () -> Unit,
) {
    // Counter-screen gestures, same split as the earlier wear app's recording
    // screen:
    // - A quick tap (released before the long-press timeout) fires
    //   onTap on release: count +1, Single haptic.
    // - A press still down at the long-press timeout is consumed by
    //   the (deliberately empty) onLongPress handler, so it can never
    //   also fire onTap when it is finally released: it has become a
    //   hold. That makes a medium press (released after the
    //   long-press point but before HOLD_MS) do nothing.
    // - onPress tracks the press from its real offset; the hold
    //   LaunchedEffect grows the fill and fires the decrement at
    //   HOLD_MS.
    val tapGestures = Modifier.pointerInput(Unit) {
        detectTapGestures(
            onPress = { offset ->
                onPressStart(offset)
                try {
                    tryAwaitRelease()
                } finally {
                    onPressEnd()
                }
            },
            onTap = { onTap() },
            onLongPress = {
                // Consumed on purpose; see above. The hold's own
                // action runs from the onPress state and the hold
                // effect.
            },
        )
    }

    // Swipe down opens the reset screen. A downward drag that starts
    // on this surface; the system owns a swipe that starts at the
    // very top edge. The drag detector claims the pointer once the
    // touch slop is passed, which also cancels a pending tap/hold,
    // so a swipe can never increment.
    val swipeGestures = Modifier.pointerInput(Unit) {
        detectVerticalDragGestures(
            onDragStart = { onDragReset() },
            onVerticalDrag = { change, dragAmount ->
                onDragDelta(dragAmount)
                change.consume()
            },
            onDragEnd = { onSwipeDown() },
            onDragCancel = { onDragReset() },
        )
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black)
            .then(swipeGestures)
            .then(tapGestures),
        contentAlignment = Alignment.Center
    ) {
        if (holdProgress > 0f) {
            Canvas(modifier = Modifier.fillMaxSize()) {
                val corners = listOf(
                    Offset.Zero,
                    Offset(size.width, 0f),
                    Offset(0f, size.height),
                    Offset(size.width, size.height),
                )
                val maxDistance = corners.maxOf { (pressOffset - it).getDistance() }
                drawCircle(
                    color = HoldFillColor,
                    radius = holdProgress * maxDistance,
                    center = pressOffset,
                )
            }
        }
        Text(
            text = count.toString(),
            style = MaterialTheme.typography.displayLarge.copy(
                color = Color.White,
                fontSize = 72.sp,
            ),
            maxLines = 1,
            textAlign = TextAlign.Center,
        )
    }
}

@Composable
private fun ResetScreen(
    resetSwipePx: Float,
    onDragDelta: (Float) -> Unit,
    onDragReset: () -> Unit,
    onSwipeRight: () -> Unit,
    onReset: () -> Unit,
) {
    // Swipe right returns to the counter without resetting.
    val swipeGestures = Modifier.pointerInput(Unit) {
        detectHorizontalDragGestures(
            onDragStart = { onDragReset() },
            onHorizontalDrag = { change, dragAmount ->
                onDragDelta(dragAmount)
                change.consume()
            },
            onDragEnd = { onSwipeRight() },
            onDragCancel = { onDragReset() },
        )
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black)
            .then(swipeGestures),
        contentAlignment = Alignment.Center
    ) {
        Button(onClick = onReset) {
            Text("Reset")
        }
    }
}
