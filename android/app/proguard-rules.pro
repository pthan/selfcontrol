-keepattributes Signature
-keepattributes *Annotation*

# Keep flutter_local_notifications models and classes used for (de)serialization
-keep class com.dexterous.flutterlocalnotifications.** { *; }

# Gson type tokens rely on generic signatures; keep Gson core
-keep class com.google.gson.reflect.TypeToken
-keep class com.google.gson.stream.** { *; }
-keep class com.google.gson.** { *; }

# Optional: keep Kotlin metadata used by Gson
-keepclassmembers class ** {
    @com.google.gson.annotations.SerializedName <fields>;
}
