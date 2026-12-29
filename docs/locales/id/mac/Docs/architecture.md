# Desain arsitektur dan kinerja

[English](../../../../../mac/Docs/architecture.md) | [简体中文](../../../../../mac/Docs/architecture.zh-CN.md) | **Bahasa Indonesia** | [Bahasa lain](../../../README.md)

## Pemicu tepi atas

Keadaan tersembunyi tidak mempunyai jendela transparan. `PointerEdgeMonitor` memasang pemantau `NSEvent` global dan lokal untuk gerakan serta seretan mouse; `ScreenLayoutEngine` hanya memakai geometri untuk menentukan masuknya penunjuk ke area 6 px di tengah atas setiap layar.

Identitas tiap layar stabil melalui pasangan `NSScreenNumber` dan `CGDirectDisplayID`. Tata letak bertumpu pada `screen.frame.maxY` sehingga koordinat negatif, layar bertumpuk vertikal, dan layar eksternal tanpa notch didukung.

Saat beberapa layar terhubung, Pengaturan → Umum → Mode Layar memungkinkan Anda memilih mode Dynamic Island (posisi kamera atau kustom), mode notch, atau sembunyikan untuk setiap layar. Dengan satu layar, pengaturan ini disembunyikan dan tampilan global digunakan; menghubungkan kembali memulihkan konfigurasi tersimpan setiap layar. Memperluas island, tindakan cepat, perekaman, dan pesan sementara hanya mengganti island pada layarnya sendiri. Pilih layar yang menampilkan notifikasi aktivitas secara terpisah. Pilih hitam, kaca buram, atau Liquid Glass secara terpisah untuk island yang diciutkan pada setiap layar yang menampilkannya. Layar tanpa pilihan material tersendiri memakai material global.

Di Pengaturan → Notifikasi dan Kesehatan, aktifkan “Tampilkan island saat tidak aktif” agar island dengan material tampilan ciut yang dipilih muncul saat tidak ada aktivitas dalam mode takik atau di posisi kamera. Nonaktifkan opsi ini untuk menyembunyikannya saat tidak aktif. Island di posisi khusus tetap terlihat. Jika tata letak layar berbeda, pengaturan mencantumkan layar tempat opsi ini berlaku.

“Pulau mengambang saat diciutkan” nonaktif secara default. Pada notch atau posisi kamera, pemberitahuan sementara, kuota, dan progres unduhan muncul di kapsul samping. Setiap sisi memuat paling banyak satu kapsul. Bisukan mikrofon ditampilkan sebagai pemberitahuan sementara sesuai prioritas pengingat sementara dan ditarik otomatis setelah durasi umpan balik yang sudah ada berakhir. Tidak ada ikon permanen untuk perangkat yang dibisukan. Semua kapsul memiliki tinggi yang sama dengan kapsul bisu. Tugas AI yang berlangsung lama dan media tetap di pulau utama. Kedua gaya kuota menampilkan ikon penyedia di tengah cincin. Gaya ringkas hanya menampilkan cincin dan ikon; gaya terperinci juga menampilkan angka. Lebar kapsul terperinci menyesuaikan isinya. Peliharaan bergeser ke luar pada sisinya sendiri. Dalam animasi bergaya iPhone, kapsul menjauh dari pulau utama dan meregangkan penghubung yang lebih tebal di sisi pulau utama dan meruncing ke arah kapsul, tercermin di kedua sisi, hingga menyempit dan putus. Saat diam, kapsul terpisah sepenuhnya. Saat menghilang, gerakannya berbalik dan kapsul menyatu kembali dengan pulau utama. Kapsul tetap terlihat dalam tangkapan layar. Semua pulau mengambang dan penghubung sementara mengikuti material saat diciutkan yang dipilih — hitam, kaca buram, atau Liquid Glass — termasuk pilihan setiap layar.

Pada build debug, `ZISLA_DEBUG_COLLAPSED_BUBBLES=1 make run` menyisipkan aktivitas AI, kuota, dan unduhan simulasi. Gunakan `ZISLA_DEBUG_COLLAPSED_BUBBLES=detailed make update` untuk angka kuota terperinci. `make run` dan `make update` meneruskan variabel lingkungan ini hanya ke build debug. Gunakan `ZISLA_DEBUG_COLLAPSED_BUBBLES_LOOP=1 make update` untuk mengulang jalur masuk dan keluar yang sama dengan jeda di antara tahap. Gabungkan dengan `ZISLA_DEBUG_COLLAPSED_BUBBLES=detailed` untuk menampilkan angka kuota. Animasi ini tidak mengubah pengaturan Kurangi Gerakan di macOS.

Jalankan `ZISLA_DEBUG_DOWNLOAD_PROGRESS=1 make update` untuk menyimulasikan unduhan dalam mode takik atau di posisi kamera. Garis progres bergerak dari kiri searah jarum jam mengelilingi kapsul dalam 4 detik. Garis tetap penuh selama 1 detik, lalu siklus berulang. Jalankan `make update` untuk mengakhiri pratinjau.

Jalankan `ZISLA_DEBUG_GLIDE_CURSOR=1 make update` untuk menahan kursor eksekusi Glider di tengah layar utama saat diam pada build debug (pelacakan kursor normal tetap berjalan selama tugas berlangsung). Jalankan `make update` untuk mengakhiri pratinjau.

## Jendela

Koneksi headphone baru menggantikan pemberitahuan koneksi yang masih menunggu. Pemberitahuan yang sama tidak menempati kedua kapsul samping.

Pulau utama mempertahankan satu `.borderless + .nonactivatingPanel`:

- Memakai level `.statusBar` tanpa menutupi layar terkunci atau menu sistem.
- `.canJoinAllSpaces + .fullScreenAuxiliary` mendukung Spaces dan aplikasi layar penuh biasa.
- Pembukaan hover tidak memanggil `NSApp.activate` sehingga fokus aplikasi saat ini tetap.
- Keadaan tersembunyi memakai `orderOut` sehingga jendela transparan tidak mengambil area bilah menu.

Panel notifikasi kiri/kanan dibuat sesuai kebutuhan dan disembunyikan begitu antreannya kosong.

Kartu memakai panel yang tidak mengaktifkan app. Secara bawaan, kartu berada di atas ikon desktop dan di bawah jendela biasa. Zisla menyimpan sematan di desktop-pins dalam folder data app. Rak, catatan, dan kalender merujuk ke item asli. Kartu clipboard menyimpan salinan lokal.

Palet Perintah memakai panel terpisah yang tidak mengaktifkan aplikasi. Panel menerima fokus papan ketik saat dibuka oleh pengguna. Saat integrasi aktif, UUID pintasan yang dipilih dikirim sebagai argumen terpisah ke `/usr/bin/shortcuts`. Zisla menangkap palet dalam gambar layar dan menutup panel sebelum menampilkan antarmuka pemilihan area tangkapan layar.

## Transfer Jaringan Lokal

Baki membuka listener HTTP saat pengguna mulai berbagi. Listener terikat ke alamat IPv4 Wi-Fi atau Ethernet dan memeriksa subnet penerima. URL acak mengizinkan pengunduhan berulang hingga kedaluwarsa. Setiap unduhan menutup koneksinya sendiri. Listener dan deskriptor berkas dilepas saat tautan kedaluwarsa, berbagi dibatalkan, listener atau pembacaan berkas gagal, atau aplikasi ditutup. Entri ZIP sementara dihapus dari direktori setelah berkas dibuka.

## Status dan konkurensi

Centang “Internasional” dan “Tiongkok” secara terpisah pada baris Qoder yang sama. Judul, kolom input, dan tombol untuk setiap kredensial situs tetap dalam satu baris. Saat Anda menggulir, baris yang diperluas sedikit mengecil di tepi atas dan membesar di tepi bawah. “Kurangi Gerakan” menonaktifkan efek ini.

- AppKit, status SwiftUI, dan kontrol jendela tetap pada `MainActor`.
- Pembersihan mengecualikan item terlindung dari penghapusan, berkas komunikasi seperti soket, dan direktori tidak dapat diakses milik akun lain. Akses Disk Penuh tidak menghapus batasan ini. Direktori terlindung tidak dikosongkan secara rekursif; kegagalan akses nyata tetap terlihat.
- Saat keluar, statistik pengetikan dan aktivitas ringkasan harian disimpan tanpa menunggu penghentian perangkat keras mixer aplikasi yang macet. Menonaktifkan mixer saat zisla tetap terbuka masih memulihkan pemutaran sebelum operasi selesai.
- Pemantauan latar belakang membuka sensor tutup dan membuat lapisan animasi hanya saat animasi tutup aktif; menonaktifkannya atau menangguhkan sesi menghentikan polling. Deteksi media dan pencampuran aplikasi berbagi satu pemantau pemutaran. Proses audio tidak aktif melewati kueri PID mikrofon.
- Pembersihan mencatat item yang dipastikan tidak ada tanpa menambah jumlah item dipindahkan atau byte dibebaskan. Pemindahan ke Sampah yang terinterupsi dicoba ulang sekali setelah identitas berkas asli dan kelayakan pembersihan diperiksa kembali. Kegagalan izin tetap dilaporkan sebagai kegagalan.
- LaunchAgent debug dimulai dengan `make run` atau `make update`, memulai ulang setelah keluar tidak normal, dan tetap berhenti setelah keluar berhasil. `make stop` tetap menghapus sumber daya terkelola.
- `CodexSessionActivityDetector` memeriksa setiap proses leluhur bersama satu kali per pemindaian. Hasil tidak dibawa ke pemindaian berikutnya agar perubahan proses diperiksa kembali.
- Setelah akses berkas gagal, pembersihan memeriksa status Akses Disk Penuh saat ini. Asisten izin hanya dibuka jika akses ditolak atau belum pernah diminta; izin yang sudah diberikan dan status tidak diketahui mempertahankan kesalahan tanpa permintaan baru.
- `AIStateMonitor` melepaskan objek Foundation sementara setelah setiap proses detektor aktivitas, termasuk saat gagal. Hasil deteksi dan jalur yang dipantau tetap tersedia setelah pelepasan.
- Unduhan, cuaca, dan permintaan GitHub memakai actor.
- `VideoDownloadFaviconStore` berbagi permintaan yang sedang berjalan untuk setiap host yang dinormalisasi. Membatalkan satu penunggu tidak membatalkan permintaan bersama; catatannya dihapus saat selesai, sementara cache dan urutan alternatif tetap sama.
- `FocusModeStatusStore.Reader` memakai ulang JSON yang telah diurai selama identitas, ukuran, serta waktu perubahan isi dan status berkas tetap sama. Setiap polling tetap menilai kedaluwarsa berdasarkan waktu saat ini. Selama pemeriksaan berkala, status ketersediaan hanya dipublikasikan saat berubah, sehingga pemeriksaan tanpa perubahan tidak memicu pembaruan tampilan aplikasi.
- Status AI dari hook dipantau lewat peristiwa sistem berkas direktori. Tiap sumber sesi membandingkan mtime dan ukuran berkas sesi/aktivitas lokal terbaru, lalu menggunakan ulang cache parser jika tidak berubah.
- Deteksi otomatis hanya membaca peristiwa terstruktur, penanda status tetap, dan metadata yang perlu untuk status tugas. Isi prompt/jawaban tidak dibaca; kegagalan parser satu penyedia tidak memblokir lainnya.
- Saat Zed dan Delta dipantau bersamaan, anggaran bersama hanya diperiksa sekali setiap kali data diperbarui. Kuota Gemini dan Claude/GPT Antigravity memiliki jendela reset dan peringatan sendiri. Kuota percakapan biasa Gemini App memakai Cookie web tersimpan dari akun Google yang dipilih; Gemini CLI mempertahankan OAuth lokal. Kuota yang tidak tersedia tidak diperkirakan. “Peringatan kuota rendah” bersifat sementara dan hilang otomatis. Agar kuota tetap terlihat, aktifkan “Informasi kuota yang selalu tampil” di Pengaturan → AI. Opsi ini tersedia untuk pulau di posisi khusus, serta Mode takik atau Posisi kamera dengan “Pulau mengambang saat diciutkan” diaktifkan. Tampilan kuota tetap aktif setelah tugas AI selesai. Sakelar kuota tetap dapat diatur tanpa kredensial. Status penyedia menjelaskan apakah pengguna perlu masuk atau memakai akun tertaut untuk penagihan. Instal aplikasi atau CLI sebelum mengaktifkan pemantauan. Simpan Cookie situs sebelum mengaktifkan kuota terkait. Pemantauan dan tampilan Gemini serta Claude/GPT di Antigravity tetap terpisah. Untuk Gemini App, simpan Cookie dari gemini.google.com/usage untuk akun Google mana pun yang ingin dipantau; Gemini CLI tetap independen. Delta dan Zed berbagi anggaran untuk model yang dihosting. Di bagian “Zed / Delta”, simpan Cookie dari dashboard.zed.dev untuk akun yang Anda gunakan di Delta. Cookie baru menggantikan Cookie sebelumnya dan menentukan akun yang dipantau untuk Zed dan Delta. Saat pemantauan kuota dimatikan, Pengaturan tetap menampilkan status masuk yang terdeteksi. GPT dan Codex memakai proksi di Pengaturan → Jaringan saat diaktifkan. Cursor tampil sebagai Grok Build dan tetap memakai pengaturan yang ada. Instal atau perbarui Antigravity CLI (agy) secara terpisah dari Gemini CLI. Periksa kuota agy di Antigravity. Copilot CLI dan Qoder dapat menggunakan sesi masuk lokal. Klik ikon kunci untuk mengizinkan akses ke akun atau wilayah yang dipilih. Atur pergantian mode daya otomatis di Pengaturan → Status sistem dan pembersihan → Mode daya.
- Penundaan lipat memakai `Task` yang dapat dibatalkan dan token generasi sehingga tugas lama tidak menyembunyikan pulau yang dibuka kembali.
- Keadaan tersembunyi tidak memiliki `TimelineView`, timer 60 Hz, atau pengiriman animasi terus-menerus.
- Pencocokan konten tersimpan pada Tindakan Cepat (`ClipboardAssistantSavedContentMatcher`) berjalan secara tunda hanya ketika tidak ada detektor lebih spesifik yang cocok, memeriksa Catatan Cepat dan riwayat papan klip berbasis SQLite sesuai prioritas sambil mengecualikan kecocokan diri persis, memverifikasi izin Automasi yang sudah ada sebelum membaca Apple Notes secara senyap agar tidak memunculkan dialog atau membuka Notes, dan mencegah pemicuan ulang melalui `changeCount` pasteboard saat menyalin hasil.

## Deteksi media

MediaRemote memberi judul, sampul, progres, dan kontrol. Properti objek proses Core Audio 14.4+ memastikan aliran output aktif dan menyediakan aplikasi sumber alternatif ketika metadata hilang. Daftar proses dan status output memakai listener properti serta verifikasi periodik terbatas. Konten audio tidak pernah ditangkap; izin Screen Recording maupun Accessibility tidak diminta. Sumber dijeda, berhenti, atau bisu tidak dipertahankan di area media. Listener Core Audio untuk daftar proses dan output didaftarkan dan dihapus secara berurutan di luar thread utama, sementara hasil sesi yang sudah usang diabaikan.

## Perekaman dan mixing aplikasi

Perekaman layar dan mixer volume terpisah dari deteksi metadata. Rekaman meminta Screen Recording serta izin mikrofon/kamera yang aktif, menyimpan media pilihan lokal, dan mengelola proyek di folder rekaman terpilih. Mixer menggunakan tap Core Audio pada macOS 14.4+ dan memerlukan System Audio Recording.

Teleprompter perekaman menyimpan naskah terpisah di Mac. Filter ScreenCaptureKit hanya menyertakan ID jendela panel jika pengguna mengizinkannya untuk rekaman ini. Perekaman jendela hanya mencakup jendela yang dipilih.

Ekspor GIF satu dan banyak trek memakai `RecordingExportFrameProviding` untuk membaca dan menyusun bingkai. `RecordingExportGIFWriter` berbagi perulangan bingkai, pelaporan progres, dan finalisasi; aturan keluaran dan penyimpanan tetap sama. Kompresi GIF menggunakan tabel pencarian tetap sebesar 32 KiB untuk kode yang dibatasi hingga 12 bit, sambil mempertahankan palet, waktu, dan pemeriksaan pembatalan yang ada.

Ekspor MP4 tetap selesai saat audio berakhir sebelum video, dengan mempertahankan seluruh durasi hasil edit dan bagian hening.

Mengganti HUD volume dan kecerahan memerlukan Pemantauan Input dan Aksesibilitas. Indikator papan ketik memerlukan Pemantauan Input. Mixer per aplikasi menggunakan Perekaman Audio Sistem. Lihat status izin dan buka Pengaturan Sistem melalui Pengaturan → Izin. Peringatan penggunaan kamera dan mikrofon muncul saat pulau diciutkan. Peringatan hanya membaca status aktivitas. Ikon mikrofon merah bergaris menegaskan bahwa perangkat input default dibisukan. Dengan mixer terbuka dan kontrol bisukan mikrofon aktif, izin mikrofon yang sudah diberikan memungkinkan pengukur volume horizontal yang menyala mengikuti kerasnya suara dengan tanda yang belum tercapai tetap abu-abu. Pengambilan berhenti saat halaman ditutup, kontrol dinonaktifkan, mikrofon dibisukan, layar dikunci, atau izin dicabut. Audio tidak disimpan. Pengukur mengisi lebar baris yang tersedia dengan garis-garis sempit. Gunakan ikon mikrofon untuk membisukan atau menyalakan kembali mikrofon. Peringatan penggunaan mikrofon menampilkan ikon putih di kiri dan hanya “Digunakan” di kanan, tanpa tombol tutup. Gangguan singkat pada status aktivitas tidak mengulang peringatan. Saat island terbuka, konfirmasi bisukan atau aktifkan mikrofon muncul di dalamnya. Indikator mikrofon menunjukkan status masukan: mati saat dibisukan dan aktif saat suara diaktifkan kembali.

Saat aplikasi lain menggunakan mikrofon yang dibisukan, pulau menampilkan status bisu mikrofon sesaat.

## Material

Di Pengaturan → Umum → Gaya Dynamic Island, “Tampilan Dynamic Island” menawarkan “Menyerupai benda nyata” atau “Datar” (bawaan); pilihan menyerupai benda nyata menghadirkan pengatur waktu mekanis dengan drum logam berskala dan penunjuk tetap, yang diatur dengan menyeret atau menggulir, sambil menjaga bentuk tombol tetap bersih dengan bayangan kaca halus, aksen cahaya saat diarahkan atau aktif, serta efek cekung saat ditekan; sorotan tetap lembut. Drum tidak dapat mengubah durasi saat pengatur waktu berjalan atau dijeda. “Bersihkan Layar” menyebarkan warna hitam dari titik klik hingga seluruh layar (langsung hitam saat Kurangi Gerakan aktif); “Tetap Nyala” bergaya benda nyata mempertahankan matahari dan teks di kiri serta aliran cahaya keemasan lembut di kanan, mengalir halus hanya saat aktif, dan diam saat Kurangi Gerakan aktif. Dalam Kotak Alat bergaya skeuomorfik, ikon pembersihan layar, pembersihan keyboard, pembersihan berkas, dan Sampah berwarna putih murni saat diam. Bagian dalam ikon layar, keyboard, dan Sampah tetap transparan sampai diarahkan, diaktifkan, atau dianimasikan.

macOS 26 memakai SwiftUI `glassEffect` satu lapis; macOS 14/15 memakai `NSVisualEffectView` satu lapis. Reduce Transparency mengubah latar menjadi buram. Pulau tidak menumpuk beberapa lapisan blur/material.

Island yang diperluas dan permukaan kaca bersama (seperti Palet Perintah dan Tindakan Cepat) mengikuti Pengaturan → Umum → Tampilan di mode Liquid Glass maupun Kaca Buram: mode Terang bergradasi ke bagian bawah putih lembut yang tembus cahaya, sedangkan mode Gelap bergradasi ke abu-abu asap (dengan gradasi buram yang setara saat Kurangi Transparansi aktif).

Klik dua kali isi item riwayat papan klip untuk menyalinnya; tanda centang muncul sesaat pada barisnya. Trackpad Force Touch juga dapat memberi umpan balik haptik ringan. Menambah atau menghapus favorit menampilkan konfirmasi singkat di bagian atas, termasuk saat favorit terakhir menghilang. Catatan Cepat memakai pilihan kaca bergerak yang sama dengan bilah samping Pengaturan. Tombol aksi datar menampilkan latar dan mengecil saat ditekan; persentase volume mixer yang tidak dibisukan memakai teks lebih kontras. Filter papan klip berada di tengah bilah judul. Dalam mode Liquid Glass, menyeretnya menampilkan pembiasan warna yang sama seperti di Pengaturan. Halaman langsung muncul saat pulau diperluas, sedangkan pergantian modul tetap memakai efek geser dan pudar. Gelombang warna lembut pada panel baterai menunjukkan arah aliran daya. Saat Kurangi Gerakan aktif, aliran tetap diam sementara nilai diperbarui, dan tombol tetap menampilkan latar tekan tanpa berubah ukuran. Jika pencarian nama tempat gagal setelah lokasi diperoleh, cuaca mempertahankan koordinat; pembatalan tetap menghentikan permintaan. Saat memuat lebih banyak riwayat, bilah gulir tampil di atas daftar tanpa menyisakan kolom kosong. Saat berganti halaman, daftar kembali ke atas. Entri yang dihapus memudar; saat Kurangi Gerakan aktif, entri langsung hilang.

## Batas keamanan unduhan

Swift memulai `yt-dlp` dengan `Process.executableURL` dan larik argumen; URL selalu merupakan nilai argv terpisah setelah `--`. Konfigurasi runtime, plugin, dan exec dinonaktifkan; pipa keluaran dikuras bersamaan, progres diuraikan dengan penanda JSON.

Tugas berhasil hanya jika kode keluar 0, jalur output ada, dan jalur yang diresolusikan tetap di direktori berizin. Tiap tugas hanya membersihkan direktori sementara UUID-nya sendiri.

## Pemeriksaan dan unduhan pembaruan

Kanal terpilih mencari negara koneksi publik sekali per peluncuran. Sparkle mengambil appcast bertanda tangan bagi build terpasang, mengunduh ZIP melalui HTTPS, memeriksa tanda tangan EdDSA arsip/feed sebelum ekstraksi, mengganti aplikasi, dan membuka kembali. `CN` mulai Gitee (`update-release` untuk Release, `preview` untuk Preview) lalu mencoba feed GitHub yang sama sekali; negara lain mulai GitHub lalu Gitee sekali. Kegagalan pencarian mempertahankan Gitee pertama; setiap feed menunjuk ZIP bertanda tangan pada host-nya sendiri. Rilis menerbitkan appcast per arsitektur di samping `appcast.xml` bersama. Pemasangan satu arsitektur meminta slice-nya sendiri (x86_64 terjemahan meminta `arm64`) sehingga tidak diganti universal. Pemasangan universal menghitung slice dalam executable sendiri dan tetap memakai `appcast.xml`, juga melayani versi sebelum pembaruan per arsitektur. Perubahan pengaturan memengaruhi pemeriksaan otomatis/manual dan mereset siklus Sparkle berikutnya. Kunci publik tertanam tidak mengandung informasi akun; kunci privat tetap di macOS Keychain pengelola rilis atau berkas privat lain yang diamankan.
