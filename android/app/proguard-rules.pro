# Flutter, androidx (biometric, WorkManager) and Gson ship their own R8 rules, and classes named in
# the manifest (MainActivity, the tile, the widget, the reminder receiver) are kept automatically.
# supabase_flutter is Dart, compiled ahead of time, so R8 never sees it.

# flutter_local_notifications stores scheduled reminders as JSON using these field names. Renaming
# them would lose reminders saved by an earlier build.
-keep class com.dexterous.flutterlocalnotifications.models.** { *; }
-keepattributes Signature,*Annotation*

# home_widget finds the widget classes by name.
-keep class com.financetracker.finance_tracker.*Widget { *; }
-keep class com.financetracker.finance_tracker.SpendWidgetProvider { *; }

# local_auth: keep the plugin's generated message classes whole.
-keep class io.flutter.plugins.localauth.** { *; }
