@echo off
setlocal enabledelayedexpansion
echo == FindBLEs bootstrap ==

where flutter >nul 2>nul
if errorlevel 1 (
  echo Flutter bulunamadi. Flutter SDK kurulu olmali.
  exit /b 1
)

echo 1) Flutter create (gerekli altyapi)
flutter create . --project-name find_bles --org com.findbles --platforms android

echo 2) Overlay dosyalarini kopyaliyorum
copy /Y overlay\pubspec.yaml pubspec.yaml >nul
copy /Y overlay\analysis_options.yaml analysis_options.yaml >nul
if not exist lib mkdir lib
copy /Y overlay\lib\main.dart lib\main.dart >nul

if not exist android\app\src\main mkdir android\app\src\main
copy /Y overlay\android\app\src\main\AndroidManifest.xml android\app\src\main\AndroidManifest.xml >nul

if not exist android\app\src\main\kotlin\com\findbles mkdir android\app\src\main\kotlin\com\findbles
copy /Y overlay\android\app\src\main\kotlin\com\findbles\MainActivity.kt android\app\src\main\kotlin\com\findbles\MainActivity.kt >nul

echo 3) flutter pub get
flutter pub get

echo Bitti. Simdi: flutter run
endlocal
