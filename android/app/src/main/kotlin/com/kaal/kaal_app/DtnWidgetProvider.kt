package com.kaal.kaal_app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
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

                val launchIntent = HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java
                )
                setOnClickPendingIntent(R.id.dtn_widget_root, launchIntent)
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
