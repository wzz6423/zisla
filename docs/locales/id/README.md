# zisla

[English](../../../README.md) | [简体中文](../../../README.zh-CN.md) | **Bahasa Indonesia** | [Bahasa lain](../README.md)

**zisla adalah ruang kerja macOS native yang muncul saat dibutuhkan, lalu memberi ruang untuk pekerjaan Anda.** Arahkan penunjuk ke tengah atas layar untuk membuka satu tempat ringan bagi pekerjaan AI aktif, media, serah terima, unduhan, dan utilitas desktop. Layar tanpa notch memakai area status simulasi dengan bentuk yang sama.

Fitur ini mengikuti kode sumber saat ini, termasuk implementasi yang belum dirilis. Lihat catatan versi yang terpasang untuk mengetahui ketersediaannya.

Implementasi saat ini: **macOS 14+**. Apple Silicon adalah konfigurasi yang didukung; paket Intel mungkin berfungsi, tetapi kompatibilitas tidak dijamin.

[Tonton tur fitur lengkap — 2:40 · 1080p / 60 fps](https://wzz6423.github.io/zisla/media/zisla-launch-1080p60.mp4)

[![Tonton film peluncuran zisla](../../../web/public/media/zisla-launch-poster.webp)](https://wzz6423.github.io/zisla/media/zisla-launch-1080p60.mp4)

Musik: “Funkorama” oleh Kevin MacLeod · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) · [Sumber](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100474).

## Mengapa cocok di bagian atas layar

- **Sesuai kebutuhan, tanpa mengambil fokus.** Buka dari tepi atas, sematkan bila perlu, dan lanjutkan pekerjaan di aplikasi saat ini. “Pulau mengambang saat diciutkan” nonaktif secara default. Aktifkan untuk menampilkan pemberitahuan sementara, kuota, dan progres unduhan pada kedua sisi notch atau kamera.
- **Satu tempat untuk pekerjaan aktif.** Lihat media yang diputar, tugas AI, unduhan, timer, surel, status sistem, dan baterai tanpa membuka dasbor penuh.
- **Aktivitas AI tanpa akses percakapan.** zisla hanya membaca peristiwa terstruktur dan metadata aktivitas lokal yang diperlukan untuk menentukan status tugas. Isi prompt dan jawaban tidak dibaca.
- **Kendali tetap lokal.** Modul, riwayat papan klip, dan Tindakan Cepat memiliki sakelar terpisah; izin diminta saat fitur pertama kali digunakan.

## Kemampuannya

Seperti cermin, teleprompter ditutup dengan tombol × di sudut kanan atas. Saat cermin atau teleprompter ditutup, konten alat memudar dan konten pulau muncul perlahan. Permukaan tetap terpusat secara horizontal saat lebar dan tingginya berubah. Jika Kurangi Gerakan diaktifkan, konten langsung berganti.

### Menjaga pekerjaan desktop berjalan

| Kemampuan | Fungsinya |
| --- | --- |
| Sedang Diputar | Menampilkan sampul, judul, progres, lirik, dan kontrol pemutaran; Core Audio dapat mengenali aplikasi yang benar-benar mengeluarkan audio ketika metadata tidak tersedia. |
| Serah terima dan berbagi | Jatuhkan berkas, media, atau tautan pada area pemicu atas untuk menyimpannya di baki, menampilkannya di Finder, atau membuka menu berbagi macOS. Kompres berkas dan folder terpilih menjadi ZIP, ubah ukuran atau format gambar melalui Alat Gambar dan kembalikan hasil yang berhasil ke baki, atau impor gambar, video, dan audio ke pustaka media rekaman sambil mempertahankan proyek dan linimasa saat ini. Opsi “Simpan tangkapan layar agar bisa diedit lagi” aktif secara default. Pilih “Lanjutkan edit” pada kartu tangkapan layar di rak. Transfer Jaringan Lokal membagikan berkas pilihan melalui tautan peramban di jaringan yang sama. Tautan dapat digunakan kembali hingga kedaluwarsa. Setelah menyematkan gambar, mulai tangkapan layar baru dan arahkan penunjuk ke gambar yang disematkan agar area pilihan mengikuti jendelanya. Penyamaran cerdas mencari teks sensitif pilihan secara lokal di Mac ini, lalu menutupinya dengan blur atau mosaik. Kekuatannya dapat diatur; blur dimulai pada tingkat sedang. Mosaik mengganti area yang ditutup dengan blok sintetis buram tanpa mengambil sampel piksel asli. Persegi panjang dan elips secara bawaan memiliki garis tepi merah dan isian transparan. Pilih garis tepi atau isian, lalu gunakan warna prasetel, palet, atau pipet. |
| Papan klip dan notifikasi | Secara opsional menyimpan riwayat papan klip lokal, mengenali tautan baru di perangkat, dan menampilkan media, aktivitas AI, unduhan peramban, timer, surel, serta pembaruan dalam keadaan terlipat. Tindakan Cepat opsional menampilkan notifikasi pulau kecil setelah setiap penyalinan, dengan pratinjau kaya dan tindakan sesuai isi: buka, tampilkan di Finder, cari, terjemahkan, hitung, simpan. Setelah unduhan selesai atau berkas AirDrop tiba, pintasan yang sama dapat membuka foldernya. Gambar riwayat baru masuk antrean pengenalan teks di perangkat; cari teksnya untuk menemukan gambar asal, atau klik kanan gambar untuk mengenali atau menyalin teksnya. Tindakan Cepat juga dapat mencocokkan kata kunci yang disalin dengan Catatan Cepat dan riwayat papan klip sesuai urutan prioritas pilihan Anda, lalu menyalin hasilnya agar bisa Anda tempel sendiri. |
| Tempel Berurutan | Kumpulkan teks, gambar, dan berkas, termasuk salinan berulang, lalu tempel satu per satu sesuai urutan penyalinan. Tempel Berurutan nonaktif secara bawaan. Saat pengumpulan berhenti dan setelah setiap penempelan, Pulau Dinamis menampilkan pratinjau item berikutnya dan jumlah item yang tersisa. |
| Ruang kerja sehari-hari | Cuaca, kalender, pengingat, Mail.app, catatan Markdown dengan Apple Notes sebagai penyimpanan, informasi layar terkunci, dan peliharaan desktop opsional. Lihat pratinjau bingkai pertama sebelum mengimpor peliharaan. Lihat pratinjau peliharaan dan pilih satu untuk ditampilkan terus, atau izinkan zisla mengundi dari daftar Anda setiap tengah malam waktu setempat atau pada interval khusus. Peliharaan selalu terlihat dalam kisi 6 kolom, dengan peliharaan impor di depan dan gulir vertikal di dalam area setinggi 300 poin. Impor peliharaan dari bagian atas area ini dan hapus peliharaan impor melalui kartunya. Jika data cuaca belum lengkap, sumber lain melengkapi hasil terlengkap; data yang tersedia tetap digunakan saat sisanya tidak dapat diambil. Kartu yang dipilih memakai permukaan Liquid Glass netral yang sama dengan pengaturan tampilan. Bilah gulir internal tetap terlihat, dan tepi atas serta bawah memakai efek pemudaran dan skala yang sama dengan halaman pengaturan. Dalam rotasi acak, Interval pergantian berada tepat di bawah Mode peliharaan, diikuti pilihan sisi. Dalam rotasi acak, Pilih Semua berubah menjadi Batalkan Pilih Semua saat semua peliharaan dipilih. Mengosongkan pilihan menyembunyikan peliharaan sampai Anda memilihnya lagi. |
| Sematan Desktop | Tampilkan item dari rak, riwayat clipboard, catatan cepat, dan kalender di desktop. |

### Membuat pekerjaan AI terlihat

Centang “Internasional” dan “Tiongkok” secara terpisah pada baris Qoder yang sama. Judul, kolom input, dan tombol untuk setiap kredensial situs tetap dalam satu baris. Saat Anda menggulir, baris yang diperluas sedikit mengecil di tepi atas dan membesar di tepi bawah. “Kurangi Gerakan” menonaktifkan efek ini.

zisla memantau aktivitas lokal Codex, Claude Code, Pi, Rakazo, GitHub Copilot, Gemini, Grok, Kimi Code, Qwen Code, Qoder, ZCode, Zed Agent, Delta, Orca, TRAE, OpenCode, Harnext, WorkBuddy, WorkBuddy AI, dan sumber lain yang didukung. Tugas, status, tren token, peta panas kontribusi, dan pemberitahuan samping ditampilkan. Sakelar aktivitas dan penggunaan per penyedia hanya berlaku untuk agen lokal yang terdeteksi. Mematikan penyedia menghentikan pengumpulan aktivitas dan penggunaannya; mematikan pemantauan AI menghentikan pekerjaan latar belakang. Penggunaan Grok Build dibaca secara inkremental dengan tumpang tindih 24 jam, dan cache berbatas melepaskan data sementara. Sakelar kuota tetap dapat diatur tanpa kredensial. Status penyedia menjelaskan apakah pengguna perlu masuk atau memakai akun tertaut untuk penagihan. Instal aplikasi atau CLI sebelum mengaktifkan pemantauan. Simpan Cookie situs sebelum mengaktifkan kuota terkait. Pemantauan dan tampilan Gemini serta Claude/GPT di Antigravity tetap terpisah. Untuk Gemini App, simpan Cookie dari gemini.google.com/usage untuk akun Google mana pun yang ingin dipantau; Gemini CLI tetap independen. Delta dan Zed berbagi anggaran untuk model yang dihosting. Di bagian “Zed / Delta”, simpan Cookie dari dashboard.zed.dev untuk akun yang Anda gunakan di Delta. Cookie baru menggantikan Cookie sebelumnya dan menentukan akun yang dipantau untuk Zed dan Delta. Saat pemantauan kuota dimatikan, Pengaturan tetap menampilkan status masuk yang terdeteksi. GPT dan Codex memakai proksi di Pengaturan → Jaringan saat diaktifkan. Cursor tampil sebagai Grok Build dan tetap memakai pengaturan yang ada. Instal atau perbarui Antigravity CLI (agy) secara terpisah dari Gemini CLI. Periksa kuota agy di Antigravity. Copilot CLI dan Qoder dapat menggunakan sesi masuk lokal. Klik ikon kunci untuk mengizinkan akses ke akun atau wilayah yang dipilih.

Untuk alat tanpa sumber aktivitas lokal yang stabil, `zislactl` memungkinkan skrip, CI, dan hook alat melaporkan progres, penggunaan, dan notifikasi dengan status protokol tetap di Mac ini. Pengaturan juga dapat mendeteksi, memasang, memperbarui, dan menghapus CLI AI umum serta mengelola Skills lokal. Lihat [referensi integrasi CLI](mac/Docs/cli-reference.md) untuk penyedia dan perintah.

Kartu status yang dikirim melalui zislactl langsung tampil di Beranda pulau, dengan tindakan cepat opsional.

### Menangani hal kecil yang berguna

| Bidang | Alat yang tersedia |
| --- | --- |
| Unduhan dan dokumen | Unduhan video dan audio melalui `yt-dlp`; penggabungan, pemisahan, rotasi, pemotongan, konversi, rendering, ekspor teks, tanda air, nomor halaman, enkripsi, pembukaan kunci, dan penyuntingan metadata PDF secara lokal. Tanda air teks atau gambar pada gambar dan PDF dapat ditempatkan sekali atau diulang di seluruh halaman, dengan pengaturan warna (hanya teks), posisi (penempatan tunggal), ukuran, opasitas, rotasi, dan jarak (pengulangan). Unduhan menampilkan progres dalam persentase dan animasi riak air saat selesai. |
| Fokus dan presentasi | Timer Pomodoro dengan satu bunyi dan notifikasi lokal ketika sesi berakhir, mode tetap terjaga, pencegah tidur saat menganggur, pembersihan layar dan papan ketik, teleprompter, dan cermin kamera. Nama pengatur waktu hanya berlaku untuk sesi saat ini dan kembali ke nama bawaan saat sesi berakhir atau dibatalkan. Saat island diciutkan, ikon matahari berarti layar tetap menyala, sedangkan ikon laptop berarti Mac tidak akan tertidur saat tidak digunakan. Menyalakan Tetap Nyala menonaktifkan pengaturan tidur sistem. Mematikan fitur ini mengaktifkan kembali pengaturan tersebut jika Timer Mac dan Layar Tetap Aktif sedang tidak berjalan. Pengaturan ini tetap aktif setelah keluar dari zisla; buka kembali zisla lalu matikan fitur ini secara langsung untuk memulihkan mode tidur normal. Pengaturan → Fitur → Alat dan pemantauan. Aktifkan “Kotak Alat” untuk memakai “Timer Mac dan Layar Tetap Aktif”; tidak ada sakelar terpisah. Buka Kotak Alat dan klik “Timer Mac dan Layar Tetap Aktif”. Atur durasinya dan klik “Mulai”. Durasi bawaan adalah 30 menit. Lihat waktu tersisa di Kotak Alat. Timer menjaga layar tetap menyala dan mencegah Mac tidur saat tidak aktif atau saat penutupnya tertutup, meskipun Anda mematikan “Tetap Nyala”. Klik × untuk mengakhiri lebih awal atau tunggu hingga waktunya habis. Berikan izin administrator jika diminta. Layar bawaan dapat mati saat penutup ditutup. Timer memulihkan pengaturan tidur yang diubahnya saat waktunya habis, saat dibatalkan, saat fitur dinonaktifkan, atau saat Anda keluar dari zisla jika “Tetap Nyala” nonaktif. |
| Sistem dan baterai | Informasi CPU, GPU, memori, disk, jaringan, kipas, dan baterai, serta pembersihan cache dan log yang aman dihapus.  Riwayat sistem hanya membaca rentang tanggal yang dipilih; ekspor tetap mencakup arsip lengkap. Jumlah kategori papan klip memakai satu pemindaian, dan menonaktifkan Mail melepaskan pesan serta akun yang dimuat.  Atur pergantian mode daya otomatis di Pengaturan → Status sistem dan pembersihan → Mode daya. |
| Masukan suara | Input suara global memiliki pembersihan transkrip opsional dan riwayat suara lokal. LipSense mendukung unduhan terpisah model baca gerak bibir untuk bahasa Inggris dan Mandarin. LipSense, untuk pembacaan gerak bibir dalam bahasa Inggris, berjalan secara lokal dan nonaktif secara default. Atur pintasan dan mode perekaman di Pengaturan → Input Suara. Aktifkan LipSense sekali saja di Pengaturan → Plugin. Halaman Input Suara menampilkan status kombinasi dan akses model. Pengenalan ucapan sistem mendukung bahasa Mandarin dan Inggris. LipSense menyediakan model pembaca bibir untuk kedua bahasa. Model bahasa Mandarin berukuran sekitar 1,1 GB dan hanya berlisensi untuk penelitian nonkomersial. Untuk mengunduh model pembacaan gerak bibir dan kosakata, zisla mencoba ModelScope terlebih dahulu jika wilayah Mac diatur ke Tiongkok daratan, dan Hugging Face untuk wilayah lain. Jika gagal, zisla mencoba sumber lainnya. Unduh model di Pengaturan → Input Suara. Unduhan berlanjut setelah pengaturan ditutup. Pantau progresnya di kartu terpisah di Beranda Pulau Dinamis. Di Pengaturan → Input Suara, pilih bahasa pengenalan atau ikuti sistem. Unduh setiap model baca gerak bibir secara terpisah. Setelah model yang sesuai terpasang dan akses kamera diberikan, LipSense menggabungkan audio dan baca gerak bibir pada input suara global, Glider, dan Luma / Orbit. Pengaturan Input suara juga menambahkan mode bawaan dan pintasan opsional untuk gabungan, suara saja, dan baca bibir saja. Bobot model Mandarin hanya untuk riset nonkomersial. |

### Titik masuk dan alur kerja saat ini

Saat aplikasi lain menggunakan mikrofon yang dibisukan, pulau menampilkan status bisu mikrofon sesaat. Memerlukan macOS 14.4+.

Pulau memiliki 12 modul: Beranda, Serah Terima, Papan Klip, Pemantauan AI, Suara Papan Ketik, Unduhan, Jadwal, Surel, Catatan, Mixer Volume Aplikasi, Utilitas, dan Sistem. Detail baterai berada di Sistem; tampilan layar terkunci terpisah. Buka alat PDF, gambar, dan audio dari Pengaturan; buka studio rekaman dari Pengaturan atau bilah menu. Atur volume keluaran dan kecerahan dari kontrol berdampingan di mixer pulau, atau bisukan mikrofon default. Peringatan penggunaan kamera dan mikrofon muncul saat pulau diciutkan. Setiap aplikasi menampilkan ikon, nama, penggeser volume, dan tombol bisukan dalam satu baris. Layar eksternal menampilkan volume di kiri dan kecerahan di kanan pada baris yang sama.

- **Perekaman dan pembuatan:** Rekam layar, jendela, atau area dengan audio sistem, mikrofon, dan kamera opsional. Sunting teks, zoom, efek potret dan suara di berbagai trek, pratinjau, lalu ekspor video, GIF, Live Photo, atau audio. Alat gambar menyediakan 9 operasi lokal; audio menyediakan 27.
  Teleprompter di bilah perekaman selalu tampil di depan dan secara default tidak masuk dalam video.
- **Mixing dan pemutaran:** macOS 14.4+ mendukung volume dan bisu per aplikasi. Pilih keluaran audio di area media dan preferensi pemutar di Pengaturan.
- **Desktop dan rapat:** Pratinjau jendela Dock dan Command+Tab, catatan konteks halaman/jendela/desktop, hitung mundur rapat 10 menit, bergabung, dan catatan terkait. Goyangkan penunjuk saat menyeret berkas untuk menampilkan target jatuh di rak.
- **Ringkasan harian:** 8 templat, pratinjau, ekspor PNG manual atau terjadwal, metrik pilihan, dan folder simpan terpisah. Briefing harian hanya diekspor pada waktu yang ditetapkan dan menggunakan kembali peristiwa pengambilan sampel sistem yang ada.
- **Akun AI:** Lihat kuota akun yang didukung, waktu reset, pemberitahuan kuota rendah, dan waktu pengambilan sampel; ekspor riwayat token lokal sebagai `.xlsx`. Kuota Gemini dan Claude/GPT Antigravity memiliki pemantauan, tampilan, dan peringatan terpisah. Kuota percakapan Gemini App memakai Cookie web dari akun Google yang dipilih; Gemini CLI tetap terpisah. Pemantauan AI menampilkan bot Rakazo Desktop yang sedang berjalan. Zisla mengimpor riwayat token dari instalasi lokal bawaan ke Pi meski aplikasi desktop ditutup. Grok Build mengimpor giliran yang selesai dari ~/.grok/sessions. Tanggal dan model asli dipertahankan tanpa menghitung penggunaan dua kali saat pemindaian diulang. “Peringatan kuota rendah” bersifat sementara dan hilang otomatis. Agar kuota tetap terlihat, aktifkan “Informasi kuota yang selalu tampil” di Pengaturan → AI. Opsi ini tersedia untuk pulau di posisi khusus, serta Mode takik atau Posisi kamera dengan “Pulau mengambang saat diciutkan” diaktifkan. Tampilan kuota tetap aktif setelah tugas AI selesai.
- **Tindakan Cepat:** Tindakan popup memakai `Command+1` sampai `Command+0` secara berurutan. Pemicu tambahan default untuk konfigurasi baru adalah `Command+N` bagi tindakan pertama. Peningkatan mempertahankan pintasan tersimpan dan pemicu yang dikosongkan. Jika wilayah macOS adalah Tiongkok daratan, mesin pencari bawaan adalah Pencarian Yuanbao. Wilayah lain menggunakan Google. “Beri Tahu Saat macOS Tidak Dapat Membuka App” aktif secara default dan memerlukan izin Aksesibilitas.
- **Prasetel Jatuhkan** — Prasetel Jatuhkan aktif secara default. Atur di Pengaturan → Info → Lainnya → Rak. Beri nama prasetel lalu pilih salin ke folder, pindahkan ke folder, pindahkan ke Tempat Sampah, ZIP, konversi gambar, ubah ukuran gambar, konversi audio, atau Transfer Jaringan Lokal. Pilih folder tujuan untuk operasi yang menghasilkan berkas. Jatuhkan berkas ke prasetel di rak atau jendela yang muncul saat penunjuk digoyangkan, atau pilih berkas di rak lalu klik prasetel. Pindahkan dan Tempat Sampah hanya menerima berkas asli. Pemindahan ke Tempat Sampah meminta konfirmasi. Referensi di rak dihapus setelah pemindahan berhasil. Ukuran gambar diperkecil secara proporsional berdasarkan sisi terpanjang yang dipilih, gambar kecil tetap pada ukuran aslinya, lalu disimpan sebagai PNG. Audio dikonversi ke format pilihan dengan M4A sebagai default. Transfer Jaringan Lokal membuka jendela berbagi. Klik Mulai Berbagi untuk membuat tautan. Berkas tujuan yang sudah ada dipertahankan dan nama baru diberi nomor. Konversi dan pengubahan ukuran gambar memerlukan libvips dari Komponen Dependensi. Konversi audio memerlukan FFmpeg dan ffprobe.
- Klik “Kosongkan Rak” di bar alat rak dan konfirmasi untuk menghapus semua item. File asli tetap ada di Finder.

- **Direktori plugin:** Cari tautan plugin resmi dan pihak ketiga berdasarkan nama, ID, atau URL di halaman Pengaturan → Plugin. Katalog berada di `mac/Resources/PluginDirectory.json`. Impor folder atau ZIP. Pilih Coba untuk melihat pesan manifes atau Hapus untuk menghapus entri lokal.
- **Glider (plugin resmi, nonaktif secara default):** Aktifkan Glider (nama sementara) di Pengaturan → Plugin. Secara default, gunakan ⌃⇧A untuk suara, ⌃⇧B untuk teks, dan ⌃⇧C untuk memilih target. Kolom input muncul di tengah, tepat di bawah Pulau Dinamis. Kolom input memprediksi tindakan berikutnya dari konteks lokal dan riwayat; tekan Tab untuk mengisinya. Di Mac dengan Apple silicon yang menjalankan macOS 27 atau lebih baru, unduh Qwen3-VL 2B di Pengaturan → Glider. Beranda Pulau Dinamis menampilkan kartu progres terpisah untuk setiap unduhan. Glider membuka aplikasi yang Anda sebutkan dan memeriksa gambar serta kontrol aksesibilitas jendela tujuan sebelum setiap langkah. Lihat status Glider di Info AI → Jalankan tugas. Pilih model lokal atau kanal kunci API yang mendukung gambar untuk memandu atau mengoperasikan Mac lewat teks atau suara (`⌘D` saat panel fokus). Memerlukan izin Rekaman Layar dan Aksesibilitas. Model hanya menerima gambar jendela sasaran. Permintaan gambar memblokir pengalihan HTTP, tindakan sensitif memerlukan konfirmasi secara default, dan menekan Esc sekali menutup Glider dan menghentikan tugas hanya saat panel Glider memiliki fokus keyboard. Plugin aktif yang memiliki pengaturan tampil di grup Plugin di bawah Lainnya. Di “Persetujuan tindakan”, pilih “Persetujuan cerdas” (default) atau “Bertindak langsung”. Perintah suara menunggu jeda singkat untuk menyelesaikan transkripsi sebelum dikirim, lalu terus mendengarkan perintah berikutnya setelah selesai hingga Anda menghentikan atau menutup Glider.
  - “Tampilkan Kursor Aksi” (`showCursor`) aktif secara default dan menunjukkan sasaran serta langkah saat ini. Penanda ini tidak muncul dalam tangkapan layar dan menghilang saat tugas dihentikan, Esc ditekan, atau input aman diaktifkan.
  - Glider dapat bekerja di latar belakang pada aplikasi yang mendukungnya. Glider hanya mengirim input ke sasaran terverifikasi tanpa menggerakkan penunjuk mouse. Glider berhenti jika sasaran tidak dapat diverifikasi.
  - Pilih target lalu ketik “click here 10 times” atau “keep clicking here”. Saat Glider mengeklik, beri perintah baru atau gunakan “pause”, “resume”, atau “stop”. Jika dimulai dengan suara, Glider tetap mendengarkan selama mengeklik. Ciutkan panel untuk membisukan mikrofon.
  - Di pengaturan Glider, klik “Impor Skill” lalu pilih berkas (`.md`/`.markdown`/`.txt`) atau folder. Anda dapat mengaktifkan, menonaktifkan, atau menghapus setiap skill secara terpisah. Cantumkan nama aplikasi atau Bundle ID pada `apps` di header YAML opsional. Biarkan kosong untuk semua aplikasi. Skill hanya memberi saran. Aturan keamanan, privasi, dan konfirmasi tetap berlaku.
- **Luma · Chat Agen** (`dev.zisla.agent-chat`) Plugin resmi, nonaktif secara default. Aktifkan di Pengaturan → Plugin, lalu buka dari halaman Luma di Pulau Dinamis atau Palet Perintah. Alat aktif otomatis dengan linimasa yang dapat diperluas untuk melihat input dan hasil; saat tugas memerlukan kontrol desktop, `operate_mac` memanggil Glider secara otomatis jika aktif dan dikonfigurasi, sesuai mode izin obrolan, serta kontrol per obrolan untuk tingkat penalaran (atau nonaktif), ukuran konteks, dan 3 mode izin (Tanya Setiap Kali / Setujui Otomatis / Akses Penuh). Klik kanan untuk ganti nama, kelompokkan berdasarkan jalur folder Finder, atau arsipkan; pulihkan atau hapus di “Obrolan diarsipkan”. Sepenuhnya berjalan di Swift HTTP buatan sendiri, mendukung model lokal, 4 protokol jarak jauh (Kompatibel OpenAI, OpenAI Responses, Kompatibel Anthropic, Kompatibel Gemini) dengan editor bergaya Magpie (deteksi protokol, model uji, uji per model, daftar multimodel, ikon kustom/otomatis, tampilkan/sembunyikan kunci API, deteksi jendela konteks), serta gerbang lokal CC Switch (15721) dan magpie (3425) tanpa menyalin kredensial. Otomatisasi (tugas terjadwal) dapat diakses dari bilah samping Luma, mendukung jadwal sekali jalan, interval (setiap N menit), harian, dan mingguan dengan model, mode izin, dan tombol aktif/nonaktif per tugas, “Jalankan Sekarang”, serta riwayat utas obrolan khusus (disimpan di `Luma/sessions.json`). Obrolan dan arsip disimpan di Mac ini. Pilih teks pesan untuk dikomentari atau dibalas, buat cabang dari giliran percakapan, serta tempel atau lampirkan gambar dan file. Pintasan obrolan baru (bawaan: ⌃⇧N) memperluas Pulau Dinamis dan membuka obrolan baru di Luma. Pilih model di bawah kolom teks. Gunakan + di kiri untuk melampirkan berkas dan mikrofon di sebelah tombol Kirim untuk mendikte (⌘D). Kolom membesar dari 1 hingga 5 baris, lalu teks dapat digulir di dalamnya.
- **Orbit · Asisten desktop (nama sementara)** (`dev.zisla.orbit`) Plugin resmi, nonaktif secara default. Aktifkan di Pengaturan → Plugin lalu buka Orbit di Dynamic Island untuk membuat bot dari preset resmi (official.json offline) atau pihak ketiga (third-party.json). Setiap bot memiliki satu percakapan jangka panjang, ‘Memori jangka panjang’ yang dapat diedit (dan diperbarui via `update_memory`), serta avatar bawaan atau gambar/GIF kustom (beranimasi saat bekerja, dengan grup bilah samping (tanpa arsip atau halaman pengaturan terpisah), menghormati Kurangi Gerakan), plus obrolan suara, draf catatan rapat, lampiran, dan tugas terjadwal. Disimpan lokal di SQLite pada Orbit/bots.sqlite terpisah dari Luma. Setiap bot mendukung tingkat penalaran, jendela konteks, dan 3 mode izin, serta memanggil `operate_mac` otomatis lewat Glider saat aktif dan terkonfigurasi atau Computer Use bawaan saat Glider nonaktif. [Panduan](https://wzz6423.github.io/zisla/help.html?lang=id#guide-orbit)

- Cari modul pulau, sakelar, pengaturan, dan alat dengan papan ketik. Palet Perintah aktif secara bawaan. Kelola sakelarnya di Pengaturan → Fitur → Jendela. Atur pintasan dan Pintasan Apple di Pengaturan → Info → Lainnya, halaman terakhir dalam kelompok Info. Pilihan dan pintasan yang tersimpan tetap dipertahankan. Palet mengikuti pengaturan kaca buram atau Liquid Glass pada pulau, dengan bagian atas hitam dan bagian bawah tembus cahaya. [Palet Perintah](https://wzz6423.github.io/zisla/help.html?lang=id#guide-command-palette)

- Di Pengaturan → AI → CLI dan Skills, aktifkan pembaruan otomatis untuk CLI terpasang yang mendukung pemeriksaan versi sesuai kebutuhan. Di Skills, pilih tujuan dan “Symlink” atau “Salin berkas”; gunakan “Sinkronkan Skills Sekarang” untuk memperbarui salinan. Pembaruan otomatis CLI dan tujuan sinkronisasi dinonaktifkan pada konfigurasi baru. Sakelar tujuan sinkronisasi dan Skills yang ditemukan berada di ujung setiap baris.
- Tujuan sinkronisasi Skills mencakup direktori pengguna bawaan setiap Agent yang dikelola dan tetap nonaktif secara bawaan. GLM Coding berbagi Claude Code (~/.claude/skills). Grok menggunakan ~/.grok/skills; OpenCode menggunakan ~/.config/opencode/skills; Pi menggunakan ~/.pi/agent/skills.
- Di Pengaturan → Informasi Sistem, aktifkan “Terpisah”, “Gabungan” (dua baris), atau keduanya. “Ikon Status Gabungan” menyatukan baterai, Wi-Fi, dan metrik langsung; klik untuk membuka pemantauan sistem. Pulau dengan posisi khusus juga dapat menampilkan ikon ini.
- Di Pengaturan → Jaringan, aktifkan proksi http, https, socks5, atau socks5h untuk perintah dan pemeriksaan pembaruan CLI AI, pengelolaan dependensi dan alat rekomendasi, serta unduhan media. Status koneksi memeriksa host dan port proksi. Saat proksi ini aktif, permintaan kuota GPT dan Codex juga menggunakannya.
- Setelah menyalin perintah shell, pilih “Jalankan di latar depan” untuk menjalankannya di Terminal atau iTerm, atau “Jalankan di latar belakang” untuk eksekusi senyap. Menyalin saja tidak menjalankan perintah. Eksekusi di latar depan dapat meminta izin Automasi.

[Bantuan pengguna](https://wzz6423.github.io/zisla/help.html?lang=id#help) — Bantuan pengguna menjelaskan titik akses, langkah, izin, dan lokasi penyimpanan. [Panduan macOS](mac/README.md) mencantumkan folder simpan dan dependensi alat.

## Mulai menggunakan

### Memasang aplikasi

Unduh DMG terbaru dari [GitHub Releases](https://github.com/wzz6423/zisla/releases) atau [Gitee Releases](https://gitee.com/wzz6423/zisla/releases), pasang image, lalu seret `zisla.app` ke `Applications`.

Pilihan lainnya adalah Homebrew:

```bash
brew install --cask wzz6423/tap/zisla
```

Homebrew mengambil build yang sesuai dengan chip, sehingga Mac Apple Silicon atau Intel hanya mengunduh arsitekturnya sendiri. Cask berasal dari tap pihak ketiga `wzz6423/tap`, bukan repositori cask Homebrew sendiri; pemasangannya berarti mempercayai tap ini.

Setelah aplikasi berjalan, arahkan penunjuk ke tengah atas layar saat ini atau pilih **Show Island** dari ikon bilah menu. Paket belum dinotarisasi, sehingga peluncuran pertama dengan metode pemasangan apa pun memerlukan **Open Anyway** di **System Settings > Privacy & Security**, atau hapus atribut karantina sendiri:

```bash
xattr -d com.apple.quarantine /Applications/zisla.app
```

### Memperbarui aplikasi

Pengaturan → Umpan Balik dan Pembaruan menyatukan umpan balik, tautan GitHub dan Gitee, kebijakan pembaruan, informasi versi, serta tindakan pembaruan. Linimasa catatan rilis di halaman ini menampilkan 3 versi per halaman, dengan teks mengikuti bahasa yang dipilih dari 17 bahasa. Setelah pembaruan selesai, hanya muncul pemberitahuan singkat; buka halaman ini untuk membaca catatan, tanpa jendela catatan yang terbuka otomatis saat aplikasi dimulai. Klik × untuk membatalkan unduhan. Setelah pembaruan siap, pilih “Mulai ulang untuk menyelesaikan pembaruan”. Pilih “Periksa Pembaruan” pada kontrol ringkas di halaman ini, lalu “Unduh pembaruan” jika versi baru ditemukan; pemeriksaan, progres unduhan, dan mulai ulang tetap di halaman ini tanpa jendela pembaruan terpisah. zisla memperbarui diri melalui Sparkle dengan metode pemasangan apa pun. Untuk Homebrew, `brew upgrade` hanya mengganti aplikasi jika salinan terpasang benar-benar lebih lama daripada versi tap, karena Homebrew 5.1.6 dan lebih baru membaca versi di dalam bundle aplikasi. Ini memberi ruang bagi Sparkle tanpa menyisakan pemasangan usang. Menyebut nama cask memakai catatan pemasangan Homebrew dan dapat mengembalikan aplikasi yang sudah diperbarui Sparkle ke versi tap:  Pemeriksaan pembaruan dan versi CLI berjalan paling banyak sekali sehari dan menggabungkan loop CLI yang berulang.

```bash
brew upgrade --cask zisla
```

Tap hanya menyediakan rilis stabil; build pratinjau tetap di Releases sehingga `brew upgrade` tidak beralih ke prarilis. Menyebut nama cask ketika memakai pratinjau menggantinya dengan build stabil saat ini. Sparkle tidak menurunkan versi, sehingga kembali ke Release mempertahankan pratinjau hingga rilis stabil melampauinya. `brew uninstall --cask zisla` menghapus aplikasi; `brew uninstall --zap --cask zisla` juga membuang data lokal.

### Menjalankan dari sumber

Gunakan Xcode 27.2 (Swift 6.4.2 dan SDK macOS 27.2) beserta Metal Toolchain di Mac dengan chip Apple agar lingkungan build dan pengujian sama dengan CI.

```bash
cd mac
swift run zisla
```

Pengunduh memerlukan `yt-dlp`; `ffmpeg` opsional. Konversi Office ke PDF memerlukan LibreOffice atau OpenOffice. Petunjuk build, tes, dan pengemasan ada di [panduan pengembangan macOS](mac/README.md).


Baterai aksesori, katalog aplikasi, dan kalender diperbarui setiap 180 detik dengan jadwal berselang. Pengingat kesehatan mengikuti interval yang dipilih, 45 menit secara bawaan, serta peristiwa bangun dan penguncian alih-alih polling tiap 30 detik.

## Dirancang agar tidak mengganggu

- Di Pengaturan → Umum → Gaya Dynamic Island, “Tampilan Dynamic Island” menawarkan “Menyerupai benda nyata” atau “Datar” (bawaan); pilihan menyerupai benda nyata menghadirkan pengatur waktu mekanis dengan drum logam berskala dan penunjuk tetap, yang diatur dengan menyeret atau menggulir, sambil menjaga bentuk tombol tetap bersih dengan bayangan kaca halus, aksen cahaya saat diarahkan atau aktif, serta efek cekung saat ditekan; sorotan tetap lembut. Drum tidak dapat mengubah durasi saat pengatur waktu berjalan atau dijeda. “Bersihkan Layar” menyebarkan warna hitam dari titik klik hingga seluruh layar (langsung hitam saat Kurangi Gerakan aktif); “Tetap Nyala” bergaya benda nyata mempertahankan matahari dan teks di kiri serta aliran cahaya keemasan lembut di kanan, mengalir halus hanya saat aktif, dan diam saat Kurangi Gerakan aktif. Dalam Kotak Alat bergaya skeuomorfik, ikon pembersihan layar, pembersihan keyboard, pembersihan berkas, dan Sampah berwarna putih murni saat diam. Bagian dalam ikon layar, keyboard, dan Sampah tetap transparan sampai diarahkan, diaktifkan, atau dianimasikan.
- Klik dua kali isi item riwayat papan klip untuk menyalinnya; tanda centang muncul sesaat pada barisnya. Trackpad Force Touch juga dapat memberi umpan balik haptik ringan. Menambah atau menghapus favorit menampilkan konfirmasi singkat di bagian atas, termasuk saat favorit terakhir menghilang. Catatan Cepat memakai pilihan kaca bergerak yang sama dengan bilah samping Pengaturan. Tombol aksi datar menampilkan latar dan mengecil saat ditekan; persentase volume mixer yang tidak dibisukan memakai teks lebih kontras. Filter papan klip berada di tengah bilah judul. Dalam mode Liquid Glass, menyeretnya menampilkan pembiasan warna yang sama seperti di Pengaturan. Halaman langsung muncul saat pulau diperluas, sedangkan pergantian modul tetap memakai efek geser dan pudar. Gelombang warna lembut pada panel baterai menunjukkan arah aliran daya. Saat Kurangi Gerakan aktif, aliran tetap diam sementara nilai diperbarui, dan tombol tetap menampilkan latar tekan tanpa berubah ukuran. Jika pencarian nama tempat gagal setelah lokasi diperoleh, cuaca mempertahankan koordinat; pembatalan tetap menghentikan permintaan. Saat memuat lebih banyak riwayat, bilah gulir tampil di atas daftar tanpa menyisakan kolom kosong. Saat berganti halaman, daftar kembali ke atas. Entri yang dihapus memudar; saat Kurangi Gerakan aktif, entri langsung hilang.
- Mendukung banyak layar, Spaces, dan aplikasi layar penuh biasa tanpa mengaktifkan atau mengambil fokus dari aplikasi saat ini.
- Saat beberapa layar terhubung, Pengaturan → Umum → Mode Layar memungkinkan Anda memilih mode Dynamic Island (posisi kamera atau kustom), mode notch, atau sembunyikan untuk setiap layar. Dengan satu layar, pengaturan ini disembunyikan dan tampilan global digunakan; menghubungkan kembali memulihkan konfigurasi tersimpan setiap layar. Memperluas island, tindakan cepat, perekaman, dan pesan sementara hanya mengganti island pada layarnya sendiri. Pilih layar yang menampilkan notifikasi aktivitas secara terpisah. Pilih hitam, kaca buram, atau Liquid Glass secara terpisah untuk island yang diciutkan pada setiap layar yang menampilkannya. Layar tanpa pilihan material tersendiri memakai material global.
- Di Pengaturan → Notifikasi dan Kesehatan, aktifkan “Tampilkan island saat tidak aktif” agar island dengan material tampilan ciut yang dipilih muncul saat tidak ada aktivitas dalam mode takik atau di posisi kamera. Nonaktifkan opsi ini untuk menyembunyikannya saat tidak aktif. Island di posisi khusus tetap terlihat. Jika tata letak layar berbeda, pengaturan mencantumkan layar tempat opsi ini berlaku.
- Keadaan tersembunyi tidak memiliki jendela transparan permanen sebagai area sentuh dan tidak menjalankan loop frame; pemantauan peristiwa global dan pemeriksaan geometri memicu pembukaan.
- Memakai satu material sistem dan beralih ke latar buram ketika Reduce Transparency aktif.
- Island yang diperluas dan permukaan kaca bersama (seperti Palet Perintah dan Tindakan Cepat) mengikuti Pengaturan → Umum → Tampilan di mode Liquid Glass maupun Kaca Buram: mode Terang bergradasi ke bagian bawah putih lembut yang tembus cahaya, sedangkan mode Gelap bergradasi ke abu-abu asap (dengan gradasi buram yang setara saat Kurangi Transparansi aktif).
- Mendeteksi notch fisik dari area aman sistem; layar eksternal tanpa notch memakai overlay dengan bentuk yang sama.

Lihat [desain arsitektur dan kinerja](mac/Docs/architecture.md) untuk pertimbangan implementasinya.

## Privasi dan izin

zisla meminta izin hanya ketika fitur yang aktif pertama kali memerlukannya. Modul dapat dimatikan di Pengaturan dan otorisasi dicabut di Pengaturan Sistem macOS kapan saja. Cincin di Pengaturan → Izin menampilkan jumlah izin yang diberikan dibandingkan jumlah keseluruhan.

| Lingkup | Batas |
| --- | --- |
| Aktivitas AI | Hanya peristiwa terstruktur dan metadata aktivitas lokal. Prompt dan isi jawaban tidak pernah dibaca. |
| Papan klip dan berkas | Riwayat dan Tindakan Cepat adalah sakelar lokal terpisah. Tindakan Cepat menangani deteksi tautan papan klip secara lokal, serta unduhan selesai dan berkas AirDrop secara independen dari sakelar progres unduhan peramban. Pengenalan sepenuhnya di perangkat; tautan dan tindakan hanya berjalan setelah klik atau tekanan pemicu eksplisit. Serah terima memakai security-scoped bookmark tanpa menyalin berkas asal. |
| Catatan, surel, suara | Catatan dan surel memakai AppleScript/JXA dengan izin otomasi. Suara direkam hanya saat aktif; pengolahan transkrip mengirim teks hanya ke model lokal, penyedia jarak jauh, atau profil CLI terpilih. |
| Unduhan peramban dan media | Memakai progres berkas publik macOS, metadata MediaRemote, dan status keluaran Core Audio. Basis data riwayat peramban tidak dibaca. Jika lirik tersinkron tidak tersedia, judul dan artis saat ini dikirim ke LRCLIB; jika tidak ada kecocokan, aplikasi juga mencari lirik dan kredit artis lengkap di NetEase Cloud Music, Kuwo Music, Kugou Music, dan QQ Music. Bentuk gelombang sistem dan mixing aplikasi memproses audio lokal; perekaman menyimpan audio hanya jika sumber terkait diaktifkan. |
| Jaringan | Cuaca, IP publik, pemilihan mirror pembaruan, unduhan, pemeriksaan kuota AI aktif, dan pemasangan dependensi/CLI menghubungi layanannya. Terjemahan, pengolahan suara, dan penyuntingan rekaman AI opsional memakai penyedia atau CLI terpilih. Pengenalan suara Apple dapat memakai jaringan sesuai dukungan sistem dan bahasa. |

### Izin menurut fitur

Izin diminta saat pertama memakai fitur. Jika sebelumnya menolak, buka bagian yang sesuai di **System Settings > Privacy & Security** lalu izinkan `zisla`; nama bagian dapat berbeda antarversi macOS.

| Izin atau pengaturan sistem | Kapan diperlukan | Akses yang diizinkan |
| --- | --- | --- |
| Kendali Perangkat dan Akses Data (Accessibility pada sebagian versi) | Memasukkan transkrip otomatis ke kolom teks aplikasi saat ini | Membaca dan mencari kolom nonkata sandi, kemudian mengirim transkrip melalui API Accessibility atau `Cmd+V`. Tanpa izin, transkrip tetap disalin ke papan klip. |
| Mikrofon | Masukan suara atau mikrofon studio aktif | Menangkap mikrofon terpilih untuk merekam atau pemantauan aktif. |
| Pengenalan Ucapan | Mengubah ucapan rekaman menjadi teks | Hanya memproses ucapan yang aktif direkam. Masukan suara perlu izin Mikrofon dan Pengenalan Ucapan. |
| Akses Disk Penuh | Melihat surel ketika Mail.app tidak berjalan | Membaca indeks lokal `~/Library/Mail` untuk akun, pengirim, subjek, ringkasan, waktu, dan status baca. Jalur akses indeks ini memerlukan otorisasi. |
| Otomasi | Membaca, menulis, membalas, menandai, atau menghapus Mail.app; membaca dan menulis Apple Notes | Mengizinkan kendali atas aplikasi sistem terkait. Izin Mail dan Notes dapat dicabut terpisah. |
| Kalender; Pengingat | Modul jadwal | Membaca dan mengelola acara dan pengingat dengan izin terpisah. |
| Layanan Lokasi | Cuaca lokasi saat ini | Meminta lokasi sekali tanpa pelacakan terus-menerus. Lokasi manual tidak memerlukan izin lokasi. |
| Kamera | Cermin atau pratinjau/perekaman kamera studio | Menggunakan kamera terpilih selama fitur aktif. |
| Pemantauan Masukan | Suara, statistik mengetik, pembersihan papan ketik, serta pintasan modifier saja/tombol samping | Mengamati peristiwa fitur aktif; statistik tetap lokal. Pintasan global biasa tidak memerlukan izin ini. |
| Bluetooth | Baterai aksesori di Sistem → Baterai | Membaca informasi baterai publik dari perangkat terhubung atau berpasangan saja. |
| Rekaman Layar & Audio Sistem (Screen Recording pada macOS lama) | Tangkapan, pratinjau, rekaman, bentuk gelombang, mixer aplikasi | Membaca gambar layar dan sumber audio terpilih. Rekaman menyimpan sumber aktif secara lokal; mixer memerlukan macOS 14.4+. |
| Notifikasi | Peringatan Pomodoro | Satu bunyi dan notifikasi lokal saat timer berakhir. |
| Folder pilihan pengguna (tanpa otorisasi manual) | Serah terima, impor/ekspor, folder unduhan | Pemilih berkas sistem memberi akses direktori terpilih. Fitur ini tidak memerlukan Akses Disk Penuh. |

Pencabutan izin hanya mematikan fitur terkait. Jika fitur masih tidak tersedia setelah perubahan, tutup dan buka kembali zisla, lalu coba lagi.

[Panduan macOS](mac/README.md) mendokumentasikan seluruh perilaku izin dan jaringan.

## Dokumentasi

| Dokumen | Tujuan |
| --- | --- |
| [Panduan pengembangan macOS](mac/README.md) | Modul, AI, build, tes, rekaman performa JSONL untuk debug/rilis, izin dan batas sistem. |
| [Panduan situs — Inggris](../../../web/README.md) | Pengembangan lokal, build produksi, tautan unduhan saat ini. |
| [Panduan film peluncuran — Inggris](../../../promo/README.md) | Pratinjau Remotion, rendering, komposisi, musik, lisensi aset. |
| [Desain arsitektur dan kinerja](mac/Docs/architecture.md) | Pemicu tepi atas, perilaku jendela, konkurensi, media, keamanan unduhan. |
| [Referensi integrasi CLI](mac/Docs/cli-reference.md) | Penyedia, perintah, kolom, kode keluar `zislactl`. |
| [Desain penandatanganan dan rilis](mac/Docs/releasing.md) | Tanda tangan, notarisasi, DMG, kanal pembaruan, penerimaan rilis. |
| [Panduan kontribusi](CONTRIBUTING.md) | Lingkungan pengembangan, branch, commit, persyaratan pull request. |

## Kontribusi

Issue dan pull request dipersilakan. Baca [panduan kontribusi](CONTRIBUTING.md) dahulu. Laporkan keamanan secara pribadi melalui [GitHub Security Advisories](https://github.com/wzz6423/zisla/security/advisories/new), bukan issue publik.

## Lisensi

[PolyForm Noncommercial License 1.0.0](../../../LICENSE.md). Penggunaan nonkomersial diizinkan; penjualan perangkat lunak atau penggunaan komersial lainnya tidak diizinkan.
