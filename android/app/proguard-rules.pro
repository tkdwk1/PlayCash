# Firebase ComponentRegistrar (reflection via AndroidManifest meta-data)
-keep class com.google.firebase.components.ComponentRegistrar { *; }
-keep class * implements com.google.firebase.components.ComponentRegistrar { *; }
-keep class com.google.firebase.crashlytics.** { *; }
-keepattributes SourceFile,LineNumberTable,*Annotation*
-dontwarn com.google.firebase.crashlytics.**
