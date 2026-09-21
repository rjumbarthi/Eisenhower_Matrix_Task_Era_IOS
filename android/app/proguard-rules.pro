# R8 keep rules for release builds. Dart is AOT-compiled, so these only protect
# the Java/Kotlin plugin layer that uses reflection or generated code.

# ── home_widget → androidx.work (WorkManager) + Room ────────────────────────
# R8 previously stripped these and the app crashed on startup.
-keep class androidx.work.** { *; }
-keep class * extends androidx.work.Worker { *; }
-keep class * extends androidx.work.ListenableWorker { *; }
-keep class androidx.room.** { *; }
-keep class * extends androidx.room.RoomDatabase { *; }
-keep @androidx.room.Database class * { *; }
-keep class androidx.startup.** { *; }
-keep class * extends androidx.startup.Initializer { *; }
-keep class es.antonborri.home_widget.** { *; }

# ── flutter_local_notifications (Gson reflection on scheduled payloads) ─────
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keepattributes Signature, InnerClasses, EnclosingMethod, *Annotation*
-keep class com.google.gson.** { *; }
-keep class * extends com.google.gson.TypeAdapter
-keep class * implements com.google.gson.TypeAdapterFactory
-keep class * implements com.google.gson.JsonSerializer
-keep class * implements com.google.gson.JsonDeserializer

# ── Flutter embedding: deferred components reference Play Core (not used) ───
-dontwarn com.google.android.play.core.**
