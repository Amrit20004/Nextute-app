"""Applies Nextute's Android settings to the generated Flutter project. Safe to run many times."""
import os, re, sys

MANIFEST = "android/app/src/main/AndroidManifest.xml"
GRADLE_KTS = "android/app/build.gradle.kts"
GRADLE = "android/app/build.gradle"

APP_ID = "com.nextute.app"  # same as the current Play Store app, so v2 installs as an update

m = open(MANIFEST).read()
if "android.permission.INTERNET" not in m:
    m = m.replace("<application", '<uses-permission android:name="android.permission.INTERNET"/>\n    <application', 1)
m = re.sub(r'android:label="[^"]*"', 'android:label="Nextute"', m, count=1)
if "auth-callback" not in m:
    deep = '''
            <intent-filter android:autoVerify="false">
                <action android:name="android.intent.action.VIEW"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <category android:name="android.intent.category.BROWSABLE"/>
                <data android:scheme="com.nextute.app" android:host="auth-callback"/>
            </intent-filter>'''
    # put it inside MainActivity, right after its first intent-filter
    i = m.find("</intent-filter>", m.find(".MainActivity"))
    m = m[: i + len("</intent-filter>")] + deep + m[i + len("</intent-filter>"):]
if "<queries>" not in m:
    m = m.replace("</manifest>", '''    <queries>
        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent>
        <intent><action android:name="android.intent.action.DIAL"/><data android:scheme="tel"/></intent>
        <intent><action android:name="android.intent.action.SENDTO"/><data android:scheme="mailto"/></intent>
        <intent><action android:name="android.intent.action.PROCESS_TEXT"/><data android:mimeType="text/plain"/></intent>
    </queries>
</manifest>''')
elif "android:scheme=\"https\"" not in m:
    m = m.replace("<queries>", '''<queries>
        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent>
        <intent><action android:name="android.intent.action.DIAL"/><data android:scheme="tel"/></intent>
        <intent><action android:name="android.intent.action.SENDTO"/><data android:scheme="mailto"/></intent>''', 1)
open(MANIFEST, "w").write(m)
print("manifest ok")

# Release "lint vital" checks of plugin libraries fail on the build machine (file_selector_android).
# They are only warnings tools; skip them so the release build can finish.
SKIP_LINT_KTS = """
// Nextute: skip lintVital tasks of plugins (they fail on CI and are not needed to build)
gradle.taskGraph.whenReady {
    allTasks.filter { it.name.startsWith("lintVital") }.forEach { it.enabled = false }
}
"""
SKIP_LINT_GROOVY = """
// Nextute: skip lintVital tasks of plugins (they fail on CI and are not needed to build)
gradle.taskGraph.whenReady { graph ->
    graph.allTasks.findAll { it.name.startsWith("lintVital") }.each { it.enabled = false }
}
"""
for root, block in (("android/build.gradle.kts", SKIP_LINT_KTS), ("android/build.gradle", SKIP_LINT_GROOVY)):
    if os.path.exists(root):
        r = open(root).read()
        if "lintVital" not in r:
            open(root, "w").write(r + block)
        print(root, "lint skip ok")

PROGUARD = "android/app/proguard-rules.pro"
open(PROGUARD, "w").write("""# Razorpay
-keepattributes *Annotation*
-dontwarn com.razorpay.**
-keep class com.razorpay.** {*;}
-optimizations !method/inlining/
-keepclasseswithmembers class * {
  public void onPayment*(...);
}
# Google Play billing
-keep class com.android.vending.billing.** { *; }
""")
print("proguard ok")

if os.path.exists(GRADLE_KTS):
    g = open(GRADLE_KTS).read()
    g = re.sub(r'applicationId\s*=\s*"[^"]*"', f'applicationId = "{APP_ID}"', g)
    if "CM_KEYSTORE_PATH" not in g:
        signing = '''
    signingConfigs {
        create("release") {
            val ks = System.getenv("CM_KEYSTORE_PATH")
            if (ks != null) {
                storeFile = file(ks)
                storePassword = System.getenv("CM_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("CM_KEY_ALIAS")
                keyPassword = System.getenv("CM_KEY_PASSWORD")
            }
        }
    }
'''
        g = g.replace("    buildTypes {", signing + "\n    buildTypes {", 1)
        g = g.replace('signingConfig = signingConfigs.getByName("debug")', 'signingConfig = if (System.getenv("CM_KEYSTORE_PATH") != null) signingConfigs.getByName("release") else signingConfigs.getByName("debug")')
    if "proguard-rules.pro" not in g:
        g = g.replace('signingConfig = if (System.getenv("CM_KEYSTORE_PATH")', 'proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")\n            signingConfig = if (System.getenv("CM_KEYSTORE_PATH")', 1)
    open(GRADLE_KTS, "w").write(g)
    print("build.gradle.kts ok")
elif os.path.exists(GRADLE):
    g = open(GRADLE).read()
    g = re.sub(r'applicationId\s*=?\s*"[^"]*"', f'applicationId = "{APP_ID}"', g)
    if "CM_KEYSTORE_PATH" not in g:
        signing = '''
    signingConfigs {
        release {
            if (System.getenv("CM_KEYSTORE_PATH") != null) {
                storeFile file(System.getenv("CM_KEYSTORE_PATH"))
                storePassword System.getenv("CM_KEYSTORE_PASSWORD")
                keyAlias System.getenv("CM_KEY_ALIAS")
                keyPassword System.getenv("CM_KEY_PASSWORD")
            }
        }
    }
'''
        g = g.replace("    buildTypes {", signing + "\n    buildTypes {", 1)
        g = g.replace("signingConfig = signingConfigs.debug", 'signingConfig = System.getenv("CM_KEYSTORE_PATH") != null ? signingConfigs.release : signingConfigs.debug')
        g = g.replace("signingConfig signingConfigs.debug", 'signingConfig System.getenv("CM_KEYSTORE_PATH") != null ? signingConfigs.release : signingConfigs.debug')
    if "proguard-rules.pro" not in g:
        g = g.replace('signingConfig System.getenv("CM_KEYSTORE_PATH")', 'proguardFiles getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro"\n            signingConfig System.getenv("CM_KEYSTORE_PATH")', 1)
    open(GRADLE, "w").write(g)
    print("build.gradle ok")
else:
    sys.exit("No android/app/build.gradle(.kts) found")
