#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="PawStat"
BUNDLE_ID="app.pawstat.mac"
VERSION="${VERSION:-1.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
ARCH="$(uname -m)"

DIST_DIR="${ROOT_DIR}/dist"
APP_BUNDLE="${DIST_DIR}/${APP_NAME}.app"
DMG_STAGING="${DIST_DIR}/dmg-staging"
DMG_PATH="${DIST_DIR}/${APP_NAME}-${VERSION}-${ARCH}.dmg"

echo "==> Building ${APP_NAME} (${VERSION}, ${ARCH}) in Release mode..."
cd "${ROOT_DIR}"
swift build -c release --product PawStatMac

BIN_PATH="$(swift build -c release --show-bin-path)/PawStatMac"
if [[ ! -f "${BIN_PATH}" ]]; then
  echo "Error: Release binary not found at ${BIN_PATH}" >&2
  exit 1
fi

echo "==> Assembling ${APP_BUNDLE}..."
rm -rf "${APP_BUNDLE}" "${DMG_STAGING}" "${DMG_PATH}"
mkdir -p "${APP_BUNDLE}/Contents/MacOS" "${APP_BUNDLE}/Contents/Resources"

cp "${BIN_PATH}" "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"
chmod +x "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"
printf "APPL????" > "${APP_BUNDLE}/Contents/PkgInfo"

ICON_PLIST_ENTRY=""
if [[ -f "${ROOT_DIR}/Resources/AppIcon.icns" ]]; then
  cp "${ROOT_DIR}/Resources/AppIcon.icns" "${APP_BUNDLE}/Contents/Resources/AppIcon.icns"
  ICON_PLIST_ENTRY=$'\t<key>CFBundleIconFile</key>\n\t<string>AppIcon</string>'
fi

cat > "${APP_BUNDLE}/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleLocalizations</key>
	<array>
		<string>en</string>
		<string>zh_CN</string>
	</array>
	<key>CFBundleDisplayName</key>
	<string>${APP_NAME}</string>
	<key>CFBundleExecutable</key>
	<string>${APP_NAME}</string>
${ICON_PLIST_ENTRY}
	<key>CFBundleIdentifier</key>
	<string>${BUNDLE_ID}</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>${APP_NAME}</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>${VERSION}</string>
	<key>CFBundleVersion</key>
	<string>${BUILD_NUMBER}</string>
	<key>LSApplicationCategoryType</key>
	<string>public.app-category.utilities</string>
	<key>LSMinimumSystemVersion</key>
	<string>14.0</string>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>NSHumanReadableCopyright</key>
	<string>Copyright © 2026 listill. GNU GPLv3.</string>
</dict>
</plist>
PLIST

echo "==> Applying ad-hoc signature..."
codesign --force --deep --sign - "${APP_BUNDLE}"

if [[ "${SKIP_DMG:-0}" != "1" ]]; then
  echo "==> Creating ${DMG_PATH}..."
  mkdir -p "${DMG_STAGING}"
  cp -R "${APP_BUNDLE}" "${DMG_STAGING}/"
  ln -s /Applications "${DMG_STAGING}/Applications"
  for attempt in 1 2 3; do
    if hdiutil create \
      -volname "${APP_NAME} ${VERSION}" \
      -srcfolder "${DMG_STAGING}" \
      -ov -format UDZO \
      "${DMG_PATH}"; then
      break
    fi
    if [[ "${attempt}" -eq 3 ]]; then
      echo "Error: hdiutil failed after 3 attempts" >&2
      exit 1
    fi
    echo "hdiutil busy (attempt ${attempt}/3), retrying in 2s..."
    sleep 2
  done
  rm -rf "${DMG_STAGING}"
  (cd "${DIST_DIR}" && shasum -a 256 "$(basename "${DMG_PATH}")" > SHA256SUMS.txt)
  echo "==> Created: ${DMG_PATH}"
  cat "${DIST_DIR}/SHA256SUMS.txt"
fi

echo "==> Done: ${APP_BUNDLE}"
