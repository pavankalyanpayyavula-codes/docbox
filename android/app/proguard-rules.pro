# Extra R8 rules for DocBox release builds.
#
# WorkManager (pulled in by Google Mobile Ads) creates its Room database by
# reflection at app start. R8 removed the generated WorkDatabase_Impl class,
# so release builds crashed on launch with:
#   "Failed to create an instance of androidx.work.impl.WorkDatabase"
# Keep every Room database implementation and its no-arg constructor.
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class androidx.work.impl.** { *; }

# ML Kit Document Scanner ("Scan document") looks up its internal parts by
# class at run time. R8 removed/merged them, so tapping Scan failed with a
# NullPointerException inside mlkit_vision_document_scanner. Keep ML Kit whole
# (it is small).
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_document_scanner.** { *; }
-keep class com.google.android.gms.internal.mlkit_common.** { *; }
-keep class * implements com.google.firebase.components.ComponentRegistrar { *; }
