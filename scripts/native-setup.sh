#!/usr/bin/env bash
# Creates the native Android / iOS project from the web app.
# Usage: bash scripts/native-setup.sh android|ios
# Runs in Codemagic (or on any machine with Node 20+, plus Android Studio / Xcode for the platform).
set -euo pipefail
PLATFORM="${1:?usage: native-setup.sh android|ios}"

npm install
npm run build

# icon + splash generation tools (only needed for app builds, so not in package.json)
npm install --no-save sharp@0.33.5 @capacitor/assets@3.0.5

if [ ! -d "$PLATFORM" ]; then
  npx cap add "$PLATFORM"
fi

node scripts/make-icons.mjs
npx capacitor-assets generate --"$PLATFORM" \
  --iconBackgroundColor '#ffffff' --iconBackgroundColorDark '#ffffff' \
  --splashBackgroundColor '#ffffff' --splashBackgroundColorDark '#ffffff'

node scripts/patch-native.mjs "$PLATFORM"
npx cap sync "$PLATFORM"
