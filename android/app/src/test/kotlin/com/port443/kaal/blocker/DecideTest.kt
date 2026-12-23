package com.port443.kaal.blocker

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class DecideTest {
    private fun rule(
        id: String = "r", apps: Set<String> = setOf("a"), strict: Boolean = false,
        days: Set<Int> = setOf(1), start: Int? = null, end: Int? = null,
        daily: Int? = null, reel: Int? = null, enabled: Boolean = true,
    ) = Rule(id, id, apps, enabled, strict, days, start, end, daily, reel)

    private fun app(rules: List<Rule>, now: Now = Now(1, 600), used: Map<String, Int> = emptyMap(),
                    focus: Set<String>? = null, pkg: String = "a") =
        decideApp(rules, pkg, now, used, focus)?.ruleId

    @Test fun schedule() {
        val r = listOf(rule(start = 540, end = 1020))
        assertEquals("r", app(r, Now(1, 540)))
        assertNull(app(r, Now(1, 1020)))
        assertNull(app(r, Now(2, 600)))
        assertNull(app(r, pkg = "b"))
    }

    @Test fun pastMidnightBelongsToStartDay() {
        val r = listOf(rule(start = 1350, end = 390)) // Monday 22:30 to Tuesday 06:30
        assertEquals("r", app(r, Now(1, 1400)))
        assertEquals("r", app(r, Now(2, 100)))
        assertNull(app(r, Now(1, 100)))
        assertNull(app(r, Now(2, 1400)))
        assertEquals("r", app(listOf(rule(days = setOf(7), start = 1350, end = 390)), Now(1, 100)))
    }

    @Test fun dailyLimitIsSharedByTheRulesApps() {
        val r = listOf(rule(apps = setOf("a", "b"), daily = 10))
        assertNull(app(r, used = mapOf("a" to 300, "b" to 299)))
        assertEquals("r", app(r, used = mapOf("a" to 300, "b" to 300)))
    }

    @Test fun eitherLimitBlocks() {
        val r = listOf(rule(start = 0, end = 60, daily = 1))
        assertEquals("r", app(r, Now(1, 30)))
        assertEquals("r", app(r, Now(1, 600), mapOf("a" to 60)))
    }

    @Test fun focusLock() {
        assertEquals("focus", app(emptyList(), focus = setOf("a")))
        assertNull(app(emptyList(), focus = setOf("b")))
    }

    @Test fun strictRuleWins() {
        val r = listOf(rule("soft", start = 0, end = 1439), rule("hard", start = 0, end = 1439, strict = true))
        assertEquals("hard", app(r, focus = setOf("a")))
    }

    @Test fun disabledRuleDoesNothing() =
        assertNull(app(listOf(rule(start = 0, end = 1439, enabled = false))))

    @Test fun reelLimit() {
        assertEquals("r", decideReel(listOf(rule(reel = 0)), "a", emptyMap())?.ruleId)
        val r = listOf(rule(apps = setOf("a", "b"), reel = 100))
        assertNull(decideReel(r, "a", mapOf("a" to 99)))
        assertEquals("r", decideReel(r, "a", mapOf("a" to 60, "b" to 40))?.ruleId)
        assertNull("a reel limit never blocks the whole app", app(r, used = mapOf("a" to 999999)))
    }

    @Test fun overrideAndPostModeExpire() {
        val soft = Block("r", "r", false)
        assertNull(unlessUnlocked(soft, unlockedUntilMs = 2000, nowMs = 1000))
        assertEquals(soft, unlessUnlocked(soft, unlockedUntilMs = 2000, nowMs = 2000))
        val strict = Block("r", "r", true)
        assertEquals(strict, unlessUnlocked(strict, unlockedUntilMs = 2000, nowMs = 1000))
    }

    @Test fun pomodoroEnd() {
        assertEquals(0L, pomodoroEndMs(running = false, sinceMs = 1000, durationSec = 60, elapsedSec = 0))
        assertEquals(51_000L, pomodoroEndMs(running = true, sinceMs = 1000, durationSec = 60, elapsedSec = 10))
    }
}
