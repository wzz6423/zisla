# zisla untuk macOS

Tugas gambar, PDF, dan audio menampilkan animasi sesuai operasi: gembok menutup saat enkripsi, stempel untuk tanda air, isi menyusut saat kompresi, dan gelombang berubah saat penyuntingan audio. Jumlah kemajuan tetap terlihat. Kurangi Gerakan membuat ilustrasi diam. Jalankan `ZISLA_DEBUG_MOTION=processing make update` dari akar repositori untuk membuka Pengaturan dengan Alat Gambar dipilih. Setiap halaman operasi menampilkan animasi pemrosesannya. Beralihlah antara alat gambar, PDF, dan audio pada bar samping untuk melihat semua 49 animasi. Mode ini tidak memproses berkas. Jalankan `make update` tanpa variabel untuk kembali ke perilaku normal.

[English](../../../../mac/README.md) | [简体中文](../../../../mac/README.zh-CN.md) | **Bahasa Indonesia** | [Bahasa lain](../../README.md)

Direktori ini berisi implementasi macOS zisla. Arahkan penunjuk ke tengah atas layar untuk membuka pulau; geser menjauh untuk menyembunyikannya. Aplikasi memakai AppKit `NSPanel`, SwiftUI, dan layanan berbasis peristiwa, tanpa jendela transparan permanen untuk area pemicu atau loop frame saat tersembunyi.

Fitur ini mengikuti kode sumber saat ini, termasuk implementasi yang belum dirilis. Lihat catatan versi yang terpasang untuk mengetahui ketersediaannya.

Target Swift, ID bundle, direktori data lokal, dan `zislactl` memakai pengenal zisla. Peningkatan memigrasikan data dan preferensi lokal versi sebelumnya secara otomatis.

macOS 14 dan lebih baru didukung. macOS 26 memakai Liquid Glass; macOS 14/15 memakai material sistem native sebagai alternatif.

Saat Pengaturan dibuka, bilah gulir tipis muncul jika isi bilah samping melebihi area yang terlihat. Bilah gulir tetap tersembunyi jika seluruh isi muat di area tersebut. Pilih Keluar di bagian bawah bilah samping Pengaturan. Statistik pengetikan dan aktivitas ringkasan harian yang tertunda disimpan sebelum aplikasi ditutup. Jika penyimpanan gagal, aplikasi tetap terbuka agar Anda dapat mencoba lagi.

## Fitur

### 12 modul pulau

Saat aplikasi lain menggunakan mikrofon yang dibisukan, pulau menampilkan status bisu mikrofon sesaat.

Centang “Internasional” dan “Tiongkok” secara terpisah pada baris Qoder yang sama. Judul, kolom input, dan tombol untuk setiap kredensial situs tetap dalam satu baris. Saat Anda menggulir, baris yang diperluas sedikit mengecil di tepi atas dan membesar di tepi bawah. “Kurangi Gerakan” menonaktifkan efek ini.

| Modul | Kemampuan yang diimplementasikan |
| --- | --- |
| Beranda | Merangkum timer Pomodoro saat ini, tugas AI aktif pertama, unduhan native, dan progres beberapa unduhan peramban sesuai kebutuhan. |
| Suara dan statistik papan ketik | 20 suara bawaan; statistik mengetik lokal dapat diaktifkan terpisah, dengan tren, linimasa aplikasi, dan peta panas per tombol. |
| Serah Terima | Seret berkas, media, atau tautan ke area pemicu atas untuk menyimpannya di baki, menampilkannya di Finder, atau berbagi melalui sistem. Tangkapan tersimpan memakai kartu biru dua kali lebar dan kategori tersendiri, dengan penyalinan gambar, ekspor PNG, dan penghapusan. Kompres berkas dan folder menjadi ZIP, ubah ukuran atau format gambar dengan Alat Gambar dan kembalikan hasil yang berhasil ke baki, atau impor gambar, video, dan audio ke pustaka media rekaman tanpa mengubah proyek dan linimasa saat ini. Penyamaran cerdas mencari teks sensitif pilihan secara lokal di Mac ini, lalu menutupinya dengan blur atau mosaik. Kekuatannya dapat diatur; blur dimulai pada tingkat sedang. Mosaik mengganti area yang ditutup dengan blok sintetis buram tanpa mengambil sampel piksel asli. |
| Papan Klip | Riwayat lokal yang dapat dicari, filter gambar/URL/berkas, dan favorit; riwayat serta Tindakan Cepat (termasuk deteksi tautan lokal) memiliki sakelar terpisah. Gambar baru masuk antrean pengenalan teks di perangkat; cari teks untuk menemukan gambar asal, atau klik kanan untuk mengenali/menyalin teks. Pengenalan yang berjalan dapat dibatalkan; pengenalan latar tidak menyalin teks otomatis. |
| Pemantauan AI | Menggabungkan tugas aktif, status, tren token, peta panas kontribusi, dan pemberitahuan samping dari CLI, aplikasi desktop, serta IDE yang didukung. |
| Unduhan | Memakai `yt-dlp` untuk video dan audio; tanpa `ffmpeg`, AVFoundation membungkus trek yang kompatibel, dan tersedia alternatif Bilibili hanya-baca. Unduhan menampilkan progres dalam persentase dan animasi riak air saat selesai. |
| Jadwal | Cuaca lokasi saat ini dan hingga enam lokasi tersimpan; melihat, membuat, menghapus acara/pengingat, dan menandai pengingat selesai. Waktu pembaruan daftar cuaca muncul di bagian atas, di sebelah kiri tombol muat ulang. Jika data cuaca belum lengkap, sumber lain melengkapi hasil terlengkap; data yang tersedia tetap digunakan saat sisanya tidak dapat diambil. |
| Surel | Membaca akun Mail.app terpilih untuk melihat kotak masuk, menandai dibaca, membalas, menulis, dan memindahkan pesan ke sampah. Kotak masuk dimuat ulang di latar belakang setiap 5 menit. Penandaan sekaligus berlaku untuk pesan yang sudah ditampilkan dalam daftar saat ini. Daftar surat hanya bergulir secara vertikal; pengirim, subjek, dan pratinjau panjang dipotong di akhir baris. Saat daftar dapat digulir, bilah gulir tetap terlihat tanpa mengubah lebar baris. Jika pesan yang dipilih masih ada dalam daftar, pesan itu akan ditampilkan lagi saat pulau dibuka kembali. | Menonaktifkan Mail melepaskan pesan dan akun yang dimuat dalam memori.
| Catatan | Apple Notes sebagai satu-satunya sumber data untuk melihat, menyunting, membuat, dan menghapus catatan Markdown, dengan pratinjau langsung serta penyimpanan otomatis. |
| Mixer Volume Aplikasi | macOS 14.4+ mengatur dan membisukan setiap aplikasi yang memutar audio serta mengingat volumenya; memerlukan izin Rekaman Audio Sistem. |
| Utilitas | Timer Pomodoro dengan satu bunyi dan notifikasi lokal saat sesi selesai, mode tetap terjaga, pencegah tidur saat menganggur, pembersihan layar/papan ketik, teleprompter, cermin kamera, dan pengosongan sampah dengan konfirmasi. Nama pengatur waktu hanya berlaku untuk sesi saat ini dan kembali ke nama bawaan saat sesi berakhir atau dibatalkan. Saat island diciutkan, ikon matahari berarti layar tetap menyala, sedangkan ikon laptop berarti Mac tidak akan tertidur saat tidak digunakan. Menyalakan Tetap Nyala menonaktifkan pengaturan tidur sistem. Mematikan fitur ini mengaktifkan kembali pengaturan tersebut jika Timer Mac dan Layar Tetap Aktif sedang tidak berjalan. Pengaturan ini tetap aktif setelah keluar dari zisla; buka kembali zisla lalu matikan fitur ini secara langsung untuk memulihkan mode tidur normal. Pengaturan → Fitur → Alat dan pemantauan. Aktifkan “Kotak Alat” untuk memakai “Timer Mac dan Layar Tetap Aktif”; tidak ada sakelar terpisah. Buka Kotak Alat dan klik “Timer Mac dan Layar Tetap Aktif”. Atur durasinya dan klik “Mulai”. Durasi bawaan adalah 30 menit. Lihat waktu tersisa di Kotak Alat. Timer menjaga layar tetap menyala dan mencegah Mac tidur saat tidak aktif atau saat penutupnya tertutup, meskipun Anda mematikan “Tetap Nyala”. Klik × untuk mengakhiri lebih awal atau tunggu hingga waktunya habis. Berikan izin administrator jika diminta. Layar bawaan dapat mati saat penutup ditutup. Timer memulihkan pengaturan tidur yang diubahnya saat waktunya habis, saat dibatalkan, saat fitur dinonaktifkan, atau saat Anda keluar dari zisla jika “Tetap Nyala” nonaktif. |
| Sistem | CPU, GPU, memori, disk, jaringan, suhu, dan kipas; pelepasan memori dan pemindaian cache/log/data sementara yang aman dihapus; kesehatan baterai dan daya aksesori. | Grafik memuat rentang tanggal yang dipilih; ekspor tetap menyimpan riwayat lengkap. Atur pergantian mode daya otomatis di Pengaturan → Status sistem dan pembersihan → Mode daya. |

Seperti cermin, teleprompter ditutup dengan tombol × di sudut kanan atas. Saat cermin atau teleprompter ditutup, konten alat memudar dan konten pulau muncul perlahan. Permukaan tetap terpusat secara horizontal saat lebar dan tingginya berubah. Jika Kurangi Gerakan diaktifkan, konten langsung berganti. Teleprompter di Kotak Alat maupun Studio Perekaman juga mendukung Ikuti Suara opsional dalam tiga mode dari menu di samping tombol: Suara saja, Suara + baca bibir, dan Baca bibir saja. Mode audio memprioritaskan dikte sistem dengan penguatan konteks naskah di macOS 26+ (otomatis kembali ke `SFSpeechRecognizer`), normalisasi Mandarin tradisional ke sederhana, pencocokan homofon dan fuzzy pinyin, pemulihan progresif untuk naskah panjang, serta mulai ulang otomatis tanpa jeda. Mode baca bibir menggunakan kembali LipSense dengan jendela kamera bergulir (pada mode gabungan, lanjut suara saja bila LipSense nonaktif, model belum terpasang, atau izin kamera ditolak). Izin mikrofon, pengenalan ucapan, atau kamera hanya diminta saat mode terkait dimulai, dan audio maupun video tidak pernah disimpan. Mengaktifkan fitur ini menjeda gulir otomatis kecepatan tetap dan sebaliknya, berhenti saat sunyi, menghormati Kurangi Gerakan, dan hanya mematok ulang baris saat digulir manual.

**Kontrol audio dan video sistem**

Pengaturan → Pengaturan Audio dan Video Sistem

Semua sakelar aktif secara default. Gunakan Pengaturan → Fitur → Mixer volume aplikasi untuk mengaktifkan atau menonaktifkan seluruh fitur. Gunakan halaman ini untuk mengelola setiap kontrol, termasuk Volume Aplikasi. Aktifkan DDC/CI dari menu layar eksternal. Mixer hanya menampilkan kontrol kecerahan dan volume speaker yang didukung layar serta sambungannya. Di Gaya Tampilan, pilih Menciut atau Terbuka Ringkas untuk indikator volume dan kecerahan. Lampu latar papan ketik dan Caps Lock memiliki sakelar terpisah. macOS menangani tombol jika indikator pulau tidak tersedia. Setiap aplikasi menampilkan ikon, nama, penggeser volume, dan tombol bisukan dalam satu baris. Layar eksternal menampilkan volume di kiri dan kecerahan di kanan pada baris yang sama. Indikator volume dan kecerahan mengikuti prioritas «Petunjuk sementara». Indikator ini menggantikan sementara konten yang diciutkan dengan prioritas lebih rendah di layar tujuan, lalu memulihkannya setelah indikator selesai ditampilkan. Mode takik dan Mode Dynamic Island didukung.

Tekan Control–Option–Command–X untuk membisukan atau menyalakan kembali mikrofon. Rekam pintasan baru di bagian yang sama. Pintasan yang tersimpan tetap dipertahankan. Mengganti HUD volume dan kecerahan memerlukan Pemantauan Input dan Aksesibilitas. Indikator papan ketik memerlukan Pemantauan Input. Mixer per aplikasi menggunakan Perekaman Audio Sistem. Lihat status izin dan buka Pengaturan Sistem melalui Pengaturan → Izin. Cincin di Pengaturan → Izin menampilkan jumlah izin yang diberikan dibandingkan jumlah keseluruhan. Peringatan penggunaan kamera dan mikrofon muncul saat pulau diciutkan. Peringatan hanya membaca status aktivitas. Ikon mikrofon merah bergaris menegaskan bahwa perangkat input default dibisukan. Dengan mixer terbuka dan kontrol bisukan mikrofon aktif, izin mikrofon yang sudah diberikan memungkinkan pengukur volume horizontal yang menyala mengikuti kerasnya suara dengan tanda yang belum tercapai tetap abu-abu. Pengambilan berhenti saat halaman ditutup, kontrol dinonaktifkan, mikrofon dibisukan, layar dikunci, atau izin dicabut. Audio tidak disimpan. Pengukur mengisi lebar baris yang tersedia dengan garis-garis sempit. Gunakan ikon mikrofon untuk membisukan atau menyalakan kembali mikrofon. Peringatan penggunaan mikrofon menampilkan ikon putih di kiri dan hanya “Digunakan” di kanan, tanpa tombol tutup. Gangguan singkat pada status aktivitas tidak mengulang peringatan. Saat island terbuka, konfirmasi bisukan atau aktifkan mikrofon muncul di dalamnya. Indikator mikrofon menunjukkan status masukan: mati saat dibisukan dan aktif saat suara diaktifkan kembali.

Saat lampu latar papan ketik diatur, pulau menampilkan kecerahannya. Papan ketik harus mendukung pembacaan tingkat lampu latar. Saat Caps Lock dialihkan, pulau menampilkan status aktif atau nonaktif.
- “Cerminkan Notifikasi Sistem” (nonaktif secara default, di Pengaturan → Info → Lainnya) mencerminkan spanduk notifikasi macOS dari aplikasi lain ke Dynamic Island melalui akses Aksesibilitas berbasis peristiwa tanpa polling. Klik untuk membuka aplikasi sumber atau tekan × untuk menutup; notifikasi Zisla sendiri dikecualikan. Halaman Beranda yang diperluas menyimpan notifikasi terbaru selama 30 menit (dijeda saat terbuka), menumpuk dan memperluas notifikasi dari sumber yang sama, serta menyediakan tombol hapus semua di bilah alat Beranda.

### Transfer Jaringan Lokal

1. Transfer Jaringan Lokal aktif secara bawaan. Anda dapat menonaktifkannya di Pengaturan → Info → Lainnya → Rak. Di baki, klik kanan berkas, folder, atau tangkapan layar yang disimpan, atau buka Tindakan setelah memilih beberapa item. Pilih Transfer Jaringan Lokal, masukkan masa berlaku tautan antara 1 dan 60 menit (bawaan 10 menit), lalu klik Mulai Berbagi. Jendela berbagi terbuka di tengah layar tempat penunjuk berada dan tetap di tengah saat ukuran kontennya berubah.
2. Klik Salin Tautan untuk membagikan URL. Gunakan iPhone, perangkat Android, atau PC Windows pada jaringan lokal tepercaya yang sama. Pindai kode QR atau buka tautan yang disalin di peramban, lalu klik Unduh. Folder atau beberapa item diunduh sebagai ZIP.

Tautan dapat digunakan kembali hingga kedaluwarsa. Jika salah satu perangkat terputus dari jaringan lokal, tautan tidak dapat diakses. Tautan dapat berfungsi lagi jika kedua perangkat tersambung ke jaringan yang sama sebelum kedaluwarsa dan alamat Mac tetap sama. Klik tombol tutup pada bilah judul, tekan Esc, atau nonaktifkan fitur untuk mencabut tautan. Berkas dikirim melalui HTTP tanpa enkripsi.

### Tempel Berurutan

Kumpulkan teks, gambar, dan berkas, termasuk salinan berulang, lalu tempel satu per satu sesuai urutan penyalinan. Tempel Berurutan nonaktif secara bawaan. Saat pengumpulan berhenti dan setelah setiap penempelan, Pulau Dinamis menampilkan pratinjau item berikutnya dan jumlah item yang tersisa.

Aktifkan Tempel Berurutan di Pengaturan → Fitur → Media dan file. Sesuaikan pintasannya di Pengaturan → Info → Lainnya.

1. Tekan pintasan “Mulai atau hentikan pengumpulan” sekali atau pilih “Mulai Mengumpulkan” dari ikon zisla di bar menu.
2. Salin item secara berurutan, lalu tekan pintasan yang sama lagi atau akhiri pengumpulan dari bar menu. Pulau Dinamis memberi tahu saat pengumpulan dimulai dan dihentikan, serta setiap kali item masuk ke antrean.
3. Fokuskan tujuan yang mendukung penempelan lalu pilih “Tempel Item Berikutnya” dari bar menu atau tekan pintasannya sekali per item. Gunakan bar menu atau pintasan “Kosongkan Antrean” untuk menghapus item yang tersisa.

Pintasan bawaannya adalah ⌃⇧⌘D untuk “Mulai atau hentikan pengumpulan”, ⌃⇧⌘P untuk “Tempel Item Berikutnya”, dan ⌃⇧⌘R untuk “Kosongkan Antrean”. Setiap pintasan memerlukan Control, Shift, Command, dan satu huruf yang tersedia, serta dapat dikosongkan kapan saja. Pintasan yang tidak valid, bentrok, atau tidak tersedia akan otomatis dikosongkan dan dilaporkan di Pulau Dinamis. Command+V tetap menjadi pintasan tempel sistem. Penempelan memerlukan izin Aksesibilitas macOS. Command+V menempel ke bidang input saat ini, termasuk bidang kata sandi dan editor khusus. Pengumpulan melewati aplikasi sumber yang dikecualikan di Tindakan Cepat dan salinan yang ditandai pribadi atau sementara.

Tindakan Cepat untuk konten yang disalin dijeda selama pengumpulan dan aktif kembali saat Anda menyalin lagi setelah pengumpulan selesai. Antrean disimpan di memori dan dikosongkan saat fitur dimatikan. Jika tujuan atau papan klip berubah sebelum pengiriman, atau pengiriman gagal, item tetap dapat dicoba lagi. Salinan lebih baru dipertahankan. Salinan yang sudah tertimpa di antara pemeriksaan papan klip tidak dapat dipulihkan.

### Kemampuan lintas modul

- **Sematan Desktop** — Pengaturan → Fitur → Jendela → Sematan Desktop. Klik kanan item di “Rak”, “Riwayat clipboard”, “Catatan Cepat”, atau “Acara Kalender”, lalu pilih “Sematkan ke Desktop”. Seret kartu dari bagian atasnya. Seret pegangan di sudut kanan bawah atau tepi kartu untuk mengubah ukurannya. Gambar mempertahankan proporsi aslinya. Seret pratinjau file yang disematkan ke Finder atau aplikasi lain. Pilih teks di kartu dan tekan Command+C untuk menyalinnya. Klik kartu untuk menyorotnya. Klik area kosong di desktop untuk menyorot semua kartu. Saat kembali ke jendela aplikasi dengan transparansi aktif, kartu memakai Liquid Glass di macOS 26 atau lebih baru dan efek kaca buram di versi terdahulu. Pratinjau ringkas menampilkan awal dan akhir teks. Klik kartu lalu gulir di dalamnya untuk membaca teks panjang secara utuh. Pilih “Edit” untuk mengubah isi lengkap. Saat mengedit teks pada kartu, tekan Command+S atau Command+Return untuk menyimpan atau Esc untuk membatalkan. Tekan Command+C untuk menyalin dan Command+V untuk menempel. Urungkan dengan Command+Z dan ulangi dengan Command+Shift+Z. Pilih “Selalu di atas” agar kartu tetap di depan jendela aplikasi. Pilih “Jangan tampilkan di atas” untuk mengembalikannya ke desktop. Pilih “Tutup” untuk menghapus kartu dari desktop. Nonaktifkan “Sematan Desktop” untuk menyembunyikan semua kartu. Aktifkan kembali untuk menampilkannya. Tekan Command+W untuk menutup kartu. Menyimpan perubahan pada kartu clipboard memperbarui kartu dan menambahkan entri baru ke riwayat. Perubahan teks rak, catatan cepat, dan kalender disimpan pada item asli. Gambar, video, dan file lain hanya dapat dilihat.
- **Sedang Diputar:** MediaRemote menampilkan sampul, judul, progres, lirik bergulir, dan kontrol termasuk tombol mundur dan maju (bawaan 15 detik; pilih 5, 10, 15, 30, 60 detik, atau nonaktif di Pengaturan → Informasi Sistem → Interval lompat); Core Audio mengenali sumber audio sesungguhnya sebagai alternatif. Sumber dijeda, berhenti, atau bisu disembunyikan. Saat diciutkan, mode detail otomatis kembali ke mode ringkas jika lirik tersinkron tidak tersedia atau saat memutar video. Saat metadata MediaRemote global tidak tersedia atau merujuk ke aplikasi lain, zisla memeriksa aplikasi audio aktif melalui ID paket untuk menampilkan judul konten yang diputar sebelum kembali ke nama aplikasi.
- **Kontrol Bluetooth & Layar Kunci:** CPU → Baterai Perangkat menyediakan tombol sambung/putus cepat dan mode mendengarkan AirPods (peredam bising, transparansi, adaptif, mati) dengan izin Bluetooth tanpa polling tambahan. Pengaturan → Notifikasi dan Kesehatan menambahkan sakelar terpisah—hanya tampil saat “Info Layar Kunci” diaktifkan di Pengaturan → Fitur → Info dan Notifikasi—untuk kartu Pomodoro (aktif secara default, tanpa nama kustom), status tugas AI (nonaktif secara default, hanya ikon, status, dan jumlah), serta lencana baterai Bluetooth (aktif secara default).
- **Unduhan peramban:** Menampilkan sumber dan progres Safari, Chrome, Edge, Firefox, Brave, Vivaldi, Opera, serta Arc di Beranda, keadaan terlipat, dan pemberitahuan samping. Keberadaan berkas `.crdownload` di folder sementara sistem saja tidak memicu tampilan kartu unduhan.
- **Masukan suara:** Pintasan toggle atau tekan-untuk-bicara, pintasan global khusus, pengenalan ucapan sistem, pengolahan transkrip lokal/jarak jauh, dan riwayat rekaman lokal. Plugin resmi opsional “LipSense” (`dev.zisla.lip-reading`, nonaktif secara default) menjalankan model pembaca gerak bibir lokal untuk bahasa Inggris dan Mandarin yang diunduh terpisah. LipSense menjalankan inferensi INT8 ONNX secara lokal dan melepas model yang tidak aktif. Atur pintasan dan mode perekaman di Pengaturan → Input Suara. Aktifkan LipSense sekali saja di Pengaturan → Plugin. Halaman Input Suara menampilkan status kombinasi dan akses model. Pengenalan ucapan sistem mendukung bahasa Mandarin dan Inggris. LipSense menyediakan model pembaca bibir untuk kedua bahasa. Model bahasa Mandarin berukuran sekitar 1,1 GB dan hanya berlisensi untuk penelitian nonkomersial. Untuk mengunduh model pembacaan gerak bibir dan kosakata, zisla mencoba ModelScope terlebih dahulu jika wilayah Mac diatur ke Tiongkok daratan, dan Hugging Face untuk wilayah lain. Jika gagal, zisla mencoba sumber lainnya. Unduh model di Pengaturan → Input Suara. Unduhan berlanjut setelah pengaturan ditutup. Pantau progresnya di kartu terpisah di Beranda Pulau Dinamis Di Pengaturan → Input Suara, pilih bahasa pengenalan atau ikuti sistem. Unduh setiap model baca gerak bibir secara terpisah. Setelah model yang sesuai terpasang dan akses kamera diberikan, LipSense menggabungkan audio dan baca gerak bibir pada input suara global, Glider, dan Luma / Orbit. Pengaturan Input suara juga menambahkan mode bawaan dan pintasan opsional untuk gabungan, suara saja, dan baca bibir saja. Bobot model Mandarin hanya untuk riset nonkomersial. Juga mendukung terjemahan suara langsung (bahasa target dan pintasan khusus bawaan ⌥T; memakai model perapian suara bila diatur dan otomatis beralih ke terjemahan bawaan/sistem bila tidak, menampilkan lencana terjemahan di Dynamic Island, serta menyimpan teks asli dan terjemahan di riwayat) dan gaya per aplikasi (tampil di bawah model perapian suara hanya saat model AI dipilih; mencocokkan bundle ID aplikasi aktif saat perekaman dimulai dengan preset Akurat, Obrolan Santai, Email Formal, Kode Teknis, Catatan Ringkas, atau Kustom hingga 300 karakter sebagai petunjuk tidak tepercaya).
- **Tindakan Cepat:** Setelah setiap penyalinan, notifikasi kecil bergaya pulau menampilkan pratinjau kaya dan tindakan sesuai isi: membuka tautan, menampilkan berkas di Finder, mencari dengan mesin pilihan, menerjemahkan, menghitung, membuat acara dari tanggal, serta menyimpan teks panjang atau gambar. Setelah unduhan selesai atau AirDrop diterima, pintasan yang sama membuka folder berkas; sakelar Tindakan Cepat mengendalikannya terpisah dari progres unduhan. Mengenali URL, jalur berkas, surel, nomor telepon, warna CSS dengan contoh langsung, aritmetika, tanggal/waktu, teks bukan bahasa sistem, cuplikan kode, teks dengan hitungan, gambar mini, dan referensi berkas. Pemicu berupa tombol tindakan, pintasan tambahan default Command+N, atau modifier/tombol samping yang diatur. Ada gestur salin “tahan kiri + klik kanan” yang nonaktif secara default, daftar blokir aplikasi, sakelar jenis pengenalan, dan mode pengingat ringan.
  “Beri Tahu Saat macOS Tidak Dapat Membuka App” aktif secara default dan memerlukan izin Aksesibilitas.
  Pilih mesin pencari di Pengaturan → Tindakan Cepat → Mesin pencari. Jika wilayah macOS adalah Tiongkok daratan, mesin pencari bawaan adalah Pencarian Yuanbao. Wilayah lain menggunakan Google. Pembaruan mempertahankan pilihan yang tersimpan.
  Tindakan Cepat mendukung «Cocokkan Catatan Cepat dan papan klip»: saat Anda menyalin kata kunci, sistem mencari entri yang memuat teks tersebut di Catatan Cepat dan riwayat papan klip (mengecualikan kecocokan persis dengan teks yang disalin) sesuai Prioritas pencocokan di Pengaturan → Tindakan Cepat (Catatan Cepat dulu atau Papan klip dulu). Tindakan default menyalin entri yang cocok ke papan klip tanpa memicu ulang Tindakan Cepat sehingga Anda dapat menempelkannya sendiri.
- **Pengelolaan CLI dan Skills:** Mendeteksi, memasang, memperbarui, menghapus CLI AI umum, dan mengelola Skills lokal dari Pengaturan.
- **Peliharaan desktop:** Di Pengaturan → Pet, lihat pratinjau peliharaan bawaan dan yang diimpor. Mode Peliharaan tetap menampilkan satu peliharaan. Rotasi acak mengundi dari semua peliharaan kecuali Anda membatasi Daftar undian. Secara bawaan, undian berlangsung pada tengah malam waktu setempat. Pilih Kustom pada Interval pergantian untuk mengatur durasi dari 1 detik hingga 99:59:59. Nilai awalnya 1 jam. Letakkan peliharaan di sisi kiri atau kanan pulau. Saat Anda membuka pulau di satu layar, hewan peliharaan di layar lain tetap di tempatnya. Lihat pratinjau bingkai pertama sebelum mengimpor peliharaan. Peliharaan selalu terlihat dalam kisi 6 kolom, dengan peliharaan impor di depan dan gulir vertikal di dalam area setinggi 300 poin. Impor peliharaan dari bagian atas area ini dan hapus peliharaan impor melalui kartunya. Kartu yang dipilih memakai permukaan Liquid Glass netral yang sama dengan pengaturan tampilan. Bilah gulir internal tetap terlihat, dan tepi atas serta bawah memakai efek pemudaran dan skala yang sama dengan halaman pengaturan. Dalam rotasi acak, Interval pergantian berada tepat di bawah Mode peliharaan, diikuti pilihan sisi. Dalam rotasi acak, Pilih Semua berubah menjadi Batalkan Pilih Semua saat semua peliharaan dipilih. Mengosongkan pilihan menyembunyikan peliharaan sampai Anda memilihnya lagi.
- **Pembaruan:** Kanal Release atau Preview terpilih mencari kode negara koneksi publik sekali per peluncuran. `CN` memeriksa appcast Gitee bertanda tangan dahulu, lalu mencoba GitHub sekali; negara lain memeriksa GitHub dahulu lalu Gitee sekali. Jika pencarian gagal, Gitee tetap pertama. Sparkle kemudian mengunduh, memverifikasi, memasang, dan meluncurkan ulang. Perubahan kanal berlaku bagi pemeriksaan otomatis maupun manual. Pemeriksaan versi aplikasi dan CLI otomatis berjalan harian; CLI berbagi satu jadwal. Pemeriksaan manual tetap tersedia. Pengaturan → Umpan Balik dan Pembaruan menyatukan umpan balik, tautan GitHub dan Gitee, kebijakan pembaruan, informasi versi, serta tindakan pembaruan. Linimasa catatan rilis di halaman ini menampilkan 3 versi per halaman, dengan teks mengikuti bahasa yang dipilih dari 17 bahasa. Setelah pembaruan selesai, hanya muncul pemberitahuan singkat; buka halaman ini untuk membaca catatan, tanpa jendela catatan yang terbuka otomatis saat aplikasi dimulai. Klik × untuk membatalkan unduhan. Setelah pembaruan siap, pilih “Mulai ulang untuk menyelesaikan pembaruan”. Pilih “Periksa Pembaruan” pada kontrol ringkas di halaman ini, lalu “Unduh pembaruan” jika versi baru ditemukan; pemeriksaan, progres unduhan, dan mulai ulang tetap di halaman ini tanpa jendela pembaruan terpisah.
- **Tampilan dan interaksi:** Pengaturan mengikuti tema sistem, terang, atau gelap. Pulau mendukung permukaan transparan atau berkabut, pembukaan yang disematkan, banyak layar, Spaces, serta layar eksternal tanpa notch. Saat browser menggunakan layar penuh, arahkan penunjuk ke pulau untuk membukanya di desktop yang sama. “Pulau mengambang saat diciutkan” nonaktif secara default. Pada notch atau posisi kamera, pemberitahuan sementara, kuota, dan progres unduhan muncul di kapsul samping. Setiap sisi memuat paling banyak satu kapsul. Bisukan mikrofon ditampilkan sebagai pemberitahuan sementara sesuai prioritas pengingat sementara dan ditarik otomatis setelah durasi umpan balik yang sudah ada berakhir. Tidak ada ikon permanen untuk perangkat yang dibisukan. Tugas AI yang berlangsung lama dan media tetap di pulau utama. Kedua gaya kuota menampilkan ikon penyedia di tengah cincin. Gaya ringkas hanya menampilkan cincin dan ikon; gaya terperinci juga menampilkan angka. Peliharaan bergeser ke luar pada sisinya sendiri. Kapsul berpisah dan menyatu dengan gerakan seperti iPhone melalui penghubung yang menipis dari sisi pulau utama ke arah kapsul, tercermin di kedua sisi, dan tetap terlihat dalam tangkapan layar. Semua pulau mengambang dan penghubung sementara mengikuti material saat diciutkan yang dipilih — hitam, kaca buram, atau Liquid Glass — termasuk pilihan setiap layar.
- Di Pengaturan → Umum → Gaya Dynamic Island, “Tampilan Dynamic Island” menawarkan “Menyerupai benda nyata” atau “Datar” (bawaan); pilihan menyerupai benda nyata menghadirkan pengatur waktu mekanis dengan drum logam berskala dan penunjuk tetap, yang diatur dengan menyeret atau menggulir, sambil menjaga bentuk tombol tetap bersih dengan bayangan kaca halus, aksen cahaya saat diarahkan atau aktif, serta efek cekung saat ditekan; sorotan tetap lembut. Drum tidak dapat mengubah durasi saat pengatur waktu berjalan atau dijeda. “Bersihkan Layar” menyebarkan warna hitam dari titik klik hingga seluruh layar (langsung hitam saat Kurangi Gerakan aktif); “Tetap Nyala” bergaya benda nyata mempertahankan matahari dan teks di kiri serta aliran cahaya keemasan lembut di kanan, mengalir halus hanya saat aktif, dan diam saat Kurangi Gerakan aktif. Dalam Kotak Alat bergaya skeuomorfik, ikon pembersihan layar, pembersihan keyboard, pembersihan berkas, dan Sampah berwarna putih murni saat diam. Bagian dalam ikon layar, keyboard, dan Sampah tetap transparan sampai diarahkan, diaktifkan, atau dianimasikan.
- **Default:** Pemasangan baru mengaktifkan modul fitur. Fitur, indikator terlipat, pemberitahuan samping, metrik bilah menu, dan perilaku pembaruan dapat diatur sendiri-sendiri; pemasangan lama mempertahankan konfigurasi.
- Saat beberapa layar terhubung, Pengaturan → Umum → Mode Layar memungkinkan Anda memilih mode Dynamic Island (posisi kamera atau kustom), mode notch, atau sembunyikan untuk setiap layar. Dengan satu layar, pengaturan ini disembunyikan dan tampilan global digunakan; menghubungkan kembali memulihkan konfigurasi tersimpan setiap layar. Memperluas island, tindakan cepat, perekaman, dan pesan sementara hanya mengganti island pada layarnya sendiri. Pilih layar yang menampilkan notifikasi aktivitas secara terpisah. Pilih hitam, kaca buram, atau Liquid Glass secara terpisah untuk island yang diciutkan pada setiap layar yang menampilkannya. Layar tanpa pilihan material tersendiri memakai material global.
- Di Pengaturan → Notifikasi dan Kesehatan, aktifkan “Tampilkan island saat tidak aktif” agar island dengan material tampilan ciut yang dipilih muncul saat tidak ada aktivitas dalam mode takik atau di posisi kamera. Nonaktifkan opsi ini untuk menyembunyikannya saat tidak aktif. Island di posisi khusus tetap terlihat. Jika tata letak layar berbeda, pengaturan mencantumkan layar tempat opsi ini berlaku.

### Alat mandiri dan alur kerja

- **Direktori plugin:** Cari tautan plugin resmi dan pihak ketiga berdasarkan nama, ID, atau URL di halaman Pengaturan → Plugin. Katalog berada di `mac/Resources/PluginDirectory.json`. Impor folder atau ZIP. Pilih Coba untuk melihat pesan manifes atau Hapus untuk menghapus entri lokal. Letakkan `plugin.json` di akar folder. ZIP dapat memuat manifes di akarnya atau di dalam satu folder pembungkus. Plugin pihak ketiga yang menautkan ke repositori GitHub, Gitee, GitLab, Codeberg, Bitbucket, atau GitCode menampilkan tombol Star di sebelah tombol tindakannya untuk membuka tautan repositori. Halaman ini juga mendukung filter kategori (AI, Produktivitas, Pengembang, Media, Sistem, Utilitas), panel detail, metadata opsional (`summary`, `category`, `tags`, `capabilities`). **Aktivitas Langsung** tersedia sebagai plugin resmi bawaan yang nonaktif secara bawaan (kategori Pengembang): aktifkan di Pengaturan → Plugin untuk membuka halaman pengaturannya sendiri dengan API HTTP loopback `127.0.0.1` opsional, tampil/salin/putar token Bearer, dan panduan koneksi yang dapat dilipat (`live-activity.sock` `0600` serta `Contents/Helpers/zislactl` bawaan).
- **Glider (plugin resmi, nonaktif secara default):** Aktifkan Glider (nama sementara) di Pengaturan → Plugin. Secara default, gunakan ⌃⇧A untuk suara, ⌃⇧B untuk teks, dan ⌃⇧C untuk memilih target. Kolom input muncul di tengah, tepat di bawah Pulau Dinamis. Kolom input memprediksi tindakan berikutnya dari konteks lokal dan riwayat; tekan Tab untuk mengisinya. Di Mac dengan Apple silicon yang menjalankan macOS 27 atau lebih baru, unduh Qwen3-VL 2B di Pengaturan → Glider. Beranda Pulau Dinamis menampilkan kartu progres terpisah untuk setiap unduhan. Glider membuka aplikasi yang Anda sebutkan dan memeriksa gambar serta kontrol aksesibilitas jendela tujuan sebelum setiap langkah. Lihat status Glider di Info AI → Jalankan tugas. Pilih model lokal atau kanal kunci API yang mendukung gambar untuk memandu atau mengoperasikan Mac lewat teks atau suara (`⌘D` saat panel fokus). Memerlukan izin Rekaman Layar dan Aksesibilitas. Model hanya menerima gambar jendela sasaran. Permintaan gambar memblokir pengalihan HTTP, tindakan sensitif memerlukan konfirmasi secara default, dan menekan Esc sekali menutup Glider dan menghentikan tugas hanya saat panel Glider memiliki fokus keyboard. Nonaktif secara default. Menggunakan ID resmi `dev.wzz.zisla.desktop-assistant` yang tidak dapat ditimpa manifes lokal. Kecepatan aksi mendukung Pelan, Seimbang (default), dan Cepat. Glider tetap berjalan saat Anda menggunakan aplikasi lain. Esc hanya menghentikan tugas saat panel Glider memiliki fokus keyboard. Input suara hanya transkripsi tanpa menyimpan berkas audio. Protokol yang didukung: Kompatibel OpenAI, OpenAI Responses, Kompatibel Anthropic, dan Kompatibel Gemini. Tindakan sensitif (kirim, hapus, beli, bagikan, aplikasi Terminal/Pengaturan/Kata Sandi, tombol Return/Delete/Save/Close, seret, atau langkah bertanda model) menunggu konfirmasi. Tugas juga berhenti saat input aman, layar terkunci, tidur, atau perubahan layar, dan mengecualikan Zisla dari tangkapan. Plugin aktif yang memiliki pengaturan tampil di grup Plugin di bawah Lainnya. Di “Persetujuan tindakan”, pilih “Persetujuan cerdas” (default) atau “Bertindak langsung”. Perintah suara menunggu jeda singkat untuk menyelesaikan transkripsi sebelum dikirim, lalu terus mendengarkan perintah berikutnya setelah selesai hingga Anda menghentikan atau menutup Glider.
  - “Tampilkan Kursor Aksi” (`showCursor`) aktif secara default dan menunjukkan sasaran serta langkah saat ini. Penanda ini tidak muncul dalam tangkapan layar dan menghilang saat tugas dihentikan, Esc ditekan, atau input aman diaktifkan.
  - Glider dapat bekerja di latar belakang pada aplikasi yang mendukungnya. Glider hanya mengirim input ke sasaran terverifikasi tanpa menggerakkan penunjuk mouse. Glider berhenti jika sasaran tidak dapat diverifikasi.
  - Pilih target lalu ketik “click here 10 times” atau “keep clicking here”. Saat Glider mengeklik, beri perintah baru atau gunakan “pause”, “resume”, atau “stop”. Jika dimulai dengan suara, Glider tetap mendengarkan selama mengeklik. Ciutkan panel untuk membisukan mikrofon.
  - Di pengaturan Glider, klik “Impor Skill” lalu pilih berkas (`.md`/`.markdown`/`.txt`) atau folder. Anda dapat mengaktifkan, menonaktifkan, atau menghapus setiap skill secara terpisah. Cantumkan nama aplikasi atau Bundle ID pada `apps` di header YAML opsional. Biarkan kosong untuk semua aplikasi. Skill hanya memberi saran. Aturan keamanan, privasi, dan konfirmasi tetap berlaku.
  - Di pengaturan Glider, tambahkan paket `.app` di bawah “Aplikasi yang diblokir” untuk mencegah Glider mengambil layar, membuka, atau mengendalikannya (dicocokkan berdasarkan Bundle ID tanpa membedakan huruf besar/kecil).
- **Luma · Chat Agen** (`dev.zisla.agent-chat`) Plugin resmi, nonaktif secara default. Aktifkan di Pengaturan → Plugin, lalu buka dari halaman Luma di Pulau Dinamis atau Palet Perintah. Alat aktif otomatis dengan linimasa yang dapat diperluas untuk melihat input dan hasil; saat tugas memerlukan kontrol desktop, `operate_mac` memanggil Glider secara otomatis jika aktif dan dikonfigurasi, sesuai mode izin obrolan, serta kontrol per obrolan untuk tingkat penalaran (atau nonaktif), ukuran konteks, dan 3 mode izin (Tanya Setiap Kali / Setujui Otomatis / Akses Penuh). Klik kanan untuk ganti nama, kelompokkan berdasarkan jalur folder Finder, atau arsipkan; pulihkan atau hapus di “Obrolan diarsipkan”. Sepenuhnya berjalan di Swift HTTP buatan sendiri, mendukung model lokal, 4 protokol jarak jauh (Kompatibel OpenAI, OpenAI Responses, Kompatibel Anthropic, Kompatibel Gemini) dengan editor bergaya Magpie (deteksi protokol, model uji, uji per model, daftar multimodel, ikon kustom/otomatis, tampilkan/sembunyikan kunci API, deteksi jendela konteks), serta gerbang lokal CC Switch (15721) dan magpie (3425) tanpa menyalin kredensial. Otomatisasi (tugas terjadwal) dapat diakses dari bilah samping Luma, mendukung jadwal sekali jalan, interval (setiap N menit), harian, dan mingguan dengan model, mode izin, dan tombol aktif/nonaktif per tugas, “Jalankan Sekarang”, serta riwayat utas obrolan khusus (disimpan di `Luma/sessions.json`). Obrolan dan arsip disimpan di Mac ini. Pilih teks pesan untuk dikomentari atau dibalas, buat cabang dari giliran percakapan, serta tempel atau lampirkan gambar dan file. Pintasan obrolan baru (bawaan: ⌃⇧N) memperluas Pulau Dinamis dan membuka obrolan baru di Luma. Pilih model di bawah kolom teks. Gunakan + di kiri untuk lampiran, Cuplikan Aplikasi, dan Pilih Cuplikan (pemilih menempel bergaya Glider), serta mikrofon di sebelah tombol Kirim untuk mendikte (⌘D). Pintasan bawaan Cuplikan Aplikasi: tekan U tiga kali untuk Luma dan tekan R tiga kali untuk Orbit. Rekam ulang di pengaturan Luma atau Orbit (tombol biasa tunggal aktif lewat ketuk tiga kali, tombol pengubah tunggal lewat ketuk dua kali, dan kombinasi tombol aktif saat ditekan; pintasan tombol tunggal memerlukan Pemantauan Input, dan tombol yang ditekan tetap diketik ke aplikasi di depan). Cuplikan memerlukan Perekaman Layar, dan teks Aksesibilitas (AX) memerlukan Aksesibilitas. Kolom membesar dari 1 hingga 5 baris, lalu teks dapat digulir di dalamnya.
- **Orbit · Asisten desktop (nama sementara)** (`dev.zisla.orbit`) Plugin resmi, nonaktif secara default. Aktifkan di Pengaturan → Plugin lalu buka Orbit di Dynamic Island untuk membuat bot dari preset resmi (official.json offline) atau pihak ketiga (third-party.json). Setiap bot memiliki satu percakapan jangka panjang, ‘Memori jangka panjang’ yang dapat diedit (dan diperbarui via `update_memory`), serta avatar bawaan atau gambar/GIF kustom (beranimasi saat bekerja, dengan grup bilah samping (tanpa arsip atau halaman pengaturan terpisah), menghormati Kurangi Gerakan), plus obrolan suara, draf catatan rapat, lampiran, Cuplikan Aplikasi / Pilih Cuplikan (pemilih menempel bergaya Glider; bawaan: tekan U tiga kali untuk Luma dan R tiga kali untuk Orbit; dapat diatur di pengaturan Luma atau Orbit dengan tombol biasa tunggal yang diketuk tiga kali dan tombol pengubah tunggal yang diketuk dua kali bersama izin Pemantauan Input sementara tombol tetap diketik ke aplikasi di depan, serta kombinasi tombol yang aktif saat ditekan; izin Perekaman Layar dan Aksesibilitas berlaku), dan tugas terjadwal. Disimpan lokal di SQLite pada Orbit/bots.sqlite terpisah dari Luma. Setiap bot mendukung tingkat penalaran, jendela konteks, dan 3 mode izin, serta memanggil `operate_mac` otomatis lewat Glider saat aktif dan terkonfigurasi atau Computer Use bawaan saat Glider nonaktif. Tambahkan preset kustom di ~/Library/Application Support/zisla/Orbit/bots/third-party.json dengan jalur relatif atau tautan HTTPS .md langsung lalu klik Segarkan di editor. [Panduan](https://wzz6423.github.io/zisla/help.html?lang=id#guide-orbit)
- **Panel Pintasan** (`dev.zisla.shortcuts-panel`) Plugin resmi, mati secara bawaan. Aktifkan di Pengaturan → Plugin, lalu klik Muat ulang di Pengaturan → Panel Pintasan atau di modul pulau untuk membaca Pintasan Apple sesuai permintaan (tidak dijalankan saat peluncuran). Sematkan, lepas, urutkan ulang, sesuaikan SF Symbol dan warna aksen, beralih antara kisi ringkas dan daftar, cari, serta jalankan dalam satu klik dengan indikator proses, pelindung peluncuran ganda, dan umpan balik sementara saat pulau diciutkan. Konfigurasi disimpan secara atomik di `~/Library/Application Support/zisla/ShortcutsPanel/pins.json`.
- **Beam** (`dev.zisla.cloud-share`) Plugin resmi, nonaktif secara default. Aktifkan di Pengaturan → Plugin untuk menampilkan aksi Beam di samping Transfer LAN pada menu klik kanan dan multi-pilih Rak. Unggah file (atau arsip ZIP sementara yang dibersihkan otomatis untuk folder/multi-pilih) ke bucket S3 / Cloudflare R2 milik sendiri melalui AWS SigV4 Swift murni (khusus HTTPS, pengalihan diblokir, Secret Access Key hanya disimpan di macOS Keychain, URL CDN opsional atau tautan GET bertanda tangan 15m/1j/24j/7h — yang menyertakan Access Key ID non-rahasia di riwayat lokal bila tanpa CDN kustom — serta hapus jarak jauh), lalu salin tautan atau pindai kode QR. Tanpa server pusat. Unggahan PUT tunggal dibatasi hingga 5 GiB dan kredensial S3 / R2 disimpan secara atomik dalam satu item Keychain.
- **Harbor** (`dev.zisla.dev-ports`) Plugin resmi, mati secara default. Aktifkan di Pengaturan → Plugin untuk memeriksa port TCP aktif melalui Darwin `libproc` asli (tanpa subproses atau shell) dengan deteksi runtime (Next.js, Vite, Node.js, Bun, Deno, Python/Uvicorn/Django/Flask, Ruby/Rails, Go, Rust, Swift, Docker, Java, PHP, PostgreSQL, Redis), mencari/memfilter, membuka URL loopback (`http://127.0.0.1:<port>`, `http://[::1]:<port>`, atau `http://localhost:<port>`), menyalin URL, menampilkan folder proyek terverifikasi di Finder, serta menghentikan proses UID sama dengan konfirmasi dan pengaman keamanan. Atur rentang port (`1024–65535`), port yang diabaikan, port sistem, dan lencana saat dilipat di Pengaturan → Harbor. Penyegaran latar belakang berjalan tetap setiap 15 detik saat panel atau lencana aktif, disertai tombol penyegaran manual.
- **Relay** (`dev.zisla.shortcuts-panel`) Plugin resmi, mati secara bawaan. Aktifkan di Pengaturan → Plugin; membuka Pengaturan → Relay atau modul pulau untuk pertama kali memuat Pintasan Apple secara otomatis (tidak pernah saat peluncuran atau saat dinonaktifkan), dan Muat ulang manual tetap tersedia. Tata letak daftar dua kolom mendukung sematkan, lepas, urutkan ulang, sesuaikan SF Symbol dan warna aksen, cari, serta jalankan dalam satu klik melalui pseudo-terminal (TTY pada stdin/stdout) dengan indikator proses, pelindung peluncuran ganda, banner kesalahan yang dapat ditutup, dan umpan balik sementara saat pulau diciutkan. Disimpan secara atomik di `~/Library/Application Support/zisla/ShortcutsPanel/pins.json` (kunci `layout` lama diabaikan).
- **Invert** (`dev.zisla.scroll-reverser`) Plugin resmi, nonaktif secara default. Aktifkan di Pengaturan → Plugin untuk membalik gulir vertikal dan horizontal mouse serta trackpad/Magic Mouse secara terpisah, dengan pengecualian aplikasi berdasarkan PID jendela target (fallback ke aplikasi terdepan, ID bundel tanpa membedakan huruf besar/kecil) dan peringatan sebaris hanya saat izin Aksesibilitas belum diberikan atau listener gagal dimulai.
- **Studio rekaman:** Buka dari bilah menu atau Pengaturan. Rekam layar, jendela, atau area dengan audio sistem, mikrofon, dan kamera opsional. Sunting video, audio, gambar, dan teks lintas trek, termasuk teks, zoom, animasi, efek potret dan suara; pratinjau sebelum ekspor video, GIF, Live Photo, atau audio. Sebagian format perlu FFmpeg; HDR bergantung dukungan perangkat. Impor gambar, video, dan audio dari rak ke pustaka media sambil mempertahankan proyek dan linimasa saat ini. Di lini masa studio, Delete/Forward Delete/Command+Delete menghapus klip terpilih; Command+A memilih semua, Command+C menyalin, Command+X memotong, Command+V menempel, Command+Z mengurungkan, dan Command+Shift+Z mengulangi. Command+S menyimpan proyek. Saat kolom teks mendapat fokus, pintasan penyuntingan berlaku pada teks. Klik sambil menekan Command untuk mengubah status pilihan klip.
  Buka teleprompter di bilah perekaman, lalu ketik atau tempel naskah. Seret pegangan atas untuk memindahkan panel atau tepinya untuk mengubah ukuran. Arahkan penunjuk ke panel untuk mengatur kecepatan, ukuran huruf, jarak baris, serta opasitas teks dan latar, meratakan teks ke tengah atau membaliknya secara horizontal. Secara default panel tidak direkam. Centang “Rekam teleprompter” sebelum mulai untuk menyertakannya dalam rekaman layar atau area kali ini.
- **Alat gambar, audio, dan PDF:** Buka dari Pengaturan. Gambar memiliki 9 operasi lokal dan ekspor batch/ZIP. Audio memiliki 27 operasi termasuk mixing, normalisasi LUFS, dan pengolahan derau serta memerlukan FFmpeg dan ffprobe. Saat daftar operasi audio digulir, label dan ikon mengecil di bagian atas dan membesar di bagian bawah. PDF memiliki 13 operasi; konversi Office memerlukan LibreOffice atau OpenOffice. Buka Tambah tanda air di alat gambar atau PDF, pilih teks atau gambar, lalu penempatan tunggal atau pengulangan di seluruh halaman. Atur warna (hanya teks), posisi (penempatan tunggal), ukuran, opasitas, rotasi, dan jarak (pengulangan), lalu ekspor berkas terpisah; teks PDF tetap dapat dipilih. Ekspor dengan tanda air mempertahankan halaman tujuan, posisi, dan tingkat zoom tautan internal PDF.
- **Ringkasan harian:** Pilih satu dari 8 templat dan metrik di Pengaturan, pratinjau, lalu ekspor PNG manual atau pada waktu harian. Metrik tidak tersedia tidak ditampilkan sebagai angka nol hasil pengukuran. Ekspor otomatis dijadwalkan pada waktu pilihan dan memakai kembali pengukuran sistem yang ada.
- **Pratinjau jendela:** Arahkan ke Dock atau beralih dengan Command+Tab, lalu klik pratinjau untuk mengaktifkan jendela. Pratinjau diurutkan dari yang terlama di kiri ke terbaru di kanan, dan mengarahkan kursor ke kartu Dock menampilkan pratinjau sementara jendela di layar. Kelola fitur dan izin di Pengaturan.
- **Catatan konteks dan rapat:** Tahan pintasan catatan yang diatur lalu goyangkan penunjuk untuk menempelkan catatan ke halaman, jendela, atau desktop. Acara dengan tautan rapat menampilkan hitung mundur 10 menit sebelumnya; bergabung, membuat catatan, atau menautkan catatan lama tersedia. Kelola catatan konteks di rak.
- **Goyang untuk menjatuhkan:** Goyangkan penunjuk ketika menyeret berkas untuk menampilkan target; gestur memiliki sakelar tersendiri.
- **Keluaran audio dan preferensi pemutar:** Pilih perangkat keluaran di area media. Pengaturan memilih sumber otomatis/pemutar utama, tata letak ringkas, dan kondisi penghentian suara latar.
- **Kuota dan reset AI:** Pemantauan AI dan Pengaturan menampilkan kuota akun, waktu sampel/reset, dan peringatan kuota rendah, termasuk jendela 5h/7d yang tersedia dan anggaran Grok Build USD. Ini terpisah dari riwayat token lokal. Kuota Gemini dan Claude/GPT Antigravity memiliki pemantauan, tampilan, dan peringatan terpisah. Kuota percakapan Gemini App memakai Cookie web dari akun Google yang dipilih; Gemini CLI tetap terpisah. Riwayat token mencakup penggunaan yang tersimpan dalam basis data percakapan lokal Antigravity. Pemantauan AI menampilkan bot Rakazo Desktop yang sedang berjalan. Zisla mengimpor riwayat token dari instalasi lokal bawaan ke Pi meski aplikasi desktop ditutup. Grok Build mengimpor giliran yang selesai dari ~/.grok/sessions. Tanggal dan model asli dipertahankan tanpa menghitung penggunaan dua kali saat pemindaian diulang. Grok Build awalnya mengimpor penggunaan hingga 168 hari, lalu membaca perubahan secara inkremental dengan tumpang tindih 24 jam. “Peringatan kuota rendah” bersifat sementara dan hilang otomatis. Agar kuota tetap terlihat, aktifkan “Informasi kuota yang selalu tampil” di Pengaturan → AI. Opsi ini tersedia untuk pulau di posisi khusus, serta Mode takik atau Posisi kamera dengan “Pulau mengambang saat diciutkan” diaktifkan. Tampilan kuota tetap aktif setelah tugas AI selesai. Sakelar kuota tetap dapat diatur tanpa kredensial. Status penyedia menjelaskan apakah pengguna perlu masuk atau memakai akun tertaut untuk penagihan. Instal aplikasi atau CLI sebelum mengaktifkan pemantauan. Simpan Cookie situs sebelum mengaktifkan kuota terkait. Pemantauan dan tampilan Gemini serta Claude/GPT di Antigravity tetap terpisah. Untuk Gemini App, simpan Cookie dari gemini.google.com/usage untuk akun Google mana pun yang ingin dipantau; Gemini CLI tetap independen. Delta dan Zed berbagi anggaran untuk model yang dihosting. Di bagian “Zed / Delta”, simpan Cookie dari dashboard.zed.dev untuk akun yang Anda gunakan di Delta. Cookie baru menggantikan Cookie sebelumnya dan menentukan akun yang dipantau untuk Zed dan Delta. Saat pemantauan kuota dimatikan, Pengaturan tetap menampilkan status masuk yang terdeteksi. GPT dan Codex memakai proksi di Pengaturan → Jaringan saat diaktifkan. Cursor tampil sebagai Grok Build dan tetap memakai pengaturan yang ada. Instal atau perbarui Antigravity CLI (agy) secara terpisah dari Gemini CLI. Periksa kuota agy di Antigravity. Copilot CLI dan Qoder dapat menggunakan sesi masuk lokal. Klik ikon kunci untuk mengizinkan akses ke akun atau wilayah yang dipilih. Antigravity.app diprioritaskan di atas Gemini.app saat keduanya berjalan, dan hanya beralih ke Gemini.app atau CLI agy jika Antigravity.app tidak tersedia. Kuota bulanan pihak ketiga Google AI Ultra yang terhubung tampil terpisah sebagai OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini, dan fx · Gemini (ikon kunci mendukung otorisasi Keychain fx); Amp · Gemini belum memiliki endpoint lokal terverifikasi. Percakapan Antigravity yang aktif (conversation_summaries.db, dengan pengelompokan subagen aktif ke obrolan induk) dan sesi OpenCode v2 (session_v2) dipantau langsung dari basis data SQLite lokal baca-saja.
- **Prasetel Jatuhkan** — Prasetel Jatuhkan aktif secara default. Atur di Pengaturan → Info → Lainnya → Rak. Beri nama prasetel lalu pilih salin ke folder, pindahkan ke folder, pindahkan ke Tempat Sampah, ZIP, konversi gambar, ubah ukuran gambar, konversi audio, atau Transfer Jaringan Lokal. Pilih folder tujuan untuk operasi yang menghasilkan berkas. Jatuhkan berkas ke prasetel di rak atau jendela yang muncul saat penunjuk digoyangkan, atau pilih berkas di rak lalu klik prasetel. Pindahkan dan Tempat Sampah hanya menerima berkas asli. Pemindahan ke Tempat Sampah meminta konfirmasi. Referensi di rak dihapus setelah pemindahan berhasil. Ukuran gambar diperkecil secara proporsional berdasarkan sisi terpanjang yang dipilih, gambar kecil tetap pada ukuran aslinya, lalu disimpan sebagai PNG. Audio dikonversi ke format pilihan dengan M4A sebagai default. Transfer Jaringan Lokal membuka jendela berbagi. Klik Mulai Berbagi untuk membuat tautan. Berkas tujuan yang sudah ada dipertahankan dan nama baru diberi nomor. Konversi dan pengubahan ukuran gambar memerlukan libvips dari Komponen Dependensi. Konversi audio memerlukan FFmpeg dan ffprobe.
- Klik “Kosongkan Rak” di bar alat rak dan konfirmasi untuk menghapus semua item. File asli tetap ada di Finder.

- Palet Perintah aktif secara bawaan. Kelola sakelarnya di Pengaturan → Fitur → Jendela. Atur pintasan dan Pintasan Apple di Pengaturan → Info → Lainnya, halaman terakhir dalam kelompok Info. Pilihan dan pintasan yang tersimpan tetap dipertahankan. Pintasan bawaan adalah ⇧⌘S. Anda juga dapat merekam pintasan global lain, seperti ⌘K. Tekan lagi pintasan ini atau tekan Esc untuk menutup Palet Perintah. Gunakan ↑ dan ↓ untuk berpindah serta Return untuk memilih. Cari dalam bahasa apa pun yang didukung atau gunakan pinyin Mandarin, seperti baochiliangping, bao chi liang ping, atau inisial bclp. Pilih Tetap Nyala untuk membuka sakelarnya di Kotak Alat. Klik × untuk menghapus pencarian dan menampilkan daftar lengkap. Palet mengikuti pengaturan kaca buram atau Liquid Glass pada pulau, dengan bagian atas hitam dan bagian bawah tembus cahaya. Untuk menyertakan palet yang terbuka dalam tangkapan layar, tekan pintasan tangkapan layar Zisla lalu seret untuk memilih area palet. [Palet Perintah](https://wzz6423.github.io/zisla/help.html?lang=id#guide-command-palette) Tombol × tetap terlihat saat pencarian kosong. Setelah dihapus, fokus tetap berada di kolom pencarian. Di Pengaturan → Info → Lainnya, aktifkan Pintasan Apple untuk menampilkan pintasan yang sudah ada di Mac ini. Pilih pintasan untuk menjalankannya.

- Island yang diperluas dan permukaan kaca bersama (seperti Palet Perintah dan Tindakan Cepat) mengikuti Pengaturan → Umum → Tampilan di mode Liquid Glass maupun Kaca Buram: mode Terang bergradasi ke bagian bawah putih lembut yang tembus cahaya, sedangkan mode Gelap bergradasi ke abu-abu asap (dengan gradasi buram yang setara saat Kurangi Transparansi aktif).
- Di Pengaturan → Umum → Gaya Dynamic Island, “Latar Musim, Festival & Kota” (nonaktif secara bawaan) menambahkan aksen sudut yang ringkas dan lembut mengikuti musim saat ini, festival, dan bahasa aplikasi secara otomatis (beserta efek cuaca langsung yang halus di kolom pencarian dan tajuk Pengaturan saat cuaca aktif), serta tetap diam saat Kurangi Gerakan diaktifkan.
- Di Pengaturan → Umum → Gestur Trackpad, ketiga gestur dua jari aktif secara default dan dapat diatur satu per satu: geser kiri atau kanan di tajuk yang diperluas untuk mengganti modul aktif (mendukung RTL), horizontal di kapsul media yang diciutkan untuk mengganti trek, serta horizontal di notifikasi sementara atau HUD untuk langsung menutupnya. Daftar yang dapat digulir, penggeser, dan dial mekanis tidak pernah diambil alih, serta menghormati Kurangi Gerakan.

- Di Pengaturan → AI → CLI dan Skills, aktifkan pembaruan otomatis untuk CLI terpasang yang mendukung pemeriksaan versi sesuai kebutuhan. Di Skills, pilih tujuan dan “Symlink” atau “Salin berkas”; gunakan “Sinkronkan Skills Sekarang” untuk memperbarui salinan. Pembaruan otomatis CLI dan tujuan sinkronisasi dinonaktifkan pada konfigurasi baru. Sakelar tujuan sinkronisasi dan Skills yang ditemukan berada di ujung setiap baris.
- Tujuan sinkronisasi Skills mencakup direktori pengguna bawaan setiap Agent yang dikelola dan tetap nonaktif secara bawaan. GLM Coding berbagi Claude Code (~/.claude/skills). Grok menggunakan ~/.grok/skills; OpenCode menggunakan ~/.config/opencode/skills; Pi menggunakan ~/.pi/agent/skills.
- Di Pengaturan → Informasi Sistem, aktifkan “Terpisah”, “Gabungan” (dua baris), atau keduanya. “Ikon Status Gabungan” menyatukan baterai, Wi-Fi, dan metrik langsung; klik untuk membuka pemantauan sistem. Pulau dengan posisi khusus juga dapat menampilkan ikon ini.
- Di Pengaturan → Jaringan, aktifkan proksi http, https, socks5, atau socks5h untuk perintah dan pemeriksaan pembaruan CLI AI, pengelolaan dependensi dan alat rekomendasi, serta unduhan media. Status koneksi memeriksa host dan port proksi. Saat proksi ini aktif, permintaan kuota GPT dan Codex juga menggunakannya.
- Setelah menyalin perintah shell, pilih “Jalankan di latar depan” untuk menjalankannya di Terminal atau iTerm, atau “Jalankan di latar belakang” untuk eksekusi senyap. Menyalin saja tidak menjalankan perintah. Eksekusi di latar depan dapat meminta izin Automasi.

### Urutan papan ketik Tindakan Cepat

Popup memberikan `Command+1` hingga `Command+9`, lalu `Command+0` sesuai urutan tindakan saat ini. Pemicu tambahan default konfigurasi baru adalah `Command+N` untuk tindakan pertama; `Command+Delete` menutup popup. Atur pemicu, tombol samping, dan urutan di Pengaturan. Peningkatan mempertahankan setiap kombinasi tersimpan, termasuk `Command+1` lama, pintasan khusus, dan pemicu kosong. Hanya konfigurasi baru atau kolom pemicu yang tidak ada memakai `Command+N`.

### Lokasi penyimpanan

Pengaturan → Lokasi Simpan memilih folder terpisah untuk unduhan, tangkapan, gambar, rekaman, PDF, Tindakan Cepat, dan ringkasan harian. Konfigurasi baru memakai subfolder `~/Downloads`: `picture` untuk tangkapan/gambar, `video` untuk rekaman, `pdf`, `quick`, dan `daily`. Alat audio memilih berkas/folder melalui dialog ekspor. Berkas rak tetap merujuk aslinya; tangkapan tersimpan dan status catatan konteks dikelola di `~/Library/Application Support/zisla`, proyek rekaman memakai folder rekaman. Teks Catatan Cepat tersimpan di Apple Notes.

[Bantuan dan panduan langkah demi langkah](https://wzz6423.github.io/zisla/help.html?lang=id#help) — Bantuan pengguna menjelaskan titik akses, langkah, izin, dan lokasi penyimpanan.

### Pintasan dan penyimpanan tangkapan

Setelah menyematkan gambar, mulai tangkapan layar baru dan arahkan penunjuk ke gambar yang disematkan agar area pilihan mengikuti jendelanya.

Hasil pengenalan teks menyisakan ruang di bawah ikon dan di kedua sisi, serta membungkus baris panjang. Dialog memiliki batas tinggi; hasil yang panjang dapat digulir secara vertikal di dalamnya. Penyalinan mempertahankan teks lengkap. Ikon hasil memiliki sudut membulat. Tepi gulir pada hasil pengenalan teks dan pengaturan menjadi buram secara bertahap; gulir ke awal atau akhir agar baris pertama atau terakhir terlihat jelas. Daftar email, daftar catatan, dan editor catatan di Dynamic Island menggunakan tepi gulir lembut yang sama. Teks yang diburamkan juga memudar dengan halus ke latar belakang, tanpa garis pemisah yang jelas atau potongan tajam. Area transisi pada editor catatan diperlebar dan juga mencakup bagian atas setiap halaman Dynamic Island serta kedua panel pengaturan. Jendela hasil pengenalan teks terbuka di tengah area yang dapat digunakan pada layar saat ini. Penyelarasan tangkapan layar ke jendela juga mencakup jendela pengaturan zisla.

Panah menggunakan gaya “Meruncing” secara bawaan. Pemilih gaya menampilkan “Meruncing” di kiri dan “Garis” di kanan.

Tindakan **Stash** berada antara **Pin** dan **Copy** pada toolbar tangkapan. Hasil gambar akhir, termasuk anotasi dan tangkapan gulir selesai, disimpan ke baki tanpa disalin ke papan klip. PNG dan metadata seperti aplikasi asal serta waktu tangkap disimpan lokal di SQLite dan tetap ada setelah restart. Kategori **Stashed screenshots** hanya menampilkan kartu ini.

Opsi “Simpan tangkapan layar agar bisa diedit lagi” aktif secara default. Pilih “Lanjutkan edit” pada kartu tangkapan layar di rak. “Terapkan edit” memperbarui item yang sama dan membiarkan editor tetap terbuka. Saat opsi aktif, gambar asli dan anotasi disimpan di Mac ini. Menghapus tangkapan layar juga menghapus keduanya. Penyalinan dan ekspor menggunakan PNG hasil edit. Jika opsi dinonaktifkan, tangkapan layar baru hanya disimpan sebagai PNG. Gambar asli yang sudah tersimpan tetap ada. Gunakan “Pipet warna” untuk mengambil sampel warna dan menyalin kode HEX-nya. Pulau Dinamis menampilkan “Disalin ke clipboard” setelah gambar atau warna disalin.

**Highlighter** mengikuti **Brush** untuk sorotan transparan; garis ujung dan penanda lingkaran aktif secara default dan dapat dimatikan di menunya. **Extract** mengikuti **Blur** dan mendukung pemisahan subjek/latar macOS serta seleksi bebas. Beberapa lingkaran mempertahankan gabungan area, dengan Select All dan Clear; piksel tak dipilih menjadi transparan dan ekstraksi dapat dibatalkan. Radius sudut default 0. Seret pengatur radius di atas seleksi atau gunakan **Corner radius**; lencana ukuran menampilkan `r`. Ekspor PNG bersudut transparan; reset radius 0 memulihkan piksel sudut asli.

Saat memilih tangkapan layar, arahkan penunjuk ke warna dan tekan `C` untuk menyalin nilai HEX-nya; indikator warna menampilkan pintasan ini. Setelah menyalin, “Disalin” menggantikan petunjuk sejenak, lalu petunjuk muncul kembali.

Di editor tangkapan layar atau gambar, pilih Persegi panjang atau Pena penyorot. Tekan `Control+C` untuk mengaktifkan atau menonaktifkan Pemilihan area cerdas. Arahkan penunjuk untuk melihat pratinjau teks, tautan, atau area persegi panjang yang terdeteksi di Mac ini. Klik hasil. Seret dari satu baris ke baris lain untuk mengikuti jeda baris teks. Jika tidak memilih teks, Anda tetap bisa menggambar persegi panjang secara manual. Kontrol Radius sudut sebaris dengan warna dan ketebalan garis di opsi Persegi panjang. Sudutnya siku-siku secara default. Bentuk dipertahankan saat mengekspor PNG atau menyimpan untuk diedit kembali. Setelah memilih teks dengan Pemilihan area cerdas, seret kedua gagang di awal dan akhir untuk menyesuaikan rentang; gagang akan menempel pada batas teks. Persegi panjang dan elips secara bawaan memiliki garis tepi merah dan isian transparan. Pilih garis tepi atau isian, lalu gunakan warna prasetel, palet, atau pipet. Radius sudut juga dapat diatur dengan menyeret gagang langsung pada persegi panjang yang dipilih. Elips dapat diputar dengan gagang rotasi. Saat panah dipilih, penggeser ketebalan menampilkan lebar garis saat ini dan langsung menerapkan perubahan.

Buka Blur di bar alat editor tangkapan layar, lalu pilih Penyamaran cerdas. Pemindaian langsung dimulai. Jika tidak ada kecocokan, Penyamaran cerdas tetap dipilih dan tangkapan layar tidak berubah. Filter hasil di menu Kategori di sebelah kanan. Anda dapat memindahkan atau menghapus setiap area secara terpisah. Pilih email, nomor telepon, alamat IP, alamat web, kartu pembayaran, atau kunci akses. Pilih Blur atau Mosaik dan atur kekuatannya. Pemindaian teks cepat berjalan di Mac ini dan hanya saat Anda memulainya. Pengenalan teks dapat melewatkan konten; periksa setiap tanda sebelum berbagi. Penyalinan dan ekspor menggunakan gambar yang sudah diproses. Jika tangkapan layar simpanan dapat diedit, gambar asli dan anotasi tetap tersimpan di Mac ini. Mosaik mengganti area yang ditutup dengan blok sintetis buram tanpa mengambil sampel piksel asli.

| Konteks | Tindakan | Pintasan default |
| --- | --- | --- |
| Global | Tangkapan layar | `Control+1` |
| Global | Tangkapan gulir | `Control+2` |
| Editor tangkapan | Sematkan | `Control+1` |
| Editor tangkapan | Simpan di baki | `Control+2` |
| Editor tangkapan | Persegi panjang | `Control+3` |
| Editor tangkapan | Elips | `Control+4` |
| Editor tangkapan | Kuas | `Control+5` |
| Editor tangkapan | Penyorot | `Control+6` |
| Editor tangkapan | Panah | `Control+7` |
| Editor tangkapan | Nomor | `Control+8` |
| Editor tangkapan | Teks | `Control+9` |
| Editor tangkapan | Kaburkan | `Control+0` |
| Editor tangkapan | Ekstraksi | `Control+A` |
| Editor tangkapan | Tangkapan gulir | `Control+B` |
| Editor tangkapan | Pemilihan area cerdas | `Control+C` |
| Editor tangkapan | Salin | `Enter` |
| Editor tangkapan | Simpan | `Command+S` |
| Editor tangkapan | Urungkan | `Command+Z` |
| Editor tangkapan | Ulangi | `Command+Shift+Z` |

Pengaturan menampilkan dan merekam pintasan global/editor. Salin, Simpan, Urungkan, dan Ulangi ditampilkan tetapi tidak dapat direkam ulang. Pintasan pengguna dipertahankan saat peningkatan; Pin adalah tindakan editor, bukan pintasan global terpisah, sementara menu tetap tersedia.

Default editor mengikuti toolbar: `Control+1`–`Control+9`, lalu `Control+0`, `Control+A`, `Control+B`, dan huruf berikutnya. Alokasi melewati `Q`, `M`, `N`, `W` karena salah menekan Command dapat keluar, meminimalkan, membuka, atau menutup jendela. Kombinasi pengguna tetap diizinkan.

Saat peningkatan, tata letak lama yang belum diubah, termasuk Pin/Stash sebelumnya, sekali beralih ke default di atas. Jika satu pintasan sudah disesuaikan, tata letak dipertahankan; tindakan baru dengan konflik memilih kombinasi Control kosong dalam urutan aman yang sama. Kombinasi awal juga dapat direkam ulang.


Baterai aksesori, katalog aplikasi, dan kalender diperbarui setiap 180 detik dengan jadwal berselang. Pengingat mengikuti interval pilihan, 45 menit secara bawaan, dan merespons peristiwa bangun serta penguncian.

### Gerakan dan umpan balik haptik

Klik dua kali isi item riwayat papan klip untuk menyalinnya; tanda centang muncul sesaat pada barisnya. Trackpad Force Touch juga dapat memberi umpan balik haptik ringan. Menambah atau menghapus favorit menampilkan konfirmasi singkat di bagian atas, termasuk saat favorit terakhir menghilang. Catatan Cepat memakai pilihan kaca bergerak yang sama dengan bilah samping Pengaturan. Tombol aksi datar menampilkan latar dan mengecil saat ditekan; persentase volume mixer yang tidak dibisukan memakai teks lebih kontras. Filter papan klip berada di tengah bilah judul. Dalam mode Liquid Glass, menyeretnya menampilkan pembiasan warna yang sama seperti di Pengaturan. Halaman langsung muncul saat pulau diperluas, sedangkan pergantian modul tetap memakai efek geser dan pudar. Gelombang warna lembut pada panel baterai menunjukkan arah aliran daya. Saat Kurangi Gerakan aktif, aliran tetap diam sementara nilai diperbarui, dan tombol tetap menampilkan latar tekan tanpa berubah ukuran. Jika pencarian nama tempat gagal setelah lokasi diperoleh, cuaca mempertahankan koordinat; pembatalan tetap menghentikan permintaan. Saat memuat lebih banyak riwayat, bilah gulir tampil di atas daftar tanpa menyisakan kolom kosong. Saat berganti halaman, daftar kembali ke atas. Entri yang dihapus memudar; saat Kurangi Gerakan aktif, entri langsung hilang.

## Mulai cepat

Kecuali disebutkan lain, jalankan perintah SwiftPM dan `Scripts/` di bawah dari direktori `mac/`.

### Lingkungan

- macOS 14 atau yang lebih baru untuk menjalankan aplikasi
- Gunakan Xcode 27.2 (Swift 6.4.2 dan SDK macOS 27.2) beserta Metal Toolchain di Mac dengan chip Apple agar lingkungan build dan pengujian sama dengan CI.
- Opsional: `yt-dlp` dan `ffmpeg`; konversi Office ke PDF perlu LibreOffice atau OpenOffice

Jika `xcrun --find metal` tidak menemukan kompiler, jalankan `xcodebuild -downloadComponent MetalToolchain`.

Dengan Homebrew:

```bash
brew install yt-dlp ffmpeg
brew install --cask libreoffice
```

### Menjalankan dari sumber

```bash
swift run zisla
```

Aplikasi berjalan sebagai aksesori bilah menu. Masukkan penunjuk ke area 6 px di tengah atas layar saat ini atau pilih “Show Island” dari ikon bilah menu.

Untuk menguji interval 5 detik pada build debug, jalankan `ZISLA_DEBUG_PET_ROTATION_SECONDS=5 make run` dari direktori utama repositori, aktifkan Rotasi acak dan pilih setidaknya dua peliharaan. Jalankan `make update` tanpa variabel tersebut untuk memulihkan interval yang tersimpan.

### Merekam performa aplikasi

Jalankan dari akar repositori pada macOS dengan Python 3. Mulai versi debug melalui `make run` atau buka versi resmi yang terpasang. Jika tidak ada proses yang cocok, skrip menulis `waiting` dan mengikuti peluncuran serta mulai ulang berikutnya.

```bash
python3 -B mac/Scripts/monitor-performance.py --variant debug --output ~/Desktop/zisla-debug.jsonl
python3 -B mac/Scripts/monitor-performance.py --variant release --interval 2 --samples 60 --output ~/Desktop/zisla-release.jsonl
```

Hilangkan `--variant` untuk merekam kedua versi. Hanya pemilihan berdasarkan versi yang mengikuti peluncuran ulang. `--pid 12345` merekam proses yang sedang berjalan dan datanya dapat dibaca, beserta proses turunannya. Perekaman berhenti saat proses berakhir atau PID-nya digunakan kembali. Interval bawaan satu detik; `--samples` membatasi jumlah jendela. `Ctrl+C` atau `SIGTERM` menghentikan perekaman. Folder induk dibuat, file yang sudah ada ditolak, dan log baru hanya dapat diakses pemilik (`0600`).

Kolom metadata `total_fields` mencantumkan metrik yang dirangkum dalam `totals`.

JSONL berisi metadata dan sampel bertanda waktu yang langsung ditulis, dengan data per proses dan total: penggunaan CPU (100% = satu inti), waktu CPU, siklus, instruksi, CPI interval (siklus per instruksi), memori residen/fisik/terkunci/virtual/puncak, total dan laju baca/tulis disk, penulisan logis, selisih dan laju TCP/UDP, thread/thread aktif, prioritas, kesalahan halaman/page-in, pergantian konteks, panggilan Mach/Unix, pesan IPC dan bangun. `libproc` menyediakan metrik proses dan tick CPU Mach dikonversi ke detik; `nettop` menyediakan selisih jaringan selama interval yang diatur.

Penghitung yang tidak tersedia, baris jaringan yang hilang dan total tidak lengkap bernilai `null`; kesalahan tetap disimpan. CPI bergantung pada perangkat keras dan macOS. Turunan ditemukan ulang setiap interval; layanan terpisah/XPC dan proses singkat yang berakhir di antara sampel tidak sepenuhnya teratribusi. GPU, FPS dan daya dalam watt tidak tersedia. Perekaman menambah beban. Log mencakup jalur executable, tanpa argumen atau alamat jaringan.

### Membangun `.app`

```bash
Scripts/generate-icon.sh
Scripts/build-app.sh
open "dist/zisla.app"
```

Untuk menyertakan helper `yt-dlp` resmi:

```bash
Scripts/fetch-yt-dlp.sh
Scripts/build-app.sh
```

`fetch-yt-dlp.sh` mengunduh versi mandiri resmi `yt-dlp_macos` yang ditetapkan, memverifikasi `SHA2-256SUMS` resmi, dan menguji peniruan browser secara offline sebelum memasangnya di `Tools/yt-dlp`. Versi ini menyertakan `curl_cffi` dan curl-impersonate; Homebrew memasang curl-impersonate sebagai dependensi formula yt-dlp miliknya. Zisla memeriksa peniruan sebelum mengganti Helper yang dikelolanya dan mempertahankan versi lama jika validasi gagal.

## Integrasi alat AI

### Deteksi otomatis

zisla membaca status sesi lokal publik atau stabil dari alat yang didukung, hanya mengekstrak peristiwa terstruktur dan metadata yang diperlukan untuk status tugas. Prompt dan isi jawaban tidak dibaca.

| Lingkungan | Deteksi otomatis |
| --- | --- |
| OpenAI / Anthropic | Codex CLI dan Desktop, Claude Code, serta lingkungan host-nya |
| GitHub / Google / xAI | GitHub Copilot CLI dan VS Code, Gemini CLI dan Desktop, Grok CLI |
| Alat independen dan regional | Pi, Kimi Code, Qwen Code, Qoder, ZCode Desktop dan CLI, TRAE, OpenCode, Harnext/Harness, WorkBuddy |

Menunggu persetujuan/jawaban berwarna kuning, kegagalan alat/perintah merah, eksekusi normal hijau; sumber bersamaan dikelompokkan merah, kuning, hijau. Sidecar runtime Qwen hanya dianggap aktif ketika PID hidup agar laporan tidak tersisa setelah keluar.

Aplikasi desktop chat yang tidak menyimpan peristiwa terstruktur tidak memungkinkan pemisahan andal antara terbuka menganggur dan model yang menghasilkan. Alat seperti ChatGPT sebaiknya memakai hook `zislactl` berikut; zisla tidak memalsukan aktivitas dari proses menetap.

### Protokol lokal `zislactl`

`zislactl` menulis status dan riwayat penggunaan ke SQLite:

```text
~/Library/Application Support/zisla/ai-state.sqlite
```

Riwayat bertahan setelah restart, pembaruan pengganti, dan pengosongan tugas. Hanya penghapusan manual data aplikasi menghilangkannya.

Contoh:

```bash
swift run zislactl update \
  --id build-42 \
  --provider claude \
  --title "Refactor index" \
  --progress 68 \
  --detail "17/25"

swift run zislactl usage \
  --provider claude \
  --input-tokens 12400 \
  --output-tokens 2100 \
  --model claude-opus-4-8

swift run zislactl finish --id build-42 --detail "Complete"
```

Penyedia kanonis mencakup `claude`, `codex`, `gemini`, `grok`, `gpt`, `copilot`, `kimi`, `qwen`, `coder`, `zcode`, `trae`, `opencode`, `pi`, `harness`, `doubao`; alias umum dinormalisasi otomatis. Panggil dari hook, pembungkus shell, atau skrip tugas.

Daftar AI dan keadaan terlipat menggunakan logo resmi alat untuk mengenali sumber.

Lihat [referensi integrasi CLI](Docs/cli-reference.md) untuk protokol.

Kartu status yang dikirim melalui zislactl langsung tampil di Beranda pulau, dengan tindakan cepat opsional.

Opsi “Persetujuan & Balasan Cepat AI di Island” (Pengaturan → AI) nonaktif secara default. Saat diaktifkan, baris tugas AI yang menunggu (`blocked`) menampilkan kontrol Izinkan, Tolak, dan balasan cepat yang mengantrekan respons terstruktur secara lokal untuk hook `zislactl` tanpa membaca prompt atau isi jawaban.

## Progres unduhan peramban

zisla mendengarkan progres berkas publik macOS di Downloads dan menggabungkan ekstensi sementara, atribut tambahan sumber unduhan, serta peramban yang berjalan untuk mengenali sumber. Riwayat peramban tidak dibaca dan jaringan tidak dihubungi untuk mengenali progres; tanda selesai terlihat sekitar tiga detik. Tindakan Cepat memakai sumber yang sama dan menawarkan Open Folder setelah transfer berhasil sampai ke lokasi akhir. Durasi mengikuti pengaturan Tindakan Cepat; pemberitahuan salin/transfer terbaru mengganti sebelumnya.

Ekstensi bersama .part dikaitkan dengan Firefox setelah pemeriksaan handle berkas yang dibuka untuk menulis di latar belakang. Jika proses tidak dapat diperiksa, Firefox harus berjalan. Ketika berkas sementara hilang, kartu disembunyikan setelah sekitar 0,5 detik dan informasi tetap disimpan untuk konfirmasi penyelesaian berikutnya.

## Pengunduh

Urutan pencarian executable:

1. `zisla.app/Contents/Helpers/yt-dlp`
2. `/opt/homebrew/bin/yt-dlp`
3. `/usr/local/bin/yt-dlp`
4. `~/.local/bin/yt-dlp`

URL dikirim ke `Process` sebagai nilai argv terpisah tanpa shell. Konfigurasi runtime dan plugin diabaikan, `--exec` dinonaktifkan, batas satu item diterapkan, dan berkas akhir diperiksa tetap di direktori berizin.

Tanpa `ffmpeg`:

- Video memilih trek AVC/MP4 dan M4A, lalu membungkus MP4 dengan AVFoundation; format berkas tunggal dipertahankan.
- Audio memilih M4A atau mempertahankan format asal.
- Jika yt-dlp mendapat HTTP 412, format tidak ditemukan, atau tidak tersedia lokal, Bilibili memakai API hanya-baca untuk memperoleh DASH lalu jalur pembungkus native yang sama, tanpa memasang alat tambahan.

## Catatan

Catatan Markdown pulau hanya memakai Apple Notes sebagai data. Membuat, melihat, menyunting, dan menghapus catatan yang ada didukung, bukan sekadar menambah.

- **Daftar:** Saat masuk, JXA (`osascript -l JavaScript`) membaca judul/tanggal perubahan catatan yang tidak dihapus dan mengurutkan terbaru. Kembali dari Notes memperbarui daftar; Recently Deleted disembunyikan. Pilih catatan untuk menyunting, menyegarkan, membuat, atau menghapus melalui konteks.
- **Lihat dan sunting:** AppleScript membaca `plaintext` catatan sebagai sumber Markdown ke editor. `TextEditor` native menyimpan setelah sekitar 0,8 detik tidak mengetik agar tidak memanggil AppleScript tiap tombol. Catatan baru dibuat dan dipilih di Apple Notes.
- **Pratinjau:** Parser blok merender judul, daftar biasa/bernomor/tugas, kutipan, kode berpagar, garis, tebal, miring, kode sebaris, coret, dan tautan sebagai `AttributedString`.
- **Penyimpanan:** Sumber Markdown disimpan sebagai teks biasa di `body` dengan escaping HTML dan baris kosong. `plaintext` memulihkan sumber; Apple Notes menampilkan teks biasa, tidak merender Markdown.
- **Izin:** Baca/tulis pertama meminta otorisasi otomasi Apple Notes; penolakan memberi pemberitahuan kegagalan daftar/editor.

Modul tidak menyimpan salinan lokal kedua; Apple Notes adalah backend.

## Izin dan privasi

- **Kalender:** Izin Kalender dan Pengingat diminta terpisah saat masuk; data disegarkan setelah pembuatan, penghapusan, penyelesaian.
- **Lokasi:** Cuaca meminta lokasi sekali tanpa melacak terus; lokasi lain dapat dicari, disimpan, dihapus di Pengaturan.
- **Berkas dan unduhan:** Direktori pilihan memakai security-scoped bookmark; serah terima tidak menyalin asal.
- **Papan klip:** Pemasangan baru mengaktifkan riwayat dan Tindakan Cepat (yang mengatur deteksi tautan lokal) secara terpisah. Tiap `changeCount` mengenali maksimal satu tautan lokal; parameter query tidak dicatat, API clear/declare-type/write tidak dipanggil, sehingga papan klip universal tidak diganti.
- **Tindakan Cepat:** Berjalan lokal pada `changeCount` dan transfer unduhan/AirDrop selesai. Modifier saja/tombol samping dapat memerlukan Pemantauan Masukan; gestur salin opsional juga mengirim ⌘C sintetis dan perlu Accessibility. Pengenalan tidak terhubung jaringan; buka, cari, terjemah, simpan hanya setelah klik/pemicu. Daftar blokir dan sakelar jenis mengatur pemberitahuan salin; sakelar utama juga mengatur transfer.
- **Status AI:** Deteksi membaca hanya peristiwa dan metadata lokal yang diperlukan.
- **Suara:** Mikrofon/pengenalan hanya setelah tindakan eksplisit. Rekaman, transkrip asli, dan teks hasil dikelola lokal; teks dikirim hanya ke model lokal, penyedia jarak jauh, atau profil CLI pilihan, dengan kredensial jarak jauh di basis data privat.
- **Bluetooth dan perangkat:** Daya aksesori dan perangkat seluler Apple tepercaya hanya dibaca saat tampilan baterai di Sistem terbuka.
- **Kamera dan Pemantauan Masukan:** Cermin serta pratinjau/rekaman kamera studio meminta Kamera. Kelola akses kamera LipSense di Pengaturan → Izin. Suara, statistik, pembersihan papan ketik, modifier/tombol samping memakai Pemantauan Masukan; statistik lokal dan sakelar terpisah.
- **Layar dan audio sistem:** Tangkapan, rekaman, pratinjau membaca layar dengan Screen Recording. Rekaman menyimpan sumber lokal; mikrofon/kamera hanya diminta bila aktif. Mixer memerlukan macOS 14.4+ dan System Audio Recording dengan tap Core Audio lokal.
- **Unduhan peramban:** Progres berkas publik, berkas unduhan sementara, dan informasi proses lokal dengan handle berkas yang dibuka untuk menulis diperiksa. Kueri memakai API libproc macOS di latar belakang. Riwayat peramban dan isi halaman tidak dibaca.
- **Media:** Metadata MediaRemote dan status keluaran proses Core Audio memastikan pemutaran. MediaRemote adalah framework privat, sehingga build ini tidak cocok untuk pengiriman langsung ke Mac App Store; tanpa metadata tampilkan aplikasi audio aktif. Pencarian lirik dan kredit artis lengkap mengirim judul dan artis ke LRCLIB, NetEase Cloud Music, Kuwo Music, Kugou Music, dan QQ Music sesuai kebutuhan.
- **Jaringan:** Prakiraan memakai China Weather, Open-Meteo, dan MET Norway sesuai wilayah, dengan sumber tambahan jika data belum lengkap. Peringatan resmi diambil secara terpisah dari China Weather atau WeatherKit. Kanal memperiksa negara melalui `ipinfo.io/country` sekali: `CN` Gitee lalu GitHub, negara lain sebaliknya, gagal tetap Gitee. Alternatif Bilibili memakai informasi video, URL, CDN hanya-baca; pengenalan tautan tidak menghubungi jaringan. Kuota aktif menghubungi penyedia; terjemahan, edit rekaman AI, dan pembersihan transkrip memakai model/CLI pilihan. Speech dapat memakai Apple sesuai sistem/bahasa. Pemasangan/pembaruan komponen dan CLI, IP publik, dan tindakan jaringan pilihan pengguna juga membuat permintaan.
- **Otomasi:** AppleScript/JXA membaca daftar, melihat, menyunting, membuat, menghapus Apple Notes. Memerlukan izin, tanpa jaringan, data di Apple Notes.

## Tes

```bash
swift test
```

## Dokumentasi

- [Arsitektur dan kinerja](Docs/architecture.md)
- [Referensi integrasi CLI](Docs/cli-reference.md)
- [Penandatanganan dan rilis](Docs/releasing.md)
- [Dependensi yang disertakan — Inggris](../../../../mac/Vendor/README.md)
- [Pemberitahuan pihak ketiga — Inggris](../../../../mac/Resources/ThirdPartyLicenses/README.md)

## Keterbatasan sistem

- macOS tidak memiliki API Dynamic Island publik; notch disimpulkan dari `safeAreaInsets` dan area atas tambahan, layar tanpa notch memakai simulasi overlay yang sama.
- Video DRM, jendela login, layar terkunci, sebagian layar penuh eksklusif mungkin tidak memberi data media atau mengizinkan overlay.
- Aplikasi tanpa integrasi pusat media dapat menampilkan sumber audio tetapi tidak menjamin judul/sampul/progres; video dijeda, berhenti, dan bisu sengaja disembunyikan.
- Persentase memerlukan progres macOS yang dipublikasikan peramban atau berkas sementara Downloads yang dikenal.
- Kesehatan baterai, suhu, daya langsung, aksesori bergantung perangkat, koneksi, data macOS; kolom hilang ditampilkan tidak tersedia.
- Office ke PDF memerlukan LibreOffice/OpenOffice; operasi lain lokal.
- Paket tidak dinotarisasi dan mungkin memerlukan **Open Anyway** pertama. Rilis stabil memakai sertifikat self-signed tetap agar izin bertahan; Sparkle memeriksa EdDSA tiap pembaruan sebelum ekstraksi, penggantian, dan peluncuran ulang.

## Lisensi

[PolyForm Noncommercial License 1.0.0](../../../../LICENSE.md). Nonkomersial diizinkan; penjualan atau penggunaan komersial lain tidak diizinkan.
