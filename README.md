<div align="center">
  <img src="assets/images/brb_logo_light.png" alt="brb! BeRightBeside" width="180">

  <h1>Biar sibuk nggak bikin cemas.</h1>

  <p>
    <strong>brb! (BeRightBeside)</strong> adalah aplikasi check-in privat untuk pasangan.
    Sekali ketuk untuk kabarin sedang sibuk, sampai, makan, atau sekadar masih ada.
  </p>

  <p>
    <a href="https://berightbeside.web.app"><strong>Buka Landing Page</strong></a>
    ·
    <a href="https://brb.mhmmditto.my.id"><strong>Gunakan Aplikasi</strong></a>
    ·
    <a href="https://kabar-worker.berightbeside.workers.dev/download/android"><strong>Download APK</strong></a>
  </p>

  <p>
    <img src="https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white" alt="Flutter">
    <img src="https://img.shields.io/badge/Firebase-FFCA28?logo=firebase&logoColor=black" alt="Firebase">
    <img src="https://img.shields.io/badge/Cloudflare-F38020?logo=cloudflare&logoColor=white" alt="Cloudflare">
    <img src="https://img.shields.io/badge/PWA-ready-5A67D8" alt="PWA ready">
  </p>
</div>

---

## Kenapa brb!?

Saat kerja atau ngoding fokus, kabar bisa terlupa. Mengetik chat panjang di tengah kesibukan juga sering terasa melelahkan—jadinya ditunda sampai akhirnya bikin pasangan khawatir.

brb! dibuat agar kabar singkat terasa cukup:

- **Bisa dimengerti dalam satu detik** — status pasangan langsung terlihat.
- **Nggak perlu chat panjang** — gunakan tombol cepat atau catatan satu baris.
- **Nggak mengganggu jam istirahat** — pengingat menghormati jam tidur.
- **Privat untuk berdua** — tanpa feed publik atau fitur social media.

> Awalnya dibuat untuk dipakai sendiri. Sekarang dibuka supaya pasangan lain bisa juga merasakannya.

---

## Pilih cara memakai

| Platform | Cara akses | Catatan |
| --- | --- | --- |
| 🌐 **Web** | [Buka brb!](https://brb.mhmmditto.my.id) | Cocok untuk browser desktop dan seluler |
| 🍎 **iPhone** | [Buka Web PWA](https://brb.mhmmditto.my.id) | Di Safari: **Share → Add to Home Screen** |
| 🤖 **Android** | [Download APK terbaru](https://kabar-worker.berightbeside.workers.dev/download/android) | Atau lihat [GitHub Releases](https://github.com/Idoo0oo/berightbeside/releases/latest) |

Package Android: `app.berightbeside.brb`

---

## Fitur utama

### Kabar sekali ketuk
Kirim **Lagi makan**, **Lagi jalan**, **Masih idup**, atau tombol custom buatanmu. Maksimal 8 tombol cepat agar setiap pilihan tetap sederhana.

### Status sibuk dengan perkiraan selesai
Isi kegiatan, perkiraan jam selesai, dan catatan singkat. Saat waktu lewat, pasangan bisa melihat pembaruan status dan memperpanjang waktu langsung dari notifikasi.

### Balasan cepat
Jawab dengan **Oke**, **Semangat**, atau **Kangen** sekali ketuk. Ada tombol **Sapa dia** yang memakai konfirmasi agar tidak terkirim tanpa sengaja.

### Foto apa adanya
Ambil foto persegi langsung dari kamera dan tambahkan caption singkat. Tidak bisa memilih foto dari galeri, sehingga setiap momen benar-benar baru. Foto hanya dibuka oleh pasangan yang terhubung dan tampil di widget layar utama Android.

### Pengingat yang manusiawi
Atur jam tidur, jeda pengingat sementara, dan intensitas **Santai**, **Normal**, atau **Tegas**. Pengingat membantu—bukan mengganggu.

### Mochi dan Catatan Hari Ini
Temani aktivitasmu dengan Mochi, kucing kecil yang tidak memakai streak atau sistem skor. Simpan maksimal 5 momen singkat yang otomatis terhapus setelah 7 hari.

---

## Mulai menggunakan

1. Daftar lewat email atau akun Google.
2. Hubungkan akun menggunakan **kode pasangan 6 karakter**.
3. Pilih tombol cepat, status sibuk, atau kirim kabar.
4. Pasanganmu bisa membalas, memberi sapa, atau melihat pembaruan langsung.

Hubungan pasangan dapat dilepas dan akun dapat dihapus permanen kapan saja.

---

## Teknologi

| Bagian | Teknologi |
| --- | --- |
| Aplikasi | Flutter untuk Web PWA dan Android |
| Auth & database | Firebase Auth dan Cloud Firestore |
| Push notification | Firebase Cloud Messaging |
| Backend | Cloudflare Workers dan TypeScript |
| Penyimpanan foto | Cloudinary |
| Landing page | Astro |
| CI/CD | GitHub Actions |

Arsitektur lengkap, struktur folder, prasyarat, konfigurasi, dan perintah build tersedia di [DEVELOPMENT.md](DEVELOPMENT.md).

```text
lib/             Flutter app
landing/         Landing page Astro
workers/         Cloudflare Worker API
android/         Android app dan widget
web/             PWA dan service worker
test/            Widget dan unit test
firestore.rules  Aturan akses Firestore
```

---

## Privasi

Data pasangan dibatasi agar hanya anggota pasangan yang terhubung dapat mengaksesnya. Informasi lengkap tersedia di [Privasi dan Ketentuan](https://berightbeside.web.app/privacy.html).

---

## Kredit

Dibuat oleh Ditto ([@mhmmdittoo._](https://instagram.com/mhmmdittoo._)).

Terima kasih untuk Bella a.k.a. Bellskie ([@anssdfzh](https://instagram.com/anssdfzh)), tester pertama yang paling sabar.

Ingin mendukung biaya server dan pengembangan?
[Dukung lewat BagiBagi](https://bagibagi.co/mhmmditto).
