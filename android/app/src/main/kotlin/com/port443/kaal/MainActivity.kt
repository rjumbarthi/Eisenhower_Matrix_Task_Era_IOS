package com.port443.kaal

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.os.Bundle
import android.telephony.TelephonyManager
import com.port443.kaal.blocker.registerBlockerChannel
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) takeShortcut(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        takeShortcut(intent)
    }

    // App-icon shortcuts (res/xml/shortcuts.xml) queue the same actions widgets do.
    private fun takeShortcut(intent: Intent) {
        val action = intent.getStringExtra("shortcut") ?: return
        intent.removeExtra("shortcut")
        VoiceStore.enqueue(this, action)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        registerBlockerChannel(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "taskera/device")
            .setMethodCallHandler { call, result ->
                if (call.method != "carrier") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val phone = getSystemService(TELEPHONY_SERVICE) as TelephonyManager
                result.success(phone.networkOperatorName.ifEmpty { null })
            }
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
