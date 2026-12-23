package com.port443.kaal.blocker

import android.accessibilityservice.AccessibilityService
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Rect
import android.graphics.drawable.GradientDrawable
import android.os.CountDownTimer
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Settings
import android.telecom.TelecomManager
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.view.inputmethod.InputMethodManager
import android.widget.LinearLayout
import android.widget.TextView

/** Where each app shows short videos. Unverified on real devices: see [verifiedReelPackages]. */
private val reelViewIds = mapOf(
    "com.instagram.android" to "com.instagram.android:id/clips_viewer_view_pager",
    "com.google.android.youtube" to "com.google.android.youtube:id/reel_recycler",
)

/** TikTok has no stable view id: any near full-screen vertical scroll counts as the feed. */
private val tikTokPackages = setOf("com.zhiliaoapp.musically", "com.ss.android.ugc.trill")

val reelPackages = reelViewIds.keys + tikTokPackages

/** Add a package here once its detection has been checked on a real phone. */
val verifiedReelPackages = emptySet<String>()

/** Kaal, Settings, the dialer and the launcher can never be blocked. */
fun neverBlocked(context: Context): Set<String> {
    val home = context.packageManager.resolveActivity(
        Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), 0,
    )?.activityInfo?.packageName
    val settings = context.packageManager.resolveActivity(Intent(Settings.ACTION_SETTINGS), 0)
        ?.activityInfo?.packageName
    val dialer = (context.getSystemService(Context.TELECOM_SERVICE) as TelecomManager).defaultDialerPackage
    return setOfNotNull(context.packageName, "com.android.settings", settings, home, dialer)
}

class BlockerService : AccessibilityService() {
    private lateinit var store: BlockerStore
    private val handler = Handler(Looper.getMainLooper())
    private var foreground = ""
    private var countedAt = SystemClock.elapsedRealtime()
    private var overlay: View? = null
    private var overlayKey = ""
    private var timer: CountDownTimer? = null
    private var tikTokFeed = false
    private var lastReelAt = 0L
    private var lastReelIndex = -1
    private var lastContentCheck = 0L

    private val tick = object : Runnable {
        override fun run() {
            count()
            evaluate()
            handler.postDelayed(this, TICK_MS)
        }
    }

    override fun onServiceConnected() {
        store = BlockerStore(this)
        handler.post(tick)
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent) {
        val pkg = event.packageName?.toString() ?: return
        when (event.eventType) {
            AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED -> {
                // Our own block screen, the notification shade and keyboards are not app switches.
                if (pkg == packageName && event.className?.toString()?.endsWith("MainActivity") != true) return
                if (pkg == "com.android.systemui" || pkg in keyboards()) return
                if (pkg != foreground) {
                    count()
                    foreground = pkg
                    tikTokFeed = false
                }
                evaluate()
            }
            AccessibilityEvent.TYPE_VIEW_SCROLLED -> if (pkg == foreground) onScroll(event)
            AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED -> {
                val now = SystemClock.elapsedRealtime()
                if (pkg == foreground && pkg in reelViewIds && now - lastContentCheck > 500) {
                    lastContentCheck = now
                    evaluate()
                }
            }
        }
    }

    override fun onInterrupt() {}

    override fun onUnbind(intent: Intent?): Boolean {
        handler.removeCallbacks(tick)
        hide()
        return super.onUnbind(intent)
    }

    private fun keyboards() = (getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager)
        .enabledInputMethodList.map { it.packageName }

    /** Adds the time since the last call to the app in front. */
    private fun count() {
        val now = SystemClock.elapsedRealtime()
        val seconds = ((now - countedAt) / 1000).toInt()
        if (seconds == 0) return
        countedAt += seconds * 1000L
        val screenOn = (getSystemService(Context.POWER_SERVICE) as PowerManager).isInteractive
        // A gap far longer than a tick means the phone slept.
        if (!screenOn || overlay != null || seconds > TICK_MS / 1000 * 3) return
        if (store.config().rules.none { foreground in it.apps }) return
        store.update { it.usedSec.merge(foreground, seconds, Int::plus) }
    }

    private fun onReelScreen(): Boolean {
        if (foreground in tikTokPackages) return tikTokFeed
        val id = reelViewIds[foreground] ?: return false
        return rootInActiveWindow?.findAccessibilityNodeInfosByViewId(id)?.any { it.isVisibleToUser } == true
    }

    private fun onScroll(event: AccessibilityEvent) {
        if (foreground !in reelPackages || overlay != null) return
        val source = event.source ?: return
        if (foreground in tikTokPackages) {
            val bounds = Rect().also { source.getBoundsInScreen(it) }
            if (bounds.height() < resources.displayMetrics.heightPixels * 0.8) return
            tikTokFeed = true
        } else if (source.viewIdResourceName != reelViewIds[foreground]) {
            return
        }
        // One swipe fires several scroll events.
        val now = SystemClock.elapsedRealtime()
        if (now - lastReelAt < 700 || (event.fromIndex >= 0 && event.fromIndex == lastReelIndex)) return
        lastReelAt = now
        lastReelIndex = event.fromIndex
        store.update { it.reels.merge(foreground, 1, Int::plus) }
        evaluate()
    }

    private fun evaluate() {
        val pkg = foreground
        if (pkg.isEmpty() || pkg in neverBlocked(this)) return hide()
        val rules = store.config().rules
        val day = store.day()
        val now = System.currentTimeMillis()
        val app = unlessUnlocked(
            decideApp(rules, pkg, store.now(), day.usedSec, store.focusApps(now)),
            store.unlockedUntil("app:$pkg"), now,
        )
        if (app != null) return show(app, pkg, reel = false)
        // Only a recognised reel screen is blocked, so failed detection lets the app through.
        val reel = unlessUnlocked(decideReel(rules, pkg, day.reels), store.unlockedUntil("reel:$pkg"), now)
        if (reel != null && onReelScreen()) return show(reel, pkg, reel = true)
        hide()
    }

    private fun hide() {
        timer?.cancel()
        overlay?.let { (getSystemService(Context.WINDOW_SERVICE) as WindowManager).removeView(it) }
        overlay = null
        overlayKey = ""
    }

    private fun show(block: Block, pkg: String, reel: Boolean) {
        val key = "$pkg:$reel:${block.ruleId}"
        if (key == overlayKey) return
        hide()
        overlayKey = key

        val screen = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.parseColor("#F216161D"))
            setPadding(dp(32), dp(32), dp(32), dp(32))
            isClickable = true // swallow touches meant for the app underneath
        }
        fun text(value: String, size: Float, color: Int, gap: Int) = TextView(this).apply {
            text = value
            textSize = size
            setTextColor(color)
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, dp(gap))
            screen.addView(this)
        }
        text(getString(if (reel) R_REELS else R_BLOCKED), 24f, Color.WHITE, 8)
        text(block.ruleName, 14f, Color.parseColor("#B3FFFFFF"), 24)
        val task = store.config().topTask
        if (task.isNotEmpty()) {
            text(getString(R_NEXT), 11f, Color.parseColor("#80FFFFFF"), 4)
            text(task, 18f, Color.WHITE, 32)
        }

        fun button(label: String, fill: Int) = TextView(this).apply {
            text = label
            textSize = 15f
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            background = GradientDrawable().apply { setColor(fill); cornerRadius = dp(14).toFloat() }
            screen.addView(this, LinearLayout.LayoutParams(dp(260), dp(48)).apply { topMargin = dp(10) })
        }
        button(getString(R_CLOSE), Color.parseColor("#0A84FF")).setOnClickListener {
            store.update { it.resisted++ }
            hide()
            performGlobalAction(if (reel) GLOBAL_ACTION_BACK else GLOBAL_ACTION_HOME)
        }
        if (!block.strict) {
            val more = button("", Color.parseColor("#33FFFFFF"))
            more.isEnabled = false
            more.alpha = 0.5f
            timer = object : CountDownTimer(30_000, 1000) {
                override fun onTick(left: Long) {
                    more.text = getString(R_MORE_WAIT, (left + 999) / 1000)
                }

                override fun onFinish() {
                    more.text = getString(R_MORE)
                    more.isEnabled = true
                    more.alpha = 1f
                }
            }.start()
            more.setOnClickListener {
                store.unlock("${if (reel) "reel" else "app"}:$pkg", 5)
                store.update { it.overrides++ }
                hide()
            }
        }

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT,
        )
        (getSystemService(Context.WINDOW_SERVICE) as WindowManager).addView(screen, params)
        overlay = screen
    }

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()

    private companion object {
        const val TICK_MS = 5000L
        val R_BLOCKED = com.port443.kaal.R.string.blocker_blocked
        val R_REELS = com.port443.kaal.R.string.blocker_reels_done
        val R_NEXT = com.port443.kaal.R.string.blocker_next
        val R_CLOSE = com.port443.kaal.R.string.blocker_close
        val R_MORE = com.port443.kaal.R.string.blocker_more
        val R_MORE_WAIT = com.port443.kaal.R.string.blocker_more_wait
    }
}
