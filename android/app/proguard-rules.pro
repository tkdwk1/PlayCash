# Firebase ComponentRegistrar (reflection via AndroidManifest meta-data)
-keep class com.google.firebase.components.ComponentRegistrar { *; }
-keep class * implements com.google.firebase.components.ComponentRegistrar { <init>(); *; }
-keep class com.google.firebase.crashlytics.** { *; }

# Google Mobile Ads & UMP & Flutter AdMob plugin
-keep class com.google.android.gms.ads.** { *; }
-keep class com.google.android.ump.** { *; }
-keep class io.flutter.plugins.googlemobileads.** { *; }

# AndroidX Startup / WorkManager / Room (used by Google Mobile Ads SDK at process launch)
-keep class * implements androidx.startup.Initializer { <init>(); *; }
-keep class * extends androidx.room.RoomDatabase { <init>(); *; }
-keep class androidx.work.** { *; }

-keepattributes SourceFile,LineNumberTable,*Annotation*,Signature,InnerClasses,EnclosingMethod
-dontwarn com.google.firebase.crashlytics.**
-dontwarn com.google.android.gms.ads.**
-dontwarn com.google.android.ump.**
