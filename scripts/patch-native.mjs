// Adds the things the generated native projects need:
//  - deep link scheme com.nextute.app:// (Google sign-in returns to the app)
//  - version name / build number (BUILD_NUMBER from Codemagic)
//  - Android release signing from Codemagic keystore env vars
//  - iOS export-compliance flag
import { existsSync, readFileSync, writeFileSync } from 'node:fs'

const platform = process.argv[2]
const VERSION = JSON.parse(readFileSync('package.json', 'utf8')).version
const BUILD = Number(process.env.BUILD_NUMBER || process.env.PROJECT_BUILD_NUMBER || 1)
const SCHEME = 'com.nextute.app'

function edit(file, fn) {
  if (!existsSync(file)) throw new Error('Missing ' + file)
  const before = readFileSync(file, 'utf8'); const after = fn(before)
  if (after !== before) writeFileSync(file, after)
  console.log('patched', file)
}

if (platform === 'android') {
  edit('android/app/src/main/AndroidManifest.xml', (s) => s.includes(`android:scheme="${SCHEME}"`) ? s : s.replace(
    /(<activity[\s\S]*?android:name="\.MainActivity"[\s\S]*?>)/,
    `$1
            <intent-filter android:autoVerify="false">
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="${SCHEME}" android:host="auth-callback" />
            </intent-filter>`))

  edit('android/app/build.gradle', (s) => {
    s = s.replace(/versionCode\s+\d+/, `versionCode ${BUILD}`).replace(/versionName\s+"[^"]*"/, `versionName "${VERSION}"`)
    if (!s.includes('CM_KEYSTORE_PATH')) {
      s = s.replace(/(\n\s*buildTypes\s*\{)/, `
    signingConfigs {
        release {
            if (System.getenv("CM_KEYSTORE_PATH")) {
                storeFile file(System.getenv("CM_KEYSTORE_PATH"))
                storePassword System.getenv("CM_KEYSTORE_PASSWORD")
                keyAlias System.getenv("CM_KEY_ALIAS")
                keyPassword System.getenv("CM_KEY_PASSWORD")
            }
        }
    }$1`)
      s = s.replace(/(buildTypes\s*\{\s*release\s*\{)/, `$1\n            signingConfig signingConfigs.release`)
    }
    return s
  })
}

if (platform === 'ios') {
  edit('ios/App/App/Info.plist', (s) => {
    if (!s.includes('<string>' + SCHEME + '</string>')) {
      s = s.replace(/<dict>/, `<dict>
	<key>CFBundleURLTypes</key>
	<array>
		<dict>
			<key>CFBundleURLName</key>
			<string>${SCHEME}</string>
			<key>CFBundleURLSchemes</key>
			<array>
				<string>${SCHEME}</string>
			</array>
		</dict>
	</array>
	<key>ITSAppUsesNonExemptEncryption</key>
	<false/>`)
    }
    return s.replace(/(<key>CFBundleDisplayName<\/key>\s*<string>)[^<]*(<\/string>)/, '$1Nextute$2')
  })
  edit('ios/App/App.xcodeproj/project.pbxproj', (s) => s
    .replace(/MARKETING_VERSION = [^;]+;/g, `MARKETING_VERSION = ${VERSION};`)
    .replace(/CURRENT_PROJECT_VERSION = [^;]+;/g, `CURRENT_PROJECT_VERSION = ${BUILD};`))
}
