# Flutter's own rules are also applied by the Flutter Gradle plugin. These
# extra keeps cover JNI and the plugins this app actually ships.

-keepclasseswithmembernames class * {
    native <methods>;
}

-keep class io.flutter.plugins.GeneratedPluginRegistrant { *; }

-if class * implements io.flutter.embedding.engine.plugins.FlutterPlugin
-keep,allowshrinking,allowobfuscation class <1>

-keep class com.tekartik.sqflite.** { *; }
-keep class io.flutter.plugins.imagepicker.** { *; }
-keep class net.nfet.flutter.printing.** { *; }

-dontwarn io.flutter.plugin.**
-dontwarn android.**
