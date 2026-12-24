#!/bin/bash
# Проверяет в архиве то, из-за чего App Store Connect отклоняет загрузку.
set -euo pipefail
APP="$1/Products/Applications/FreeSpace.app"
value() { /usr/libexec/PlistBuddy -c "Print :$2" "$1"; }
fail() { echo "::error::$1"; exit 1; }

[ "$(value "$1/Info.plist" ApplicationProperties:CFBundleIdentifier)" = "app.freespace.cleaner" ] || fail "В архиве нет приложения"
SDK=$(value "$APP/Info.plist" DTPlatformVersion)
echo "SDK iOS $SDK, версия $(value "$APP/Info.plist" CFBundleShortVersionString) ($(value "$APP/Info.plist" CFBundleVersion))"
[ "${SDK%%.*}" -ge 26 ] || fail "Apple принимает сборки только с iOS 26 SDK и новее, здесь $SDK"
[ "$(value "$APP/Info.plist" ITSAppUsesNonExemptEncryption)" = "false" ] || fail "Не указан ответ про шифрование"
value "$APP/Info.plist" NSPhotoLibraryUsageDescription >/dev/null || fail "Нет объяснения доступа к фото"
value "$APP/Info.plist" CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconName >/dev/null || fail "Нет значка"
[ -f "$APP/Assets.car" ] || fail "Нет ресурсов"
plutil -lint "$APP/PrivacyInfo.xcprivacy" || fail "Нет описания приватности"
[ "$(lipo -archs "$APP/FreeSpace")" = "arm64" ] || fail "Неверная архитектура"
