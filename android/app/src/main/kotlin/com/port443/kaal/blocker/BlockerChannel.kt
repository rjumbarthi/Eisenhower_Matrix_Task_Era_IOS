package com.port443.kaal.blocker

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** The `taskera/blocker` channel. See lib/blocker/blocker_channel.dart. */
fun registerBlockerChannel(context: Context, messenger: BinaryMessenger) {
    val store = BlockerStore(context)
    val service = ComponentName(context, BlockerService::class.java)

    MethodChannel(messenger, "taskera/blocker").setMethodCallHandler { call, result ->
        when (call.method) {
            "status" -> {
                // Release builds don't declare the service until the Play declaration is filed.
                val available = try {
                    context.packageManager.getServiceInfo(service, 0)
                    true
                } catch (_: PackageManager.NameNotFoundException) {
                    false
                }
                val on = Settings.Secure.getString(
                    context.contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
                ).orEmpty().split(':').any { ComponentName.unflattenFromString(it) == service }
                val debug = context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
                result.success(
                    mapOf(
                        "available" to available,
                        "enabled" to on,
                        "reelApps" to (if (debug) reelPackages else verifiedReelPackages).toList(),
                    ),
                )
            }
            "openSettings" -> {
                context.startActivity(
                    Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
                result.success(null)
            }
            "apps" -> {
                val pm = context.packageManager
                val never = neverBlocked(context)
                val launchable = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
                result.success(
                    pm.queryIntentActivities(launchable, 0)
                        .filter { it.activityInfo.packageName !in never }
                        .map { mapOf("pkg" to it.activityInfo.packageName, "label" to it.loadLabel(pm).toString()) }
                        .distinctBy { it["pkg"] },
                )
            }
            "apply" -> {
                store.setConfig(call.arguments as String)
                result.success(null)
            }
            "stats" -> {
                val d = store.day()
                result.success(
                    mapOf(
                        "usedSec" to d.usedSec,
                        "reels" to d.reels,
                        "resisted" to d.resisted,
                        "overrides" to d.overrides,
                        "blockingRuleIds" to store.blockingRuleIds(),
                        "focusOn" to (store.focusApps() != null),
                    ),
                )
            }
            "unlock" -> {
                store.unlock("app:${call.argument<String>("pkg")}", call.argument<Int>("minutes")!!)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }
}
