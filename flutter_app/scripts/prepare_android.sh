#!/usr/bin/env bash
# Creates the Android project (if missing) and applies Nextute settings.
# Runs on Codemagic before every build, so nobody needs Android Studio.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ ! -d android ]; then
  echo "== Creating Android/iOS project files"
  flutter create . --org com.nextute --project-name nextute --platforms android,ios
  rm -rf test   # default counter-app test doesn't apply to this app
fi

echo "== App icon (Nextute logo from Supabase brand bucket)"
mkdir -p assets/icon
if [ ! -s assets/icon/icon.png ]; then
  curl -fsSL "https://fmzujywipwbxlgmeigkp.supabase.co/storage/v1/object/public/brand/icon-512.png" -o assets/icon/icon.png
fi

flutter pub get
dart run flutter_launcher_icons

echo "== Patching AndroidManifest and Gradle"
python3 scripts/patch_android.py
echo "== Done"
