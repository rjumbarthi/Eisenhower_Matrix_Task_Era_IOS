package com.port443.kaal.blocker

// The block-or-allow decision. No Android imports, so it runs in unit tests.

data class Rule(
    val id: String,
    val name: String,
    val apps: Set<String>,
    val enabled: Boolean,
    val strict: Boolean,
    val days: Set<Int>, // 1 = Monday
    val startMin: Int?,
    val endMin: Int?,
    val dailyMinutes: Int?,
    val reelLimit: Int?,
)

data class Now(val day: Int, val minute: Int)

data class Block(val ruleId: String, val ruleName: String, val strict: Boolean)

fun scheduleActive(r: Rule, now: Now): Boolean {
    val start = r.startMin ?: return false
    val end = r.endMin ?: return false
    if (start < end) return now.day in r.days && now.minute >= start && now.minute < end
    // Past midnight: the early hours belong to the day the schedule started.
    val yesterday = if (now.day == 1) 7 else now.day - 1
    return (now.day in r.days && now.minute >= start) || (yesterday in r.days && now.minute < end)
}

private fun used(r: Rule, counts: Map<String, Int>) = r.apps.sumOf { counts[it] ?: 0 }

private fun strictest(blocks: List<Block>) = blocks.firstOrNull { it.strict } ?: blocks.firstOrNull()

/** Whole-app block. [focusApps] is null when Focus lock is off. */
fun decideApp(rules: List<Rule>, pkg: String, now: Now, usedSec: Map<String, Int>, focusApps: Set<String>?): Block? {
    val hits = rules.filter { r ->
        r.enabled && pkg in r.apps &&
            (scheduleActive(r, now) || (r.dailyMinutes != null && used(r, usedSec) >= r.dailyMinutes * 60))
    }.map { Block(it.id, it.name, it.strict) }
    val focus = if (focusApps != null && pkg in focusApps) listOf(Block("focus", "Focus lock", false)) else emptyList()
    return strictest(focus + hits)
}

/** Block of the Reels or Shorts screen only. */
fun decideReel(rules: List<Rule>, pkg: String, reels: Map<String, Int>): Block? = strictest(
    rules.filter { r -> r.enabled && pkg in r.apps && r.reelLimit != null && used(r, reels) >= r.reelLimit }
        .map { Block(it.id, it.name, it.strict) },
)

/** "5 more minutes" and Post Mode. A strict block ignores both. */
fun unlessUnlocked(block: Block?, unlockedUntilMs: Long, nowMs: Long): Block? =
    if (block != null && !block.strict && nowMs < unlockedUntilMs) null else block

/** When the running Pomodoro ends, or 0 if none is running. */
fun pomodoroEndMs(running: Boolean, sinceMs: Long, durationSec: Long, elapsedSec: Long): Long =
    if (running) sinceMs + (durationSec - elapsedSec) * 1000 else 0
