#!/usr/bin/env bash
# Membuat folder ios/ (kalau belum ada) lalu menerapkan pengaturan brb!.
# Aman dijalankan berulang. Butuh Flutter, python3, dan perl.
set -euo pipefail
cd "$(dirname "$0")/.."

BUNDLE_ID="app.berightbeside.brb"

if [ ! -f ios/Runner.xcodeproj/project.pbxproj ]; then
  flutter create --platforms=ios --org app.berightbeside --project-name kabar .
fi

PBXPROJ="ios/Runner.xcodeproj/project.pbxproj"
perl -pi -e "s/app\.berightbeside\.kabar/$BUNDLE_ID/g" "$PBXPROJ"
perl -pi -e 's/IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;/IPHONEOS_DEPLOYMENT_TARGET = 15.0;/g' "$PBXPROJ"
if [ -f ios/Podfile ]; then
  perl -pi -e "s/^#?\s*platform :ios.*/platform :ios, '15.0'/" ios/Podfile
fi

python3 - << 'PY'
import pathlib
import plistlib
import re

path = pathlib.Path("ios/Runner/Info.plist")
info = plistlib.loads(path.read_bytes())

info["CFBundleDisplayName"] = "brb!"
info["NSCameraUsageDescription"] = "brb! memakai kamera untuk mengambil foto Polaroid."
info["NSPhotoLibraryAddUsageDescription"] = "brb! menyimpan foto Polaroid ke galeri kamu."
info["NSPhotoLibraryUsageDescription"] = "brb! menyimpan foto Polaroid ke galeri kamu."

# URL scheme Google Sign-In = iOS client ID yang dibalik.
options = pathlib.Path("lib/firebase_options.dart")
match = None
if options.exists():
    match = re.search(
        r"iosClientId:\s*'([^']+)\.apps\.googleusercontent\.com'",
        options.read_text(encoding="utf-8"),
    )
if match:
    info["CFBundleURLTypes"] = [{
        "CFBundleTypeRole": "Editor",
        "CFBundleURLSchemes": [f"com.googleusercontent.apps.{match.group(1)}"],
    }]
else:
    print("PERINGATAN: iosClientId tidak ditemukan, login Google di iOS belum akan jalan.")

path.write_bytes(plistlib.dumps(info))
PY

echo "Folder ios/ siap (bundle ID $BUNDLE_ID, minimal iOS 15.0)."
