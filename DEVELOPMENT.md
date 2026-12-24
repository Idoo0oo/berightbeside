# Pengembangan brb!

## Arsitektur

Dirancang agar bisa berjalan gratis tanpa kartu kredit, untuk pemakaian pribadi sampai soft launch.

| Bagian | Teknologi |
| --- | --- |
| Aplikasi (`lib/`) | Flutter, untuk Web PWA dan APK Android |
| Landing page (`landing/`) | Astro dan Tailwind CSS, statis |
| Auth, database, push, hosting | Firebase Spark: Auth, Firestore, FCM, Hosting |
| Backend (`workers/`) | Cloudflare Workers Free Tier (TypeScript) |
| Penyimpanan foto | Cloudinary (authenticated storage) |

Worker memverifikasi Firebase ID Token dan menangani:

- `/api/notify`
- `/api/pair/*`
- `/api/photos/*`
- `/api/feedback`
- `/api/webhook/bagibagi`
- `/api/account/delete`

Cron berjalan tiap 5 menit (`*/5 * * * *`) untuk pengingat bertahap. Zona waktu pengguna dideteksi otomatis.

## Struktur folder

```text
.
├── lib/             # Kode Flutter (auth, onboarding, pairing, home, photos, settings)
├── web/             # Entry PWA, manifest, privacy.html, service worker push
├── android/         # Konfigurasi Android dan widget Polaroid
├── assets/          # Logo adaptif dan 10 pose SVG Mochi (mode siang dan malam)
├── workers/         # Cloudflare Worker (TypeScript, Vitest)
├── landing/         # Landing page (Astro, Tailwind CSS)
├── test/            # Unit dan widget test Flutter (viewport 375x812)
├── firestore.rules  # Aturan keamanan (data pasangan hanya untuk anggotanya)
└── firebase.json    # Konfigurasi Hosting dan Firestore
```

## Prasyarat

- Flutter SDK 3.50+ (Dart 3.14+)
- Node.js 20+ (Worker, landing page, Firebase CLI)
- Proyek Firebase sendiri. Jalankan `flutterfire configure` untuk membuat `lib/firebase_options.dart` dan `android/app/google-services.json`.
- Untuk APK rilis: `android/key.properties` dan keystore `.jks`.

File konfigurasi Firebase dan file penandatanganan tidak disertakan di repo publik.

## Tes dan cek statis

```powershell
# Worker
npm --prefix workers run typecheck
npm --prefix workers test

# Landing page
npm --prefix landing run check
npm --prefix landing run build

# Flutter
dart analyze lib test
flutter test
```

## Build dan deploy

```powershell
# Web PWA
flutter build web --release `
  --dart-define=KABAR_VAPID_KEY=<WEB_PUSH_VAPID_KEY> `
  --dart-define=KABAR_WORKER_URL=<WORKER_URL>

# APK Android
flutter build apk --release `
  --dart-define=KABAR_WORKER_URL=<WORKER_URL>

# Worker
cd workers
npx wrangler deploy
cd ..

# Hosting dan Firestore rules
firebase deploy --only hosting,firestore:rules
```