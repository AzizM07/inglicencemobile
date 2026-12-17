# Flutter
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Play Core (deferred components) — referenced by Flutter engine but not used
-dontwarn com.google.android.play.core.**

# http / okhttp
-dontwarn okhttp3.**
-dontwarn okio.**

# Unity Ads (réseau branché dans LevelPlay)
-keepattributes *Annotation*
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}
-keep class com.unity3d.ads.** { *; }
-keep class com.unity3d.services.** { *; }
-dontwarn com.ironsource.adapters.unityads.**

# Meta Audience Network (réseau branché dans LevelPlay)
-keep class com.facebook.ads.** { public protected *; }
-dontwarn com.facebook.ads.**
