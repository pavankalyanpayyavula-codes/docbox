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
