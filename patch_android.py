import os, sys, shutil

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

# 3. 自定义提醒语音：仓库里放了 reminder.mp3（或 .ogg/.wav）就自动启用
for ext in ("mp3", "ogg", "wav"):
    src = "reminder." + ext
    if os.path.exists(src):
        raw = os.path.join(root, "android/app/src/main/res/raw")
        os.makedirs(raw, exist_ok=True)
        shutil.copy(src, os.path.join(raw, src))
        m = os.path.join(root, "lib/main.dart")
        t = open(m, encoding="utf-8").read().replace("const hasVoice = false;", "const hasVoice = true;")
        open(m, "w", encoding="utf-8").write(t)
        print("voice enabled:", src)
        break
# 4. 插画：根目录的 plant1~5.png 复制进 assets
ad = os.path.join(root, "assets")
os.makedirs(ad, exist_ok=True)
open(os.path.join(ad, ".keep"), "w").write("")
for n in range(1, 6):
    f = "plant%d.png" % n
    if os.path.exists(f):
        shutil.copy(f, os.path.join(ad, f))
print("patched")
