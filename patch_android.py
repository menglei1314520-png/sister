import os, sys

root = sys.argv[1]

# 1. AndroidManifest：加权限、通知接收器、中文应用名
mp = os.path.join(root, "android/app/src/main/AndroidManifest.xml")
s = open(mp, encoding="utf-8").read()
perms = '''    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
    <uses-permission android:name="android.permission.VIBRATE"/>
    <uses-permission android:name="android.permission.USE_EXACT_ALARM"/>
    <uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM" android:maxSdkVersion="32"/>
'''
receivers = '''        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver"/>
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON"/>
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
'''
s = s.replace("<application", perms + "    <application", 1)
s = s.replace("</application>", receivers + "    </application>", 1)
s = s.replace('android:label="move_reminder"', 'android:label="活动提醒"')
open(mp, "w", encoding="utf-8").write(s)

# 2. Gradle：打开 desugaring（通知插件需要）
kts = os.path.join(root, "android/app/build.gradle.kts")
groovy = os.path.join(root, "android/app/build.gradle")
if os.path.exists(kts):
    g = open(kts, encoding="utf-8").read()
    g = g.replace("compileOptions {", "compileOptions {\n        isCoreLibraryDesugaringEnabled = true", 1)
    g += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
    open(kts, "w", encoding="utf-8").write(g)
else:
    g = open(groovy, encoding="utf-8").read()
    g = g.replace("compileOptions {", "compileOptions {\n        coreLibraryDesugaringEnabled true", 1)
    g += "\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'\n}\n"
    open(groovy, "w", encoding="utf-8").write(g)
print("patched")
