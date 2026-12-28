package com.port443.kaal

import android.content.Context
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONArray

/** The home_widget store, which lib/services/dtn_widget_bridge.dart reads. */
object VoiceStore {
    private fun prefs(context: Context) = HomeWidgetPlugin.getData(context)

    private fun array(context: Context, key: String): JSONArray =
        runCatching { JSONArray(prefs(context).getString(key, "") ?: "") }.getOrDefault(JSONArray())

    @Synchronized
    fun addTask(context: Context, title: String) {
        val inbox = array(context, "voice_inbox").put(title)
        prefs(context).edit().putString("voice_inbox", inbox.toString()).apply()
    }

    @Synchronized
    fun enqueue(context: Context, action: String) {
        val queued = prefs(context).getString("dtn_actions", "") ?: ""
        val next = if (queued.isEmpty()) action else "$queued,$action"
        prefs(context).edit().putString("dtn_actions", next).apply()
    }

    fun topTasks(context: Context): List<String> {
        val tasks = array(context, "dtn_tasks")
        return (0 until minOf(tasks.length(), 3)).map { tasks.getJSONObject(it).getString("title") }
    }
}
