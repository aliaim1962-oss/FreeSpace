#!/bin/bash
# Собирает FreeSpace.ipa без подписи и проверяет, что архив годится для TestFlight.
set -euo pipefail
xcodebuild -version
xcodebuild archive -project FreeSpace.xcodeproj -scheme FreeSpace -configuration Release \
  -destination "generic/platform=iOS" -archivePath build/FreeSpace.xcarchive CODE_SIGNING_ALLOWED=NO
"$(dirname "$0")/check-archive.sh" build/FreeSpace.xcarchive
mkdir Payload
cp -R build/FreeSpace.xcarchive/Products/Applications/FreeSpace.app Payload/
zip -qry FreeSpace.ipa Payload
