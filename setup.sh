#!/usr/bin/env bash
set -euo pipefail

echo "== FindBLEs bootstrap =="
if ! command -v flutter >/dev/null 2>&1; then
  echo "Flutter bulunamadı. Flutter SDK kurulu olmalı."
  exit 1
fi

# Create a fresh Flutter app in this folder (only if not already)
if [ ! -f "pubspec.yaml" ] || [ ! -d "android" ] || [ ! -d "lib" ]; then
  echo "Bu script proje klasörünün kökünde çalıştırılmalı."
  exit 1
fi

echo "1) Flutter create (gerekli altyapı)"
flutter create . --project-name find_bles --org com.findbles --platforms android

echo "2) Overlay dosyalarını kopyalıyorum (lib, pubspec, manifest, MainActivity)"
cp -f overlay/pubspec.yaml pubspec.yaml
cp -f overlay/analysis_options.yaml analysis_options.yaml
mkdir -p lib
cp -f overlay/lib/main.dart lib/main.dart

mkdir -p android/app/src/main
cp -f overlay/android/app/src/main/AndroidManifest.xml android/app/src/main/AndroidManifest.xml

mkdir -p android/app/src/main/kotlin/com/findbles
cp -f overlay/android/app/src/main/kotlin/com/findbles/MainActivity.kt android/app/src/main/kotlin/com/findbles/MainActivity.kt

echo "3) flutter pub get"
flutter pub get

echo "Bitti. Şimdi: flutter run"
