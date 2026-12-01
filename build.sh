#!/bin/zsh
# Compile WhyApp et l'installe dans /Applications.
set -e
cd "$(dirname "$0")"
swift build -c release 2>&1 | grep -E "error|warning: unre|Compiling WhyApp|Build complete" || true
BIN=.build/release/WhyApp
[[ -x $BIN ]] || { echo "echec de compilation"; exit 1; }

APP="/Applications/WhyApp.app"
STAGE=$(mktemp -d)/WhyApp.app
mkdir -p "$STAGE/Contents/MacOS" "$STAGE/Contents/Resources"
cp $BIN "$STAGE/Contents/MacOS/WhyApp"
cp Resources/inject.js Resources/inject.css Resources/notify.js Resources/drop.js Resources/complete.js "$STAGE/Contents/Resources/"
cp Resources/AppIcon.icns "$STAGE/Contents/Resources/AppIcon.icns"
cat > "$STAGE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>com.mossab.whyapp</string>
  <key>CFBundleName</key><string>WhyApp</string>
  <key>CFBundleDisplayName</key><string>WhyApp</string>
  <key>CFBundleExecutable</key><string>WhyApp</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>$(date +%Y%m%d%H%M)</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.social-networking</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSMicrophoneUsageDescription</key><string>Pour enregistrer des messages vocaux et passer des appels.</string>
  <key>NSSpeechRecognitionUsageDescription</key><string>Pour transcrire les messages vocaux, sur ce Mac.</string>
  <key>NSCameraUsageDescription</key><string>Pour les appels vidéo et les photos.</string>
</dict>
</plist>
PLIST
# Signature : SIGN_ID, ou le contenu de .sign-id, sinon signature ad hoc (« - »).
SIGN_ID=${SIGN_ID:-$(cat .sign-id 2>/dev/null || echo -)}
codesign --force --timestamp=none --sign "$SIGN_ID" "$STAGE" 2>&1 | grep -v "replacing existing" || true
codesign --verify "$STAGE"
# Fermeture propre (WebKit a le temps d'ecrire la base de WhatsApp) ; la tuer peut l'abimer.
if pgrep -x WhyApp >/dev/null; then
  osascript -e 'quit app "WhyApp"' >/dev/null 2>&1 || true
  for i in {1..20}; do pgrep -x WhyApp >/dev/null || break; sleep 0.5; done
fi
rm -rf "$APP"
mv "$STAGE" "$APP"
echo "installe : $APP"
