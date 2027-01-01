package com.port443.kaal

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.content.res.Configuration
import android.widget.RemoteViews
import org.json.JSONArray
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * Home-screen "Do The Next" widget. Renders the current top task pushed from
 * Flutter via the home_widget shared store. Tapping it opens the app.
 */
class DtnWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.dtn_widget).apply {
                val title = widgetData.getString("dtn_title", "Nothing queued")
                    ?: "Nothing queued"
                val meta = widgetData.getString("dtn_meta", "Do The Next")
                    ?: "Do The Next"
                setTextViewText(R.id.dtn_widget_title, title)
                setTextViewText(R.id.dtn_widget_meta, meta)
                paint(context, widgetData)

                // The card and tick take the top task's quadrant colour.
                val q = runCatching {
                    JSONArray(widgetData.getString("dtn_tasks", "[]")).getJSONObject(0).getInt("q")
                }.getOrDefault(3)
                val quad = when (q) {
                    1 -> 0xFFF25022
                    2 -> 0xFF7FBA00
                    3 -> 0xFF00A4EF
                    else -> 0xFFFFB900
                }.toInt()
                setInt(R.id.dtn_widget_card, "setColorFilter", quad)
                setInt(R.id.dtn_widget_dot, "setColorFilter", quad)

                val launchIntent = HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java
                )
                setOnClickPendingIntent(R.id.dtn_widget_root, launchIntent)
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    /**
     * Settings > Display > Home screen widgets (look_* keys from DtnWidgetBridge).
     * Glass keeps the layout's colors: they come from res/color(-night)(-v31), which
     * the launcher resolves itself, so they follow the phone's dark mode and, on
     * Android 12+, its wallpaper colors. Only the opacity is set here.
     * Solid paints the app's theme, like the iOS widgets' Chrome.
     */
    private fun RemoteViews.paint(context: Context, data: SharedPreferences) {
        val glass = data.getString("look_glass", "true") != "false"
        val opacity = data.getString("look_opacity", null)?.toFloatOrNull() ?: 0.35f
        if (glass) {
            setInt(R.id.dtn_widget_bg, "setImageAlpha", (opacity.coerceIn(0f, 1f) * 255).toInt())
            setInt(R.id.dtn_widget_stroke, "setImageAlpha", 110)
            return
        }
        val theme = data.getString("look_theme", null)?.toIntOrNull() ?: 3
        val accent = data.getString("look_accent", null)?.toLongOrNull()?.toInt()
            ?: 0xFF0A84FF.toInt()
        val night = when (theme) {
            0, 2 -> true
            1 -> false
            else -> (context.resources.configuration.uiMode and
                Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
        }
        val bg = when {
            !night -> 0xFFFBFCFF
            theme == 0 -> 0xFF0A0A0C
            else -> 0xFF0D1B33
        }.toInt()
        setInt(R.id.dtn_widget_bg, "setColorFilter", bg)
        setInt(R.id.dtn_widget_bg, "setImageAlpha", 255)
        // SRC_ATOP keeps the filter color opaque, so the edge's faintness is the alpha.
        setInt(R.id.dtn_widget_stroke, "setColorFilter", if (night) 0xFFFFFFFF.toInt() else 0xFF000000.toInt())
        setInt(R.id.dtn_widget_stroke, "setImageAlpha", if (night) 0x33 else 0x1A)
        setTextColor(R.id.dtn_widget_title, if (night) 0xFFF2F2F7.toInt() else 0xFF1C1C1E.toInt())
        setTextColor(R.id.dtn_widget_meta, accent)
    }
}
