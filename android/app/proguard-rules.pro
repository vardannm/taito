# WorkManager is initialized before Flutter by AndroidX Startup. Room creates
# this generated database through reflection, so R8 must retain its constructor.
# Without it, release builds crash with "Failed to create an instance of
# androidx.work.impl.WorkDatabase" before the game can open.
-keep class androidx.work.impl.WorkDatabase_Impl {
    public <init>();
}

# shared_preferences_android 2.5+ calls its Kotlin API from Dart through JNI,
# finding classes and methods by their exact names and signatures. When R8
# renamed kotlin.coroutines.Continuation (and kotlin.Unit/Result), every
# SharedPreferencesAsync call failed with NoSuchMethodError in release builds:
# the profile never loaded or saved on Android, so the tutorial, coins and
# levels reset on every launch. Keep everything that lookup names.
-keep class io.flutter.plugins.sharedpreferences.** { *; }
-keep class kotlin.coroutines.Continuation { *; }
-keep class kotlin.coroutines.intrinsics.CoroutineSingletons { *; }
-keep class kotlin.coroutines.intrinsics.IntrinsicsKt { *; }
-keep class kotlin.Unit { *; }
-keep class kotlin.Result { *; }
-keep class kotlin.Result$Failure { *; }
-keep class kotlin.enums.EnumEntries { *; }
-keep class kotlin.jvm.internal.DefaultConstructorMarker { *; }
