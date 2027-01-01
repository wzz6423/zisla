import { createCatalog } from './createCatalog';

export const id = createCatalog({
  meta: {
    documentTitle: 'zisla · Ruang kerja dinamis',
    description:
      'zisla adalah ruang kerja macOS native untuk tugas AI, ringkasan harian dan edit rekaman, dengan hewan kustom, tangkapan layar dan izin di satu tempat.',
    ogTitle: 'zisla · Letakkan apa yang terjadi di tempat yang dapat Anda lihat',
    ogDescription:
      'Lihat tugas AI dan kegiatan harian, rekam dan edit di Mac, impor hewan sendiri dan kelola izin di satu tempat.',
  },
  tagline: 'Ruang kerja dinamis native untuk macOS',
  header: {
    navAriaLabel: 'Navigasi utama',
    brandHomeAriaLabel: 'Beranda zisla',
    menuOpenLabel: 'Buka menu navigasi',
    menuCloseLabel: 'Tutup navigasi',
    menuButtonTitle: 'Buka navigasi',
    navItems: {
      help: "Bantuan",
      showcase: 'Fitur',
      ai: 'Alur kerja AI',
      download: 'Unduh',
      changelog: 'Catatan perubahan',
      faq: 'Pertanyaan umum',
      developers: 'Pengembang',
    },
    downloadCta: 'Unduh',
    downloadCtaAriaLabel: 'Buka bagian unduhan',
    languageLabel: 'Bahasa antarmuka',
    themeLabel: 'Tampilan',
    themeModes: { auto: 'Otomatis (sistem)', light: 'Mode terang', dark: 'Mode gelap' },
  },
  hero: {
    eyebrow: 'RUANG KERJA MACOS NATIVE',
    title: 'zisla<br><em>Letakkan yang terjadi<br>tepat di tempat yang dapat Anda lihat.</em>',
    lede:
      'Kumpulkan tugas AI, media, berkas, dan agenda di bagian atas layar. Setelah menyalin sesuatu, bilah tindakan cepat terpisah menampilkan pratinjau dan menyarankan langkah berikutnya. Muncul saat dibutuhkan lalu menyingkir setelah selesai.',
    downloadCta: 'Unduh',
    downloadCtaAriaLabel: 'Unduh',
    sourceCta: 'Lihat kode sumber',
    sourceCtaAriaLabel: 'Lihat kode sumber zisla di GitHub',
    hints: [
      'Gerakkan penunjuk ke bagian atas layar untuk membuka, tanpa klik',
      'Setelah menyalin, tekan Command+N untuk langkah cerdas berikutnya',
      'Menutup sendiri tanpa mengganggu pekerjaan',
    ],
  },
  proof: {
    ariaLabel: 'Ringkasan produk',
    items: {
      modules: { title: '{count} modul di bagian atas', desc: 'Aktifkan alur kerja yang Anda perlukan' },
      os: { title: 'macOS 14+', desc: 'Pengalaman desktop native' },
      displays: { title: 'Banyak layar', desc: 'Bekerja pada layar ber-notch dan eksternal' },
      local: { title: 'Lokal terlebih dahulu', desc: 'Status AI tidak pernah membaca percakapan' },
    },
  },
  showcase: {
    eyebrow: 'SATU TITIK MASUK / ALUR KERJA HARIAN',
    title: 'Alur kerja harian, <span>di bagian atas layar.</span>',
    lede:
      'Dari tugas AI hingga clipboard, agenda, dan status sistem, zisla mengumpulkan alur kerja desktop yang tersebar di satu titik masuk.',
    ariaLabel: 'Katalog fitur zisla',
    summaryMono: '{modules} MODUL / {groups} ALUR KERJA',
    summaryLede: "Fitur ini mengikuti kode sumber saat ini, termasuk implementasi yang belum dirilis. Lihat catatan versi yang terpasang untuk mengetahui ketersediaannya.",
    summaryNote: '{modules} modul di bagian atas dan {features} kemampuan mandiri, dari pratinjau jendela dan tangkapan layar hingga pengelolaan AI dan aplikasi rekomendasi.',
    groupNames: {
      island: 'Alur kerja atas layar',
      ai: 'Alur kerja AI',
      daily: 'Informasi harian',
      tools: 'Utilitas',
    },
    groupCount: '{count} modul',
    pointsAriaLabel: 'Sorotan {name}',
    modules: {
      dashboard: { name: 'Beranda', caption: 'Kartu dinamis hanya muncul saat sesi fokus, tugas AI, unduhan, atau kartu status terkirim sedang aktif; saat tidak ada aktivitas, tidak ada ruang yang terpakai. Halaman utama mengelompokkan tugas AI yang berjalan menurut aplikasi dan langsung menampilkan kartu status yang dikirim lewat zislactl card-update beserta tindakan cepat opsional.', points: ['Muncul sesuai kebutuhan', 'Progres langsung', 'Tata letak menyesuaikan'] },
      shelf: { name: 'Rak', caption: "Simpan berkas di rak untuk mencari, memilih, dan berbagi. Buat ZIP atau PDF, ubah ukuran atau format gambar, lalu kirim media ke catatan atau studio. Klik kanan item di rak untuk menyematkannya ke desktop. Opsi “Simpan tangkapan layar agar bisa diedit lagi” aktif secara default. Pilih “Lanjutkan edit” pada kartu tangkapan layar di rak. Prasetel Jatuhkan menyalin atau memindahkan berkas, membuat ZIP, memindahkan berkas asli ke Tempat Sampah, mengubah ukuran atau format gambar, mengonversi audio, dan membuka Transfer Jaringan Lokal. Bagikan berkas pilihan lewat Transfer Jaringan Lokal dengan kode QR atau tautan yang dapat digunakan kembali selama 1–60 menit. Kedua perangkat harus tetap berada di jaringan lokal yang sama untuk mengunduh.", points: ['Pencarian, massal, dan Prasetel Jatuhkan', 'Gambar ke PDF dan Catatan cepat', 'Edit video di studio'] },
      clipboard: { name: 'Clipboard', caption: "Cari riwayat lokal dan teks dalam gambar. Filter menurut jenis atau aplikasi, simpan favorit, dan kirim entri ke Catatan Cepat. Aktifkan Tempel Berurutan untuk mengumpulkan teks, gambar, dan berkas sesuai urutan salin lalu menempelkannya satu per satu melalui pintasan khusus atau bar menu.", points: ["Riwayat di dalam pulau", "Filter berdasarkan jenis", "Antrean Tempel Berurutan"] },
      aiMonitor: { name: 'Monitor AI', caption: 'Menggabungkan tugas dan status dari CLI AI, aplikasi desktop, dan IDE. Angka pemakaian yang andal menghasilkan tren token dan peta aktivitas; pilih tanggal untuk melihat token masukan, keluaran, dan total menurut penyedia serta model. Lihat riwayat, ekspor seluruhnya sebagai .xlsx, atau hapus di Pengaturan. Menampilkan sisa kuota akun yang sebenarnya, waktu reset, dan peringatan kuota rendah, termasuk periode 5h/7d serta anggaran Grok Build dalam dolar jika tersedia. Tidak membaca teks prompt atau balasan. Tata letak ringkas juga menampilkan sisa kuota dalam bentuk cincin. Pilih wilayah akun secara terpisah; catatan penggunaan harian dan warna sisa kuota tetap konsisten di semua tata letak. Kuota Gemini dan Claude/GPT Antigravity memiliki pemantauan, tampilan, dan peringatan terpisah. Kuota percakapan Gemini App memakai Cookie web dari akun Google yang dipilih; Gemini CLI tetap terpisah. Riwayat token mencakup penggunaan yang tersimpan dalam basis data percakapan lokal Antigravity. Kuota bulanan pihak ketiga Google AI Ultra dipantau terpisah per agen sebagai OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini, dan fx · Gemini; Amp · Gemini ditandai belum didukung secara lokal.', points: ['Tugas dari berbagai alat AI', 'Riwayat model dan ekspor .xlsx', 'Kuota akun dan waktu reset'] },
      keyboardSound: { name: 'Suara keyboard', caption: 'Memutar 20 suara keyboard mekanis bawaan untuk penekanan tombol global, dengan volume dan variasi nada yang dapat diatur. Aktifkan statistik mengetik lokal untuk melihat ringkasan, tren, riwayat, lini masa aplikasi, dan peta tombol F1-F12. Total suara, durasi dikte, kecepatan dan waktu yang dihemat juga ada di dasbor keyboard. Konfigurasi baru mengaktifkan suara dan statistik, yang bisa dimatikan terpisah.', points: ['20 suara bawaan', 'Suara lepas dan variasi nada', 'Statistik bisa diubah terpisah'] },
      download: { name: 'Pengunduh', caption: "Tempel tautan atau biarkan zisla mengenali tautan dari clipboard setelah diaktifkan. Pilih video atau audio dan unduh ke folder default atau folder pilihan. Tautan yang didukung menampilkan sumber, progres dalam persentase, dan animasi riak air saat selesai. Pilih folder unduhan di Pengaturan → Lokasi Penyimpanan, terpisah dari tangkapan layar dan rekaman. Tautan Bilibili mengunduh bagian yang dipilih. Kelola komponen di Pengaturan → Komponen yang diperlukan, dengan pilihan pembaruan harian untuk komponen yang sudah terpasang. Komponen resmi yt-dlp menyertakan peniruan browser. Zisla memeriksanya secara offline sebelum pemasangan atau penggantian; curl-impersonate tidak perlu dipasang terpisah. Proksi opsional mendukung unduhan media, permintaan CLI AI, dan alat terkelola.", points: ['Mode video / audio', 'Folder default atau khusus', 'Sumber dan progres langsung'] },
      agenda: { name: 'Agenda dan cuaca', caption: 'Menampilkan cuaca lokasi Anda dan hingga enam tempat pilihan. Lihat, tambah, atau hapus acara serta pengingat, lalu tandai pengingat sebagai selesai. Acara dengan tautan rapat menampilkan hitung mundur 10 menit sebelum mulai dan dapat diikuti dengan satu klik. Buat catatan rapat atau tautkan dan lepaskan catatan kontekstual yang sudah ada. Waktu pembaruan daftar cuaca muncul di bagian atas, di sebelah kiri tombol muat ulang. Jika data cuaca belum lengkap, sumber lain melengkapi hasil terlengkap; data yang tersedia tetap digunakan saat sisanya tidak dapat diambil.', points: ['Cuaca dan kalender', 'Hitung mundur 10 menit', 'Ikuti rapat dan tautkan catatan'] },
      mail: { name: 'Mail', caption: 'Membaca akun yang diaktifkan di Mail. Lihat kotak masuk, tandai satu pesan atau semua pesan yang ditampilkan dalam daftar sebagai dibaca, balas, tulis, dan pindahkan pesan ke Sampah dari pulau. Pilih lampiran saat menulis; panduan yang jelas ditampilkan jika izin belum ada. Kotak masuk dimuat ulang di latar belakang setiap 5 menit. Daftar surat hanya bergulir secara vertikal; pengirim, subjek, dan pratinjau panjang dipotong di akhir baris. Saat daftar dapat digulir, bilah gulir tetap terlihat tanpa mengubah lebar baris. Jika pesan yang dipilih masih ada dalam daftar, pesan itu akan ditampilkan lagi saat pulau dibuka kembali.', points: ['Akun Mail', 'Balas dan tulis di dalam pulau', 'Panduan izin transparan'] },
      quickNotes: { name: 'Catatan cepat', caption: 'Menggunakan aplikasi Catatan sistem untuk melihat, mengedit, membuat, dan menghapus catatan dengan pratinjau Markdown langsung, serta melompat langsung ke sembilan catatan pertama dengan Command+1 hingga 9. Draf ditulis kembali secara otomatis. Pratinjau lampiran tulisan tangan dan edit teks sebelum atau sesudahnya sambil mempertahankan aslinya. Gunakan Command dan tombol panah untuk berpindah antarcatatan. Teks yang ditempel mengikuti tipografi asli teks utama.', points: ['Data berada di Catatan', 'Editor Markdown', 'Draf tersimpan otomatis'] },
      volumeMixer: {
        name: 'Mixer volume per aplikasi',
        caption: 'Atur volume dan bisukan secara terpisah untuk aplikasi yang memutar audio. Memerlukan macOS 14.4 atau lebih baru dan izin perekaman audio sistem. Pengaturan volume diingat per aplikasi, dan sumber audio lama hilang saat pemutaran berhenti. Atur volume keluaran dan kecerahan dari kontrol berdampingan di mixer pulau, atau bisukan mikrofon default. Peringatan penggunaan kamera dan mikrofon muncul saat pulau diciutkan. Saat aplikasi lain menggunakan mikrofon yang dibisukan, pulau menampilkan status bisu mikrofon sesaat. Setiap aplikasi menampilkan ikon, nama, penggeser volume, dan tombol bisukan dalam satu baris. Layar eksternal menampilkan volume di kiri dan kecerahan di kanan pada baris yang sama. Cursor awalnya mengimpor penggunaan hingga 168 hari, lalu membaca perubahan secara inkremental dengan tumpang tindih 24 jam.',
        points: ['Volume per aplikasi', 'Bisukan terpisah', 'macOS 14.4+'],
      },
      toolbox: { name: 'Utilitas', caption: 'Pengatur waktu fokus, layar tetap menyala, pembersihan layar dan keyboard yang memblokir tombol termasuk F1-F12, teleprompter, cermin, dan Sampah dalam satu halaman. Jeda, lanjutkan, atau reset Pomodoro dan lihat progresnya dalam tata letak ringkas horizontal maupun vertikal. Mulai pembersihan berkas yang tidak diperlukan dari utilitas dengan pengaturan pembersihan sistem, lalu pantau progres dan hasilnya di island. Nama pengatur waktu hanya berlaku untuk sesi saat ini dan kembali ke nama bawaan saat sesi berakhir atau dibatalkan. Saat island diciutkan, ikon matahari berarti layar tetap menyala, sedangkan ikon laptop berarti Mac tidak akan tertidur saat tidak digunakan. Jalankan beberapa hitung mundur bernama bersama Pomodoro. Jeda, lanjutkan, atau batalkan setiap timer. Takik menampilkan timer yang berakhir paling awal, sedangkan pulau mengambang menampilkan hingga dua baris. Menyalakan Tetap Nyala menonaktifkan pengaturan tidur sistem. Mematikan fitur ini mengaktifkan kembali pengaturan tersebut jika Timer Mac dan Layar Tetap Aktif sedang tidak berjalan. Pengaturan ini tetap aktif setelah keluar dari zisla; buka kembali zisla lalu matikan fitur ini secara langsung untuk memulihkan mode tidur normal. “Timer Mac dan Layar Tetap Aktif” tersedia di Kotak Alat tanpa sakelar terpisah. Fitur ini menjaga layar tetap menyala dan mencegah Mac tidur saat tidak aktif atau saat penutupnya tertutup, selama durasi pilihan Anda (bawaan 30 menit). Berikan izin administrator jika diminta. Anda dapat melihat waktu tersisa atau membatalkan timer lebih awal. Dalam Kotak Alat bergaya skeuomorfik, ikon pembersihan layar, pembersihan keyboard, pembersihan berkas, dan Sampah berwarna putih murni saat diam. Bagian dalam ikon layar, keyboard, dan Sampah tetap transparan sampai diarahkan, diaktifkan, atau dianimasikan.', points: ['Penghitung fokus', 'Blokir F1-F12 saat membersihkan', 'Teleprompter dan cermin · tutup dengan tombol × di kanan atas · saat ditutup, ukuran berubah dari tengah dan konten pulau muncul perlahan'] },
      system: { name: 'Status sistem', caption: "Memantau CPU, GPU, memori, disk, jaringan, kipas, dan suhu NVMe SMART yang tersedia. Lihat riwayat per menit pada rentang tanggal, ekspor .xlsx, atau hapus di Pengaturan. Periksa kesehatan, siklus, suhu, kapasitas baterai, daya perangkat sekitar, dan IPv4/IPv6 publik. Pilih mode daya otomatis saat tersambung listrik atau memakai baterai, dengan opsi hemat daya pada 20% atau kurang. Isi segera hingga 100% ketika macOS mengizinkannya. Tinjau cache, log, sisa preferensi, dan ruang kerja AI yang terlantar sebelum memindahkannya ke Sampah; pembersihan opsional dapat berjalan setiap 7, 15, atau 30 hari. Pembersihan terjadwal mati secara bawaan; pilih hanya item tepercaya atau semua item yang dapat diproses, termasuk yang perlu ditinjau. Jalankan pembersihan di latar belakang dengan progres dan hasil di pulau. Temukan instalasi aplikasi duplikat dan sisa pembaruan aplikasi. Ikon pemantauan dapat ditampilkan terpisah, digabung dalam dua baris, atau sebagai ikon status gabungan. Atur pergantian mode daya otomatis di Pengaturan → Status sistem dan pembersihan → Mode daya.", points: ['Pemantauan tingkat chip', 'Grafik riwayat dan ekspor .xlsx', 'Tinjau sebelum memindahkan ke Sampah'] },
    },
  },
  extensions: {
    eyebrow: 'DI DALAM DAN DI LUAR PULAU',
    title: 'Di luar pulau, <span>tetap menjadi alat desktop.</span>',
    lede: 'Tangkapan layar, alat gambar dan audio, dikte, media, unduhan browser, serta pengelolaan AI hadir di tempat yang mudah dijangkau.',
    ariaLabel: 'Kemampuan desktop mandiri',
    summaryMono: 'MELAMPAUI PULAU',
    summaryLede: 'Kemampuan yang sering dipakai, masing-masing di tempat yang alami.',
    summaryNote: 'Pratinjau jendela, tangkapan layar, dan Tindakan Cepat mudah dijangkau; aplikasi rekomendasi membantu Anda menemukan lebih banyak alat desktop.',
    features: {
      floatingIsland: {
        title: 'Pulau mengambang yang menyesuaikan tata letak',
        description: 'Gunakan posisi kamera atau pilih posisi sendiri di tepi layar. Posisi kustom diingat saat berganti mode. Tata letak ringkas horizontal dan vertikal menyesuaikan panjang berdasarkan ikon status, tugas AI, unduhan dan media, dengan opsi menampilkan lebih banyak informasi. Atur urutan modul dengan menyeretnya di Pengaturan → Tata Letak Dynamic Island, atau pulihkan urutan bawaan. Prioritas informasi status ringkas juga dapat diatur di halaman yang sama. Saat beberapa layar terhubung, Pengaturan → Umum → Mode Layar memungkinkan Anda memilih mode Dynamic Island (posisi kamera atau kustom), mode notch, atau sembunyikan untuk setiap layar. Dengan satu layar, pengaturan ini disembunyikan dan tampilan global digunakan; menghubungkan kembali memulihkan konfigurasi tersimpan setiap layar. Memperluas island, tindakan cepat, perekaman, dan pesan sementara hanya mengganti island pada layarnya sendiri. Pilih layar yang menampilkan notifikasi aktivitas secara terpisah. Pilih hitam, kaca buram, atau Liquid Glass secara terpisah untuk island yang diciutkan pada setiap layar yang menampilkannya. Layar tanpa pilihan material tersendiri memakai material global. Saat pulau terbuka, tekan Command+Panah Kiri atau Command+Panah Kanan untuk berpindah di antara modul yang terlihat secara berulang. “Pulau mengambang saat diciutkan” nonaktif secara default. Pada notch atau posisi kamera, pemberitahuan sementara, kuota, dan progres unduhan muncul di kapsul samping. Setiap sisi memuat paling banyak satu kapsul. Bisukan mikrofon ditampilkan sebagai pemberitahuan sementara sesuai prioritas pengingat sementara dan ditarik otomatis setelah durasi umpan balik yang sudah ada berakhir. Tidak ada ikon permanen untuk perangkat yang dibisukan. Semua kapsul memiliki tinggi yang sama dengan kapsul bisu. Tugas AI yang berlangsung lama dan media tetap di pulau utama. Kedua gaya kuota menampilkan ikon penyedia di tengah cincin. Gaya ringkas hanya menampilkan cincin dan ikon; gaya terperinci juga menampilkan angka. Lebar kapsul terperinci menyesuaikan isinya. Peliharaan bergeser ke luar pada sisinya sendiri. Dalam animasi bergaya iPhone, kapsul menjauh dari pulau utama dan meregangkan penghubung yang lebih tebal di sisi pulau utama dan meruncing ke arah kapsul, tercermin di kedua sisi, hingga menyempit dan putus. Saat diam, kapsul terpisah sepenuhnya. Saat menghilang, gerakannya berbalik dan kapsul menyatu kembali dengan pulau utama. Kapsul tetap terlihat dalam tangkapan layar. Semua pulau mengambang dan penghubung sementara mengikuti material saat diciutkan yang dipilih — hitam, kaca buram, atau Liquid Glass — termasuk pilihan setiap layar. Di Pengaturan → Umum → Gaya Dynamic Island, “Tampilan Dynamic Island” menawarkan “Menyerupai benda nyata” atau “Datar” (bawaan); pilihan menyerupai benda nyata menghadirkan pengatur waktu mekanis dengan drum logam berskala dan penunjuk tetap, yang diatur dengan menyeret atau menggulir, sambil menjaga bentuk tombol tetap bersih dengan bayangan kaca halus, aksen cahaya saat diarahkan atau aktif, serta efek cekung saat ditekan; sorotan tetap lembut. Drum tidak dapat mengubah durasi saat pengatur waktu berjalan atau dijeda. “Bersihkan Layar” menyebarkan warna hitam dari titik klik hingga seluruh layar (langsung hitam saat Kurangi Gerakan aktif); “Tetap Nyala” bergaya benda nyata mempertahankan matahari dan teks di kiri serta aliran cahaya keemasan lembut di kanan, mengalir halus hanya saat aktif, dan diam saat Kurangi Gerakan aktif. Island yang diperluas dan permukaan kaca bersama (seperti Palet Perintah dan Tindakan Cepat) mengikuti Pengaturan → Umum → Tampilan di mode Liquid Glass maupun Kaca Buram: mode Terang bergradasi ke bagian bawah putih lembut yang tembus cahaya, sedangkan mode Gelap bergradasi ke abu-abu asap (dengan gradasi buram yang setara saat Kurangi Transparansi aktif). Di Pengaturan → Umum → Gaya Dynamic Island, “Latar Musim, Festival & Kota” (nonaktif secara bawaan) menambahkan aksen sudut yang ringkas dan lembut mengikuti musim saat ini, festival, dan bahasa aplikasi secara otomatis (beserta efek cuaca langsung yang halus di kolom pencarian dan tajuk Pengaturan saat cuaca aktif), serta tetap diam saat Kurangi Gerakan diaktifkan. “Cerminkan Notifikasi Sistem” (nonaktif secara default, di Pengaturan → Fitur → Info dan Notifikasi) mencerminkan spanduk notifikasi macOS dari aplikasi lain ke Dynamic Island melalui akses Aksesibilitas berbasis peristiwa tanpa polling. Klik untuk membuka aplikasi sumber atau tekan × untuk menutup; notifikasi Zisla sendiri dikecualikan.',
        detail: 'Posisi kustom · Ikon status tetap · Informasi adaptif · Koneksi baru menggantikan pemberitahuan lama',
      },
      dailyBriefing: {
        title: 'Hari Anda dalam ringkasan harian',
        description: "Pilih dari delapan templat, tentukan data penggunaan, pengetikan, sistem dan aktivitas zisla, lalu lihat pratinjau. Ekspor PNG secara manual atau pada waktu harian pilihan. Riwayat Durasi Layar dipakai saat aktif dan tersedia. Pilih folder ekspor terpisah di Pengaturan → Lokasi Penyimpanan. Anda juga dapat menyertakan sisa kuota akun yang sebenarnya dan waktu pengambilannya. Ekspor otomatis dijadwalkan pada waktu pilihan dan memakai kembali pengukuran sistem yang ada.",
        detail: '8 templat · Pilih isi · Pratinjau dan ekspor PNG terjadwal',
      },
      userCare: {
        title: 'Pengingat saat bekerja',
        description: 'Atur interval untuk istirahat, minum, bergerak dan mengistirahatkan mata. Pesan bervariasi menurut topik dan waktu. Jeda alami, kunci layar dan tidur mereset waktu. Selesai fokus dan tindakan catatan bisa menampilkan umpan balik singkat. Aktifkan atau matikan di Pengaturan.',
        detail: 'Interval dapat diatur · Pesan sesuai waktu · Emoji dan kaomoji acak',
      },
      contextNotes: {
        title: 'Catatan yang terikat tempat',
        description: 'Simpan catatan yang bisa diedit untuk halaman web, jendela aplikasi atau desktop dan lihat saat kembali. Lampirkan tangkapan jendela, kelola catatan di rak, dan atur pengingat berulang dari satu jam hingga tiga hari atau matikan.',
        detail: 'Catatan lokasi · Tangkapan jendela · Pengingat berulang',
      },
      recording: {
        title: 'Rekam dan edit di studio',
        description: "Rekam layar, jendela, atau area, edit trek, takarir serta efek potret/suara, lalu ekspor. Mendukung HDR pada perangkat yang sesuai dan impor dari rak. Pulau Dinamis dapat disertakan saat merekam layar atau area tertentu. Opsi ini dinonaktifkan secara default dan tidak memengaruhi perekaman satu jendela. Teleprompter di bilah perekaman selalu tampil di depan dan secara default tidak masuk dalam video.",
        detail: 'Efek potret dan suara · Jejak kursor berwarna · Pemutaran dan ekspor multitrek',
      },
      permissions: {
        title: 'Izin sistem di satu tempat',
        description: "Tinjau status di Pengaturan → Izin, mulai permintaan yang didukung atau buka halaman sistem terkait. Status izin diperbarui setelah akses diberikan. Bantuan menyeret aplikasi mempermudah izin yang mengharuskan penambahan aplikasi. Cincin di Pengaturan → Izin menampilkan jumlah izin yang diberikan dibandingkan jumlah keseluruhan.",
        detail: "Status izin · Permintaan dan tautan",
      },
      imageTools: {
        title: 'Alat Gambar',
        description: 'Sembilan alat lokal di Pengaturan: kompresi; konversi PNG, JPEG, WebP, AVIF, dan JPEG XL; ubah ukuran dan potong; bandingkan format terkecil; putar dan cerminkan; tanda air; mosaik dan buram; kenali teks serta tabel; hapus latar belakang. Ekspor massal atau ZIP, dengan folder tersendiri di Pengaturan → Lokasi Penyimpanan. Tanda air teks atau gambar dapat ditempatkan sekali atau diulang di seluruh halaman, dengan pengaturan warna (hanya teks), posisi (penempatan tunggal), ukuran, opasitas, rotasi, dan jarak (pengulangan).',
        detail: '9 alat lokal · Lima format · Ekspor massal dan ZIP · Animasi sesuai operasi',
      },
      audioTools: {
        title: 'Alat audio',
        description: '27 operasi lokal di Pengaturan, termasuk konversi, kompresi, potong, pisah, sambung dan campur, ekstraksi audio dari video, normalisasi LUFS, fade, kecepatan dan nada, pengurangan derau dan penghapusan hening, EQ, dinamika, kanal, serta tag. Memerlukan FFmpeg dan ffprobe; pilih berkas atau folder untuk ekspor.',
        detail: '27 operasi lokal · Edit dan campur · FFmpeg dan ffprobe · Animasi sesuai operasi',
      },
      pdf: {
        title: 'Alat PDF',
        description: "Tersedia di Pengaturan. 13 operasi di perangkat: gabungkan, pisahkan, putar, pangkas, konversi gambar dan Office, render ke gambar, ekstrak teks, tambahkan tanda air dan nomor halaman, enkripsi, hapus kata sandi, dan edit metadata. Teks dan gambar berbagi satu halaman penambahan tanda air untuk penempatan tunggal atau pengulangan di seluruh halaman, dengan pengaturan warna (hanya teks), posisi (penempatan tunggal), ukuran, opasitas, rotasi, dan jarak (pengulangan). Teks dokumen tetap dapat dipilih. Ekspor dengan tanda air mempertahankan halaman tujuan, posisi, dan tingkat zoom tautan internal PDF.",
        detail: '13 alat di perangkat · Gabungkan sesuai urutan Anda · Tidak ada yang meninggalkan Mac · Animasi sesuai operasi',
      },

      windowPreviews: {
        title: 'Lihat jendela, klik untuk beralih',
        description:
          'Pratinjau jendela dari Dock atau dengan Command-Tab, lalu klik kartu untuk mengaktifkan jendela. Jendela diurutkan dari yang terlama di kiri ke terbaru di kanan, dan mengarahkan kursor ke kartu Dock menampilkan pratinjau sementara jendela di layar sebelum Anda mengklik. Konfigurasi baru mengaktifkan fitur ini; kelola fitur dan izinnya di Pengaturan. Jendela tertutup dan duplikat disaring, dan pratinjau Dock tetap tersembunyi selama menu konteks terbuka.',
        detail: 'Dock dan Command-Tab · Klik untuk beralih · Dapat diatur',
      },
      capture: { title: 'Tangkapan, tangkapan gulir, dan pin', description: 'Pemilihan area cerdas membantu Persegi panjang dan Pena penyorot mengikuti teks dan tautan lintas baris. Sudut persegi panjang dapat diatur. ' + 'Tangkap, sematkan atau gabungkan tangkapan bergulir dengan pintasan yang dapat disesuaikan. Sorot area, ekstrak bagian gambar, bulatkan sudut dan pertahankan anotasi saat ekspor. Kenali dan salin teks, terjemahkan lalu salin hasilnya, atau ekspor tabel ke .xlsx. Simpan tangkapan di rak. Pengaturan memeriksa konflik dengan suara dan Tindakan Cepat. Dialog simpan terbuka di folder tangkapan layar dari Pengaturan → Lokasi Penyimpanan. Tangkapan yang disematkan tetap ada saat mengambil lagi. Gunakan gulir otomatis lambat untuk tangkapan panjang, dan tangkap HDR pada perangkat yang mendukung. Penyesuaian area tangkapan ke jendela juga mencakup jendela pengaturan. Gambar yang disematkan mengikuti ukuran bingkainya saat diperbesar lewat bilah alat atau trackpad, atau saat sudutnya diseret. Opsi “Simpan tangkapan layar agar bisa diedit lagi” aktif secara default. Pilih “Lanjutkan edit” pada kartu tangkapan layar di rak. “Terapkan edit” memperbarui item yang sama dan membiarkan editor tetap terbuka. Setelah menyematkan gambar, mulai tangkapan layar baru dan arahkan penunjuk ke gambar yang disematkan agar area pilihan mengikuti jendelanya. Penyamaran cerdas mencari teks sensitif pilihan secara lokal di Mac ini, lalu menutupinya dengan blur atau mosaik. Kekuatannya dapat diatur; blur dimulai pada tingkat sedang. Mosaik mengganti area yang ditutup dengan blok sintetis buram tanpa mengambil sampel piksel asli.', detail: 'Sorot dan ekstrak · Pengenalan, terjemahan dan salin · Sudut bulat dan .xlsx' },
voice: { title: 'Input suara dan pembersihan', description: 'Tekan tombol untuk beralih atau tahan untuk berbicara dengan pengenalan suara sistem, kosakata khusus bidang, dan kata khusus Anda. Jika diinginkan, gunakan Ollama, LM Studio, atau model jarak jauh untuk mengoreksi transkrip tanpa mengubah maknanya dan memformat hal-hal yang disebutkan sebagai daftar secara jelas. Pengaturan → Monitor Sistem dan Pembersihan dapat menghapus audio yang berumur lebih dari 7, 15, atau 30 hari sambil menyimpan transkrip; pembersihan otomatis nonaktif secara default. Plugin resmi opsional “LipSense” (dev.zisla.lip-reading, nonaktif secara default) mendukung unduhan terpisah model baca gerak bibir lokal untuk bahasa Inggris dan Mandarin, lalu melepas model yang tidak aktif. Atur pintasan dan mode perekaman di Pengaturan → Input Suara. Aktifkan LipSense sekali saja di Pengaturan → Plugin. Halaman Input Suara menampilkan status kombinasi dan akses model. Pengenalan ucapan sistem mendukung bahasa Mandarin dan Inggris. LipSense menyediakan model pembaca bibir untuk kedua bahasa. Model bahasa Mandarin berukuran sekitar 1,1 GB dan hanya berlisensi untuk penelitian nonkomersial. Untuk mengunduh model pembacaan gerak bibir dan kosakata, zisla mencoba ModelScope terlebih dahulu jika wilayah Mac diatur ke Tiongkok daratan, dan Hugging Face untuk wilayah lain. Jika gagal, zisla mencoba sumber lainnya. Unduh model di Pengaturan → Input Suara. Unduhan berlanjut setelah pengaturan ditutup. Pantau progresnya di kartu terpisah di Beranda Pulau Dinamis. Di Pengaturan → Input Suara, pilih bahasa pengenalan atau ikuti sistem. Unduh setiap model baca gerak bibir secara terpisah. Setelah model yang sesuai terpasang dan akses kamera diberikan, LipSense menggabungkan audio dan baca gerak bibir pada input suara global, Glider, dan Luma / Orbit. Pengaturan Input suara juga menambahkan mode bawaan dan pintasan opsional untuk gabungan, suara saja, dan baca bibir saja. Bobot model Mandarin hanya untuk riset nonkomersial.', detail: 'Dua mode rekaman · Kosakata dan kata khusus · Pembersihan opsional' },
      media: { title: 'Media dan suara latar sistem', description: 'Kendalikan pemutaran dari bagian atas pulau atau pilih suara latar macOS. Suara dapat berhenti saat layar terkunci, screensaver dimulai, atau layar tidur. Pilih gelombang suara atau cahaya sampul; progres pemutaran juga muncul dalam tata letak ringkas dan mengambang. Lihat semua artis yang terlibat dan ikuti lirik sesuai irama lagu. Saat diciutkan, mode detail otomatis kembali ke mode ringkas jika lirik tersinkron tidak tersedia atau saat memutar video. Saat metadata MediaRemote global tidak tersedia atau merujuk ke aplikasi lain, zisla memeriksa aplikasi audio aktif melalui ID paket untuk menampilkan judul konten yang diputar sebelum kembali ke nama aplikasi.', detail: 'Kontrol pemutaran · Lirik tersinkron · Berhenti otomatis' },
      browserDownloads: { title: 'Progres unduhan browser', description: 'Mendeteksi unduhan Safari, Chrome, Edge, Firefox, Brave, Vivaldi, Opera, dan Arc, lalu menampilkan sumber serta progres langsung di atas. Progres menampilkan nama berkas tujuan yang sebenarnya jika disediakan browser. Keberadaan berkas .crdownload di folder sementara sistem saja tidak memicu tampilan kartu unduhan. Berkas .part dari alat baris perintah tidak membuat kartu unduhan peramban. Ketika berkas sementara hilang, kartu disembunyikan setelah sekitar 0,5 detik. Transfer yang kemudian dikonfirmasi berhasil tetap menawarkan Buka Folder.', detail: '8 browser · Deteksi sumber · Pemberitahuan selesai' },
      copyAssistant: { title: 'Tindakan Cepat dan langkah berikutnya', description: "Setelah diaktifkan, teks, tautan, berkas, atau gambar yang disalin dipratinjau di bilah terpisah dengan saran buka, tampilkan di Finder, cari, terjemahkan, hitung, atau simpan—hanya setelah Anda mengonfirmasi. Buka folder berkas melalui Tindakan Cepat setelah unduhan browser atau transfer AirDrop. Mendukung folder unduhan bawaan dan pilihan di Chrome, dengan sakelar terpisah dari tampilan progres unduhan. Alamat IP memiliki tindakan pencarian dan membuka tautan terpisah. Konversi mengenali satuan mata uang kecil; katalog mencakup Emoji 18.0. Teks dan gambar yang disimpan memakai folder Tindakan Cepat terpisah di Pengaturan → Lokasi Penyimpanan. Jika aplikasi tidak dapat dibuka, Tindakan Cepat memeriksa integritas, tanda tangan, dan kebijakan keamanan macOS, lalu menghapus atribut karantina dan membukanya setelah pemeriksaan berhasil. Atur urutan tindakan per jenis yang dikenali di Pengaturan → Tindakan Cepat. Jumlah uang mendukung simbol regional dan kode mata uang dengan prefiks. Deteksi perintah mendukung here-document. Pilih Pencarian Yuanbao atau mesin pencari lain di Pengaturan → Tindakan Cepat → Mesin pencari. Tindakan Cepat juga dapat mencocokkan kata kunci yang disalin dengan Catatan Cepat dan riwayat papan klip (tanpa kecocokan identik) sesuai Prioritas pencocokan (Catatan Cepat dulu atau Papan klip dulu) di Pengaturan → Tindakan Cepat, lalu menyalin entri yang cocok untuk Anda tempel. “Beri Tahu Saat macOS Tidak Dapat Membuka App” aktif secara default dan memerlukan izin Aksesibilitas. Tindakan eksplisit menjalankan perintah shell yang disalin di Terminal atau iTerm, atau secara senyap di latar belakang.", detail: 'Pengenalan lokal · Cocokkan Catatan & papan klip · Command+N sebagai default' },
      aiManagement: { title: 'Pengelolaan CLI AI dan Skills', description: "Deteksi, pasang, perbarui, dan hapus CLI AI dari Pengaturan, serta tinjau dan kelola Skills lokal agar lebih jarang berpindah terminal. Pilih pembaruan otomatis untuk CLI terpasang yang mendukung pemeriksaan versi dan sinkronkan Skills lewat tautan simbolis atau salinan berkas.", detail: 'Deteksi dan pasang · Perbarui dan hapus · Skills lokal' },
      pet: { title: 'Hewan peliharaan pulau', description: 'Peliharaan selalu terlihat dalam kisi 6 kolom, dengan peliharaan impor di depan dan gulir vertikal di dalam area setinggi 300 poin. Impor peliharaan dari bagian atas area ini dan hapus peliharaan impor melalui kartunya. Pilih dari katalog hewan dan karakter yang diperluas, atau impor gambar, animasi atau video yang didukung dan beri nama. Lihat pratinjau peliharaan dan pilih satu untuk ditampilkan terus, atau izinkan zisla mengundi dari daftar Anda setiap tengah malam waktu setempat atau pada interval khusus. Letakkan di salah satu sisi pulau dan hapus hewan impor di Pengaturan. Animasi maksimal 30 detik, berkas maksimal 100 MB. Saat Anda membuka pulau di satu layar, hewan peliharaan di layar lain tetap di tempatnya. Lihat pratinjau bingkai pertama sebelum mengimpor peliharaan. Kartu yang dipilih memakai permukaan Liquid Glass netral yang sama dengan pengaturan tampilan. Bilah gulir internal tetap terlihat, dan tepi atas serta bawah memakai efek pemudaran dan skala yang sama dengan halaman pengaturan. Dalam rotasi acak, Interval pergantian berada tepat di bawah Mode peliharaan, diikuti pilihan sisi. Dalam rotasi acak, Pilih Semua berubah menjadi Batalkan Pilih Semua saat semua peliharaan dipilih. Mengosongkan pilihan menyembunyikan peliharaan sampai Anda memilihnya lagi.', detail: 'Pratinjau dan rotasi acak · Impor gambar dan video · Hapus hewan kustom' },
      lockScreen: { title: 'Informasi layar terkunci', description: "Tampilkan tanggal, status, dan media yang sedang diputar di layar terkunci macOS secara opsional.", detail: "Pilihan pengguna · Tidak mengambil fokus" },
      agentChat: {
        title: "Luma · Chat Agen",
        description: "Plugin resmi, nonaktif secara default. Aktifkan di Pengaturan → Plugin, lalu buka dari halaman Luma di Pulau Dinamis atau Palet Perintah. Alat aktif otomatis dengan linimasa yang dapat diperluas untuk melihat input dan hasil; saat tugas memerlukan kontrol desktop, `operate_mac` memanggil Glider secara otomatis jika aktif dan dikonfigurasi, sesuai mode izin obrolan, serta kontrol per obrolan untuk tingkat penalaran (atau nonaktif), ukuran konteks, dan 3 mode izin (Tanya Setiap Kali / Setujui Otomatis / Akses Penuh). Klik kanan untuk ganti nama, kelompokkan berdasarkan jalur folder Finder, atau arsipkan; pulihkan atau hapus di “Obrolan diarsipkan”. Sepenuhnya berjalan di Swift HTTP buatan sendiri, mendukung model lokal, 4 protokol jarak jauh (Kompatibel OpenAI, OpenAI Responses, Kompatibel Anthropic, Kompatibel Gemini) dengan editor bergaya Magpie (deteksi protokol, model uji, uji per model, daftar multimodel, ikon kustom/otomatis, tampilkan/sembunyikan kunci API, deteksi jendela konteks), serta gerbang lokal CC Switch (15721) dan magpie (3425) tanpa menyalin kredensial. Otomatisasi (tugas terjadwal) dapat diakses dari bilah samping Luma, mendukung jadwal sekali jalan, interval (setiap N menit), harian, dan mingguan dengan model, mode izin, dan tombol aktif/nonaktif per tugas, “Jalankan Sekarang”, serta riwayat utas obrolan khusus (disimpan di `Luma/sessions.sqlite`). Pilih teks pesan untuk dikomentari atau dibalas, buat cabang dari giliran percakapan, serta tempel atau lampirkan gambar dan file. Pintasan obrolan baru (bawaan: ⌃⇧N) memperluas Pulau Dinamis dan membuka obrolan baru di Luma. Pilih model di bawah kolom teks. Gunakan + di kiri untuk lampiran, Cuplikan Aplikasi, dan Pilih Cuplikan (pemilih menempel bergaya Glider), serta mikrofon di sebelah tombol Kirim untuk mendikte (⌘D). Pintasan bawaan Cuplikan Aplikasi: tekan U tiga kali untuk Luma dan tekan R tiga kali untuk Orbit. Rekam ulang di pengaturan Luma atau Orbit (tombol biasa tunggal aktif lewat ketuk tiga kali, tombol pengubah tunggal lewat ketuk dua kali, dan kombinasi tombol aktif saat ditekan; pintasan tombol tunggal memerlukan Pemantauan Input, dan tombol yang ditekan tetap diketik ke aplikasi di depan). Cuplikan memerlukan Perekaman Layar, dan teks Aksesibilitas (AX) memerlukan Aksesibilitas. Kolom membesar dari 1 hingga 5 baris, lalu teks dapat digulir di dalamnya. Dilengkapi linimasa berpikir dan eksekusi langsung bergaya nanobot (streaming penalaran, rel vertikal, durasi tiap langkah, serta kartu pikiran Markdown dan input/output alat yang disimpan di SQLite).",
        detail: "Obrolan dan arsip disimpan di Mac ini.",
      },
      orbit: {
        title: "Orbit · Asisten desktop (nama sementara)",
        description: "Plugin resmi, nonaktif secara default. Aktifkan di Pengaturan → Plugin lalu buka Orbit di Dynamic Island untuk membuat bot dari preset resmi (official.json offline) atau pihak ketiga (third-party.json). Setiap bot memiliki satu percakapan jangka panjang, ‘Memori jangka panjang’ yang dapat diedit (dan diperbarui via `update_memory`), serta avatar bawaan atau gambar/GIF kustom (beranimasi saat bekerja, dengan grup bilah samping (tanpa arsip; dengan halaman Pengaturan Orbit untuk pintasan Cuplikan Aplikasi, pembuatan/pengelolaan/delegasi bot, keahlian bersama, duplikasi/sembunyikan, @, dan ⌘K), menghormati Kurangi Gerakan), plus obrolan suara, draf catatan rapat, lampiran, Cuplikan Aplikasi / Pilih Cuplikan (pemilih menempel bergaya Glider; bawaan: tekan U tiga kali untuk Luma dan R tiga kali untuk Orbit; dapat diatur di pengaturan Luma atau Orbit dengan tombol biasa tunggal yang diketuk tiga kali dan tombol pengubah tunggal yang diketuk dua kali bersama izin Pemantauan Input sementara tombol tetap diketik ke aplikasi di depan, serta kombinasi tombol yang aktif saat ditekan; izin Perekaman Layar dan Aksesibilitas berlaku), dan tugas terjadwal. Disimpan lokal di SQLite pada Orbit/bots.sqlite terpisah dari Luma. Setiap bot mendukung tingkat penalaran, jendela konteks, dan 3 mode izin, serta memanggil `operate_mac` otomatis lewat Glider saat aktif dan terkonfigurasi atau Computer Use bawaan saat Glider nonaktif. Memori kini memakai sistem 3 lapis (Memori Bot, Memori Bersama, dan Log Harian) dengan `manage_memory`, memori otomatis, deduplikasi, retensi log 30 hari, sitasi dengan tombol Lupakan sekali klik, serta Mode Privat.",
        detail: "Kelola bot, memori jangka panjang, avatar GIF, suara, dan tugas terjadwal di Dynamic Island.",
      },
      localPlugins: {
        title: "Direktori plugin",
        description: "Cari tautan plugin resmi dan pihak ketiga berdasarkan nama, ID, atau URL di halaman Pengaturan → Plugin. Impor folder atau ZIP. Pilih Coba untuk melihat pesan manifes atau Hapus untuk menghapus entri lokal. Di halaman yang sama, aktifkan plugin resmi Glider (nama sementara, nonaktif secara default) untuk memandu atau mengendalikan Mac lewat suara atau teks menggunakan model yang mendukung gambar. Model hanya menerima gambar jendela sasaran. Tindakan sensitif menunggu konfirmasi. Secara default, gunakan ⌃⇧A untuk suara, ⌃⇧B untuk teks, dan ⌃⇧C untuk memilih target. Kolom input muncul di tengah, tepat di bawah Pulau Dinamis. Kolom input memprediksi tindakan berikutnya dari konteks lokal dan riwayat; tekan Tab untuk mengisinya. Di Mac dengan Apple silicon yang menjalankan macOS 27 atau lebih baru, unduh Qwen3-VL 2B di Pengaturan → Glider. Beranda Pulau Dinamis menampilkan kartu progres terpisah untuk setiap unduhan. Glider membuka aplikasi yang Anda sebutkan dan memeriksa gambar serta kontrol aksesibilitas jendela tujuan sebelum setiap langkah. Lihat status Glider di Info AI → Jalankan tugas. Esc hanya menutup Glider dan menghentikan tugas saat panel Glider memiliki fokus keyboard. Plugin aktif yang memiliki pengaturan tampil di grup Plugin di bawah Lainnya. Di “Persetujuan tindakan”, pilih “Persetujuan cerdas” (default) atau “Bertindak langsung”. “Tampilkan Kursor Aksi” (`showCursor`) aktif secara default dan menunjukkan sasaran. Penanda ini tidak muncul dalam tangkapan layar dan menghilang saat tugas dihentikan, Esc ditekan, atau input aman diaktifkan. Esc hanya menghentikan tugas saat panel Glider memiliki fokus keyboard. Glider dapat bekerja di latar belakang pada aplikasi yang mendukungnya. Glider hanya mengirim input ke sasaran terverifikasi tanpa menggerakkan penunjuk mouse. Glider berhenti jika sasaran tidak dapat diverifikasi. Di pengaturan Glider, klik “Impor Skill” lalu pilih berkas (`.md`/`.markdown`/`.txt`) atau folder. Anda dapat mengaktifkan, menonaktifkan, atau menghapus setiap skill secara terpisah. Cantumkan nama aplikasi atau Bundle ID pada `apps` di header YAML opsional. Biarkan kosong untuk semua aplikasi. Skill hanya memberi saran. Aturan keamanan, privasi, dan konfirmasi tetap berlaku. Perintah suara menunggu jeda singkat untuk menyelesaikan transkripsi sebelum dikirim, lalu terus mendengarkan perintah berikutnya setelah selesai hingga Anda menghentikan atau menutup Glider. Pilih target lalu ketik “click here 10 times” atau “keep clicking here”. Saat Glider mengeklik, beri perintah baru atau gunakan “pause”, “resume”, atau “stop”. Jika dimulai dengan suara, Glider tetap mendengarkan selama mengeklik. Klik mikrofon untuk berhenti mendengarkan. Plugin pihak ketiga yang menautkan ke repositori GitHub, Gitee, GitLab, Codeberg, Bitbucket, atau GitCode menampilkan tombol Star di sebelah tombol tindakannya untuk membuka tautan repositori. Di pengaturan Glider, tambahkan paket .app di bawah “Aplikasi yang diblokir” untuk mencegah Glider mengambil layar, membuka, atau mengendalikannya (dicocokkan berdasarkan Bundle ID tanpa membedakan huruf besar/kecil).",
        detail: "Kode sumber · Lisensi · Impor lokal",
      },
      recommendedTools: {
        title: 'Aplikasi rekomendasi',
        description:
          'Temukan OpenScreen untuk rekaman dan edit video, DockDoor untuk pratinjau jendela dan pergantian aplikasi, Zshell sebagai ruang kerja terminal native macOS, CC Switch untuk konfigurasi alat koding AI dan peralihan proksi, serta Magpie untuk agregasi akun AI dan perutean lokal. Aplikasi pihak ketiga ini dipasang terpisah.',
        detail: 'Temukan alat desktop · Aplikasi pihak ketiga · Instalasi terpisah',
      },
      commandPalette: {
        title: 'Palet Perintah',
        description:
          "Cari modul pulau, sakelar, pengaturan, dan alat lewat papan ketik untuk langsung membuka tujuan atau mengubah sakelar. Mendukung pencarian dalam semua bahasa yang didukung serta pinyin Mandarin lengkap maupun inisial. Aktifkan Pintasan Apple di Lainnya untuk menjalankan pintasan di Mac ini, atau kirim permintaan ke profil masuk AI CLI yang diimpor dan baca jawabannya di dalam palet. Palet Perintah aktif secara bawaan. Kelola sakelarnya di Pengaturan → Fitur → Jendela. Atur pintasan dan Pintasan Apple di Pengaturan → Info → Lainnya, halaman terakhir dalam kelompok Info. Pilihan dan pintasan yang tersimpan tetap dipertahankan. Terbuka dengan ⇧⌘S secara bawaan atau pintasan global pilihan Anda. Palet mengikuti pengaturan kaca buram atau Liquid Glass pada pulau, dengan bagian atas hitam dan bagian bawah tembus cahaya.",
        detail: 'Pencarian multibahasa dan pinyin · Pintasan Apple dan AI CLI · Bawaan ⇧⌘S',
      },
    },
  },
  ai: {
    eyebrow: "ALUR AI",
    title: "Pantau tugas AI, <span>penggunaan dan kuota.</span>",
    lede: "Lihat tugas per aplikasi, penggunaan model per tanggal, dan sisa kuota akun.",
    summaryMono: "TUGAS / PENGGUNAAN / KUOTA",
    summaryLede: "Tugas AI, penggunaan, dan kuota di satu tempat.",
    toolsHeading: 'Alat AI yang didukung',
    toolsLede: "Mendeteksi tugas dari CLI, aplikasi desktop, dan IDE yang didukung.",
    toolsAriaLabel: 'Alat AI yang didukung',
    boundariesHeading: "Privasi",
    privacyPoints: [
      "Status tugas dan penggunaan disimpan di Mac",
      "Teks prompt dan balasan tidak dibaca",
      "Percakapan tidak diunggah",
    ],
    bridgeHeading: 'Hubungkan tugas Anda sendiri',
    bridgeLede: "Gunakan zislactl untuk menampilkan skrip dan tugas build di bilah status.",
    zislactlTaskTitle: 'Build dan rilis',
    copyZislactlAriaLabel: 'Salin perintah zislactl',
  },
  flow: {
    eyebrow: 'IRAMA INTERAKSI',
    title: 'Naikkan, <span>lihat, lalu lepaskan.</span>',
    lede: 'Tidak pernah mengambil fokus dan menutup saat Anda selesai melihat.',
    ariaLabel: 'Irama interaksi di bagian atas',
    summaryMono: 'BILAH STATUS / 3 LANGKAH',
    summaryLede: 'Membuka saat diperlukan dan menutup setelah selesai.',
    summaryNote: 'Dipicu posisi penunjuk, tidak memakan ruang saat kosong, dan tidak mengambil fokus.',
    steps: {
      trigger: { phase: 'Picu', title: 'Gerakkan penunjuk ke tengah atas', desc: "Dapat digunakan di layar berponi dan layar eksternal." },
      review: { phase: 'Tinjau', title: 'Lihat status saat ini sekilas', desc: 'Media, berkas, AI, agenda, dan alat sistem berada di tempat yang sama.' },
      dismiss: { phase: 'Tutup', title: 'Kembali ke pekerjaan', desc: 'Jauhkan penunjuk dan panel menutup; membuka tidak mengaktifkan aplikasi atau mengambil fokus.' },
    },
  },
  help: {
    "title": "Mulai memakai zisla",
    "lede": "Pilih tugas lalu ikuti pintu masuk, langkah, izin, dan tempat penyimpanan. Fitur ini mengikuti kode sumber saat ini, termasuk implementasi yang belum dirilis. Lihat catatan versi yang terpasang untuk mengetahui ketersediaannya.",
    "labels": {
      "entry": "Pintu masuk",
      "shortcuts": "Pintasan",
      "permissions": "Izin",
      "output": "Hasil dan penyimpanan"
    },
    "guides": {
      "command-palette": {
        "title": "Palet Perintah",
        "summary": "Cari modul pulau, sakelar, pengaturan, dan alat dengan papan ketik.",
        "entry": "Palet Perintah aktif secara bawaan. Kelola sakelarnya di Pengaturan → Fitur → Jendela. Atur pintasan dan Pintasan Apple di Pengaturan → Info → Lainnya, halaman terakhir dalam kelompok Info. Pilihan dan pintasan yang tersimpan tetap dipertahankan.",
        "steps": [
          "Buka palet dan ketik nama atau sebagian nama. Pilih hasil untuk membuka tujuannya atau mengubah sakelar. Cari dalam bahasa apa pun yang didukung atau gunakan pinyin Mandarin, seperti baochiliangping, bao chi liang ping, atau inisial bclp. Klik × untuk menghapus pencarian dan menampilkan daftar lengkap. Tombol × tetap terlihat saat pencarian kosong. Setelah dihapus, fokus tetap berada di kolom pencarian.",
          "Palet mengikuti pengaturan kaca buram atau Liquid Glass pada pulau, dengan bagian atas hitam dan bagian bawah tembus cahaya. Untuk menyertakan palet yang terbuka dalam tangkapan layar, tekan pintasan tangkapan layar Zisla lalu seret untuk memilih area palet.",
          "Di Pengaturan → Info → Lainnya, aktifkan Pintasan Apple untuk menampilkan pintasan yang sudah ada di Mac ini. Pilih pintasan untuk menjalankannya.",
          "Pilih profil masuk AI CLI yang telah diimpor, masukkan permintaan, lalu pilih Jalankan. CLI harus tersedia dan fitur pemantauan progres dan penggunaan AI harus aktif."
        ],
        "shortcuts": "Pintasan bawaan adalah ⇧⌘S. Anda juga dapat merekam pintasan global lain, seperti ⌘K. Tekan lagi pintasan ini atau tekan Esc untuk menutup Palet Perintah. Gunakan ↑ dan ↓ untuk berpindah serta Return untuk memilih.",
        "permissions": "Pintasan Apple dan AI CLI yang dikonfigurasi menerapkan izin dan persyaratan masuknya masing-masing.",
        "output": "macOS menjalankan pintasan yang dipilih. Jawaban CLI muncul di palet."
      },
      "clipboard": {
        "title": "Gunakan kembali yang disalin",
        "summary": "Cari riwayat atau pilih tindakan setelah menyalin.",
        "entry": "Pulau → Papan klip; Pengaturan → Tindakan cepat.",
        "steps": [
          "Aktifkan riwayat atau tindakan cepat lalu salin teks atau tautan contoh.",
          "Buka papan klip, saring atau cari, lalu klik dua kali isi item untuk menyalinnya. Saat memuat lebih banyak riwayat, bilah gulir tampil di atas daftar tanpa menyisakan kolom kosong. Saat berganti halaman, daftar kembali ke atas. Entri yang dihapus memudar; saat Kurangi Gerakan aktif, entri langsung hilang.",
          "Salin gambar contoh dengan teks yang jelas, tunggu pengenalan lokal di latar belakang, lalu cari kata dari gambar untuk menemukan gambar asli.",
          "Klik kanan gambar untuk mengenali atau menyalin teksnya; batalkan saat pengenalan berlangsung jika perlu. Pengenalan di latar belakang tidak menyalin teks otomatis.",
          "Tempel di aplikasi tujuan; untuk salinan baru, pilih langkah berikutnya di jendela tindakan cepat.",
          "Pilih mesin pencari di Pengaturan → Tindakan Cepat → Mesin pencari. Jika wilayah macOS adalah Tiongkok daratan, mesin pencari bawaan adalah Pencarian Yuanbao. Wilayah lain menggunakan Google. Pembaruan mempertahankan pilihan yang tersimpan.",
          "Di Pengaturan → Tindakan Cepat, aktifkan «Cocokkan Catatan Cepat dan papan klip» dan atur «Prioritas pencocokan» (Catatan Cepat dulu atau Papan klip dulu). Menyalin kata kunci menampilkan entri cocok pertama (tanpa teks identik); konfirmasi menyalin hasilnya ke papan klip untuk ditempel manual.",
          "Setelah menyalin perintah shell, pilih “Jalankan di latar depan” untuk menjalankannya di Terminal atau iTerm, atau “Jalankan di latar belakang” untuk eksekusi senyap. Menyalin saja tidak menjalankan perintah. Eksekusi di latar depan dapat meminta izin Automasi."
        ],
        "shortcuts": "Command+1…9 lalu Command+0 mengikuti urutan tindakan. Konfigurasi baru juga memakai Command+N untuk tindakan pertama; Command+Delete menutup. Pintasan yang disimpan atau dikosongkan tetap dipertahankan.",
        "permissions": "Riwayat dan pengenalan lokal. Pemicu tombol pengubah/mouse perlu Pemantauan Input; gestur salin opsional perlu Aksesibilitas. Terjemahan memakai layanan pilihan.",
        "output": "Riwayat dalam data aplikasi lokal. Simpan teks/gambar memakai Pengaturan → Lokasi penyimpanan → Tindakan cepat; default baru ~/Downloads/quick."
      },
      "clipboard-paste-queue": {
        "title": "Tempel Berurutan",
        "summary": "Kumpulkan teks, gambar, dan berkas, termasuk salinan berulang, lalu tempel satu per satu sesuai urutan penyalinan. Tempel Berurutan nonaktif secara bawaan. Saat pengumpulan berhenti dan setelah setiap penempelan, Pulau Dinamis menampilkan pratinjau item berikutnya dan jumlah item yang tersisa.",
        "entry": "Aktifkan Tempel Berurutan di Pengaturan → Fitur → Media dan file. Sesuaikan pintasannya di Pengaturan → Info → Lainnya.",
        "steps": [
          "Tekan pintasan “Mulai atau hentikan pengumpulan” sekali atau pilih “Mulai Mengumpulkan” dari ikon zisla di bar menu.",
          "Salin item secara berurutan, lalu tekan pintasan yang sama lagi atau akhiri pengumpulan dari bar menu. Pulau Dinamis memberi tahu saat pengumpulan dimulai dan dihentikan, serta setiap kali item masuk ke antrean.",
          "Fokuskan tujuan yang mendukung penempelan lalu pilih “Tempel Item Berikutnya” dari bar menu atau tekan pintasannya sekali per item. Gunakan bar menu atau pintasan “Kosongkan Antrean” untuk menghapus item yang tersisa."
        ],
        "shortcuts": "Pintasan bawaannya adalah ⌃⇧⌘D untuk “Mulai atau hentikan pengumpulan”, ⌃⇧⌘P untuk “Tempel Item Berikutnya”, dan ⌃⇧⌘R untuk “Kosongkan Antrean”. Setiap pintasan memerlukan Control, Shift, Command, dan satu huruf yang tersedia, serta dapat dikosongkan kapan saja. Pintasan yang tidak valid, bentrok, atau tidak tersedia akan otomatis dikosongkan dan dilaporkan di Pulau Dinamis. Command+V tetap menjadi pintasan tempel sistem.",
        "permissions": "Penempelan memerlukan izin Aksesibilitas macOS. Command+V menempel ke bidang input saat ini, termasuk bidang kata sandi dan editor khusus. Pengumpulan melewati aplikasi sumber yang dikecualikan di Tindakan Cepat dan salinan yang ditandai pribadi atau sementara.",
        "output": "Tindakan Cepat untuk konten yang disalin dijeda selama pengumpulan dan aktif kembali saat Anda menyalin lagi setelah pengumpulan selesai. Antrean disimpan di memori dan dikosongkan saat fitur dimatikan. Jika tujuan atau papan klip berubah sebelum pengiriman, atau pengiriman gagal, item tetap dapat dicoba lagi. Salinan lebih baru dipertahankan. Salinan yang sudah tertimpa di antara pemeriksaan papan klip tidak dapat dipulihkan."
      },
      "capture": {
        "title": "Tangkap dan edit layar",
        "summary": "Edit tangkapan atau rekaman lalu ekspor hasilnya.",
        "entry": "Bilah menu → Tangkapan/Rekaman; Pengaturan → Rekaman → Studio.",
        "steps": [
          "Tangkap area atau jendela; edit, salin, simpan, atau taruh di rak. Panah menggunakan gaya “Meruncing” secara bawaan. Pemilih gaya menampilkan “Meruncing” di kiri dan “Garis” di kanan. Hasil pengenalan teks menyisakan ruang di bawah ikon dan di kedua sisi, serta membungkus baris panjang. Dialog memiliki batas tinggi; hasil yang panjang dapat digulir secara vertikal di dalamnya. Penyalinan mempertahankan teks lengkap. Ikon hasil memiliki sudut membulat. Tepi gulir pada hasil pengenalan teks dan pengaturan menjadi buram secara bertahap; gulir ke awal atau akhir agar baris pertama atau terakhir terlihat jelas. Daftar email, daftar catatan, dan editor catatan di Dynamic Island menggunakan tepi gulir lembut yang sama. Teks yang diburamkan juga memudar dengan halus ke latar belakang, tanpa garis pemisah yang jelas atau potongan tajam. Area transisi pada editor catatan diperlebar dan juga mencakup bagian atas setiap halaman Dynamic Island serta kedua panel pengaturan. Jendela hasil pengenalan teks terbuka di tengah area yang dapat digunakan pada layar saat ini. Penyelarasan tangkapan layar ke jendela juga mencakup jendela pengaturan zisla.",
          "Opsi “Simpan tangkapan layar agar bisa diedit lagi” aktif secara default. Pilih “Lanjutkan edit” pada kartu tangkapan layar di rak. “Terapkan edit” memperbarui item yang sama dan membiarkan editor tetap terbuka. Saat opsi aktif, gambar asli dan anotasi disimpan di Mac ini. Menghapus tangkapan layar juga menghapus keduanya. Penyalinan dan ekspor menggunakan PNG hasil edit. Jika opsi dinonaktifkan, tangkapan layar baru hanya disimpan sebagai PNG. Gambar asli yang sudah tersimpan tetap ada. Gunakan “Pipet warna” untuk mengambil sampel warna dan menyalin kode HEX-nya. Pulau Dinamis menampilkan “Disalin ke clipboard” setelah gambar atau warna disalin.",
          "Pilih layar, jendela, atau area dan aktifkan hanya sumber audio/kamera yang perlu. Aktifkan “Rekam Pulau Dinamis Zisla” di pengaturan perekaman atau bilah tangkap untuk menyertakan pulau saat merekam layar dan area.",
          "Buka teleprompter di bilah perekaman, lalu ketik atau tempel naskah. Seret pegangan atas untuk memindahkan panel atau tepinya untuk mengubah ukuran. Arahkan penunjuk ke panel untuk mengatur kecepatan, ukuran huruf, jarak baris, serta opasitas teks dan latar, meratakan teks ke tengah atau membaliknya secara horizontal. Secara default panel tidak direkam. Centang “Rekam teleprompter” sebelum mulai untuk menyertakannya dalam rekaman layar atau area kali ini.",
          "Hentikan, edit dan pratinjau di studio, lalu ekspor format pilihan.",
          "Setelah menyematkan gambar, mulai tangkapan layar baru dan arahkan penunjuk ke gambar yang disematkan agar area pilihan mengikuti jendelanya.",
          "Di editor tangkapan layar atau gambar, pilih Persegi panjang atau Pena penyorot. Tekan Control+C untuk mengaktifkan atau menonaktifkan Pemilihan area cerdas. Arahkan penunjuk untuk melihat pratinjau teks, tautan, atau area persegi panjang yang terdeteksi di Mac ini. Klik hasil. Seret dari satu baris ke baris lain untuk mengikuti jeda baris teks. Jika tidak memilih teks, Anda tetap bisa menggambar persegi panjang secara manual. Kontrol Radius sudut sebaris dengan warna dan ketebalan garis di opsi Persegi panjang. Sudutnya siku-siku secara default. Bentuk dipertahankan saat mengekspor PNG atau menyimpan untuk diedit kembali. Setelah memilih teks dengan Pemilihan area cerdas, seret kedua gagang di awal dan akhir untuk menyesuaikan rentang; gagang akan menempel pada batas teks. Persegi panjang dan elips secara bawaan memiliki garis tepi merah dan isian transparan. Pilih garis tepi atau isian, lalu gunakan warna prasetel, palet, atau pipet. Radius sudut juga dapat diatur dengan menyeret gagang langsung pada persegi panjang yang dipilih. Elips dapat diputar dengan gagang rotasi. Saat panah dipilih, penggeser ketebalan menampilkan lebar garis saat ini dan langsung menerapkan perubahan.",
          "Buka Blur di bar alat editor tangkapan layar, lalu pilih Penyamaran cerdas. Pemindaian langsung dimulai. Jika tidak ada kecocokan, Penyamaran cerdas tetap dipilih dan tangkapan layar tidak berubah. Filter hasil di menu Kategori di sebelah kanan. Anda dapat memindahkan atau menghapus setiap area secara terpisah. Pilih email, nomor telepon, alamat IP, alamat web, kartu pembayaran, atau kunci akses. Pilih Blur atau Mosaik dan atur kekuatannya. Pemindaian teks cepat berjalan di Mac ini dan hanya saat Anda memulainya. Pengenalan teks dapat melewatkan konten; periksa setiap tanda sebelum berbagi. Penyalinan dan ekspor menggunakan gambar yang sudah diproses. Jika tangkapan layar simpanan dapat diedit, gambar asli dan anotasi tetap tersimpan di Mac ini. Mosaik mengganti area yang ditutup dengan blok sintetis buram tanpa mengambil sampel piksel asli."
        ],
        "shortcuts": "Control+1 tangkapan; Control+2 tangkapan panjang. Control+Shift+1/2/3 merekam layar/jendela/area; Control+Shift+6 membuka studio. Dapat diubah di pengaturan. Saat memilih tangkapan layar, arahkan penunjuk ke warna dan tekan C untuk menyalin nilai HEX-nya; indikator warna menampilkan pintasan ini. Setelah menyalin, “Disalin” menggantikan petunjuk sejenak, lalu petunjuk muncul kembali. Di lini masa studio, Delete/Forward Delete/Command+Delete menghapus klip terpilih; Command+A memilih semua, Command+C menyalin, Command+X memotong, Command+V menempel, Command+Z mengurungkan, dan Command+Shift+Z mengulangi. Command+S menyimpan proyek. Saat kolom teks mendapat fokus, pintasan penyuntingan berlaku pada teks. Klik sambil menekan Command untuk mengubah status pilihan klip.",
        "permissions": "Perlu Perekaman Layar. Mikrofon dan kamera perlu izin masing-masing, termasuk pratinjau kamera.",
        "output": "Default baru: ~/Downloads/picture untuk gambar, ~/Downloads/video untuk rekaman/proyek. Folder diatur terpisah. Beberapa ekspor perlu FFmpeg. Ekspor MP4 tetap selesai saat audio berakhir sebelum video, dengan mempertahankan seluruh durasi hasil edit dan bagian hening."
      },
      "shelf": {
        "title": "Teruskan file lewat rak",
        "summary": "Siapkan file untuk aplikasi lain tanpa menyalin aslinya.",
        "entry": "Pulau → Rak; seret ke pemicu atas.",
        "steps": [
          "Seret file contoh ke atas atau goyangkan saat menyeret bila gesturnya aktif.",
          "Buka rak dan pilih kategori atau item yang diperlukan.",
          "Seret ke tujuan, tampilkan di Finder, atau bagikan; tangkapan yang disimpan dapat diekspor sebagai PNG.",
          "Pilih berkas atau folder dan pilih kompresi ZIP di menu konteks; arsip kembali ke rak.",
          "Pilih gambar di rak lalu ubah ukuran atau format; jalankan alat gambar dan hasil yang berhasil kembali ke rak.",
          "Pilih gambar, video, atau audio lalu impor ke pustaka media studio rekaman; proyek dan linimasa saat ini tetap dipertahankan.",
          "Transfer Jaringan Lokal aktif secara bawaan. Anda dapat menonaktifkannya di Pengaturan → Info → Lainnya → Rak. Di baki, klik kanan berkas, folder, atau tangkapan layar yang disimpan, atau buka Tindakan setelah memilih beberapa item. Pilih Transfer Jaringan Lokal, masukkan masa berlaku tautan antara 1 dan 60 menit (bawaan 10 menit), lalu klik Mulai Berbagi. Jendela berbagi terbuka di tengah layar tempat penunjuk berada dan tetap di tengah saat ukuran kontennya berubah.",
          "Klik Salin Tautan untuk membagikan URL. Gunakan iPhone, perangkat Android, atau PC Windows pada jaringan lokal tepercaya yang sama. Pindai kode QR atau buka tautan yang disalin di peramban, lalu klik Unduh. Folder atau beberapa item diunduh sebagai ZIP.",
          "Tautan dapat digunakan kembali hingga kedaluwarsa. Jika salah satu perangkat terputus dari jaringan lokal, tautan tidak dapat diakses. Tautan dapat berfungsi lagi jika kedua perangkat tersambung ke jaringan yang sama sebelum kedaluwarsa dan alamat Mac tetap sama. Klik tombol tutup pada bilah judul, tekan Esc, atau nonaktifkan fitur untuk mencabut tautan. Berkas dikirim melalui HTTP tanpa enkripsi.",
          "Klik “Kosongkan Rak” di bar alat rak dan konfirmasi untuk menghapus semua item. File asli tetap ada di Finder.",
          "Prasetel Jatuhkan aktif secara default. Atur di Pengaturan → Info → Lainnya → Rak. Beri nama prasetel lalu pilih salin ke folder, pindahkan ke folder, pindahkan ke Tempat Sampah, ZIP, konversi gambar, ubah ukuran gambar, konversi audio, atau Transfer Jaringan Lokal. Pilih folder tujuan untuk operasi yang menghasilkan berkas. Jatuhkan berkas ke prasetel di rak atau jendela yang muncul saat penunjuk digoyangkan, atau pilih berkas di rak lalu klik prasetel. Pindahkan dan Tempat Sampah hanya menerima berkas asli. Pemindahan ke Tempat Sampah meminta konfirmasi. Referensi di rak dihapus setelah pemindahan berhasil. Ukuran gambar diperkecil secara proporsional berdasarkan sisi terpanjang yang dipilih, gambar kecil tetap pada ukuran aslinya, lalu disimpan sebagai PNG. Audio dikonversi ke format pilihan dengan M4A sebagai default. Transfer Jaringan Lokal membuka jendela berbagi. Klik Mulai Berbagi untuk membuat tautan. Berkas tujuan yang sudah ada dipertahankan dan nama baru diberi nomor. Konversi dan pengubahan ukuran gambar memerlukan libvips dari Komponen Dependensi. Konversi audio memerlukan FFmpeg dan ffprobe."
        ],
        "shortcuts": "Seret dengan penunjuk. Gestur goyang diatur terpisah; tidak perlu pintasan tetap.",
        "permissions": "Pemilih file dan bookmark aman memberi akses ke file pilihan. Tangkapan perlu Perekaman Layar.",
        "output": "Referensi rak dan tangkapan layar disimpan secara lokal. Hasil prasetel memakai tujuan pilihan. Pindahkan mengubah lokasi berkas asli, dan Tempat Sampah memindahkan berkas asli ke sana. Arsip ZIP dari menu konteks dan hasil Alat Gambar yang berhasil kembali ke rak. Media impor ditambahkan ke pustaka proyek rekaman."
      },
      "weather": {
        "title": "Lihat cuaca terlengkap yang tersedia",
        "summary": "Periksa cuaca lokasi saat ini atau lokasi tersimpan dan lengkapi data yang belum tersedia.",
        "entry": "Island → Jadwal; Pengaturan → Cuaca.",
        "steps": [
          "Aktifkan Cuaca di Pengaturan → Fitur; cari dan simpan tempat lain di pengaturan cuaca.",
          "Buka Jadwal atau segarkan cuaca. Jika data belum lengkap, sumber lain mengisi bagian yang hilang berdasarkan hasil terlengkap.",
          "Jika sumber tambahan tidak tersedia, pertahankan informasi yang ada dan jangan tampilkan metrik yang belum diperoleh.",
          "Periksa sumber yang digunakan lewat tautan di bawah daftar cuaca; peringatan resmi diambil terpisah."
        ],
        "shortcuts": "Gunakan tombol penyegaran di Jadwal; tidak ada pintasan global tetap.",
        "permissions": "Lokasi saat ini memerlukan izin lokasi; tempat yang ditambahkan manual tidak. Cuaca dan peringatan memakai jaringan.",
        "output": "Cuaca disimpan dalam memori dan tempat tersimpan tetap lokal. Data parsial ditampilkan jika tidak dapat dilengkapi; prakiraan lebih lama dari satu jam disembunyikan."
      },
      "meeting": {
        "title": "Ikuti rapat dan simpan catatan",
        "summary": "Hubungkan rapat kalender dengan catatan konteks.",
        "entry": "Pulau → Agenda; aktifkan kalender dan catatan konteks di Pengaturan.",
        "steps": [
          "Buat atau buka acara dengan tautan rapat yang didukung dan waktu awal/akhir valid.",
          "Klik Gabung; hitung mundur muncul 10 menit sebelumnya.",
          "Buat, simpan, atau tautkan catatan dari acara; buka kembali lewat agenda atau rak."
        ],
        "shortcuts": "Gabung dan catatan memakai tombol. Di lokasi lain tahan tombol yang diatur lalu goyangkan; default Command.",
        "permissions": "Perlu akses kalender. Catatan jendela mungkin perlu Aksesibilitas; tangkapan terlampir perlu Perekaman Layar.",
        "output": "Catatan rapat ada dalam data rak lokal. Catatan cepat adalah fitur terpisah memakai Apple Notes."
      },
      "ai": {
        "title": "Hubungkan AI dan cek kuota",
        "summary": "Pantau tugas, pemakaian tercatat, dan kuota akun.",
        "entry": "Pengaturan → AI; pulau → Monitor AI.",
        "steps": [
          "Pengaturan → AI → Pemantauan Aktivitas dan Penggunaan hanya menampilkan agen terdeteksi dan membaca jalur lokalnya yang sudah ada. Sakelar penyedia mengatur pengumpulan aktivitas dan token; kuota akun diatur terpisah. Mematikan pemantauan AI menghentikan pekerjaan latar belakangnya.",
          "Sakelar kuota tetap dapat diatur tanpa kredensial. Status penyedia menjelaskan apakah pengguna perlu masuk atau memakai akun tertaut untuk penagihan. Instal aplikasi atau CLI sebelum mengaktifkan pemantauan. Simpan Cookie situs sebelum mengaktifkan kuota terkait. Pemantauan dan tampilan Gemini serta Claude/GPT di Antigravity tetap terpisah. Untuk Gemini App, simpan Cookie dari gemini.google.com/usage untuk akun Google mana pun yang ingin dipantau; Gemini CLI tetap independen. Delta dan Zed berbagi anggaran untuk model yang dihosting. Di bagian “Zed / Delta”, simpan Cookie dari dashboard.zed.dev untuk akun yang Anda gunakan di Delta. Cookie baru menggantikan Cookie sebelumnya dan menentukan akun yang dipantau untuk Zed dan Delta. Saat pemantauan kuota dimatikan, Pengaturan tetap menampilkan status masuk yang terdeteksi. GPT dan Codex memakai proksi di Pengaturan → Jaringan saat diaktifkan. Cursor tampil sebagai Grok Build dan tetap memakai pengaturan yang ada. Instal atau perbarui Antigravity CLI (agy) secara terpisah dari Gemini CLI. Periksa kuota agy di Antigravity. Copilot CLI dan Qoder dapat menggunakan sesi masuk lokal. Klik ikon kunci untuk mengizinkan akses ke akun atau wilayah yang dipilih. Antigravity.app diprioritaskan di atas Gemini.app saat keduanya berjalan, dan hanya beralih ke Gemini.app atau CLI agy jika Antigravity.app tidak tersedia. Kuota bulanan pihak ketiga Google AI Ultra yang terhubung tampil terpisah sebagai OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini, dan fx · Gemini (ikon kunci mendukung otorisasi Keychain fx); Amp · Gemini belum memiliki endpoint lokal terverifikasi. Percakapan Antigravity yang aktif (conversation_summaries.db, dengan pengelompokan subagen aktif ke obrolan induk) dan sesi OpenCode v2 (session_v2) dipantau langsung dari basis data SQLite lokal baca-saja.",
          "Lihat waktu sampel/reset dan peringatan; buka riwayat atau ekspor .xlsx. Centang “Internasional” dan “Tiongkok” secara terpisah pada baris Qoder yang sama. Judul, kolom input, dan tombol untuk setiap kredensial situs tetap dalam satu baris. Saat Anda menggulir, baris yang diperluas sedikit mengecil di tepi atas dan membesar di tepi bawah. “Kurangi Gerakan” menonaktifkan efek ini.",
          "Pemantauan AI menampilkan bot Rakazo Desktop yang sedang berjalan. Zisla mengimpor riwayat token dari instalasi lokal bawaan ke Pi meski aplikasi desktop ditutup. Grok Build mengimpor giliran yang selesai dari ~/.grok/sessions. Tanggal dan model asli dipertahankan tanpa menghitung penggunaan dua kali saat pemindaian diulang.",
          "Kartu status yang dikirim melalui zislactl langsung tampil di Beranda pulau, dengan tindakan cepat opsional. Gunakan card-update untuk memperbarui kartu dengan ID yang sama, card-list untuk melihat kartu aktif, dan card-remove untuk menghapus kartu. Kartu tetap terlihat sampai kedaluwarsa atau dihapus.",
          "Di Pengaturan → AI → CLI dan Skills, aktifkan pembaruan otomatis untuk CLI terpasang yang mendukung pemeriksaan versi sesuai kebutuhan. Di Skills, pilih tujuan dan “Symlink” atau “Salin berkas”; gunakan “Sinkronkan Skills Sekarang” untuk memperbarui salinan. Pembaruan otomatis CLI dan tujuan sinkronisasi dinonaktifkan pada konfigurasi baru. Sakelar tujuan sinkronisasi dan Skills yang ditemukan berada di ujung setiap baris.",
          "Tujuan sinkronisasi Skills mencakup direktori pengguna bawaan setiap Agent yang dikelola dan tetap nonaktif secara bawaan. GLM Coding berbagi Claude Code (~/.claude/skills). Grok menggunakan ~/.grok/skills; OpenCode menggunakan ~/.config/opencode/skills; Pi menggunakan ~/.pi/agent/skills.",
          "“Peringatan kuota rendah” bersifat sementara dan hilang otomatis. Agar kuota tetap terlihat, aktifkan “Informasi kuota yang selalu tampil” di Pengaturan → AI. Opsi ini tersedia untuk pulau di posisi khusus, serta Mode takik atau Posisi kamera dengan “Pulau mengambang saat diciutkan” diaktifkan. Tampilan kuota tetap aktif setelah tugas AI selesai.",
          "Opsi “Persetujuan & Balasan Cepat AI di Island” (Pengaturan → AI) nonaktif secara default. Saat diaktifkan, baris tugas AI yang menunggu (`blocked`) menampilkan kontrol Izinkan, Tolak, dan balasan cepat yang mengantrekan respons terstruktur secara lokal untuk hook `zislactl` tanpa membaca prompt atau isi jawaban. Gunakan response-poll dengan --consume untuk membaca keputusan, response-wait --id <id> --timeout <1-3600> di hook, dan response-clear untuk membersihkan entri lama."
        ],
        "shortcuts": "Pakai monitor atau Pengaturan, tanpa pintasan global tetap. zislactl memakai argumen yang terdokumentasi.",
        "permissions": "Deteksi lokal membaca status terstruktur. Kuota menghubungi penyedia; edit AI opsional memakai model atau CLI pilihan.",
        "output": "Tugas/pemakaian: ~/Library/Application Support/zisla/ai-state.sqlite. Kuota berasal dari penyedia, bukan perkiraan token; data hilang tetap tidak tersedia."
      },
      "orbit": {
        "title": "Orbit · Asisten desktop (nama sementara)",
        "summary": "Buat bot dengan percakapan jangka panjang, memori persisten, avatar gambar/GIF, suara, lampiran, jadwal, dan kontrol desktop otomatis.",
        "entry": "Aktifkan Orbit di Pengaturan → Plugin (nonaktif secara default), lalu buka halaman Orbit di Pulau Dinamis atau melalui Palet Perintah.",
        "steps": [
          "Buka editor bot. official.json bawaan menyediakan preset resmi offline; pilih preset untuk melihat sumber, avatar, dan instruksi sebelum menyimpan.",
          "Tambahkan jalur relatif atau tautan HTTPS langsung ke file .md di ~/Library/Application Support/zisla/Orbit/bots/third-party.json lalu klik Segarkan di editor. File .md jarak jauh hanya dimuat saat dipilih tanpa pengalihan.",
          "Sesuaikan nama, instruksi, Memori jangka panjang, dan avatar bawaan atau gambar/GIF kustom. Avatar beranimasi saat bekerja, dengan grup bilah samping (tanpa arsip atau halaman pengaturan terpisah), dan menghormati Kurangi Gerakan; memori dikirim di setiap pesan dan dapat diperbarui via `update_memory`.",
          "Isi “Tugas terjadwal” dan waktu, centang “Setiap hari” untuk mengulang setiap hari, lalu biarkan Zisla tetap berjalan. Pengarsipan menjeda jadwal.",
          "Gunakan + untuk “Tambah lampiran” (gambar, PDF, atau teks UTF-8), “Cuplikan Aplikasi” (gambar jendela depan dan teks Aksesibilitas), “Pilih Cuplikan” (pemilih menempel bergaya Glider), memulai “Obrolan suara” (mengirim setelah jeda), atau “Catatan Rapat” (transkrip tetap di draf).",
          "Pilih model di bawah kolom teks. Gunakan + di kiri untuk lampiran, Cuplikan Aplikasi, dan Pilih Cuplikan (pemilih menempel bergaya Glider), serta mikrofon di sebelah tombol Kirim untuk mendikte (⌘D). Pintasan bawaan Cuplikan Aplikasi: tekan U tiga kali untuk Luma dan tekan R tiga kali untuk Orbit. Rekam ulang di pengaturan Luma atau Orbit (tombol biasa tunggal aktif lewat ketuk tiga kali, tombol pengubah tunggal lewat ketuk dua kali, dan kombinasi tombol aktif saat ditekan; pintasan tombol tunggal memerlukan Pemantauan Input, dan tombol yang ditekan tetap diketik ke aplikasi di depan). Cuplikan memerlukan Perekaman Layar, dan teks Aksesibilitas (AX) memerlukan Aksesibilitas. Kolom membesar dari 1 hingga 5 baris, lalu teks dapat digulir di dalamnya.",
          "Saat tugas perlu mengontrol desktop, bot otomatis memanggil `operate_mac` sesuai mode izinnya: memakai Glider jika aktif dan terkonfigurasi, atau Computer Use bawaan dengan model bot saat Glider nonaktif.",
          "Model dan kontrol: Luma dan Orbit berjalan penuh di Swift HTTP buatan sendiri, mendukung model lokal serta 4 protokol jarak jauh (Kompatibel OpenAI, OpenAI Responses, Kompatibel Anthropic, Kompatibel Gemini). Editor bergaya Magpie menyediakan deteksi protokol, model uji, uji per model, daftar multimodel, ikon kustom/otomatis, tampilkan/sembunyikan kunci API, dan deteksi jendela konteks; tiap obrolan dapat mengatur penalaran (atau nonaktif), ukuran konteks, dan 3 mode izin. Di “Gerbang lokal”, pilih CC Switch (15721) atau magpie (3425), segarkan daftar, atau isi nama model; Zisla tidak menyalin kredensial."
        ],
        "shortcuts": "⌘D mengubah Input Suara; ⌘N Bot baru; ⌘Return kirim; Esc hentikan generasi.",
        "permissions": "Suara memerlukan mikrofon dan pengenalan ucapan. Cuplikan Aplikasi, Pilih Cuplikan, Glider, dan Computer Use bawaan (`operate_mac`) memerlukan Perekaman Layar dan Aksesibilitas; pintasan Cuplikan Aplikasi dengan tombol tunggal juga memerlukan Pemantauan Input. Pesan, memori, dan lampiran dikirim ke model yang dipilih.",
        "output": "Bot, percakapan, avatar, dan memori disimpan lokal di SQLite pada ~/Library/Application Support/zisla/Orbit/bots.sqlite, terpisah dari Luma/sessions.sqlite. Preset kustom berada di ~/Library/Application Support/zisla/Orbit/bots/third-party.json. Orbit tidak memiliki arsip; Pengaturan → Orbit mengatur pintasan Cuplikan Aplikasi, dan menghapus grup memindahkan bot kembali ke Tanpa grup."
      },
      "media-tools": {
        "title": "Proses gambar, audio, dan PDF",
        "summary": "Gunakan alat lokal mandiri pada file contoh.",
        "entry": "Pengaturan → Alat Gambar / Audio / PDF.",
        "steps": [
          "Tambahkan gambar, pilih operasi dan opsi, jalankan lalu ekspor hasil atau ZIP.",
          "Pilih gambar di rak lalu ubah ukuran atau format; jalankan alat gambar dan hasil yang berhasil kembali ke rak.",
          "Pasang FFmpeg dan ffprobe di komponen, tambahkan audio, pilih potong atau campur lalu file atau folder keluaran. Saat daftar operasi digulir, label dan ikon mengecil di bagian atas dan membesar di bagian bawah.",
          "Tambahkan PDF sesuai urutan, jalankan dan simpan. Konversi Office perlu LibreOffice atau OpenOffice lokal."
        ],
        "shortcuts": "Tombol alat; tanpa pintasan global tetap.",
        "permissions": "Pemilih file memberi akses ke file dan folder pilihan. Proses lokal; memasang komponen mengunduhnya.",
        "output": "Default baru: gambar ~/Downloads/picture, PDF ~/Downloads/pdf, diatur terpisah. Audio memakai dialog ekspor."
      },
      "daily-briefing": {
        "title": "Buat ringkasan harian",
        "summary": "Pratinjau statistik sebelum ekspor PNG.",
        "entry": "Pengaturan → Ringkasan harian.",
        "steps": [
          "Pilih templat dan statistik.",
          "Buka pratinjau, periksa data tersedia dan folder keluaran.",
          "Ekspor hari ini atau aktifkan ekspor harian dan waktunya."
        ],
        "shortcuts": "Tombol Pratinjau dan Ekspor; tanpa pintasan tetap.",
        "permissions": "Aktifkan fitur statistik terkait. Riwayat Durasi Layar mungkin perlu Akses Disk Penuh; kuota menghubungi penyedia.",
        "output": "PNG di folder ringkasan; default baru ~/Downloads/daily. Data hilang bukan nol terukur."
      },
      "desktop": {
        "title": "Pratinjau jendela dan buat catatan konteks",
        "summary": "Pindah ke jendela lalu tinggalkan catatan lokasinya.",
        "entry": "Pengaturan → Pratinjau jendela / Catatan konteks; Dock, Command+Tab dan rak.",
        "steps": [
          "Aktifkan pratinjau dan izin, arahkan ke aplikasi Dock atau pakai Command+Tab lalu klik kartu.",
          "Di halaman, jendela atau desktop contoh, tahan tombol pilihan dan goyangkan; tulis lalu simpan.",
          "Kembali ke lokasi atau buka dari rak; tambah pengingat berkala atau tangkapan jendela bila perlu."
        ],
        "shortcuts": "Command+Tab beralih aplikasi. Catatan default menahan Command, bisa diubah.",
        "permissions": "Pratinjau perlu Aksesibilitas dan Perekaman Layar. Deteksi jendela memakai Aksesibilitas; tangkapan lampiran Perekaman Layar.",
        "output": "Catatan dan gambar dalam data rak lokal di ~/Library/Application Support/zisla."
      },
      "timed-idle-sleep": {
        "title": "Timer Mac dan Layar Tetap Aktif",
        "summary": "Jaga layar tetap menyala dan cegah Mac tidur saat tidak aktif atau saat penutupnya tertutup, selama waktu yang Anda pilih.",
        "entry": "Pengaturan → Fitur → Alat dan pemantauan",
        "steps": [
          "Aktifkan “Kotak Alat” untuk memakai “Timer Mac dan Layar Tetap Aktif”; tidak ada sakelar terpisah.",
          "Buka Kotak Alat dan klik “Timer Mac dan Layar Tetap Aktif”. Atur durasinya dan klik “Mulai”. Durasi bawaan adalah 30 menit.",
          "Lihat waktu tersisa di Kotak Alat. Timer menjaga layar tetap menyala dan mencegah Mac tidur saat tidak aktif atau saat penutupnya tertutup, meskipun Anda mematikan “Tetap Nyala”. Klik × untuk mengakhiri lebih awal atau tunggu hingga waktunya habis."
        ],
        "shortcuts": "Tekan Return di kolom durasi untuk memulai.",
        "permissions": "Berikan izin administrator jika diminta. Layar bawaan dapat mati saat penutup ditutup.",
        "output": "Timer memulihkan pengaturan tidur yang diubahnya saat waktunya habis, saat dibatalkan, saat fitur dinonaktifkan, atau saat Anda keluar dari zisla jika “Tetap Nyala” nonaktif. Permintaan daya lain tetap aktif selama aplikasi berjalan. “Tetap Nyala” dapat membuat pengaturan tidur sistem tetap nonaktif setelah aplikasi ditutup."
      },
      "desktop-pins": {
        "title": "Sematan Desktop",
        "summary": "Tampilkan item dari rak, riwayat clipboard, catatan cepat, dan kalender di desktop.",
        "entry": "Pengaturan → Fitur → Jendela → Sematan Desktop",
        "steps": [
          "Klik kanan item di “Rak”, “Riwayat clipboard”, “Catatan Cepat”, atau “Acara Kalender”, lalu pilih “Sematkan ke Desktop”.",
          "Seret kartu dari bagian atasnya. Seret pegangan di sudut kanan bawah atau tepi kartu untuk mengubah ukurannya. Gambar mempertahankan proporsi aslinya. Seret pratinjau file yang disematkan ke Finder atau aplikasi lain. Pilih teks di kartu dan tekan Command+C untuk menyalinnya. Klik kartu untuk menyorotnya. Klik area kosong di desktop untuk menyorot semua kartu. Saat kembali ke jendela aplikasi dengan transparansi aktif, kartu memakai Liquid Glass di macOS 26 atau lebih baru dan efek kaca buram di versi terdahulu. Pratinjau ringkas menampilkan awal dan akhir teks. Klik kartu lalu gulir di dalamnya untuk membaca teks panjang secara utuh. Pilih “Edit” untuk mengubah isi lengkap.",
          "Pilih “Selalu di atas” agar kartu tetap di depan jendela aplikasi. Pilih “Jangan tampilkan di atas” untuk mengembalikannya ke desktop. Pilih “Tutup” untuk menghapus kartu dari desktop. Nonaktifkan “Sematan Desktop” untuk menyembunyikan semua kartu. Aktifkan kembali untuk menampilkannya."
        ],
        "shortcuts": "Saat mengedit teks pada kartu, tekan Command+S atau Command+Return untuk menyimpan atau Esc untuk membatalkan. Tekan Command+C untuk menyalin dan Command+V untuk menempel. Urungkan dengan Command+Z dan ulangi dengan Command+Shift+Z. Tekan Command+W untuk menutup kartu.",
        "permissions": "Menggunakan izin yang sudah tersedia untuk Catatan, Kalender, dan Pengingat.",
        "output": "Menyimpan perubahan pada kartu clipboard memperbarui kartu dan menambahkan entri baru ke riwayat. Perubahan teks rak, catatan cepat, dan kalender disimpan pada item asli. Gambar, video, dan file lain hanya dapat dilihat."
      },
      "playback": {
        "title": "Pilih pemutaran dan campur volume aplikasi",
        "summary": "Pilih keluaran dan atur aplikasi yang berbunyi.",
        "entry": "Area media → Perangkat keluaran; Pengaturan → Sumber media; pulau → Mixer.",
        "steps": [
          "Putar audio contoh dan pilih keluaran tersedia.",
          "Pilih sumber otomatis atau pemutar favorit, atur interval lompat (5, 10, 15, 30, 60 detik, atau nonaktif; bawaan 15 detik), lalu uji tombol pemutaran dan lompat.",
          "Di macOS 14.4+, buka mixer, izinkan Perekaman Audio Sistem lalu atur atau bisukan aplikasi."
        ],
        "shortcuts": "Tombol dan penggeser; tanpa pintasan tetap.",
        "permissions": "Mixer perlu macOS 14.4+ dan Perekaman Audio Sistem. Perangkat tergantung koneksi; Bluetooth mungkin perlu izin.",
        "output": "Keluaran adalah pilihan sistem. Volume aplikasi diingat lokal; tidak mengekspor file."
      },
      "system-av": {
        "title": "Kontrol audio dan video sistem",
        "summary": "Atur volume keluaran dan kecerahan dari kontrol berdampingan di mixer pulau, atau bisukan mikrofon default. Peringatan penggunaan kamera dan mikrofon muncul saat pulau diciutkan. Saat aplikasi lain menggunakan mikrofon yang dibisukan, pulau menampilkan status bisu mikrofon sesaat. Setiap aplikasi menampilkan ikon, nama, penggeser volume, dan tombol bisukan dalam satu baris. Layar eksternal menampilkan volume di kiri dan kecerahan di kanan pada baris yang sama.",
        "entry": "Pengaturan → Pengaturan Audio dan Video Sistem",
        "steps": [
          "Semua sakelar aktif secara default. Gunakan Pengaturan → Fitur → Mixer volume aplikasi untuk mengaktifkan atau menonaktifkan seluruh fitur. Gunakan halaman ini untuk mengelola setiap kontrol, termasuk Volume Aplikasi.",
          "Aktifkan DDC/CI dari menu layar eksternal. Mixer hanya menampilkan kontrol kecerahan dan volume speaker yang didukung layar serta sambungannya.",
          "Di Gaya Tampilan, pilih Menciut atau Terbuka Ringkas untuk indikator volume dan kecerahan. Lampu latar papan ketik dan Caps Lock memiliki sakelar terpisah. macOS menangani tombol jika indikator pulau tidak tersedia. Saat lampu latar papan ketik diatur, pulau menampilkan kecerahannya. Papan ketik harus mendukung pembacaan tingkat lampu latar. Saat Caps Lock dialihkan, pulau menampilkan status aktif atau nonaktif. Indikator volume dan kecerahan mengikuti prioritas «Petunjuk sementara». Indikator ini menggantikan sementara konten yang diciutkan dengan prioritas lebih rendah di layar tujuan, lalu memulihkannya setelah indikator selesai ditampilkan. Mode takik dan Mode Dynamic Island didukung."
        ],
        "shortcuts": "Tekan Control–Option–Command–X untuk membisukan atau menyalakan kembali mikrofon. Rekam pintasan baru di bagian yang sama. Pintasan yang tersimpan tetap dipertahankan.",
        "permissions": "Mengganti HUD volume dan kecerahan memerlukan Pemantauan Input dan Aksesibilitas. Indikator papan ketik memerlukan Pemantauan Input. Mixer per aplikasi menggunakan Perekaman Audio Sistem. Lihat status izin dan buka Pengaturan Sistem melalui Pengaturan → Izin.",
        "output": "Peringatan hanya membaca status aktivitas. Ikon mikrofon merah bergaris menegaskan bahwa perangkat input default dibisukan. Dengan mixer terbuka dan kontrol bisukan mikrofon aktif, izin mikrofon yang sudah diberikan memungkinkan pengukur volume horizontal yang menyala mengikuti kerasnya suara dengan tanda yang belum tercapai tetap abu-abu. Pengambilan berhenti saat halaman ditutup, kontrol dinonaktifkan, mikrofon dibisukan, layar dikunci, atau izin dicabut. Audio tidak disimpan. Pengukur mengisi lebar baris yang tersedia dengan garis-garis sempit. Gunakan ikon mikrofon untuk membisukan atau menyalakan kembali mikrofon. Peringatan penggunaan mikrofon menampilkan ikon putih di kiri dan hanya “Digunakan” di kanan, tanpa tombol tutup. Gangguan singkat pada status aktivitas tidak mengulang peringatan. Saat island terbuka, konfirmasi bisukan atau aktifkan mikrofon muncul di dalamnya. Indikator mikrofon menunjukkan status masukan: mati saat dibisukan dan aktif saat suara diaktifkan kembali."
      }
    },
    "workflowsTitle": "Demo alur singkat",
    "workflows": {
      "copy-next": {
        "title": "Cari, salin, dan gunakan lagi",
        "steps": [
          "Cari kata contoh “brew” dalam riwayat.",
          "Salin item yang cocok.",
          "Tempel di aplikasi tujuan. Cuplikan memperlihatkan pencarian dan penyalinan; salinan baru punya tindakan cepat terpisah."
        ]
      },
      "drop-output": {
        "title": "Taruh file dan siapkan keluaran",
        "steps": [
          "Seret gambar contoh dari Finder ke rak atas.",
          "Buka rak dan pilih gambar.",
          "Seret ke tujuan atau simpan tangkapan sebagai PNG. Cuplikan memperlihatkan penempatan ke rak."
        ]
      },
      "meeting-note": {
        "title": "Dari rapat ke catatan",
        "steps": [
          "Buka rapat dengan tautan gabungnya.",
          "Pilih Catatan rapat baru atau Tautkan catatan lama.",
          "Simpan dan buka kembali dari acara atau rak. Cuplikan memperlihatkan pembuatan dan penautan."
        ]
      }
    },
    "excerptLabel": "Putar cuplikan",
    "guideLinkLabel": "Baca panduan",
    "videoNotice": "Cuplikan dari tur fitur yang sudah ada dengan data demo. Teks dalam video berbahasa Inggris; langkah di sini memakai bahasa pilihan. Tur lengkap 2:40 dan kredit musik ada di bawah.",
    "preferencesTitle": "Preferensi berguna",
    "preferences": [
      "Di Pengaturan → Notifikasi dan Kesehatan, aktifkan “Tampilkan island saat tidak aktif” agar island dengan material tampilan ciut yang dipilih muncul saat tidak ada aktivitas dalam mode takik atau di posisi kamera. Nonaktifkan opsi ini untuk menyembunyikannya saat tidak aktif. Island di posisi khusus tetap terlihat. Jika tata letak layar berbeda, pengaturan mencantumkan layar tempat opsi ini berlaku.",
      "Di Pengaturan → Pet, lihat pratinjau peliharaan bawaan dan yang diimpor. Mode Peliharaan tetap menampilkan satu peliharaan. Rotasi acak mengundi dari semua peliharaan kecuali Anda membatasi Daftar undian. Secara bawaan, undian berlangsung pada tengah malam waktu setempat. Pilih Kustom pada Interval pergantian untuk mengatur durasi dari 1 detik hingga 99:59:59. Nilai awalnya 1 jam. Lihat pratinjau bingkai pertama sebelum mengimpor peliharaan. Peliharaan selalu terlihat dalam kisi 6 kolom, dengan peliharaan impor di depan dan gulir vertikal di dalam area setinggi 300 poin. Impor peliharaan dari bagian atas area ini dan hapus peliharaan impor melalui kartunya. Kartu yang dipilih memakai permukaan Liquid Glass netral yang sama dengan pengaturan tampilan. Bilah gulir internal tetap terlihat, dan tepi atas serta bawah memakai efek pemudaran dan skala yang sama dengan halaman pengaturan. Dalam rotasi acak, Interval pergantian berada tepat di bawah Mode peliharaan, diikuti pilihan sisi. Dalam rotasi acak, Pilih Semua berubah menjadi Batalkan Pilih Semua saat semua peliharaan dipilih. Mengosongkan pilihan menyembunyikan peliharaan sampai Anda memilihnya lagi.",
      "Aktifkan goyang saat menyeret untuk menampilkan rak. Catatan konteks memakai tombol tahan tersendiri.",
      "Pilih keluaran audio di area media dan sumber otomatis atau pemutar favorit di Pengaturan. Ini tidak membagi perangkat berbeda per aplikasi.",
      "Suara tombol dan statistik ketikan berdiri sendiri dan memakai Pemantauan Input. Mixer aplikasi perlu macOS 14.4+ dan Perekaman Audio Sistem.",
      "Ringkasan harian menawarkan 8 templat, pratinjau, serta ekspor PNG manual atau harian dengan folder terpisah.",
      "Di Pengaturan → Informasi Sistem, aktifkan “Terpisah”, “Gabungan” (dua baris), atau keduanya. “Ikon Status Gabungan” menyatukan baterai, Wi-Fi, dan metrik langsung; klik untuk membuka pemantauan sistem. Pulau dengan posisi khusus juga dapat menampilkan ikon ini.",
      "Di Pengaturan → Jaringan, aktifkan proksi http, https, socks5, atau socks5h untuk perintah dan pemeriksaan pembaruan CLI AI, pengelolaan dependensi dan alat rekomendasi, serta unduhan media. Status koneksi memeriksa host dan port proksi. Saat proksi ini aktif, permintaan kuota GPT dan Codex juga menggunakannya.",
      "Saat Pengaturan dibuka, bilah gulir tipis muncul jika isi bilah samping melebihi area yang terlihat. Bilah gulir tetap tersembunyi jika seluruh isi muat di area tersebut. Pilih Keluar di bagian bawah bilah samping Pengaturan. Statistik pengetikan dan aktivitas ringkasan harian yang tertunda disimpan sebelum aplikasi ditutup. Jika penyimpanan gagal, aplikasi tetap terbuka agar Anda dapat mencoba lagi.",
      "Pemantauan aktivitas AI melepaskan memori sementara setelah setiap proses detektor, termasuk saat gagal. Menonaktifkan animasi tutup menghentikan polling sensor; deteksi media dan mixer aplikasi berbagi pemantauan pemutaran. Baterai aksesori, katalog aplikasi, dan kalender diperbarui setiap 180 detik dengan jadwal berselang. Pengingat mengikuti interval pilihan, 45 menit secara bawaan, dan merespons peristiwa bangun serta penguncian.",
      "Pembersihan melewati item yang dipastikan tidak ada dan mencoba ulang pemindahan ke Sampah yang terinterupsi sekali setelah pemeriksaan keamanan. Kegagalan akses tetap terlihat.",
      "Pembersihan mengecualikan item terlindung dari penghapusan, berkas komunikasi seperti soket, dan direktori tidak dapat diakses milik akun lain. Akses Disk Penuh tidak menghapus batasan ini. Direktori terlindung tidak dikosongkan secara rekursif; kegagalan akses nyata tetap terlihat.",
      "Jika pembersihan menemui kesalahan akses, aplikasi memeriksa status Akses Disk Penuh saat ini sebelum menampilkan asisten izin. Izin yang sudah diberikan tidak memicu permintaan ulang; kesalahan berkas tetap terlihat dalam hasil pembersihan.",
      "Saat keluar, statistik pengetikan dan aktivitas ringkasan harian disimpan tanpa menunggu penghentian perangkat keras mixer aplikasi yang macet. Menonaktifkan mixer saat zisla tetap terbuka masih memulihkan pemutaran sebelum operasi selesai.",
      "Klik dua kali isi item riwayat papan klip untuk menyalinnya; tanda centang muncul sesaat pada barisnya. Trackpad Force Touch juga dapat memberi umpan balik haptik ringan. Menambah atau menghapus favorit menampilkan konfirmasi singkat di bagian atas, termasuk saat favorit terakhir menghilang. Catatan Cepat memakai pilihan kaca bergerak yang sama dengan bilah samping Pengaturan. Tombol aksi datar menampilkan latar dan mengecil saat ditekan; persentase volume mixer yang tidak dibisukan memakai teks lebih kontras. Filter papan klip berada di tengah bilah judul. Dalam mode Liquid Glass, menyeretnya menampilkan pembiasan warna yang sama seperti di Pengaturan. Halaman langsung muncul saat pulau diperluas, sedangkan pergantian modul tetap memakai efek geser dan pudar. Gelombang warna lembut pada panel baterai menunjukkan arah aliran daya. Saat Kurangi Gerakan aktif, aliran tetap diam sementara nilai diperbarui, dan tombol tetap menampilkan latar tekan tanpa berubah ukuran. Jika pencarian nama tempat gagal setelah lokasi diperoleh, cuaca mempertahankan koordinat; pembatalan tetap menghentikan permintaan."
    ]
  },
  download: {
    eyebrow: 'SIAP SAAT ANDA SIAP',
    title: 'Unduh zisla',
    copy: 'Untuk Mac Apple Silicon. Versi, arsitektur lain, dan checksum tersedia di halaman rilis. Setelah memasang, Sparkle memverifikasi tanda tangan terlebih dahulu, lalu mengunduh, memasang, dan memulai ulang sesuai pengaturan Anda; pembaruan mempertahankan izin yang sudah diberikan. Pengaturan → Umpan Balik dan Pembaruan menyatukan umpan balik, tautan GitHub dan Gitee, kebijakan pembaruan, informasi versi, serta tindakan pembaruan. Linimasa catatan rilis di halaman ini menampilkan 3 versi per halaman, dengan teks mengikuti bahasa yang dipilih dari 17 bahasa. Setelah pembaruan selesai, hanya muncul pemberitahuan singkat; buka halaman ini untuk membaca catatan, tanpa jendela catatan yang terbuka otomatis saat aplikasi dimulai. Klik × untuk membatalkan unduhan. Setelah pembaruan siap, pilih “Mulai ulang untuk menyelesaikan pembaruan”. Pilih “Periksa Pembaruan” pada kontrol ringkas di halaman ini, lalu “Unduh pembaruan” jika versi baru ditemukan; pemeriksaan, progres unduhan, dan mulai ulang tetap di halaman ini tanpa jendela pembaruan terpisah.',
    primaryCta: 'Unduh',
    primaryCtaAriaLabel: 'Unduh zisla',
    releaseCta: 'Lihat rilis',
    releaseCtaAriaLabel: 'Lihat detail rilis di GitHub',
    brewMono: 'HOMEBREW / SATU PERINTAH',
    brewNote: 'Sparkle memperbarui zisla sendiri, jadi brew upgrade hanya mengganti aplikasi bila salinan terpasang benar-benar lebih lama daripada versi di tap — sejak Homebrew 5.1.6 yang dibaca adalah versi di dalam aplikasi itu sendiri. Menyebut cask secara eksplisit, seperti brew upgrade --cask zisla, berpatokan pada catatan pemasangan Homebrew dan bisa mengembalikanmu ke versi tap setelah pembaruan lewat Sparkle. Tap hanya menyediakan versi stabil. Tap ini milik pihak ketiga dan aplikasinya belum dinotarisasi, jadi peluncuran pertama perlu memilih "Buka Saja" di Pengaturan Sistem → Privasi & Keamanan.',
    copyBrewCommandAriaLabel: 'Salin perintah pemasangan Homebrew',
    notes: {
      system: { term: 'Sistem', value: 'macOS 14 atau lebih baru · Konfigurasi yang didukung: Mac Apple Silicon' },
      install: { term: 'Pasang', value: 'Pasang DMG lalu seret ke Applications' },
      package: { term: 'Paket', value: 'Apple Silicon (arm64) · DMG' },
      architectures: { term: 'Arsitektur lain', value: 'Halaman rilis' },
      mirror: { term: 'Mirror', value: 'Gitee Releases' },
    },
  },
  changelog: {
    releaseNotes: {
      'v0.1.28': [
        "Buka teleprompter yang selalu di depan dari bilah perekaman. Pindahkan atau ubah ukurannya, atur kecepatan gulir, ukuran teks, jarak baris dan opasitas, atau cerminkan teks. Perekaman teleprompter nonaktif secara bawaan.",
        "Penyamaran cerdas menemukan jenis teks sensitif yang dipilih di Mac ini dan menutupinya dengan buram atau mosaik yang dapat diatur. Periksa tanda sebelum membagikan tangkapan layar.",
        "Dynamic Island menampilkan item antrean tempel berikutnya dan jumlah yang tersisa. Riwayat papan klip memakai bilah gulir bertumpuk, kembali ke atas saat berganti halaman dan menganimasikan penghapusan satu entri.",
        "Pantau kuota Delta melalui anggaran bersama Zed. Simpan Cookie akun dari dashboard.zed.dev pada Zed / Delta; menggantinya mengubah akun yang dipantau untuk kedua aplikasi.",
        "Pemilih memakai kontrol Liquid Glass ringkas yang dapat diseret. Penyalinan menampilkan centang dan umpan balik haptik pada trackpad yang mendukung; favorit menampilkan konfirmasi. Pilihan catatan memakai kaca yang bergerak, sedangkan tombol dan aliran daya mengikuti Kurangi Gerakan.",
        "Alat gambar dan audio menampilkan animasi sesuai operasi yang dipilih. Perbesar perbandingan gambar untuk memeriksa detail dan gulir operasi audio tanpa memotong item terakhir.",
        "Item sementara papan klip memakai nama yang lebih jelas dan salinan Unicode dengan byte berbeda tetap disimpan terpisah. Judul Catatan Cepat yang dipilih tetap putih. Shelf memperbaiki crash dan folder ganda setelah memuat ulang penanda.",
        "Ekspor rekaman berhenti di akhir media dan mengikuti pembatalan. Unduhan mempertahankan berkas hasil saat penggabungan aliran. Penanganan waktu media, cadangan lokasi cuaca dan diagnostik terjemahan lebih andal.",
        "Pemantauan saat diam, cache ikon dan pembaruan hitung mundur mengurangi pekerjaan latar belakang. Ringkasan harian mempertahankan waktu layar bertingkat; statistik pengetikan dan berkas sesi AI parsial mempertahankan perilaku percobaan ulang.",
        "Situs menjeda partikel di luar layar dan mengikuti Kurangi Gerakan. Navigasi bantuan mengikuti panduan yang terlihat, dan pengantar yang dijeda digambar ulang setelah ukuran berubah.",
      ],
      'v0.1.27': [
        'Tekan ⇧⌘S untuk mencari modul, pengaturan, dan alat. Palet perintah juga dapat menjalankan Pintasan Apple dan mengirim pertanyaan ke CLI AI yang telah diatur.',
        'Bagikan berkas dari rak di jaringan yang sama lewat kode QR atau tautan yang berlaku 1–60 menit. Seret berkas ke preset untuk memindahkan, mengompresi, atau mengonversinya.',
        'Tempel teks, gambar, dan berkas sesuai urutan penyalinan, termasuk duplikat. Tindakan cepat mencari kata yang disalin dalam catatan cepat dan riwayat papan klip.',
        'Pilih material pulau yang diciutkan per layar. Di takik atau kamera, sembunyikan pulau saat menganggur atau tampilkan unduhan dan kuota di kedua sisi. Gaya skeuomorfik dilengkapi pewaktu mekanis.',
        'Lanjutkan penyuntingan tangkapan layar di rak atau sejajarkan area dengan gambar yang disematkan. Gunakan panah meruncing atau Control+C dengan persegi panjang atau penyorot untuk memilih beberapa baris. Pemilih warna menampilkan pintasan salin.',
        'Ulangi tanda air berupa teks atau gambar di seluruh foto dan PDF. Tautan internal PDF tetap menuju lokasi semula. Sertakan pulau saat merekam layar atau area tertentu.',
        'Atur volume dan kecerahan atau bisukan mikrofon bawaan di mixer. Cegah Mac tertidur untuk waktu tertentu. Pemutar menampilkan semua artis dan lirik tersinkron.',
        'Pasang plugin lokal dari folder atau ZIP. Gunakan zislactl untuk menampilkan kartu status dengan tindakan di Beranda. Sinkronkan Skills ke semua agen yang dikelola.',
        'Pilih apakah kuota selalu terlihat. Monitor AI kembali menampilkan penggunaan Rakazo dan Grok Build serta memberi lebih banyak ruang untuk tugas.',
        'Saat pertama dibuka, langit berubah dari pagi hingga malam. Pengingat menyesuaikan waktu. Kini tersedia riwayat versi multibahasa dan pemberitahuan singkat setelah pembaruan.',
        'Pulau membuka dan menutup lebih mulus. Pemeriksaan latar belakang dan penggunaan memori berkurang. Pengembang dapat merekam metrik CPU, memori, disk, jaringan, dan utas dalam JSONL.',
      ],
      'v0.1.26': [
        'Sematkan item rak, riwayat clipboard, catatan cepat, atau acara kalender ke desktop. Pindahkan atau ubah ukuran kartu, edit teks yang didukung, atau tempatkan kartu di atas jendela aplikasi.',
        'Temukan gambar clipboard dari teks yang dikenali di Mac. Buat ZIP dari pilihan di rak, ubah ukuran atau format gambar, atau kirim media ke studio perekaman.',
        'Atur mode dan posisi pulau untuk setiap layar atau sembunyikan di layar tertentu. Gunakan Command+Panah Kiri atau Command+Panah Kanan untuk berpindah di antara modul yang terlihat. Transisi pudar tampil saat Kurangi Gerakan dimatikan. Di Catatan Cepat, Command+Panah Atas berpindah dari catatan pertama ke terakhir, dan Command+Panah Bawah dari terakhir ke pertama.',
        'Jalankan beberapa hitung mundur bernama bersama Pomodoro. Jeda, lanjutkan, atau batalkan masing-masing. Saat pulau diringkas, ikon matahari menandakan layar tetap menyala, dan laptop menandakan tidur saat tidak aktif dicegah.',
        'Lihat pratinjau hewan peliharaan dan pilih satu hewan tetap atau kelompok untuk dipilih secara acak pada tengah malam setempat atau pada interval khusus.',
        'Pantau kuota Gemini dan Claude/GPT di Antigravity secara terpisah. Kuota chat Gemini App terpisah dari Gemini CLI. Riwayat token memulihkan penggunaan dari Antigravity, log lokal Gemini CLI, dan sesi Codex yang diarsipkan.',
        'Tindakan Cepat menambahkan Pencarian Yuanbao. Untuk pengaturan baru, Pencarian Yuanbao menjadi bawaan jika wilayah macOS adalah Tiongkok daratan. Wilayah lain menggunakan Google. Pembaruan mempertahankan mesin pencari yang tersimpan.',
        'Cuaca melengkapi data dari sumber lain dan menampilkan waktu di sebelah tombol muat ulang. Mail tetap dapat digunakan saat diperbarui di latar belakang. Pulau tetap responsif saat QQ Music dijeda.',
        'Kartu unduhan mengabaikan peristiwa lama dan berkas sistem sementara. Pulau terbuka di ruang layar penuh yang aktif. Pembersihan disk menemukan lebih banyak cadangan tugas agen dan duplikat tersembunyi. Statistik pengetikan mengurangi pemrosesan setiap ketukan.',
        'Situs web menyediakan panduan langkah demi langkah dalam 17 bahasa dan video perkenalan dua menit yang diperbarui.',
      ],
      'v0.1.25': [
        'Mulai pembersihan berkas yang tidak diperlukan dari utilitas dengan pengaturan yang sudah ada. Progres dan hasil muncul di island; pesan hasil AI tetap terbaca sebelum informasi pembersihan kembali ditampilkan.',
        'Isi tangkapan layar yang disematkan mengikuti ukuran bingkainya saat menggunakan bilah alat, trackpad, atau sudut gambar, termasuk gambar HDR.',
        'Daftar cuaca menampilkan satu waktu pembaruan dan mengelompokkan sumber tanpa entri berulang.',
        'Statistik pengetikan kembali menampilkan bilah gulir vertikal dan dasbor tetap berada dalam area yang terlihat.',
        'Alat audio menyesuaikan area pengaturan yang terlihat, dengan pengguliran terpisah untuk daftar operasi dan panel penyuntingan.',
        'Mixer volume aplikasi menyembunyikan sumber audio yang tidak aktif, mempertahankan kontrol volume dan bisu yang tersimpan, serta memungkinkan percobaan ulang jika deteksi audio gagal.',
      ],
      'v0.1.24': [
        'Riwayat Clipboard dapat mencari dan mengelompokkan entri berdasarkan aplikasi sumber. Tindakan Cepat mengenali perintah yang berisi here-document.',
        'Pembersihan sistem dapat berjalan di latar belakang dengan progres dan hasil di pulau. Pembersihan Disk menemukan instalasi aplikasi duplikat dan sisa pembaruan aplikasi.',
        'Lokasi Penyimpanan dapat memulihkan semua folder keluaran ke lokasi bawaan. Kelompok pengaturan dan urutan halaman ditata ulang.',
        'Rekam HDR pada perangkat yang didukung. Pengenalan teks, terjemahan, dan pratinjau HDR tangkapan layar dipulihkan; penyesuaian tangkapan ke jendela juga mencakup jendela pengaturan.',
        'Catatan cepat mendukung navigasi dengan Command dan tombol panah. Teks yang ditempel mempertahankan tipografi asli teks utama.',
        'Pengaturan kuota AI mendukung wilayah terpisah. Riwayat penggunaan harian dan warna sisa kuota tetap konsisten pada kartu yang diperluas dan pemberitahuan ringkas. Giliran Kimi yang dibatalkan menghapus kesalahan, dan penyegaran langganan dibatalkan sebelum membaca kredensial.',
        'Pratinjau jendela menyaring jendela tertutup dan duplikat, mengikuti identitas jendela saat memakai jalur cadangan, dan tetap tersembunyi selama menu konteks Dock terbuka.',
        'Pemantauan media menyegarkan sumber lama dan mengakhiri aktivitas audio setelah sampel berhenti. Pengaturan volume aplikasi disimpan; fade audio mengikuti waktu sampel yang didekode. Audio keyboard dan statistik menangani pemutaran yang tidak tersedia dan data kosong.',
        'Perubahan izin diperbarui setelah akses diberikan, dengan bantuan menyeret aplikasi saat pengaturan. Kesalahan alat yang direkomendasikan tetap mudah dibaca.',
      ],
      'v0.1.23': [
        'Alat gambar menambah sembilan operasi lokal: kompresi, konversi lima format, ukuran dan pemotongan, perbandingan format terkecil, rotasi dan pencerminan, tanda air, mosaik dan blur, pengenalan teks dan tabel, serta penghapusan latar. Ekspor batch dan ZIP tersedia, dengan folder penyimpanan terpisah untuk alat PDF dan gambar.',
        'Alat audio menambah 27 operasi lokal untuk konversi, penyuntingan, pemisahan, penggabungan, pencampuran, ekstraksi audio, normalisasi LUFS, efek, kanal, dan tag. Memerlukan FFmpeg dan ffprobe; pilih berkas atau folder ekspor.',
        'Pemantauan akun AI menampilkan cincin sisa kuota, waktu reset, dan peringatan kuota rendah di tata letak island, termasuk jendela 5h/7d dan anggaran Cursor dalam USD jika tersedia. Ringkasan harian dapat menyertakan kuota nyata dan waktu pengambilan datanya.',
        'Pilih tanggal pada tren penggunaan AI atau peta panas untuk melihat token masukan, keluaran, dan total per penyedia dan model. Lihat, ekspor seluruh riwayat sebagai .xlsx, atau hapus di Pengaturan. Beranda mengelompokkan pekerjaan AI per aplikasi dan menampilkan hasil ekspor ringkasan di island.',
        'Acara kalender dengan tautan rapat menampilkan hitung mundur mulai 10 menit sebelum acara dan tombol bergabung sekali klik. Buat catatan rapat atau hubungkan dan putuskan catatan kontekstual. Mail dapat menandai seluruh kotak masuk sebagai telah dibaca.',
        'Rak menambah pencarian, filter, dan pilihan jamak untuk menyalin, berbagi, atau mengirim ke Catatan Cepat. Konversi gambar ke PDF, kenali teks gambar untuk catatan, dan buka video terpilih di studio rekaman.',
        'Pilih mode daya otomatis untuk adaptor dan baterai, dengan opsi tetap hemat daya saat 20% atau kurang. Isi hingga 100% segera jika macOS menyediakan tindakan itu. Pengaturan menyediakan riwayat sistem, ekspor .xlsx, dan penghapusan.',
        'Tata letak Pomodoro ringkas horizontal dan vertikal menambah progres, jeda, lanjutkan, dan reset. Menyorot kontrol mempertahankan island dalam keadaan tertutup, termasuk tata letak vertikal dengan informasi tambahan.',
        'Tangkapan layar panjang menambah gulir otomatis lambat untuk jendela terpilih. Tangkapan HDR tersedia pada perangkat yang mendukung; penyuntingan mempertahankan pengaturan rendering dan ekspor gambar.',
        'Tindakan Cepat dapat memperbaiki aplikasi yang tidak terbuka setelah memeriksa integritas, tanda tangan, dan kebijakan keamanan macOS. Atur urutan per jenis, lihat contoh tambahan, dan gunakan simbol mata uang regional atau kode dengan prefiks. Pencarian penerbangan, kereta, dan paket diprioritaskan.',
        'Pengaturan memisahkan Tata Letak Dynamic Island, Ringkasan Harian, Notifikasi dan Perhatian, serta Alur Kerja ke halaman masing-masing. Atur prioritas status ringkas dan pilih pembaruan harian komponen terpasang. Pembersihan rekaman berpindah ke Monitor Sistem dan Pembersihan dengan transkrip tetap disimpan.',
        'Unduhan browser menampilkan nama berkas tujuan yang nyata jika tersedia. Rendering saat diam, pemindaian AI, pemuatan riwayat sistem, dan pemutaran studio memakai lebih sedikit sumber daya. Logo AI ringkas, kartu kuota, dan animasi hasil diperbaiki, bersama gulir cuaca, drop rak, penulisan Mail, dan penyimpanan riwayat clipboard.',
        'Beranda menambah tur fitur 160 detik yang dimulai dengan klik dan tautan video asli. Situs tetap dapat dipakai tanpa WebGL, dan rekomendasi aplikasi kini mencakup ruang kerja terminal Zshell.',
      ],
      'v0.1.22': [
        'Studio menambahkan penghalusan kulit, kecerahan, perampingan wajah dan tubuh, preset suara yang bisa diatur serta pemantauan mikrofon opsional. Efek dapat diatur sebelum merekam dan saat mengedit.',
        'Warna jejak kursor halus dapat dipilih. Pemutaran studio menampilkan hasil edit beserta trek, efek dan audio.',
        'Pengaturan → Lokasi Penyimpanan memisahkan unduhan, tangkapan layar, rekaman, Tindakan Cepat dan ringkasan harian. Pembaruan mempertahankan lokasi sebelumnya, lalu setiap folder dapat diubah sendiri.',
        'Pembersihan sistem opsional memindahkan item ke Sampah setiap 7, 15 atau 30 hari. Pilih item tepercaya atau semua item yang dapat diproses, termasuk yang perlu ditinjau; nonaktif secara default. Pembersihan disk menambahkan tinjauan folder kerja AI tanpa sesi tersimpan, melindungi sesi yang disimpan dan folder baru.',
        'Riwayat clipboard dapat menghapus item lebih lama dari 7, 15 atau 30 hari otomatis sambil mempertahankan favorit. Penghapusan otomatis nonaktif secara default.',
        'Catatan Cepat menampilkan lampiran tulisan tangan dan mendukung edit teks sebelum atau sesudahnya melalui Catatan, dengan lampiran asli tetap dipertahankan.',
        'Monitor AI menyembunyikan sisa kuota langganan, mempertahankan penggunaan harian dan memperbaiki pengguliran grafik serta label bulan. Pengaturan baterai digabung ke Status sistem.',
        'Quiet.md hadir sebagai aplikasi rekomendasi untuk catatan lokal, dengan pemasangan dan pengelolaan di Pengaturan.',
        'Bilibili mengunduh bagian video yang dipilih dan menangani lebih banyak format tautan. Penghapusan kalender menyasar kejadian berulang yang dipilih. Tangkapan yang disematkan tetap terlihat saat mengambil lagi, dengan label alat lebih jelas dan penanda ukuran lebih andal.',
      ],
      'v0.1.21': [
        'Pemantauan sistem menyimpan seluruh riwayat per menit yang ada maupun baru secara default hingga Anda menghapusnya. Grafik untuk rentang waktu apa pun dan ekspor .xlsx tetap tersedia.',
        'Unduhan, rekaman, dan tangkapan layar berbagi satu lokasi penyimpanan. Dialog simpan tangkapan layar terbuka di folder unduhan saat ini; pengaturan lokasi rekaman yang duplikat dihapus.',
        'Lokasi tampilan indikator status dan entri pencariannya hanya muncul untuk tata letak kapsul dengan posisi kustom. Baris disembunyikan pada tata letak notch atau kapsul di kamera saat hanya dapat memakai bilah menu.',
        'Hitung mundur Tindakan Cepat memakai bilah progres bawah pada tata letak notch. Tata letak kapsul tetap menampilkan progres di seluruh kelilingnya.',
      ],
      'v0.1.20': [
        'Pilih dari delapan templat, tentukan data penggunaan, pengetikan, sistem dan aktivitas zisla, lalu lihat pratinjau. Ekspor PNG secara manual atau pada waktu harian pilihan. Riwayat Durasi Layar dipakai saat aktif dan tersedia; data yang hilang tidak dianggap nol terukur.',
        'Atur interval untuk istirahat, minum, bergerak dan mengistirahatkan mata. Pesan menyesuaikan waktu. Jeda alami, kunci layar dan tidur mereset waktu. Selesai fokus dan tindakan catatan bisa menampilkan umpan balik singkat. Aktifkan atau matikan di Pengaturan. Simpan catatan yang bisa diedit untuk halaman web, jendela aplikasi atau desktop dan lihat saat kembali. Lampirkan tangkapan jendela, kelola catatan di rak, dan atur pengingat berulang dari satu jam hingga tiga hari atau matikan.',
        'Gunakan posisi kamera atau pilih posisi sendiri di tepi layar. Posisi kustom diingat saat berganti mode. Tata letak ringkas horizontal dan vertikal menyesuaikan panjang berdasarkan ikon status, tugas AI, unduhan dan media, dengan opsi menampilkan lebih banyak informasi. Pilih gelombang suara atau cahaya sampul; progres pemutaran juga muncul dalam tata letak ringkas dan mengambang.',
        'Pilih dari katalog hewan dan karakter yang diperluas, atau impor gambar, animasi atau video yang didukung dan beri nama. Letakkan di salah satu sisi pulau dan hapus hewan impor di Pengaturan. Animasi maksimal 30 detik, berkas maksimal 100 MB.',
        'Rekam layar, jendela atau area dengan audio sistem, mikrofon dan kamera opsional. Edit video, audio, gambar dan teks di banyak trek, tambahkan animasi, zoom dan subtitle serta lihat pratinjau tajam. Pilih rasio asli, 16:9, 9:16, 1:1 atau 4:3. Ekspor video, GIF, Live Photo atau audio; beberapa format memerlukan FFmpeg. Usulan AI opsional dipratinjau sebelum diterapkan.',
        'Tangkap, sematkan atau gabungkan tangkapan bergulir dengan pintasan yang dapat disesuaikan. Sorot area, ekstrak bagian gambar, bulatkan sudut dan pertahankan anotasi saat ekspor. Kenali dan salin teks, terjemahkan lalu salin hasilnya, atau ekspor tabel ke .xlsx. Simpan tangkapan di rak. Pengaturan memeriksa konflik dengan suara dan Tindakan Cepat.',
        'Deteksi tugas Cursor ditambahkan bersama penggunaan numerik dan kuota langganan yang tersedia untuk Cursor dan Muse Code. Tugas Cursor tetap terlihat selama alat berjalan lama. Alamat IP memiliki tindakan pencarian dan membuka tautan terpisah. Konversi mengenali satuan mata uang kecil; katalog mencakup Emoji 18.0.',
        'Atur volume dan bisukan secara terpisah untuk aplikasi yang memutar audio. Memerlukan macOS 14.4 atau lebih baru dan izin perekaman audio sistem. Tersedia di Pengaturan, di luar karusel modul pulau. Tinjau status di Pengaturan → Izin, mulai permintaan yang didukung atau buka halaman sistem terkait. Sambutan pertama memakai daftar yang sama dan menandai izin yang harus diatur manual. Total suara, durasi dikte, kecepatan dan waktu yang dihemat juga ada di dasbor keyboard. Konfigurasi baru mengaktifkan suara dan statistik, yang bisa dimatikan terpisah. Pilih berkas saat menulis untuk dilampirkan ke pesan. Baca catatan rilis sebelum pemasangan dan setelah mulai ulang.',
      ],
    },
    eyebrow: 'Catatan perubahan',
    title: 'Perubahan di setiap rilis zisla: fitur baru, peningkatan, dan perbaikan.',
    lede: 'Perubahan di setiap rilis zisla: fitur baru, peningkatan, dan perbaikan.',
    ariaLabel: 'riwayat rilis zisla',
    releaseCountLabel: 'rilis',
    latestLabel: 'terbaru',
    shippedLabel: 'dirilis',
    latestBadge: 'Terbaru',
    noteLabel: 'rilis',
    pagerAriaLabel: 'Halaman changelog',
    pageLabel: 'Halaman {page}',
    prevPageLabel: 'Sebelumnya',
    nextPageLabel: 'Berikutnya',
  },
  faq: {
    eyebrow: 'JAWABAN YANG JELAS',
    title: 'Pertanyaan umum.',
    lede: 'Izin, privasi, dan kompatibilitas.',
    items: {
      audience: { question: 'Untuk siapa zisla?', answer: 'Untuk pengguna Mac yang ingin AI, media, berkas, dan agenda di satu tempat. Layar tanpa notch juga didukung.' },
      aiPrivacy: { question: 'Apakah zisla membaca percakapan AI saya?', answer: 'Tidak. Pemantauan status AI hanya membaca status tugas, bukan teks prompt atau balasan.' },
      copyAssistant: { question: 'Apakah tindakan cepat membuka atau mengunggah yang saya salin?', answer: 'Tidak. Pengenalan dan pratinjau terjadi di Mac, dan langkah berikutnya dijalankan hanya setelah konfirmasi Anda.' },
      permissions: {
        question: 'Izin sistem apa yang diperlukan zisla?',
        answer: '<p>Pengaturan → Izin menyatukan status, permintaan dan tautan ke Pengaturan Sistem. Beberapa izin harus diatur manual. Anda memilih permintaan yang dimulai; layar sambutan pertama juga menyediakan kontrol yang sama.</p><p>Perekaman layar dan audio sistem, mikrofon serta kamera dipakai untuk tangkapan, rekaman, mixer dan cermin sesuai fitur. Dikte juga memakai pengenalan ucapan. Kalender, Pengingat, Lokasi, Bluetooth dan Otomatisasi mendukung fitur terkait. Menambah kota cuaca manual tidak memerlukan lokasi.</p><p>Konfigurasi baru mengaktifkan suara keyboard dan statistik, yang bisa dimatikan terpisah. Kejadian tombol global memerlukan pemantauan input. Statistik menyimpan jumlah, kode tombol, waktu dan nama aplikasi, bukan teks yang diketik. Aksesibilitas dipakai untuk penyisipan, gestur, pembersihan dan kontrol jendela.</p><p>Akses Disk Penuh mungkin diperlukan untuk indeks surel lokal dan riwayat Durasi Layar dalam ringkasan harian. Pemilih berkas memberi akses ke folder yang dipilih. Matikan fitur di zisla atau cabut izin di Pengaturan Sistem → Privasi &amp; Keamanan.</p>',
      },
      localVoice: {
        question: 'Bagaimana cara memakai model lokal untuk merapikan transkrip suara?',
        answer: `
      <p>Ollama, LM Studio, dan layanan lokal lain yang kompatibel dengan OpenAI didukung.</p>
      <ol>
        <li>Unduh atau muat model yang diinginkan di aplikasi model lokal, lalu jalankan layanannya.</li>
        <li>Buka Pengaturan → Suara → Model Lokal, tambahkan dan aktifkan konfigurasi, pilih Ollama atau LM Studio, lalu masukkan URL layanan. Untuk layanan lain yang kompatibel dengan OpenAI, pilih LM Studio juga. Biarkan API Key kosong jika layanan tidak memerlukan autentikasi.</li>
        <li>Pilih model yang ditemukan secara otomatis, lalu pilih konfigurasi tersebut di Model Organisasi Suara → Gunakan Model.</li>
      </ol>
      <p>zisla menyarankan model Gemma 4 QAT berdasarkan chip dan total RAM. Model yang disarankan tidak diunduh atau dimuat secara otomatis.</p>
    `.trim(),
      },
      network: { question: 'Apakah zisla terhubung ke internet?', answer: 'Cuaca, pemeriksaan pembaruan bertanda tangan, unduhan yang Anda mulai, dan pembersihan suara jarak jauh opsional menggunakan jaringan sesuai kebutuhan. Jika lirik tersinkron tidak tersedia, judul dan artis saat ini dikirim ke LRCLIB; jika tidak ada kecocokan, NetEase Cloud Music, Kuwo Music, Kugou Music, dan QQ Music juga ditanya untuk lirik dan kredit artis lengkap. Deteksi tautan clipboard berjalan lokal. Model lokal merapikan teks setelah transkripsi; pengenalan suara Apple masih dapat menggunakan jaringan, bergantung pada bahasa dan dukungan sistem. Pemantauan kuota akun AI yang aktif juga menghubungi layanan penyedia yang dipilih.' },
      multiDisplay: { question: 'Apakah zisla mendukung banyak layar?', answer: 'Ya: banyak layar, Spaces, dan aplikasi layar penuh biasa; membuka tidak mengambil fokus. Saat browser menggunakan layar penuh, arahkan penunjuk ke pulau untuk membukanya di desktop yang sama. Saat beberapa layar terhubung, Pengaturan → Umum → Mode Layar memungkinkan Anda memilih mode Dynamic Island (posisi kamera atau kustom), mode notch, atau sembunyikan untuk setiap layar. Dengan satu layar, pengaturan ini disembunyikan dan tampilan global digunakan; menghubungkan kembali memulihkan konfigurasi tersimpan setiap layar. Memperluas island, tindakan cepat, perekaman, dan pesan sementara hanya mengganti island pada layarnya sendiri. Pilih layar yang menampilkan notifikasi aktivitas secara terpisah. Pilih hitam, kaca buram, atau Liquid Glass secara terpisah untuk island yang diciutkan pada setiap layar yang menampilkannya. Layar tanpa pilihan material tersendiri memakai material global.' },
      intel: { question: 'Bisakah digunakan di Mac Intel?', answer: 'Build Intel mungkin tersedia, tetapi kompatibilitas tidak dijamin. Konfigurasi yang didukung saat ini adalah Apple Silicon.' },
      storage: { question: 'Di mana zisla menyimpan data?', answer: 'Data lokal berada di ~/Library/Application Support/zisla/. Statistik mengetik disimpan terpisah di ~/Library/Application Support/zisla/typing-stats.sqlite3. Catatan cepat memakai aplikasi Catatan sistem. Pengaturan → Lokasi Penyimpanan menyediakan folder terpisah untuk unduhan, alat PDF, alat gambar, tangkapan layar, rekaman, Tindakan Cepat, dan ringkasan harian. Pembaruan mempertahankan lokasi yang telah dipilih; setiap folder kemudian dapat diubah sendiri. Pulihkan semua folder penyimpanan ke lokasi bawaan dalam satu tindakan.' },
    },
  },
  developers: {
    eyebrow: 'OPEN SOURCE SEBAGAI DEFAULT',
    title: 'Sumber daya pengembang.',
    lede: 'Berlisensi PolyForm Noncommercial 1.0.0—hanya untuk penggunaan nonkomersial, apa adanya atau di-build dari kode sumber.',
    docs: {
      macos: { title: 'Panduan pengembangan macOS', description: 'Fitur, build, pengujian dan rekaman CPU/CPI, memori, jaringan, disk serta thread ke JSONL untuk debug/rilis' },
      architecture: { title: 'Arsitektur dan performa', description: 'Pemicu atas layar, jendela, dan desain performa' },
      cli: { title: 'Integrasi CLI', description: 'Perintah dan bidang zislactl' },
      releasing: { title: 'Penandatanganan dan rilis', description: 'Tanda tangan, notarization, dan proses rilis' },
      contributing: { title: 'Panduan kontribusi', description: 'Lingkungan, branch, commit, dan persyaratan pull request' },
    },
    quickStartMono: 'MULAI CEPAT / SUMBER',
    quickStartHeading: 'Jalankan dari sumber atau hubungkan tugas Anda sendiri.',
    copyRunCommandAriaLabel: 'Salin perintah untuk menjalankan dari sumber',
    githubRepoLabel: 'Repositori GitHub',
    giteeRepoLabel: 'Repositori Gitee',
    checksumLabel: 'SHA-256',
    performancePoints: [
      'Mendukung banyak layar, Spaces, dan aplikasi layar penuh biasa; membuka tidak mengaktifkan aplikasi atau mengambil fokus',
      "Menggunakan latar buram saat Kurangi Transparansi aktif",
      'Liquid Glass di macOS 26+, dengan fallback otomatis ke material native di macOS 14 dan 15',
    ],
  },
  film: {
    title: "Video pengenalan",
    videoAriaLabel: "Video pengenalan zisla",
    openVideoLabel: "Buka video",
    playbackError: "Video tidak dapat diputar.",
    musicLabel: "Musik",
    excerptLabel: "Cuplikan",
  },
  footer: {
    brandHomeAriaLabel: 'Kembali ke beranda zisla',
    previewChannelLabel: 'Saluran Preview',
    tagline: 'Open source, native, dan berada dalam kendali Anda.',
  },
  pageLoadError: { message: "Halaman ini tidak dapat dimuat. Muat ulang untuk mencoba lagi.", reloadLabel: "Muat ulang" },
  common: { copyCommandTitle: 'Salin perintah', copiedAriaLabel: 'Tersalin' },
  toast: { runCommandCopied: 'Perintah menjalankan sumber disalin', zislactlCopied: 'Perintah zislactl disalin', brewCommandCopied: 'Perintah pemasangan Homebrew disalin' },
});
