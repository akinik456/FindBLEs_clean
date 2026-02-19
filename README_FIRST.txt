# FindBLEs

Basit BLE cihaz bulma arayüzü (Android 12 ile test edilecek).

## Ne yapar?
- Scan butonu ile BLE taraması başlatır
- Cihazları listeler
- Cihaza tıklayınca RSSI'a göre "yakınlık" barı ve yaklaşınca hızlanan beep (sistem click sesi) verir

## Kurulum
Bu zip içinde proje *overlay* olarak geliyor.

1) Zip'i aç
2) Terminali proje klasöründe aç
3) Kur:
- macOS/Linux: `bash setup.sh`
- Windows: `setup.bat`

Sonra:
- `flutter run`

Not: Bluetooth + Location izinlerini ver, ayrıca cihazın **Location services** açık olsun.
