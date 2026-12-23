package com.port443.kaal.blocker

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.LocalDateTime

class Config(
    val rules: List<Rule> = emptyList(),
    val focusApps: Set<String> = emptySet(),
    val focusLock: Boolean = false,
    val focusUntilMs: Long = 0,
    val topTask: String = "",
)

private fun JSONArray.strings() = (0 until length()).map { getString(it) }.toSet()
private fun JSONObject.intOrNull(k: String) = if (isNull(k)) null else getInt(k)
private fun JSONObject.counts(k: String): MutableMap<String, Int> {
    val o = optJSONObject(k) ?: return mutableMapOf()
    return o.keys().asSequence().associateWith { o.getInt(it) }.toMutableMap()
}

/** Today's counters. They reset at local midnight. */
class Day(
    val date: String,
    val usedSec: MutableMap<String, Int> = mutableMapOf(),
    val reels: MutableMap<String, Int> = mutableMapOf(),
    var resisted: Int = 0,
    var overrides: Int = 0,
)

/** Everything the service needs, kept in native storage so it works without Flutter. */
class BlockerStore(private val context: Context) {
    private val prefs = context.getSharedPreferences("kaal_blocker", Context.MODE_PRIVATE)
    private var cachedRaw: String? = null
    private var cached = Config()

    fun setConfig(json: String) = prefs.edit().putString("config", json).apply()

    /** Unreadable config blocks nothing. */
    fun config(): Config {
        val raw = prefs.getString("config", null)
        if (raw == cachedRaw) return cached
        cachedRaw = raw
        cached = try {
            val o = JSONObject(raw!!)
            val arr = o.getJSONArray("rules")
            Config(
                rules = (0 until arr.length()).map { i ->
                    val r = arr.getJSONObject(i)
                    val days = r.getJSONArray("days")
                    Rule(
                        r.getString("id"), r.getString("name"), r.getJSONArray("apps").strings(),
                        r.getBoolean("enabled"), r.getBoolean("strict"),
                        (0 until days.length()).map { days.getInt(it) }.toSet(),
                        r.intOrNull("startMin"), r.intOrNull("endMin"),
                        r.intOrNull("dailyMinutes"), r.intOrNull("reelLimit"),
                    )
                },
                focusApps = o.getJSONArray("focusApps").strings(),
                focusLock = o.getBoolean("focusLock"),
                focusUntilMs = o.optLong("focusUntilMs"),
                topTask = o.optString("topTask"),
            )
        } catch (_: Exception) {
            Config()
        }
        return cached
    }

    /** The apps Focus lock is blocking right now, or null if it isn't. */
    fun focusApps(nowMs: Long = System.currentTimeMillis()): Set<String>? {
        val c = config()
        if (!c.focusLock) return null
        // Read Flutter's own Pomodoro state, so pausing from the notification
        // lifts the lock even when Kaal is closed. See pomodoro_provider.dart.
        val f = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        fun long(k: String) = (f.all["flutter.kaal.pomodoro.$k"] as? Number)?.toLong() ?: 0
        val pomodoroEnd = pomodoroEndMs(
            f.getBoolean("flutter.kaal.pomodoro.running", false),
            long("runningSinceMs"), long("durationSec"), long("elapsedAtPause"),
        )
        return if (nowMs < maxOf(c.focusUntilMs, pomodoroEnd)) c.focusApps else null
    }

    fun day(): Day {
        val today = LocalDate.now().toString()
        return try {
            val o = JSONObject(prefs.getString("day", "{}")!!)
            if (o.optString("date") != today) Day(today)
            else Day(today, o.counts("usedSec"), o.counts("reels"), o.optInt("resisted"), o.optInt("overrides"))
        } catch (_: Exception) {
            Day(today)
        }
    }

    fun update(change: (Day) -> Unit) {
        val d = day().also(change)
        val o = JSONObject()
            .put("date", d.date)
            .put("usedSec", JSONObject(d.usedSec as Map<*, *>))
            .put("reels", JSONObject(d.reels as Map<*, *>))
            .put("resisted", d.resisted)
            .put("overrides", d.overrides)
        prefs.edit().putString("day", o.toString()).apply()
    }

    /** [key] is "app:<package>" or "reel:<package>". */
    fun unlockedUntil(key: String) = prefs.getLong("unlock.$key", 0)

    fun unlock(key: String, minutes: Int) =
        prefs.edit().putLong("unlock.$key", System.currentTimeMillis() + minutes * 60_000L).apply()

    fun now(): Now = LocalDateTime.now().let { Now(it.dayOfWeek.value, it.hour * 60 + it.minute) }

    /** Rules blocking something right now. Strict ones can't be edited meanwhile. */
    fun blockingRuleIds(): List<String> {
        val d = day()
        val now = now()
        return config().rules.filter { r ->
            r.apps.any { pkg ->
                decideApp(listOf(r), pkg, now, d.usedSec, null) != null ||
                    decideReel(listOf(r), pkg, d.reels) != null
            }
        }.map { it.id }
    }
}
