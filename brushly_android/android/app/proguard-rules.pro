# Flutter Engine & Embedding
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Keep MainActivity entry point
-keep class com.anshullabs.brushly.MainActivity { *; }

# Keep annotations and generic signatures used by reflection/plugins
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod,Exceptions

# Play Core optional split-install references from Flutter embedding
-dontwarn com.google.android.play.core.**
-dontwarn io.flutter.embedding.engine.deferredcomponents.**

# Keep image_picker / exif / path_provider classes invoked via platform channels
-keep class io.flutter.plugins.imagepicker.** { *; }
-keep class io.flutter.plugins.pathprovider.** { *; }
-keep class androidx.exifinterface.** { *; }

# Strip Android Log.d / Log.v calls in release builds
-assumenosideeffects class android.util.Log {
    public static boolean isLoggable(java.lang.String, int);
    public static int v(...);
    public static int d(...);
}
