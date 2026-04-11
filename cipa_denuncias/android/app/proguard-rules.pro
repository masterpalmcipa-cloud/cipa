# Flutter / plugins
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**

# Firebase
-keepattributes *Annotation*
-keepattributes Signature
-keepattributes Exceptions
-keep class com.google.firebase.** { *; }
-keep class com.google.android.gms.** { *; }

# Gson (usado por alguns SDKs)
-keepattributes EnclosingMethod
-keepclassmembers enum * { *; }
