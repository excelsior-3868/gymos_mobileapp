# Keep Flutter wrapper & JNI bindings
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Keep flutter_local_notifications & Gson/notification receivers
-keep class com.dexterous.** { *; }
-keep class androidx.biometric.** { *; }
-dontwarn com.google.errorprone.annotations.**
# Flutter embedding references optional Play Core deferred-component APIs
-dontwarn com.google.android.play.core.**
