#!/bin/bash
# Builds "Claude Accounts.app" into ./build. Universal binary, signed with $SIGN_IDENTITY
# (default: ad hoc, fine for local use; releases pass the Developer ID).
#   VERSION=1.2.3 SIGN_IDENTITY="Developer ID Application: ..." scripts/build-app.sh
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${VERSION:-0.0.0-dev}"
IDENTITY="${SIGN_IDENTITY:--}"
APP="build/Claude Accounts.app"

# Standalone is opt-in and does not bundle an updater.
STANDALONE=false
if [[ "${1:-}" == "--standalone" ]]; then STANDALONE=true; fi
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
if "$STANDALONE"; then
  sdk="${SDKROOT:-$(xcrun --sdk macosx --show-sdk-path)}"
  mkdir -p build/local
  for arch in arm64 x86_64; do
    xcrun swiftc -sdk "$sdk" -O -whole-module-optimization -target "$arch-apple-macos13.0" \
      -module-cache-path build/local/modules -o "build/local/ClaudeAccounts-$arch" Sources/ClaudeAccounts/*.swift
  done
  xcrun lipo -create build/local/ClaudeAccounts-{arm64,x86_64} -output "$APP/Contents/MacOS/ClaudeAccounts"
else
  BUILD_ARGS=(-c release --arch arm64 --arch x86_64)
  if [[ -n "${SDKROOT:-}" ]]; then BUILD_ARGS+=(-Xswiftc -sdk -Xswiftc "$SDKROOT"); fi
  swift build "${BUILD_ARGS[@]}"
  BIN="$(swift build "${BUILD_ARGS[@]}" --show-bin-path)/ClaudeAccounts"
  cp "$BIN" "$APP/Contents/MacOS/ClaudeAccounts"
  SPARKLE_FW="$(find .build/artifacts -path '*macos-arm64_x86_64/Sparkle.framework' -maxdepth 6 | head -1)"
  [ -d "$SPARKLE_FW" ] || { echo "Sparkle.framework not found"; exit 1; }
  mkdir -p "$APP/Contents/Frameworks"
  ditto "$SPARKLE_FW" "$APP/Contents/Frameworks/Sparkle.framework"
  rm -rf "$APP/Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices" "$APP/Contents/Frameworks/Sparkle.framework/XPCServices"
fi
"$APP/Contents/MacOS/ClaudeAccounts" --render-app-icon "$APP/Contents/Resources/AppIcon.icns"

cat >"$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>dev.yannik.claude-accounts</string>
  <key>CFBundleName</key><string>Claude Accounts</string>
  <key>CFBundleDisplayName</key><string>Claude Accounts</string>
  <key>CFBundleExecutable</key><string>ClaudeAccounts</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>NSHumanReadableCopyright</key><string>© 2026 Yannik Zimmermann. MIT License.</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>CFBundleURLTypes</key><array>
    <dict><key>CFBundleURLName</key><string>Claude link</string>
          <key>CFBundleURLSchemes</key><array><string>claude</string></array></dict>
    <dict><key>CFBundleURLName</key><string>Claude Accounts launcher</string>
          <key>CFBundleURLSchemes</key><array><string>claudeaccounts</string></array></dict>
  </array>
</dict></plist>
PLIST

# Sign inside-out: Sparkle's helpers, then the framework, then the app (hardened runtime for releases).
FW="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
if [ "$IDENTITY" = "-" ]; then SIGN=(codesign --force --sign -); else SIGN=(codesign --force --options runtime --timestamp --sign "$IDENTITY"); fi
if ! "$STANDALONE"; then
  # Preserve the upstream update feed for release builds unless a fork overrides it.
  plutil -insert SUFeedURL -string "${UPDATE_FEED_URL:-https://github.com/tschannik/claude-accounts/releases/latest/download/appcast.xml}" "$APP/Contents/Info.plist"
  plutil -insert SUPublicEDKey -string "${UPDATE_PUBLIC_KEY:-7CIGgvQcCsp/x/wvEw8RZGABc3b+306wjjHYMx0szMo=}" "$APP/Contents/Info.plist"
  plutil -insert SUEnableAutomaticChecks -bool YES "$APP/Contents/Info.plist"
  plutil -insert SUScheduledCheckInterval -integer 86400 "$APP/Contents/Info.plist"
  "${SIGN[@]}" "$FW/Autoupdate"
  "${SIGN[@]}" "$FW/Updater.app"
  "${SIGN[@]}" "$APP/Contents/Frameworks/Sparkle.framework"
fi
"${SIGN[@]}" "$APP"
codesign --verify --deep --strict "$APP"
echo "built: $APP ($VERSION)"
