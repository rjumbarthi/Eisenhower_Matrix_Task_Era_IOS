package com.port443.kaal

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import com.port443.kaal.blocker.registerBlockerChannel
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        registerBlockerChannel(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "taskera/home_widget_pin")
            .setMethodCallHandler { call, result ->
                if (call.method != "requestPin") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }

                val manager = AppWidgetManager.getInstance(this)
                val provider = ComponentName(this, DtnWidgetProvider::class.java)
                result.success(
                    manager.isRequestPinAppWidgetSupported &&
                        manager.requestPinAppWidget(provider, null, null)
                )
            }
    }
}
