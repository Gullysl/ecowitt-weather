#!/bin/sh
# Builds, signs and packages the app, publishes it to the Pi, then commits, tags and releases on GitHub.
# Usage: tools/release.sh VERSION BUILD "Short note"    (run from anywhere; needs xcodegen, gh and the Pi key)
set -eu
VERSION="$1"; BUILD="$2"; NOTE="$3"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
APP_DIR="$ROOT/app"
if [ -f "$ROOT/.deploy.env" ]; then
  set -a
  # shellcheck disable=SC1091
  . "$ROOT/.deploy.env"
  set +a
fi
PI="${PI:-pi@raspberrypi.local}"
KEY="${PI_KEY:-$HOME/.ssh/weather_pi_ed25519}"
REPO="${REPO:-$(gh repo view --json nameWithOwner -q .nameWithOwner)}"

cd "$APP_DIR"
sed -i '' "s/MARKETING_VERSION: \".*\"/MARKETING_VERSION: \"$VERSION\"/; s/CURRENT_PROJECT_VERSION: \".*\"/CURRENT_PROJECT_VERSION: \"$BUILD\"/" project.yml
xcodegen generate >/dev/null
xcodebuild -project EcowittWeather.xcodeproj -scheme EcowittWeather -sdk iphoneos -configuration Release \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build 2>&1 | grep -E " error:|BUILD (SUCCEEDED|FAILED)" | grep -v CoreDevice
APP=build/Build/Products/Release-iphoneos/Weather.app
codesign --force --sign - --timestamp=none --entitlements WidgetExtension/Widget.entitlements "$APP/PlugIns/WeatherWidget.appex"
codesign --force --sign - --timestamp=none --entitlements Resources/Weather.entitlements "$APP"
rm -rf Payload EcowittWeather.ipa && mkdir Payload && cp -R "$APP" Payload/ && zip -qr EcowittWeather.ipa Payload && rm -rf Payload
printf '{"version": "%s", "build": %s, "notes": "%s"}\n' "$VERSION" "$BUILD" "$NOTE" > version.json
scp -i "$KEY" -o BatchMode=yes EcowittWeather.ipa version.json "$PI:/home/pi/ecowitt-logger/app/"

cd "$ROOT"
git add -A
git commit -q -m "Release $VERSION (build $BUILD): $NOTE"
git tag -a "v$VERSION" -m "Ecowitt Weather $VERSION (build $BUILD)"
BRANCH="$(git symbolic-ref --short HEAD)"
git push -q origin "$BRANCH" --tags
gh release create "v$VERSION" app/EcowittWeather.ipa --repo "$REPO" \
  --title "$VERSION (build $BUILD)" --notes "$NOTE. Install from the Update banner. See CHANGELOG.md."
echo "released $VERSION ($BUILD)"
