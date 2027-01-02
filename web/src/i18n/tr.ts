import { createCatalog } from './createCatalog';

export const tr = createCatalog({
  meta: {
    documentTitle: 'zisla · Dinamik çalışma alanı',
    description:
      'zisla, AI görevleri, günlük özetler ve kayıt düzenleme için yerel macOS çalışma alanıdır; özel hayvanlar, ekran görüntüleri ve izinler tek yerdedir.',
    ogTitle: 'zisla · Olan biteni görebileceğiniz yere taşıyın',
    ogDescription:
      'AI görevlerini ve gününüzü görün, Mac’te kaydedip düzenleyin, özel hayvanınızı aktarın ve izinleri tek yerden yönetin.',
  },
  tagline: 'Yerel macOS dinamik çalışma alanı',
  header: {
    navAriaLabel: 'Ana gezinme',
    brandHomeAriaLabel: 'zisla ana sayfası',
    menuOpenLabel: 'Gezinme menüsünü aç',
    menuCloseLabel: 'Gezinmeyi kapat',
    menuButtonTitle: 'Gezinmeyi aç',
    navItems: {
      help: "Yardım",
      showcase: 'Özellikler',
      ai: 'AI iş akışı',
      download: 'İndir',
      changelog: 'Değişiklik günlüğü',
      faq: 'SSS',
      developers: 'Geliştiriciler',
    },
    downloadCta: 'İndir',
    downloadCtaAriaLabel: 'İndirme bölümüne git',
    languageLabel: 'Arayüz dili',
    themeLabel: 'Görünüm',
    themeModes: { auto: 'Otomatik (sistem)', light: 'Açık mod', dark: 'Koyu mod' },
  },
  hero: {
    eyebrow: 'YEREL MACOS ÇALIŞMA ALANI',
    title: 'zisla<br><em>Olan biteni,<br>tam da görebileceğiniz yerde.</em>',
    lede:
      'AI görevlerini, medyayı, dosyaları ve gündeminizi ekranın üst kısmında toplayın. Bir şeyi kopyaladıktan sonra ayrı bir hızlı eylem çubuğu içeriği orada önizler ve sonraki adımı önerir. Gerektiğinde görünür, işiniz bittiğinde kenara çekilir.',
    downloadCta: 'İndir',
    downloadCtaAriaLabel: 'zisla indir',
    sourceCta: 'Kaynak kodunu görüntüle',
    sourceCtaAriaLabel: 'zisla kaynak kodunu GitHub üzerinde görüntüle',
    hints: [
      'Genişletmek için ekranın üstüne gelin — tıklama gerekmez',
      'Kopyaladıktan sonra akıllı sonraki adım için Command+N tuşlarına basın',
      'İşinizi bölmeden kendiliğinden kapanır',
    ],
  },
  proof: {
    ariaLabel: 'Ürün özeti',
    items: {
      modules: { title: '{count} ekran üstü modül', desc: 'İhtiyacınız olan iş akışlarını etkinleştirin' },
      os: { title: 'macOS 14+', desc: 'Yerel masaüstü deneyimi' },
      displays: { title: 'Çoklu ekran', desc: 'Çentikli ve harici ekranlarla çalışır' },
      local: { title: 'Önce yerel', desc: 'AI durumu konuşmalarınızı asla okumaz' },
    },
  },
  showcase: {
    eyebrow: 'TEK GİRİŞ NOKTASI / GÜNLÜK İŞ AKIŞLARI',
    title: 'Günlük iş akışları, <span>ekranın üstünde.</span>',
    lede:
      'AI görevlerinden panoya, gündeminize ve sistem durumuna kadar zisla, dağınık masaüstü iş akışlarını tek bir giriş noktasında toplar.',
    ariaLabel: 'zisla özellik kataloğu',
    summaryMono: '{modules} MODÜL / {groups} İŞ AKIŞI',
    summaryLede: "Bu özellikler, henüz yayımlanmamış çalışmalar dahil güncel kaynak kodunu yansıtır. Kullanılabilirlik için kurulu sürümünüzün sürüm notlarını kontrol edin.",
    summaryNote:
      'Ekranın üstünde {modules} modül ve pencere önizlemeleri ile çekimden AI yönetimine ve önerilen uygulamalara uzanan {features} bağımsız özellik.',
    groupNames: {
      island: 'Ekran üstü iş akışları',
      ai: 'AI iş akışı',
      daily: 'Günlük bilgiler',
      tools: 'Yardımcı araçlar',
    },
    groupCount: '{count} modül',
    pointsAriaLabel: '{name} öne çıkanları',
    modules: {
      dashboard: { name: 'Ana sayfa', caption: 'Canlı kartlar yalnızca odak oturumu, AI görevi, indirme veya gönderilmiş bir durum kartı etkinken görünür; hiçbir şey olmadığında yer kaplamaz. Ana sayfa, çalışan AI görevlerini uygulamaya göre gruplar ve zislactl card-update ile gönderilen durum kartlarını isteğe bağlı hızlı eylemlerle birlikte doğrudan gösterir.', points: ['İhtiyaç olduğunda görünür', 'Canlı ilerleme', 'Düzen otomatik uyarlanır'] },
      shelf: { name: 'Raf', caption: "Dosyaları rafta tutup arayın, seçin ve paylaşın. ZIP veya PDF oluşturun, resimleri boyutlandırıp dönüştürün, medyayı notlara veya stüdyoya gönderin. Raftaki bir öğeye sağ tıklayarak onu masaüstüne sabitleyin. “Saklanan ekran görüntüleri düzenlenebilir kalsın” seçeneği varsayılan olarak açıktır. Raftaki ekran görüntüsü kartında “Düzenlemeye devam et” seçeneğini seçin. Bırakma Ön Ayarları dosyaları kopyalar veya taşır, ZIP oluşturur, orijinalleri Çöp Sepeti’ne taşır, görselleri boyutlandırır veya dönüştürür, sesi dönüştürür ve Yerel Ağ Aktarımı’nı açar. Seçili dosyaları Yerel Ağ Aktarımı ile QR kodu ya da 1–60 dakika geçerli, yeniden kullanılabilen bir bağlantıyla paylaşın. İndirme için iki cihaz da aynı yerel ağda kalmalıdır.", points: ['Arama, toplu işlemler ve Bırakma Ön Ayarları', 'Görsellerden PDF ve Hızlı Notlar', 'Stüdyoda video düzenleme'] },
      clipboard: { name: 'Pano', caption: "Yerel geçmişte ve resim metninde arayın. Tür veya uygulamaya göre süzün, favori kaydedin ve Hızlı Notlar’a gönderin. Metinleri, görselleri ve dosyaları kopyalama sırasıyla toplayıp özelleştirilebilir kısayollarla veya menü çubuğundan tek tek yapıştırmak için Sırayla Yapıştır’ı etkinleştirin.", points: ["Ada içinde geçmiş", "Türe göre filtreleme", "Sırayla Yapıştır kuyruğu"] },
      aiMonitor: { name: 'AI izleyici', caption: 'AI CLI’ları, masaüstü uygulamaları ve IDE’lerdeki görevleri ve durumları toplar. Güvenilir sayısal veriler token eğilimlerini ve etkinlik haritasını oluşturur; sağlayıcı ve modele göre giriş, çıkış ve toplam tokenları görmek için tarih seçin. Ayarlar’da geçmişi görün, tamamını .xlsx olarak dışa aktarın veya temizleyin. Gerçek hesap kotalarını, yenilenme zamanlarını ve düşük kota bildirimlerini; varsa 5h/7d pencerelerini ve Grok Build’ın dolar bütçelerini gösterir. İstem ve yanıt metinlerini okumaz. Kompakt ada düzenleri de kalan kotayı halkalarla gösterir. Hesap bölgelerini ayrı ayrı seçin; günlük kullanım kayıtları ve kalan kota renkleri tüm düzenlerde tutarlı kalır. Antigravity Gemini ve Claude/GPT kotalarının izleme, gösterim ve uyarıları ayrıdır. Gemini App sohbet kotası seçilen Google hesabının web Cookie bilgisiyle sorgulanır; Gemini CLI ayrı izlenir. Token geçmişi, Antigravity’nin yerel konuşma veritabanlarında kayıtlı kullanımı içerir. Google AI Ultra üçüncü taraf aylık kotaları her aracı için ayrı ayrı OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini ve fx · Gemini olarak izlenir; Amp · Gemini yerel olarak desteklenmiyor şeklinde gösterilir.', points: ['Farklı AI araçlarından görevler', 'Model geçmişi ve .xlsx dışa aktarma', 'Hesap kotaları ve yenilenme zamanı'] },
      keyboardSound: { name: 'Klavye sesleri', caption: 'Global tuş vuruşları için ayarlanabilir ses ve doğal perde değişimiyle 20 yerleşik mekanik klavye sesi çalar; destekleyen seslerde tuş bırakma sesleri de bulunur. Yerel yazma istatistiklerini açarak bugünün özetini, eğilimleri, geçmişi, uygulama zaman çizelgesini ve F1-F12 tuşlarını içeren tuş ısı haritasını görün. Ses toplamı, dikte süresi, hız ve kazanılan zaman klavye panosunda da yer alır. Yeni yapılandırmalar sesleri ve yazma istatistiklerini açar; ayrı kapatılabilir.', points: ['20 yerleşik ses', 'Tuş bırakma sesleri ve perde değişimi', 'İstatistikler ayrı açılıp kapanır'] },
      download: { name: 'İndirici', caption: "Bir bağlantı yapıştırın veya etkinleştirdikten sonra zisla'nın panodan bağlantıları almasına izin verin. Video ya da ses seçip varsayılan klasöre veya istediğiniz bir klasöre indirin. Desteklenen bağlantılar kaynak simgesini, yüzde olarak ilerlemeyi ve tamamlandığında su dalgası animasyonunu gösterir. İndirme klasörünü Ayarlar → Kayıt Konumu altında ekran görüntülerinden ve kayıtlardan ayrı seçin. Bilibili bağlantıları seçilen video bölümünü indirir. Bileşenleri Ayarlar → Gerekli bileşenler altında yönetin ve kurulu bileşenlerin günlük güncellenmesini seçin. Resmî yt-dlp bileşeni tarayıcı taklidini içerir. Zisla, kurulum veya değiştirme öncesinde çevrimdışı doğrular; curl-impersonate ayrıca kurulmaz. İsteğe bağlı vekil sunucu medya indirmelerini, AI CLI isteklerini ve yönetilen araçları destekler.", points: ['Video / ses modları', 'Varsayılan veya özel klasör', 'Kaynak simgesi ve canlı ilerleme'] },
      agenda: { name: 'Gündem ve hava durumu', caption: 'Bulunduğunuz yerin ve seçtiğiniz en fazla altı konumun hava durumunu gösterir. Takvim etkinlikleri ve anımsatıcıları görün, ekleyin, silin ve tamamlandı olarak işaretleyin. Toplantı bağlantısı olan etkinlikler başlangıçtan 10 dakika önce geri sayım gösterir ve tek tıkla katılmanızı sağlar. Toplantı notu oluşturun veya mevcut konum notlarını bağlayıp bağlantılarını kaldırın. Hava durumu listesinin güncelleme zamanı, başlık satırında yenileme düğmesinin solunda görünür. Hava durumu verileri eksikse diğer kaynaklar en kapsamlı sonucu tamamlar; kalan veriler alınamazsa mevcut veriler korunur.', points: ['Hava durumu ve takvim', 'Toplantıdan 10 dakika önce geri sayım', 'Katılın ve notları bağlayın'] },
      mail: { name: 'Mail', caption: 'Mail’de etkin hesapları okur. Ada içinde gelen kutusunu görün, tek iletiyi veya listede gösterilen tüm iletileri okundu işaretleyin, yanıtlayın, yazın ve Çöp Sepeti’ne taşıyın. Yazarken ekleri seçebilirsiniz; eksik izinler açık yönlendirmeyle belirtilir. Gelen kutusu arka planda 5 dakikada bir yenilenir. Posta listesi yalnızca dikey kayar; uzun gönderen adları, konular ve önizlemeler satır sonunda kısaltılır. Liste kaydırılabiliyorsa kaydırma çubuğu görünür kalır ve satır genişliği değişmez. Seçili ileti hâlâ listedeyse ada yeniden açıldığında yine o ileti gösterilir.', points: ['Mail hesapları', 'Ada içinde yanıtla ve yaz', 'Açık izin yönlendirmesi'] },
      quickNotes: { name: 'Hızlı Notlar', caption: 'Sistem Notlar uygulamasını temel alır: notları canlı Markdown önizlemesiyle görüntüleyin, düzenleyin, oluşturun ve silin, Command+1 ila 9 ile ilk dokuz nota doğrudan geçin. Taslaklar otomatik olarak Notlar\'a geri yazılır. El yazısı eklerini önizleyin ve özgün ekleri koruyarak öncesindeki veya sonrasındaki metni düzenleyin. Notlar arasında gezinmek için Command ve ok tuşlarını kullanın. Yapıştırılan metin, gövde metninin yerel tipografisini izler.', points: ['Veriler Notlar\'da', 'Markdown düzenleyici', 'Taslaklar otomatik kaydedilir'] },
      volumeMixer: {
        name: 'Uygulama ses düzeyi mikseri',
        caption: 'Ses çalan uygulamaların sesini ve sessize alınmasını ayrı ayarlayın. macOS 14.4 veya sonrası ve sistem sesi kaydı izni gerekir. Ses ayarları her uygulama için hatırlanır ve oynatma durduğunda eski ses kaynakları kaybolur. Adadaki mikserde yan yana bulunan denetimlerle çıkış sesini ve ekran parlaklığını ayarlayın veya varsayılan mikrofonu susturun. Kamera ve mikrofon kullanım uyarıları daraltılmış adada görünür. Mikrofon susturulmuşken başka bir uygulama onu kullanırsa ada, susturulmuş durumunu kısa süre gösterir. Her uygulama simgesini, adını, ses sürgüsünü ve susturma düğmesini tek satırda gösterir. Harici ekranlarda aynı satırın solunda ses, sağında parlaklık bulunur. Cursor ilk seferde en fazla 168 günlük kullanımı içe aktarır, ardından değişiklikleri 24 saatlik örtüşmeyle artımlı okur.',
        points: ['Uygulama başına ses', 'Ayrı sessize alma', 'macOS 14.4+'],
      },
      toolbox: { name: 'Yardımcı araçlar', caption: 'Odak sayacı, ekranı uyanık tutma, ekran temizliği, F1-F12 dahil tuşları engelleyen klavye temizliği, teleprompter, ayna ve Çöp Sepeti tek sayfada. Pomodoro’yu duraklatın, sürdürün veya sıfırlayın; yatay ve dikey kompakt görünümlerde ilerlemeyi izleyin. Yardımcı araçlardan sistem temizleme ayarlarınızla gereksiz dosyaları temizlemeyi başlatın ve ilerlemeyi ve sonuçları adada izleyin. Zamanlayıcı adı yalnızca geçerli oturum için kullanılır ve oturum bittiğinde veya iptal edildiğinde varsayılan ada döner. Ada daraltıldığında güneş simgesi ekranın açık kaldığını, dizüstü bilgisayar simgesi ise Mac’in boşta kaldığında uyumasının engellendiğini gösterir. Pomodoro ile birlikte birden fazla adlandırılmış geri sayım başlatın. Her birini duraklatabilir, sürdürebilir veya iptal edebilirsiniz. Çentik, en yakında bitecek sayacı, yüzen ada ise en fazla iki satırı gösterir. Uyanık Tut özelliği açıldığında sistemin uyku ayarı devre dışı kalır. Özellik kapatıldığında, Mac ve ekranı uyanık tutan sayaç çalışmıyorsa ayar yeniden etkinleşir. Bu ayar zisla’dan çıktıktan sonra da etkin kalır; normal uykuya dönmek için zisla’yı yeniden açıp özelliği doğrudan kapatın. “Mac ve ekran uyanık kalsın (süreli)”, ayrı bir anahtar olmadan Araç Kutusu’nda bulunur. Belirlediğiniz süre boyunca (varsayılan 30 dakika) ekranı açık tutar ve Mac’in boştayken ya da kapağı kapalıyken uykuya geçmesini önler. İstenirse yönetici izni verin. Kalan süreyi görebilir veya sayacı erken iptal edebilirsiniz. Skeuomorfik Araç Kutusu’nda ekran temizleme, klavye temizleme, dosya temizleme ve Çöp Sepeti simgeleri boşta saf beyaz görünür. Ekran, klavye ve Çöp Sepeti simgelerinin iç kısmı; üzerine gelinene, etkinleştirilene veya animasyon başlayana kadar saydam kalır.', points: ['Odak sayacı', 'Temizleme sırasında F1-F12 engellenir', 'Teleprompter ve ayna · sağ üstteki × ile kapatılır · kapatırken boyut merkezden değişir ve ada içeriği yavaşça belirir'] },
      system: { name: 'Sistem durumu', caption: "CPU, GPU, bellek, disk, ağ, fanlar ve mevcut NVMe SMART sıcaklığını izler. Ayarlar’da bir tarih aralığının dakika bazlı geçmişini görün, .xlsx olarak aktarın veya temizleyin. Pil sağlığı, döngü, sıcaklık, kapasite, yakındaki cihazların şarjı ve genel IPv4/IPv6’yı kontrol edin. Prizde ve pilde kullanım için otomatik güç modları seçin; isteğe bağlı olarak %20 veya altında düşük güç modunu kullanın. macOS izin verdiğinde hemen %100’e şarj edin. Önbellekleri, günlükleri, kalan tercihleri ve sahipsiz AI çalışma alanlarını Çöp Sepeti’ne taşımadan önce inceleyin; temizliği 7, 15 veya 30 günde bir zamanlayabilirsiniz. Zamanlanmış temizlik varsayılan olarak kapalıdır; yalnızca güvenilir öğeleri veya inceleme gerektirenler dahil tüm işlenebilir öğeleri seçin. Ada üzerinde ilerleme ve sonuçlarla temizliği arka planda çalıştırın. Yinelenen uygulama kurulumlarını ve uygulama güncellemelerinin artıklarını bulun. İzleme simgeleri ayrı, iki satırda birleştirilmiş veya birleşik durum simgesi olarak gösterilebilir. Otomatik güç modu geçişini Ayarlar → Sistem durumu ve temizleme → Güç modu bölümünden yapılandırın.", points: ['Çip düzeyinde izleme', 'Geçmiş grafikleri ve .xlsx dışa aktarma', 'Çöp Sepeti’ne taşımadan önce inceleyin'] },
    },
  },
  extensions: {
    eyebrow: 'ADA İÇİNDE VE DIŞINDA',
    title: 'Adadan uzakta da <span>masaüstü aracıdır.</span>',
    lede: 'Ekran görüntüleri, görsel ve ses araçları, dikte, medya, tarayıcı indirmeleri ve AI yönetimi kolay erişilen yerlerde görünür.',
    ariaLabel: 'Bağımsız masaüstü özellikleri',
    summaryMono: 'ADANIN ÖTESİNDE',
    summaryLede: 'Sık kullanılan özellikler, her biri doğal yerinde.',
    summaryNote: 'Pencere önizlemeleri, çekim ve Hızlı Eylemler elinizin altında; önerilen uygulamalarla daha fazla masaüstü aracı keşfedin.',
    features: {
      floatingIsland: {
        title: 'Düzene uyum sağlayan yüzen ada',
        description: 'Kamera konumunu kullanın veya ekran kenarında özel bir konum seçin. Mod değiştirildiğinde özel konum hatırlanır. Yatay ve dikey kompakt düzenler uzunluklarını durum simgeleri, AI görevleri, indirmeler ve medyaya göre ayarlar; daha fazla bilgi gösterilebilir. Ayarlar → Dynamic Island Düzeni bölümünde modülleri sürükleyerek sıralayın veya varsayılan sırayı geri yükleyin. Aynı sayfada kompakt durum bilgilerinin önceliğini de değiştirebilirsiniz. Birden çok ekran bağlıyken Ayarlar → Genel → Ekran Modları bölümünde her ekran için Dynamic Island modu (kamera veya özel konum), çentik modu ya da gizleme seçilebilir. Tek ekranda bu ayar gizlenir ve genel görünüm kullanılır; yeniden bağlanınca her ekranın kayıtlı yapılandırması geri yüklenir. Genişletme, hızlı işlemler, kayıt ve geçici mesajlar yalnızca kendi ekranlarındaki adanın yerini alır. Etkinlik bildirimlerinin görüneceği ekranları ayrıca seçebilirsiniz. Adanın göründüğü her ekran için daraltılmış durumun malzemesini ayrı seçin: siyah, buzlu cam veya Liquid Glass. Ayrı malzeme seçilmeyen ekranlar genel malzemeyi kullanır. Ada açıkken görünür modüller arasında döngüsel geçiş yapmak için Command+Sol Ok veya Command+Sağ Ok tuşlarına basın. “Daraltılmış durumda yüzen adalar” varsayılan olarak kapalıdır. Çentik veya kamera konumunda geçici bildirimler, kotalar ve indirme ilerlemesi yan kapsüllerde gösterilir. Her yanda en fazla bir kapsül bulunur. Mikrofonu sessize alma, geçici hatırlatıcıların önceliğini izleyen geçici bir bildirimdir ve mevcut geri bildirim süresi sonunda otomatik olarak geri çekilir. Sessize alınmış cihaz için kalıcı bir simge gösterilmez. Tüm kapsüller sessize alma kapsülüyle aynı yüksekliktedir. Uzun süren AI görevleri ve medya ana adada kalır. Her iki kota stilinde de sağlayıcının kendi simgesi halkanın ortasında yer alır. Kompakt stil yalnız halkayı ve simgeyi gösterir; ayrıntılı stil değerleri de gösterir. Ayrıntılı kapsülün genişliği içeriğine göre ayarlanır. Evcil hayvan bulunduğu tarafta dışa kayar. iPhone tarzı animasyonda kapsül ana adadan uzaklaşır. Aradaki köprü uzar, ana ada tarafında kalın kalıp kapsüle doğru incelir ve iki yanda ayna simetrisi oluşturur; ardından daralıp kopar. Kapsül durduğunda tamamen ayrıdır. Kaybolurken hareket tersine döner ve kapsül ana adayla yeniden birleşir. Kapsüller ekran görüntülerinde görünür kalır. Tüm yüzen adalar ve geçici köprüler, ekran başına seçim dahil, seçili daraltılmış ada malzemesini — siyah, buzlu cam veya Liquid Glass — kullanır. Ayarlar → Genel → Dynamic Island Stili bölümündeki “Dynamic Island Görünümü”, “Gerçekçi” veya “Düz” (varsayılan) seçeneklerini sunar; Gerçekçi, sürükleme veya kaydırmayla ayarlanan ölçekli metal tamburlu ve sabit göstergeli mekanik zamanlayıcının yanı sıra sade düğme biçimlerini koruyarak ince cam gölgeleme, üzerine gelindiğinde veya etkinken yumuşak ışık vurgusu ve basıldığında çökme efekti sunar; parlamalar ölçülü tutulur. Zamanlayıcı çalışırken veya duraklatılmışken tamburla süre değiştirilemez. “Ekranı Temizle” tıklama noktasından tüm ekrana siyah yayar (Hareketi Azalt açıkken anında); gerçekçi “Uyanık Tut” solda güneş ve metni, sağda yumuşak altın ışık akışını korur, yalnızca etkinken hafifçe akmayı sürdürür ve Hareketi Azalt açıkken sabit kalır. Genişletilmiş ada ve paylaşılan cam yüzeyler (Komut Paleti ve Hızlı Eylemler gibi), hem Liquid Glass hem de Buzlu Cam modlarında Ayarlar → Genel → Görünüm ayarını izler: Açık mod alt kısımda daha aydınlık kırık beyaz yarı saydam tona, Koyu mod ise dumanlı gri tona geçer (Saydamlığı Azalt açıkken eşdeğer opak geçişler korunur). Ayarlar → Genel → Dynamic Island Stili altındaki “Mevsim, Bayram ve Şehir Manzaraları” (varsayılan kapalı), genişletilmiş adanın kenarlarında geçerli mevsimi, bayramları ve uygulama dilini otomatik izleyen sade süslemeler gösterir (hava durumu açıkken Ayarlar arama kutusu ve üst bölümde hafif canlı hava efektleri ekler); Hareketi Azalt açıkken sabit kalır. “Sistem Bildirimlerini Yansıt” (varsayılan olarak kapalı, Ayarlar → Özellikler → Bilgi ve Bildirimler altında), yoklama yapmadan olay tabanlı Erişilebilirlik izniyle diğer uygulamaların macOS bildirim şeritlerini Dynamic Island’a yansıtır. Kaynak uygulamayı açmak için tıklayın veya kapatmak için × düğmesine basın; Zisla’nın kendi uyarıları hariç tutulur.',
        detail: 'Özel konum · Kalıcı durum simgeleri · Uyarlanan bilgiler · Yeni bağlantı önceki bildirimi değiştirir',
      },
      dailyBriefing: {
        title: 'Gününüz bir günlük özette',
        description: "Sekiz şablondan seçin; kullanım, yazma, sistem ve zisla etkinlik verilerini belirleyip önizleyin. PNG’yi elle veya günlük seçilen saatte dışa aktarın. Ekran Süresi geçmişi açık ve kullanılabilir olduğunda kullanılır. Ayarlar → Kayıt Konumu altında ayrı bir aktarma klasörü seçin. Gerçek hesap kotalarını ve ölçüm zamanlarını da ekleyebilirsiniz. Otomatik dışa aktarma seçilen saate planlanır ve mevcut sistem ölçümlerini yeniden kullanır.",
        detail: '8 şablon · İçerik seçimi · Önizleme ve zamanlı PNG aktarma',
      },
      userCare: {
        title: 'Çalışırken bakım hatırlatmaları',
        description: 'Mola, su, hareket ve göz dinlendirme aralığını ayarlayın. İletiler konuya ve günün saatine göre değişir. Doğal molalar, kilit ve uyku sayacı sıfırlar. Odak bitişi ve not eylemleri kısa geri bildirim gösterebilir. Ayarlar’dan açıp kapatın.',
        detail: 'Ayarlanabilir aralık · Saate göre iletiler · Rastgele emoji ve kaomoji',
      },
      contextNotes: {
        title: 'Konuma bağlı notlar',
        description: 'Web sayfası, uygulama penceresi veya masaüstüne düzenlenebilir not kaydedin ve dönünce görün. Pencere görüntüsü ekleyin, rafta yönetin ve bir saatten üç güne tekrarlanan hatırlatmalar ayarlayın ya da kapatın.',
        detail: 'Konum notları · Pencere görüntüleri · Tekrarlanan hatırlatmalar',
      },
      recording: {
        title: 'Stüdyoda kaydedin ve düzenleyin',
        description: "Ekran, pencere veya alanı kaydedin; izleri, altyazıları ve görüntü/ses efektlerini düzenleyip aktarın. Uyumlu aygıtlarda HDR ve raftan medya aktarımı. Ekranın tamamını veya bir bölümünü kaydederken Dinamik Ada’yı da kayda ekleyebilirsiniz. Bu seçenek varsayılan olarak kapalıdır ve tek pencere kaydını etkilemez. Kayıt çubuğundaki teleprompter her zaman üstte kalır ve varsayılan olarak videoda görünmez.",
        detail: 'Portre ve ses efektleri · Renkli imleç izleri · Çoklu iz oynatma ve aktarma',
      },
      permissions: {
        title: 'Sistem izinleri tek yerde',
        description: "Ayarlar → İzinler bölümünde durumu inceleyin, desteklenen istekleri başlatın veya ilgili sistem sayfasını açın. Erişim verildikten sonra izin durumu yenilenir. Uygulama sürükleme yardımcısı, uygulamanın eklenmesini gerektiren izinlerde yardımcı olur. Ayarlar → İzinler bölümündeki halka, verilen izin sayısını toplam izin sayısına göre gösterir.",
        detail: "İzin durumu · İstekler ve bağlantılar",
      },
      imageTools: {
        title: 'Görsel Araçları',
        description: 'Ayarlar’da dokuz yerel araç: sıkıştırma; PNG, JPEG, WebP, AVIF ve JPEG XL dönüştürme; boyutlandırma ve kırpma; en küçük biçimi karşılaştırma; döndürme ve yansıtma; filigran; mozaik ve bulanıklaştırma; metin ve tablo tanıma; arka plan kaldırma. Toplu veya ZIP dışa aktarın; Ayarlar → Kayıt Konumu’nda ayrı görsel klasörü seçebilirsiniz. Metin veya görsel filigranını tek konuma ya da tüm sayfaya tekrarlı yerleştirin; renk (yalnızca metin), konum (tek yerleştirme), boyut, opaklık, dönme açısı ve aralığı (tekrarlı yerleştirme) ayarlayın.',
        detail: '9 yerel araç · Beş biçim · Toplu ve ZIP dışa aktarma · İşleme özgü animasyonlar',
      },
      audioTools: {
        title: 'Ses araçları',
        description: 'Ayarlar’da dönüştürme, sıkıştırma, kırpma, bölme, birleştirme ve miks, videodan ses çıkarma, LUFS normalleştirme, geçişler, hız ve perde, gürültü ve sessizlik giderme, EQ, dinamik, kanallar ve etiketler dahil 27 yerel işlem. FFmpeg ve ffprobe gerektirir; dışa aktarırken dosya veya klasör seçin.',
        detail: '27 yerel işlem · Düzenleme ve miks · FFmpeg ve ffprobe · İşleme özgü animasyonlar',
      },
      pdf: {
        title: 'PDF araçları',
        description: "Ayarlar’da kullanılabilir. Mac'inizde çalışan 13 işlem: birleştirme, bölme, döndürme, kırpma, görüntü ve Office dosyalarını dönüştürme, görüntü olarak oluşturma, metin çıkarma, metin veya görüntü filigranı ekleme, sayfa numarası ekleme, şifreleme, parolayı kaldırma ve meta verileri düzenleme. Metin ve görseller tek bir filigran ekleme sayfasını paylaşır; tek konuma ya da tüm sayfaya tekrarlı yerleştirme, renk (yalnızca metin), konum (tek yerleştirme), boyut, opaklık, dönme açısı ve aralık (tekrarlı yerleştirme) ayarları sunulur. Belge metni seçilebilir kalır. Filigranlı dışa aktarma, PDF iç bağlantılarının hedef sayfasını, konumunu ve yakınlaştırma düzeyini korur.",
        detail: 'Cihazda çalışan 13 araç · Kendi sıranızla birleştirin · Hiçbir şey Mac\'inizden çıkmaz · İşleme özgü animasyonlar',
      },

      windowPreviews: {
        title: 'Pencereye bakın, tıklayıp geçin',
        description:
          'Dock veya Command-Tab üzerinden pencereleri önizleyin, etkinleştirmek için karta tıklayın. Pencereler eskiden (solda) yeniye (sağda) sıralanır ve bir Dock önizleme kartının üzerine gelmek tıklamadan önce pencereyi ekranda geçici olarak gösterir. Yeni yapılandırmalar bu özelliği açar; özelliği ve izinlerini Ayarlar’dan yönetin. Kapalı ve yinelenen pencereler filtrelenir; bağlam menüleri açıkken Dock önizlemeleri gizli kalır.',
        detail: 'Dock ve Command-Tab · Tıklayarak geçiş · Ayarlanabilir',
      },
      capture: { title: 'Ekran görüntüleri, kaydırmalı yakalama ve sabitleme', description: 'Akıllı bölge seçimi, Dikdörtgen ve Fosforlu kalem araçlarının metni ve bağlantıları satırlar boyunca izlemesini sağlar. Dikdörtgenin köşe yarıçapı ayarlanabilir. ' + 'Özelleştirilebilir kısayollarla ekran görüntüsü alın, sabitleyin veya kaydırmalı görüntüleri birleştirin. Vurgulayın, görüntü bölgelerini çıkarın, köşeleri yuvarlayın ve dışa aktarırken açıklamaları koruyun. Metni tanıyıp kopyalayın, çevirip sonucu kopyalayın veya tabloları .xlsx olarak aktarın. Görüntüleri rafa alın. Ayarlar ses ve Hızlı Eylem çakışmalarını denetler. Kaydetme kutusu Ayarlar → Kayıt Konumu altındaki ekran görüntüsü klasöründe açılır. Sabitlenen görüntüler yeni yakalamalarda korunur. Uzun çekimler için yavaş otomatik kaydırmayı kullanın; desteklenen cihazlarda HDR ekran görüntüsü alabilirsiniz. Yakalama alanını pencereye hizalama, ayarlar penceresini de kapsar. Sabitlenen görüntüler, araç çubuğu veya izleme dörtgeniyle yakınlaştırıldığında ya da bir köşesi sürüklendiğinde çerçeveleriyle birlikte ölçeklenir. “Saklanan ekran görüntüleri düzenlenebilir kalsın” seçeneği varsayılan olarak açıktır. Raftaki ekran görüntüsü kartında “Düzenlemeye devam et” seçeneğini seçin. “Düzenlemeleri uygula” aynı öğeyi günceller ve düzenleyiciyi açık bırakır. Bir görüntüyü sabitledikten sonra yeni bir ekran görüntüsü başlatın ve seçim alanını sabitlenmiş görüntünün penceresine hizalamak için imleci görüntünün üzerine getirin. Akıllı gizleme, seçilen hassas metni bu Mac üzerinde bulur ve bulanıklaştırma veya mozaikle kapatır. Yoğunluk ayarlanabilir; bulanıklaştırma varsayılan olarak orta düzeydedir. Mozaik, özgün pikselleri örneklemek yerine kapatılan alanı opak sentetik bloklarla değiştirir.', detail: 'Vurgulama ve çıkarma · Tanıma, çeviri ve kopyalama · Yuvarlak köşeler ve .xlsx' },
voice: { title: 'Sesli giriş ve temizleme', description: 'Sistemin konuşma tanımasını, alan sözlüklerini ve özel sözcükleri kullanarak kayıt için bir tuşla geçiş yapın veya konuşmak için tuşu basılı tutun. İsterseniz Ollama, LM Studio ya da uzak bir modelle anlamı koruyarak dökümü düzeltin ve açıkça sıraladığınız maddeleri biçimlendirin. Ayarlar → Sistem İzleme ve Temizlik, 7, 15 veya 30 günden eski kayıt seslerini silip metinleri saklayabilir; otomatik temizlik varsayılan olarak kapalıdır. İsteğe bağlı resmi “LipSense” eklentisi (dev.zisla.lip-reading, varsayılan olarak kapalı) İngilizce ve Mandarin dudak okuma modellerini ayrı ayrı indirmeyi destekler ve kullanılmayan modeli bellekten kaldırır. Kısayolu ve kayıt modunu Ayarlar → Sesli Giriş bölümünde ayarlayın. LipSense’i Ayarlar → Eklentiler bölümünde yalnızca bir kez etkinleştirin. Sesli Giriş sayfası birleştirme durumunu ve model yönetimi bağlantısını gösterir. Sistem konuşma tanıma Çince ve İngilizceyi destekler. LipSense her iki dil için dudak okuma modeli sunar. Çince model yaklaşık 1,1 GB boyutundadır ve yalnızca ticari olmayan araştırmalar için lisanslanmıştır. Dudak okuma modelini ve sözcük listesini indirmek için zisla, Mac’in bölgesi Çin ana karası olarak ayarlandığında önce ModelScope’u, diğer bölgelerde Hugging Face’i dener. İndirme başarısız olursa diğer kaynağı dener. Modeli Ayarlar → Sesli Giriş bölümünden indirin. Ayarları kapattığınızda indirme devam eder. İlerlemeyi Dinamik Ada’nın Ana sayfa sekmesindeki ayrı karttan izleyin. Ayarlar → Sesli Girdi bölümünde tanıma dilini seçin veya sistem ayarını izleyin. Dudak okuma modellerini diller için ayrı ayrı indirin. Uygun model yüklendiğinde ve kamera erişimi verildiğinde LipSense, genel sesli girişte, Glider ve Luma / Orbit içinde sesi ve dudak okumayı birleştirir. Sesli giriş ayarlarına varsayılan mod ile birleşik, yalnızca ses ve yalnızca dudak okuma kısayollarını da ekler. Mandarin modelinin ağırlıkları yalnızca ticari olmayan araştırmalar içindir.', detail: 'İki kayıt modu · Sözlükler ve etkin sözcükler · İsteğe bağlı model temizleme' },
      media: { title: 'Medya ve sistem ortam sesleri', description: 'Çalan içeriği adanın üstünden kontrol edin veya bir macOS sistem ortam sesi seçin. Ekran kilitlendiğinde, ekran koruyucu başladığında ya da ekran uykuya geçtiğinde otomatik olarak durabilir. Dalga biçimi veya kapak parıltısını seçin; oynatma ilerlemesi kompakt ve yüzen görünümlerde de yer alır. Parçadaki tüm sanatçıları görün ve şarkı sözlerini müzikle birlikte takip edin. Daraltılmış durumda eşzamanlı şarkı sözü yoksa veya video oynatılıyorsa ayrıntılı mod otomatik olarak kompakt moda döner. Genel MediaRemote meta verileri eksikse veya başka bir uygulamayı gösteriyorsa, uygulama adına dönmeden önce oynatılan içeriğin başlığını göstermek için zisla etkin ses uygulamasını paket kimliğiyle sorgular.', detail: 'Oynatma denetimi · Eşzamanlı şarkı sözleri · Ortam sesi otomatik durur' },
      browserDownloads: { title: 'Tarayıcı indirme ilerlemesi', description: 'Safari, Chrome, Edge, Firefox, Brave, Vivaldi, Opera ve Arc indirmelerini algılar; kaynaklarını ve canlı ilerlemeyi ekranın üstünde gösterir. Tarayıcı sağladığında ilerleme gerçek hedef dosya adını gösterir. Sistemin geçici klasöründe bir .crdownload dosyasının bulunması tek başına indirme kartının görünmesine yol açmaz. Komut satırı araçlarının .part dosyaları tarayıcı indirme kartı oluşturmaz. Geçici dosya kaybolduğunda kart yaklaşık 0,5 saniye sonra gizlenir. Daha sonra başarılı olduğu doğrulanan aktarım yine Klasörü Aç seçeneğini sunar.', detail: '8 tarayıcı · Kaynak algılama · Tamamlanma bildirimi' },
      copyAssistant: { title: 'Hızlı Eylemler ve akıllı sonraki adımlar', description: "Etkinleştirildiğinde kopyalanan metin, bağlantı, dosya veya görüntü ayrı bir üst çubukta önizlenir; açma, Finder'da gösterme, arama, çevirme, hesaplama veya kaydetme gibi sonraki adımlar yalnızca onayınızdan sonra gerçekleştirilir. Tarayıcı indirmesi veya AirDrop aktarımı bittikten sonra Hızlı Eylemler ile dosyanın klasörünü açın. Chrome’un varsayılan ve seçilen indirme klasörleri desteklenir; indirme ilerlemesinden bağımsız açılıp kapatılır. IP adreslerinde sorgulama ve bağlantı açma ayrı eylemlerdir. Dönüşüm yerel küçük para birimlerini tanır; katalog Emoji 18.0 içerir. Kaydedilen metin ve görüntüler Ayarlar → Kayıt Konumu altındaki ayrı Hızlı Eylem klasörünü kullanır. Uygulama açılmadığında Hızlı Eylemler bütünlüğünü, imzasını ve macOS güvenlik politikasını kontrol eder; kontroller geçince karantina özniteliklerini kaldırıp uygulamayı açabilir. Ayarlar → Hızlı Eylemler altında tanınan türlerin eylem sırasını değiştirin. Tutarlar bölgesel para simgelerini ve önekli para birimi kodlarını destekler. Komut algılama here-document belgelerini destekler. Ayarlar → Hızlı Eylemler → Arama motoru bölümünde Yuanbao Arama’yı veya başka bir arama motorunu seçin. Ayrıca Ayarlar → Hızlı Eylemler altında Eşleştirme Önceliği (Önce Hızlı Notlar veya Önce Pano) seçilerek kopyalanan anahtar sözcükler Hızlı Notlar ve pano geçmişiyle eşleştirilebilir (birebir aynı kayıtlar hariç) ve eşleşen içerik yapıştırmanız için panoya kopyalanır. “macOS Bir Uygulamayı Açamadığında Bildir” varsayılan olarak açıktır ve Erişilebilirlik izni gerektirir. Açıkça seçilen bir işlem, kopyalanan kabuk komutlarını Terminal veya iTerm’de ya da arka planda sessizce çalıştırır.", detail: 'Cihazda tanıma · Hızlı Not ve pano eşleştirme · Varsayılan Command+N' },
      aiManagement: { title: 'AI CLI ve Skills yönetimi', description: "Ayarlar'dan popüler AI CLI'larını algılayın, kurun, güncelleyin ve kaldırın; yerel Skills'leri inceleyip yönetin, böylece terminaller ve araçlar arasında daha az geçiş yapın. Sürüm denetimini destekleyen kurulu CLI’lar için otomatik güncellemeyi seçin ve Skills öğelerini sembolik bağlantı veya dosya kopyasıyla eşitleyin.", detail: 'Algıla ve kur · Güncelle ve kaldır · Yerel Skills' },
      pet: { title: 'Ada evcil hayvanı', description: 'Evcil hayvanlar, içe aktarılanlar önde olacak şekilde 6 sütunlu bir ızgarada görünür; 300 punto yüksekliğindeki alanın içinde dikey kaydırma yapılır. Hayvanları bu alanın üstünden içe aktarın ve içe aktarılanları kendi kartlarından kaldırın. Genişletilmiş hayvan ve karakter kataloğundan seçin ya da desteklenen görüntü, animasyon veya videoyu adlandırarak içe aktarın. Evcil hayvanların önizlemesine bakıp birini sabit tutabilir veya zisla’nın listenizden her gece yerel saatle gece yarısında ya da belirlediğiniz aralıklarla rastgele bir hayvan seçmesini sağlayabilirsiniz. Adanın iki yanına yerleştirin ve içe aktarılanları Ayarlar’dan kaldırın. Animasyonlar en fazla 30 saniye, dosyalar en fazla 100 MB olabilir. Adayı bir ekranda genişlettiğinizde diğer ekranlardaki evcil hayvanlar yerinde kalır. Evcil hayvanı içe aktarmadan önce ilk karenin önizlemesini inceleyin. Seçilen kartlar, görünüm ayarlarıyla aynı nötr Liquid Glass yüzeyini kullanır. İç kaydırma çubuğu görünür kalır; üst ve alt kenarlar ayarlar sayfasıyla aynı solma ve ölçekleme efektlerini kullanır. Rastgele geçişte Değişim aralığı, Evcil hayvan modu ayarının hemen altında yer alır; ardından taraf seçimi gelir. Rastgele geçişte tüm hayvanlar seçildiğinde Tümünü Seç düğmesi Tümünün Seçimini Kaldır olarak değişir. Seçimi boşaltmak, yeniden bir hayvan seçene kadar hayvanı gizler.', detail: 'Önizleme ve rastgele değişim · Görüntü ve video içe aktarma · Özel hayvanları kaldırma' },
      lockScreen: { title: 'Kilit ekranı bilgileri', description: "Tarihi, durumu ve çalan içeriği isteğe bağlı olarak macOS kilit ekranında gösterin.", detail: "İsteğe bağlı · Odağı almaz" },
      agentChat: {
        title: "Luma · Ajan Sohbeti",
        description: "Varsayılan olarak kapalı resmî eklenti. Ayarlar → Eklentiler bölümünde etkinleştirip Dinamik Ada Luma sayfasından veya Komut Paleti’nden açın. Araçlar otomatik etkinleşir ve girdi ile sonuçlar genişletilebilir zaman çizelgesinde görünür; masaüstü denetimi gerektiğinde `operate_mac`, Glider etkin ve yapılandırılmışsa sohbetin izin moduna göre Glider’ı otomatik çağırır, her sohbet için düşünme düzeyini (veya kapalı), bağlam penceresini ve 3 izin modunu (Her Seferinde Sor / Otomatik Onayla / Tam Erişim) ayarlayabilirsiniz. Sağ tıklayıp yeniden adlandırın, Finder klasör yoluna göre gruplayın veya arşivleyin; “Arşivlenen sohbetler” bölümünden geri yükleyin veya silin. Tamamen kendi Swift HTTP altyapımızla çalışır; yerel modelleri, 4 uzak protokolü (OpenAI uyumlu, OpenAI Responses, Anthropic Uyumlu, Gemini Uyumlu) ve Magpie tarzı düzenleyiciyi (protokol algılama, test modeli, model bazlı deneme, çoklu model listesi, özel/alınan simge, API anahtarını göster/gizle, algılanan bağlam pencereleri) ile kimlik bilgisi kopyalamayan CC Switch (15721) ve magpie (3425) yerel ağ geçitlerini destekler. Otomasyonlar (zamanlanmış görevler) Luma kenar çubuğundan erişilebilir; görev başına model, izin modu, etkinleştirme/devre dışı bırakma anahtarı, “Şimdi Çalıştır” ve özel sohbet dizisi geçmişiyle (`Luma/sessions.sqlite` içinde saklanır) bir kez, aralık (her N dakikada bir), günlük ve haftalık zamanlamaları destekler. Yorum veya yanıt için mesaj metnini seçin, bir turdan yeni dal oluşturun ve görselleri ya da dosyaları yapıştırın veya ekleyin. Yeni sohbet kısayolu (varsayılan: ⌃⇧N) Dinamik Ada’yı genişletir ve Luma’da yeni bir sohbet açar. Modeli giriş alanının altından seçin. Dosya ekleri, “Uygulama Anlık Görüntüsü” ve “Anlık Görüntü Seç” (Glider tarzı yapışmalı seçici) için soldaki + işaretini, dikte için Gönder düğmesinin yanındaki mikrofonu kullanın (⌘D). Varsayılan Uygulama Anlık Görüntüsü kısayolları: Luma için üç kez U ve Orbit için üç kez R. Bunları Luma veya Orbit ayarlarında yeniden kaydedin (tek bir normal tuş üç dokunuşla, tek bir değiştirici tuş çift dokunuşla ve tuş kombinasyonu basıldığında çalışır; tek tuşlu kısayollar Giriş İzleme izni gerektirir ve basılan tuşlar yine öndeki uygulamaya yazılır). Yakalamalar Ekran Kaydı izni, Erişilebilirlik (AX) metni ise Erişilebilirlik izni gerektirir. Alan 1 satırdan 5 satıra kadar genişler, ardından metni alan içinde kaydırabilirsiniz. nanobot esintili canlı düşünme ve yürütme zaman çizelgesi sunar (akış halinde akıl yürütme, dikey hat, adım süresi ve SQLite’a kaydedilen açılır düşünce ile araç girdi/çıktı kartları).",
        detail: "Sohbetler ve arşivler bu Mac’te saklanır.",
      },
      orbit: {
        title: "Orbit · Masaüstü asistanları (geçici ad)",
        description: "Resmî eklenti, varsayılan olarak kapalıdır. Ayarlar → Eklentiler’den açıp Dynamic Island’da Orbit ile resmî (çevrimdışı official.json) veya üçüncü taraf (third-party.json) şablonlarla botlar oluşturabilirsiniz. Her bot tek bir uzun süreli sohbet, düzenlenebilir «Uzun süreli bellek» (`update_memory` ile güncellenebilir) ve yerleşik ya da özel görsel/GIF avatar (çalışırken hareketli, arşivde uykuda, Hareketi Azalt’a uyar), sesli sohbet, toplantı taslakları, ekler, “Uygulama Anlık Görüntüsü” / “Anlık Görüntü Seç” (Glider tarzı yapışmalı seçici; varsayılan: Luma için üç kez U ve Orbit için R; Luma veya Orbit ayarlarında yapılandırılabilen kısayolda tek normal tuş üç dokunuşla ve tek değiştirici tuş Giriş İzleme izniyle çift dokunuşla çalışırken basılan tuşlar yine öndeki uygulamaya yazılır, kombinasyon ise basıldığında çalışır; Ekran Kaydı ve Erişilebilirlik izinleri gerekir) ve zamanlanmış görevler sunar. Luma’dan ayrı olarak yerel SQLite Orbit/bots.sqlite dosyasına kaydedilir. Her bot düşünme düzeyi, bağlam penceresi ve 3 izin modunu destekler; masaüstü gerektiğinde `operate_mac` aracını Glider açık ve yapılandırılmışsa Glider ile, kapalıysa yerleşik Computer Use ile otomatik çalıştırır. Orbit ayar sayfasında Uygulama Anlık Görüntüsü kısayolu yapılandırılabilir; bot oluşturma/yönetme/devretme, paylaşılan yetenekler, çoğaltma/gizleme, @ ve ⌘K desteklenir. Bellek artık `manage_memory`, otomatik bellek, tekilleştirme, 30 günlük kayıt saklama, tek tıkla unutmalı kaynak gösterimi ve Gizli Mod ile 3 katmanlıdır (Bot Belleği, Paylaşılan Bellek ve Günlük Kayıt).",
        detail: "Dynamic Island’da botları, uzun süreli belleği, GIF avatarları, sesi ve zamanlanmış görevleri yönetin.",
      },
      localPlugins: {
        title: "Eklenti dizini",
        description: "Ayarlar → Eklentiler sayfasında resmî ve üçüncü taraf eklenti bağlantılarını ada, kimliğe veya URL’ye göre arayın. Bir klasörü veya ZIP dosyasını içe aktarın. Bildirim dosyasındaki iletiyi görmek için Dene’yi, yerel kaydı kaldırmak için Sil’i seçin. Aynı sayfadan resmî Glider eklentisini (geçici ad, varsayılan olarak kapalı) etkinleştirerek görsel destekli bir modelle Mac’inizi ses veya metinle yönlendirebilir veya kontrol edebilirsiniz. Model yalnızca hedef pencerenin görüntüsünü alır. Hassas işlemler onay için duraklar. Varsayılan kısayollar ses için ⌃⇧A, metin için ⌃⇧B ve hedef seçmek için ⌃⇧C’dir. Giriş alanı Dinamik Ada’nın hemen altında ortalanır. Giriş alanı yerel bağlam ve geçmişe göre sonraki işlemi tahmin eder; doldurmak için Tab tuşuna basın. macOS 27 veya daha yeni bir sürümü çalıştıran Apple çipli bir Mac’te Qwen3-VL 2B modelini Ayarlar → Glider bölümünden indirin. Dinamik Ada’nın Ana sayfa sekmesinde her indirme için ayrı bir ilerleme kartı görünür. Glider belirttiğiniz uygulamayı açar ve her adımdan önce hedef pencerenin görüntüsünü ve erişilebilirlik denetimlerini kontrol eder. Glider’ın durumunu AI bilgisi → Görevi çalıştır bölümünde izleyin. Esc, Glider’ı yalnızca panel klavye odağındayken kapatır ve görevi durdurur. Ayarları olan etkin eklentiler, Diğer grubunun altındaki Eklentiler grubunda görünür. “İşlem onayı” bölümünde “Akıllı onay” (varsayılan) veya “Doğrudan uygula” seçeneğini belirleyin. “İşlem İmleci Göster” (`showCursor`) varsayılan olarak açıktır ve hedefi gösterir. Bu gösterge ekran görüntülerine dahil edilmez. Görev durduğunda, Esc tuşuna bastığınızda veya güvenli giriş başladığında kaybolur. Glider, desteklenen uygulamalarda arka planda çalışabilir. Fare işaretçisini hareket ettirmeden girdiyi yalnızca doğrulanmış hedefe gönderir. Hedefi doğrulayamazsa durur. Glider ayarlarında “Skill İçe Aktar” düğmesine tıklayın ve bir dosya (`.md`/`.markdown`/`.txt`) veya klasör seçin. Her skill’i ayrı ayrı etkinleştirebilir, devre dışı bırakabilir veya silebilirsiniz. İsteğe bağlı YAML başlığındaki `apps` alanına uygulama adlarını veya paket kimliklerini yazın. Tüm uygulamalar için alanı boş bırakın. Skill’ler yalnızca ipucu sağlar. Güvenlik, gizlilik ve onay kuralları geçerliliğini korur. Sesli komutlar gönderilmeden önce yazıya aktarmanın tamamlanması için kısa bir duraklama bekler ve işlem bittikten sonra Glider’ı durdurana veya kapatana kadar sonraki komutu dinlemeye devam eder. Hedefi seçip “click here 10 times” veya “keep clicking here” yazın. Glider tıklarken yeni bir komut verebilir veya “pause”, “resume” ya da “stop” kullanabilirsiniz. Sesle başlatırsanız Glider tıklarken dinlemeye devam eder. Dinlemeyi durdurmak için mikrofona tıklayın. GitHub, Gitee, GitLab, Codeberg, Bitbucket veya GitCode depolarına bağlanan üçüncü taraf eklentiler, depo bağlantısını açan bir Star düğmesini eylemlerinin yanında gösterir. Glider ayarlarında “Engellenen uygulamalar” bölümüne .app paketleri ekleyerek Glider’ın bu uygulamaları yakalamasını, başlatmasını veya kontrol etmesini engelleyebilirsiniz (Bundle ID büyük/küçük harf duyarsız eşleştirilir).",
        detail: "Kaynak kodu · Lisanslar · Yerel içe aktarma",
      },
      recommendedTools: {
        title: 'Önerilen uygulamalar',
        description:
          'Kayıt ve video düzenleme için OpenScreen, pencere önizleme ve uygulama geçişi için DockDoor, macOS için yerel terminal çalışma alanı olarak Zshell, AI kodlama aracı yapılandırması ve proxy geçişi için CC Switch ile AI hesap toplama ve yerel yönlendirme için Magpie uygulamalarını keşfedin. Bunlar ayrı kurulan üçüncü taraf uygulamalardır.',
        detail: 'Masaüstü araçları keşfedin · Üçüncü taraf uygulamalar · Ayrı kurulum',
      },
      commandPalette: {
        title: 'Komut Paleti',
        description:
          "Ada modüllerini, açma kapama seçeneklerini, ayarları ve araçları klavyeyle arayıp ilgili yeri açın veya seçeneği hemen değiştirin. Desteklenen tüm dillerde ve Çince pinyin ile baş harfleriyle aramayı destekler. Diğer bölümünde Apple Kestirmeleri’ni açarak bu Mac’teki kestirmeleri çalıştırabilir ya da içe aktarılan yapay zekâ CLI oturum açma profiline istem gönderip yanıtı palette okuyabilirsiniz. Komut Paleti varsayılan olarak açıktır. Ana anahtarı Ayarlar → Özellikler → Pencere bölümünden yönetin. Kestirmeyi ve Apple Kestirmeleri’ni Bilgi grubunun son sayfası olan Ayarlar → Bilgi → Diğer bölümünde yapılandırın. Kaydedilmiş seçimler ve kestirmeler korunur. Varsayılan olarak ⇧⌘S veya özel bir genel kestirmeyle açılır. Palet, adanın buzlu cam veya Liquid Glass ayarını izler. Üst kısmı siyah, alt kısmı yarı saydamdır.",
        detail: 'Çok dilli ve pinyin arama · Apple Kestirmeleri ve AI CLI · Varsayılan ⇧⌘S',
      },
    },
  },
  ai: {
    eyebrow: "AI İŞ AKIŞI",
    title: "AI görevlerini, <span>kullanımı ve kotaları izleyin.</span>",
    lede: "Görevleri uygulamaya, model kullanımını tarihe göre ve hesapların kalan kotalarını görüntüleyin.",
    summaryMono: "GÖREVLER / KULLANIM / KOTALAR",
    summaryLede: "AI görevleri, kullanım ve kotalar tek yerde.",
    toolsHeading: 'Desteklenen AI araçları',
    toolsLede: "Desteklenen CLI, masaüstü uygulaması ve IDE görevlerini algılar.",
    toolsAriaLabel: 'Desteklenen AI araçları',
    boundariesHeading: "Gizlilik",
    privacyPoints: [
      "Görev durumu ve kullanım Mac’inizde saklanır",
      "İstem ve yanıt metinleri okunmaz",
      "Konuşmalar yüklenmez",
    ],
    bridgeHeading: 'Kendi görevlerinizi bağlayın',
    bridgeLede: "Komut dosyalarını ve derleme görevlerini durum çubuğunda göstermek için zislactl kullanın.",
    zislactlTaskTitle: 'Derleme ve yayınlama',
    copyZislactlAriaLabel: 'zislactl komutunu kopyala',
  },
  flow: {
    eyebrow: 'ETKİLEŞİM RİTMİ',
    title: 'Yukarı gelin, <span>bakın, sonra bırakın.</span>',
    lede: 'Odağı asla almaz ve baktığınızda yeniden kapanır.',
    ariaLabel: 'Ekran üstü etkileşim ritmi',
    summaryMono: 'DURUM ÇUBUĞU / 3 ADIM',
    summaryLede: 'İhtiyaç duyduğunuzda genişler, okumanız bitince geri çekilir.',
    summaryNote: 'İşaretçi konumuyla tetiklenir. İçerik yokken yer kaplamaz ve kullandığınız uygulamanın odağını asla çalmaz.',
    steps: {
      trigger: { phase: 'Tetikle', title: 'İşaretçiyi ekranın üst orta kısmına taşıyın', desc: "Çentikli ekranlarda ve harici monitörlerde çalışır." },
      review: { phase: 'İncele', title: 'Mevcut duruma göz atın', desc: 'Medya, dosyalar, AI, gündem ve sistem araçları aynı yerde bulunur.' },
      dismiss: { phase: 'Kapat', title: 'Yaptığınız işe dönün', desc: 'İşaretçiyi uzaklaştırdığınızda kapanır; genişletme uygulamayı etkinleştirmez ve odağı almaz.' },
    },
  },
  help: {
    "title": "zisla kullanmaya başlayın",
    "lede": "Bir görev seçin; giriş, adımlar, izinler ve kayıt konumunu izleyin. Bu özellikler, henüz yayımlanmamış çalışmalar dahil güncel kaynak kodunu yansıtır. Kullanılabilirlik için kurulu sürümünüzün sürüm notlarını kontrol edin.",
    "labels": {
      "entry": "Giriş",
      "shortcuts": "Kısayollar",
      "permissions": "İzinler",
      "output": "Sonuç ve depolama"
    },
    "guides": {
      "command-palette": {
        "title": "Komut Paleti",
        "summary": "Ada modüllerini, açma kapama seçeneklerini, ayarları ve araçları klavyeyle arayın.",
        "entry": "Komut Paleti varsayılan olarak açıktır. Ana anahtarı Ayarlar → Özellikler → Pencere bölümünden yönetin. Kestirmeyi ve Apple Kestirmeleri’ni Bilgi grubunun son sayfası olan Ayarlar → Bilgi → Diğer bölümünde yapılandırın. Kaydedilmiş seçimler ve kestirmeler korunur.",
        "steps": [
          "Paleti açın ve bir adın tamamını veya bir bölümünü yazın. İlgili yeri açmak veya seçeneği değiştirmek için sonucu seçin. Desteklenen dillerden herhangi birinde arayın veya baochiliangping, bao chi liang ping ya da bclp baş harfleri gibi Çince pinyin kullanın. Aramayı temizlemek ve tam listeyi görmek için × simgesine tıklayın. Arama boşken × düğmesi görünür kalır. Temizledikten sonra odak arama alanında kalır.",
          "Palet, adanın buzlu cam veya Liquid Glass ayarını izler. Üst kısmı siyah, alt kısmı yarı saydamdır. Açık paleti ekran görüntüsüne almak için Zisla’nın ekran görüntüsü kestirmesine basın ve sürükleyerek paletin alanını seçin.",
          "Ayarlar → Bilgi → Diğer bölümünde Apple Kestirmeleri’ni açarak bu Mac’teki mevcut kestirmeleri listeleyin. Çalıştırmak istediğiniz kestirmeyi seçin.",
          "İçe aktarılan yapay zekâ CLI oturum açma profilini seçin, bir istem girin ve Çalıştır’ı seçin. CLI kullanılabilir olmalı, yapay zekâ ilerleme ve kullanım takibi açık olmalıdır."
        ],
        "shortcuts": "Varsayılan kestirme ⇧⌘S’dir. ⌘K gibi başka bir genel kestirme kaydedebilirsiniz. Komut Paleti’ni kapatmak için bu kestirmeye tekrar basın veya Esc tuşuna basın. ↑ ve ↓ ile ilerleyin, Return ile seçin.",
        "permissions": "Apple Kestirmeleri ve yapılandırılan yapay zekâ CLI kendi izinlerini ve oturum açma gerekliliklerini uygular.",
        "output": "macOS seçili kestirmeyi çalıştırır. CLI yanıtları palette görünür."
      },
      "clipboard": {
        "title": "Kopyaladığınızı yeniden kullanın",
        "summary": "Geçmişten bulun veya kopyalama sonrası bir işlem seçin.",
        "entry": "Ada → Pano; Ayarlar → Hızlı işlemler.",
        "steps": [
          "Geçmişi veya hızlı işlemleri açıp örnek metin ya da bağlantı kopyalayın.",
          "Panoyu açın, süzün veya arayın, ardından kopyalamak için öğenin içeriğine çift tıklayın. Daha fazla geçmiş yüklendiğinde kaydırma çubuğu boş bir sütun ayırmadan listenin üzerinde görünür. Sayfa değiştirildiğinde liste en üste döner. Silinen tek bir kayıt solarak kaybolur; Hareketi Azalt açıkken hemen kaldırılır.",
          "Okunaklı metin içeren örnek bir resmi kopyalayın, cihazda arka plan tanımasını bekleyin ve asıl resmi bulmak için içindeki bir sözcüğü arayın.",
          "Metni tanımak veya kopyalamak için resme sağ tıklayın; tanıma sürerken iptal edebilirsiniz. Arka plan tanıması metni otomatik kopyalamaz.",
          "Hedef uygulamaya yapıştırın; yeni kopyada hızlı işlem penceresinden sonraki adımı seçin.",
          "Ayarlar → Hızlı Eylemler → Arama motoru bölümünden arama motorunu seçin. macOS bölgesi Çin anakarası olduğunda varsayılan motor Yuanbao Arama’dır. Diğer bölgelerde Google kullanılır. Güncellemeler kayıtlı seçimi korur.",
          "Ayarlar → Hızlı Eylemler bölümünde «Hızlı Notlar ve Pano Eşleştirme»yi etkinleştirip «Eşleştirme Önceliği»ni (Önce Hızlı Notlar veya Önce Pano) seçin. Anahtar sözcük kopyalandığında ilk eşleşen kayıt görünür (birebir aynı metin hariç); onaylamak sonucu elle yapıştırmanız için panoya kopyalar.",
          "Bir kabuk komutunu kopyaladıktan sonra Terminal veya iTerm için “Ön planda çalıştır”, sessiz çalıştırma için “Arka planda çalıştır” seçin. Yalnızca kopyalamak komutu çalıştırmaz. Ön planda çalıştırma, Otomasyon izni isteyebilir."
        ],
        "shortcuts": "Command+1…9 ve Command+0 işlem sırasını izler. Yeni ayarlarda Command+N ayrıca ilk işlemi çalıştırır; Command+Delete kapatır. Kayıtlı veya temizlenmiş kısayollar korunur.",
        "permissions": "Geçmiş ve tanıma yereldir. Değiştirici/fare tetikleyicileri Giriş İzleme, isteğe bağlı kopyalama hareketi Erişilebilirlik ister. Çeviri seçilen hizmeti kullanır.",
        "output": "Geçmiş yerel uygulama verisindedir. Metin/resim kaydı Ayarlar → Kayıt konumu → Hızlı işlemler kullanır; yeni varsayılan ~/Downloads/quick."
      },
      "clipboard-paste-queue": {
        "title": "Sırayla Yapıştır",
        "summary": "Metinleri, görselleri ve dosyaları tekrarlarıyla birlikte toplayıp kopyalandıkları sırada tek tek yapıştırın. Sırayla Yapıştır varsayılan olarak kapalıdır. Toplama sona erdiğinde ve her yapıştırmadan sonra Dinamik Ada sıradaki öğenin önizlemesini ve kalan öğe sayısını gösterir.",
        "entry": "Ayarlar → Özellikler → Ortam ve dosyalar bölümünden Sırayla Yapıştır’ı etkinleştirin. Kısayolları Ayarlar → Bilgi → Diğer bölümünden özelleştirin.",
        "steps": [
          "“Toplamayı başlat veya durdur” kısayoluna bir kez basın ya da menü çubuğundaki zisla simgesinden “Toplamayı Başlat”ı seçin.",
          "Öğeleri istediğiniz sırayla kopyalayın, sonra aynı kısayola tekrar basın veya menü çubuğundan toplamayı bitirin. Dinamik Ada, toplamanın başladığını, her bir öğenin kuyruğa eklendiğini ve toplamanın durduğunu bildirir.",
          "Yapıştırmayı destekleyen bir hedefe odaklanın ve her öğe için menü çubuğundan “Sonraki Öğeyi Yapıştır”ı seçin veya kısayoluna bir kez basın. Kalan öğeleri silmek için menü çubuğunu veya “Kuyruğu Temizle” kısayolunu kullanın."
        ],
        "shortcuts": "Varsayılan kısayollar “Toplamayı başlat veya durdur” için ⌃⇧⌘D, “Sonraki Öğeyi Yapıştır” için ⌃⇧⌘P ve “Kuyruğu Temizle” için ⌃⇧⌘R’dir. Her kısayol Control, Shift, Command ve kullanılabilir bir harf gerektirir ve istenildiğinde temizlenebilir. Geçersiz, çakışan veya kullanılamayan kısayollar otomatik olarak temizlenir ve Dinamik Ada’da hata bildirimi gösterilir. Command+V sistemin yapıştırma kısayolu olarak kalır.",
        "permissions": "Yapıştırma için macOS Erişilebilirlik izni gerekir. Command+V, parola alanları ve özel düzenleyiciler dahil geçerli giriş alanına yapıştırır. Toplama sırasında Hızlı Eylemler’de hariç tutulan kaynak uygulamalar ile özel veya geçici olarak işaretlenen kopyalar atlanır.",
        "output": "Kopyalanan içerik için Hızlı Eylemler toplama sırasında duraklatılır ve toplama bittikten sonraki ilk kopyalamada devam eder. Kuyruk bellekte kalır ve özellik kapatılınca temizlenir. Göndermeden önce hedef veya pano değişirse ya da gönderim başarısız olursa öğe yeniden denemek için kuyrukta kalır. En yeni kopya korunur. Pano denetimleri arasında üzerine yazılmış kopyalar geri getirilemez."
      },
      "capture": {
        "title": "Ekranı yakalayın ve düzenleyin",
        "summary": "Ekran görüntüsü veya kaydı düzenleyip dışa aktarın.",
        "entry": "Menü çubuğu → Görüntü/Kayıt; Ayarlar → Kayıt → Stüdyo.",
        "steps": [
          "Bölge veya pencere yakalayın; düzenleyin, kopyalayın, kaydedin veya rafa koyun. Oklar varsayılan olarak “Sivrilen” stilini kullanır. Stil seçicisinde solda “Sivrilen”, sağda “Çizgi” bulunur. Metin tanıma sonuçları simgenin altında ve her iki tarafta boşluk bırakır, uzun satırları alt satıra geçirir. İletişim kutusunun yüksekliği sınırlıdır; uzun sonuçlar içinde dikey olarak kaydırılır. Kopyalama metnin tamamını korur. Sonuç simgesinin köşeleri yuvarlatılmıştır. Metin tanıma sonuçları ve ayarlardaki kaydırma kenarları giderek bulanıklaşır; başa veya sona kaydırıldığında ilk veya son satır net görünür. Dinamik Ada içindeki posta listeleri, not listeleri ve not düzenleyicileri de aynı yumuşak kaydırma kenarlarını kullanır. Bulanık metin, belirgin bir ayırıcı çizgi veya keskin bir kesilme olmadan arka plana doğru yumuşakça kaybolur. Not düzenleyicilerindeki geçiş alanı genişletildi; efekt, Dinamik Ada’nın her sayfasının üst kısmına ve her iki ayarlar paneline de uygulanır. Metin tanıma sonucu pencereleri, geçerli ekranın kullanılabilir alanının ortasında açılır. Ekran görüntülerini pencerelere hizalama, zisla ayarlar penceresini de kapsar.",
          "“Saklanan ekran görüntüleri düzenlenebilir kalsın” seçeneği varsayılan olarak açıktır. Raftaki ekran görüntüsü kartında “Düzenlemeye devam et” seçeneğini seçin. “Düzenlemeleri uygula” aynı öğeyi günceller ve düzenleyiciyi açık bırakır. Bu seçenek açıkken özgün görüntü ve açıklamalar bu Mac’te kalır. Saklanan ekran görüntüsü silinince bu veriler de silinir. Kopyalama ve dışa aktarma, düzenlemeleri içeren PNG’yi kullanır. Seçeneği kapattığınızda yeni görüntüler yalnızca PNG olarak saklanır. Önceden saklanan özgün görüntüler korunur. Bir renk örneği alıp HEX kodunu kopyalamak için “Damlalık” aracını kullanın. Görüntü veya renk kopyalanınca Dinamik Ada üzerinde “Panoya kopyalandı” bildirimi görünür.",
          "Ekran, pencere veya bölge seçin; yalnızca gereken ses/kamera kaynaklarını açın. Ekran ve bölge kayıtlarına adayı eklemek için Kayıt ayarlarında veya yakalama çubuğunda “Zisla Dinamik Ada’yı kaydet” seçeneğini açın.",
          "Kayıt çubuğundan teleprompteri açıp metni yazın veya yapıştırın. Taşımak için üst tutamacı, boyutlandırmak için kenarları sürükleyin. Hızı, yazı boyutunu, satır aralığını ve metin ile arka plan opaklığını ayarlamak, metni ortalamak veya yatay çevirmek için imleci panelin üzerine getirin. Panel varsayılan olarak kayda girmez. Bu ekran veya bölge kaydına eklemek için başlamadan önce “Teleprompteri kaydet” seçeneğini işaretleyin.",
          "Kaydı durdurun, stüdyoda düzenleyip önizleyin ve istediğiniz biçimde dışa aktarın.",
          "Bir görüntüyü sabitledikten sonra yeni bir ekran görüntüsü başlatın ve seçim alanını sabitlenmiş görüntünün penceresine hizalamak için imleci görüntünün üzerine getirin.",
          "Ekran görüntüsü veya resim düzenleyicisinde Dikdörtgen ya da Fosforlu kalem aracını seçin. Akıllı bölge seçimi modunu açmak veya kapatmak için Control+C tuşlarına basın. Bu Mac üzerinde algılanan metin, bağlantı veya dikdörtgen alanı önizlemek için imleci üzerine getirin. Adaya tıklayın. Satır sonlarını izlemek için bir metin satırından diğerine sürükleyin. Metin aralığı seçilmediğinde elle dikdörtgen çizebilirsiniz. Dikdörtgen seçeneklerinde Köşe yarıçapı, renk ve çizgi kalınlığıyla aynı satırdadır. Köşeler varsayılan olarak diktir. PNG dışa aktarımında ve düzenlenebilir saklamada şekil korunur. Akıllı bölge seçimiyle metni seçtikten sonra aralığı ayarlamak için başlangıç ve bitişteki iki tutamacı sürükleyin; tutamaçlar metin sınırlarına oturur. Dikdörtgenler ve elipsler varsayılan olarak kırmızı kenarlıklı ve saydam dolguludur. Kenarlığı veya dolguyu seçip hazır renkleri, paleti veya damlalığı kullanın. Köşe yarıçapını seçili dikdörtgen üzerindeki tutamacı sürükleyerek de ayarlayabilirsiniz. Elipsleri döndürme tutamacıyla çevirebilirsiniz. Bir oku seçtiğinizde kalınlık kaydırıcısı geçerli çizgi kalınlığını gösterir ve değişiklikleri hemen uygular.",
          "Ekran görüntüsü düzenleyici araç çubuğunda Bulanıklık’ı açın ve Akıllı gizleme’yi seçin. Tarama hemen başlar. Eşleşme bulunmazsa Akıllı gizleme seçili kalır ve ekran görüntüsü değişmez. Sonuçları sağdaki Kategoriler menüsünden filtreleyin. Her alanı ayrı ayrı taşıyabilir veya silebilirsiniz. E-posta, telefon numarası, IP adresi, web adresi, ödeme kartı veya erişim anahtarını seçin. Bulanıklaştırma veya Mozaik’i seçip yoğunluğu ayarlayın. Hızlı metin taraması bu Mac üzerinde yalnızca siz başlattığınızda çalışır. Metin tanıma içeriği atlayabilir; paylaşmadan önce her işareti kontrol edin. Kopyalama ve dışa aktarma işlenmiş görüntüyü kullanır. Saklanan ekran görüntülerini düzenlenebilir tutarsanız özgün görüntü ve açıklamalar bu Mac’te kalır. Mozaik, özgün pikselleri örneklemek yerine kapatılan alanı opak sentetik bloklarla değiştirir."
        ],
        "shortcuts": "Control+1 görüntü; Control+2 uzun görüntü. Control+Shift+1/2/3 ekran/pencere/bölge kaydı; Control+Shift+6 stüdyo. Ayarlarda değiştirilebilir. Ekran görüntüsü alanını seçerken işaretçiyi bir rengin üzerine getirip HEX değerini kopyalamak için C tuşuna basın; renk göstergesi bu kısayolu gösterir. Kopyalamadan sonra “Kopyalandı” kısa süreyle ipucunun yerine geçer, ardından ipucu geri gelir. Stüdyonun zaman çizelgesinde Delete/Forward Delete/Command+Delete seçili klipleri siler; Command+A tümünü seçer, Command+C kopyalar, Command+X keser, Command+V yapıştırır, Command+Z geri alır ve Command+Shift+Z yineler. Command+S projeyi kaydeder. Bir metin alanı odaktayken düzenleme kısayolları metne uygulanır. Command tuşunu basılı tutarak tıklamak klibin seçim durumunu değiştirir.",
        "permissions": "Ekran Kaydı izni gerekir. Mikrofon ve kamera kendi izinlerini ister; kamera önizlemesi de buna dahildir.",
        "output": "Yeni varsayılanlar: görüntüler ~/Downloads/picture, kayıt/projeler ~/Downloads/video. Klasörler ayrı ayarlanır. Bazı biçimler FFmpeg ister. Ses videodan önce bitse de MP4 dışa aktarımı tamamlanır; düzenlenen sürenin tamamı ve sessiz aralıklar korunur."
      },
      "shelf": {
        "title": "Dosyaları raf üzerinden aktarın",
        "summary": "Asılları kopyalamadan dosyaları başka uygulama için hazırlayın.",
        "entry": "Ada → Raf; üst tetikleme alanına sürükleyin.",
        "steps": [
          "Örnek dosyayı yukarı sürükleyin veya hareket açıksa sürüklerken işaretçiyi sallayın.",
          "Rafı açıp kategori veya gereken öğeleri seçin.",
          "Hedefe sürükleyin, Finder’da gösterin veya paylaşın; saklanan ekran görüntüsü PNG olarak kaydedilebilir.",
          "Dosya veya klasör seçip bağlam menüsünden ZIP sıkıştırmasını seçin; arşiv rafa döner.",
          "Raftan resim seçip boyutlandırma veya biçim dönüştürmeyi seçin; resim araçlarını çalıştırın ve başarılı çıktılar rafa dönsün.",
          "Resim, video veya ses seçip kayıt stüdyosunun medya kitaplığına aktarın; geçerli proje ve zaman çizelgesi korunur.",
          "Yerel Ağ Aktarımı varsayılan olarak açıktır. Ayarlar → Bilgi → Diğer → Raf bölümünden kapatabilirsiniz. Rafta bir dosyaya, klasöre veya kaydedilen ekran görüntüsüne sağ tıklayın ya da birden fazla öge seçtikten sonra İşlemler’i açın. Yerel Ağ Aktarımı’nı seçin, 1 ile 60 dakika arasında bir süre girin (varsayılan 10 dakika) ve Paylaşımı Başlat’a tıklayın. Paylaşım penceresi işaretçinin bulunduğu ekranın ortasında açılır ve içeriğin boyutu değiştiğinde ortada kalır.",
          "URL’yi paylaşmak için Bağlantıyı Kopyala’ya tıklayın. Aynı güvenilir yerel ağdaki iPhone, Android cihaz veya Windows bilgisayarla QR kodunu tarayın ya da kopyalanan bağlantıyı tarayıcıda açın ve İndir’e tıklayın. Klasör veya birden fazla öge ZIP olarak indirilir.",
          "Bağlantıyı süresi dolana kadar yeniden kullanabilirsiniz. Cihazlardan biri yerel ağdan ayrılırsa bağlantıya erişilemez. Süre dolmadan her iki cihaz aynı ağa yeniden bağlanır ve Mac aynı adreste kalırsa bağlantı tekrar çalışabilir. Bağlantıyı iptal etmek için başlık çubuğundaki kapatma düğmesine tıklayın, Esc tuşuna basın veya özelliği kapatın. Dosyalar şifrelenmemiş HTTP üzerinden gönderilir.",
          "Raf araç çubuğunda “Rafı Temizle”ye tıklayın ve tüm öğeleri kaldırmak için onaylayın. Özgün dosyalar Finder’da kalır.",
          "Bırakma Ön Ayarları varsayılan olarak açıktır. Ayarlar → Bilgi → Diğer → Raf bölümünde yapılandırın. Bir ad verin ve klasöre kopyalama, klasöre taşıma, Çöp Sepeti, ZIP, görüntü dönüştürme, görüntü boyutlandırma, ses dönüştürme veya Yerel Ağ Aktarımı işlemini seçin. Dosya üreten işlemler için hedef klasör seçin. Dosyaları raftaki veya sallamayla açılan penceredeki ön ayara bırakın ya da rafta dosyaları seçip ön ayara tıklayın. Taşı ve Çöp Sepeti yalnızca orijinal dosyaları kabul eder. Çöp Sepeti’ne taşıma onay ister. Başarılı taşımadan sonra raf başvuruları kaldırılır. Görseller seçilen en uzun kenara göre orantılı küçültülür, küçük görsellerin boyutu korunur ve sonuç PNG olarak kaydedilir. Ses seçilen biçime dönüştürülür, varsayılan M4A’dır. Yerel Ağ Aktarımı paylaşım penceresini açar. Bağlantıyı oluşturmak için Paylaşımı Başlat’a tıklayın. Mevcut hedef dosyalar korunur ve yeni dosya adlarına numara eklenir. Görüntü dönüştürme ve boyutlandırma, bağımlılık bileşenlerindeki libvips’i gerektirir. Ses dönüştürme FFmpeg ve ffprobe gerektirir."
        ],
        "shortcuts": "İşaretçiyle sürükleyin. Sallama hareketi ayrı ayarlanır; sabit kısayol gerekmez.",
        "permissions": "Dosya seçici ve güvenli yer imleri seçili dosyalara erişim sağlar. Yakalama Ekran Kaydı ister.",
        "output": "Raf başvuruları ve saklanan ekran görüntüleri yerel olarak kaydedilir. Ön ayar çıktıları seçilen hedefe yazılır. Taşı, orijinal dosyanın konumunu değiştirir. Çöp Sepeti, orijinalleri Çöp Sepeti’ne taşır. Bağlam menüsünün ZIP arşivleri ve Görsel Araçları’nın başarılı çıktıları rafa döner. İçe aktarılan medya kayıt projesinin kitaplığına eklenir."
      },
      "weather": {
        "title": "Mevcut en kapsamlı hava durumunu görüntüleyin",
        "summary": "Geçerli veya kayıtlı konumların hava durumunu kontrol edin ve eksik bilgileri tamamlayın.",
        "entry": "Ada → Ajanda; Ayarlar → Hava Durumu.",
        "steps": [
          "Ayarlar → Özellikler’de Hava Durumu’nu etkinleştirin; hava durumu ayarlarında başka yerler arayıp kaydedin.",
          "Ajanda’yı açın veya hava durumunu yenileyin. Eksik alanlar en kapsamlı sonuç temel alınarak diğer kaynaklarla tamamlanır.",
          "Ek kaynaklar kullanılamıyorsa mevcut bilgiler korunur ve alınamayan ölçümler gösterilmez.",
          "Katkıda bulunan kaynakları hava listesi altındaki bağlantılardan kontrol edin; resmî uyarılar ayrı alınır."
        ],
        "shortcuts": "Ajanda’daki yenile düğmesini kullanın; sabit bir genel kısayol yoktur.",
        "permissions": "Geçerli konum için konum izni gerekir; elle eklenen yerler için gerekmez. Hava durumu ve uyarılar ağı kullanır.",
        "output": "Hava durumu bellekte, kayıtlı yerler yerel olarak tutulur. Tamamlama yapılamazsa mevcut kısmi veriler gösterilir; bir saatten eski tahminler gizlenir."
      },
      "meeting": {
        "title": "Toplantıya katılın ve notları saklayın",
        "summary": "Takvim toplantısını bağlam notuyla ilişkilendirin.",
        "entry": "Ada → Takvim; Ayarlar’da takvim ve bağlam notlarını açın.",
        "steps": [
          "Desteklenen toplantı bağlantısı ve geçerli başlangıç/bitiş zamanı olan etkinlik oluşturun veya açın.",
          "Katıl’a basın; geri sayım 10 dakika önce görünür.",
          "Etkinlikten not oluşturun, kaydedin veya ilişkilendirin; takvimden ya da raftan yeniden açın."
        ],
        "shortcuts": "Katılma ve notlar düğmelerle yapılır. Başka konumlarda ayarlanan tuşu basılı tutup sallayın; varsayılan Command.",
        "permissions": "Takvim erişimi gerekir. Pencere notları Erişilebilirlik, eklenen görüntüler Ekran Kaydı gerektirebilir.",
        "output": "Toplantı notları yerel raf verisindedir. Hızlı Notlar ayrı özelliktir ve Apple Notlar’ı kullanır."
      },
      "ai": {
        "title": "AI bağlayın ve kotaları kontrol edin",
        "summary": "Görevleri, kayıtlı kullanımı ve hesap kotalarını izleyin.",
        "entry": "Ayarlar → AI; ada → AI izleyici.",
        "steps": [
          "Ayarlar → AI → Etkinlik ve Kullanım İzleme yalnızca algılanan aracıları gösterir ve mevcut yerel yollarını okur. Sağlayıcı anahtarı etkinlik ve token toplamayı yönetir; hesap kotaları ayrı ayarlanır. AI izlemeyi kapatmak bu özelliğin arka plan çalışmasını durdurur.",
          "Kimlik bilgileri olmasa da kota anahtarları değiştirilebilir. Sağlayıcı durumu oturum açma veya faturalandırma için bağlı hesap gerekip gerekmediğini açıklar. İzlemeyi açmadan önce uygulamayı veya CLI’ı yükleyin. İlgili kota anahtarını açmadan önce web sitesi Cookie bilgilerini kaydedin. Antigravity Gemini ile Claude/GPT izleme ve gösterimi ayrı kalır. Gemini App için izlemek istediğiniz herhangi bir Google hesabının gemini.google.com/usage Cookie bilgisini kaydedin; Gemini CLI bağımsızdır. Delta ve Zed, barındırılan modeller için aynı bütçeyi kullanır. “Zed / Delta” bölümünde, Delta’da kullandığınız hesabın dashboard.zed.dev sitesindeki Cookie bilgisini kaydedin. Yeni Cookie öncekinin yerini alır ve hem Zed hem de Delta için izlenecek hesabı belirler. Kota izleme kapalıyken de Ayarlar algılanan oturum durumunu gösterir. GPT ve Codex, Ayarlar → Ağ bölümündeki proxy etkinse onu kullanır. Cursor, Grok Build olarak görünür ve mevcut ayarları korunur. Antigravity CLI (agy) ve Gemini CLI uygulamalarını ayrı ayrı yükleyip güncelleyebilirsiniz. agy kotasını Antigravity altında kontrol edin. Copilot CLI ve Qoder yerel oturumları kullanabilir. Seçilen hesap veya bölge için erişim izni vermek üzere anahtar simgesine tıklayın. Her ikisi de çalışırken Antigravity.app, Gemini.app’ten önce gelir ve yalnızca Antigravity.app kullanılamadığında Gemini.app veya agy CLI’ye dönülür. Bağlı Google AI Ultra üçüncü taraf aylık kotaları OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini ve fx · Gemini olarak ayrı gösterilir (fx anahtar zinciri için anahtar simgesiyle izin verilebilir); Amp · Gemini için doğrulanmış yerel uç nokta yoktur. Etkin Antigravity sohbetleri (conversation_summaries.db, etkin alt ajanları kök sohbete toplayarak) ve OpenCode v2 oturumları (session_v2) doğrudan yerel salt okunur SQLite veritabanlarından izlenir.",
          "Örnekleme/sıfırlama zamanı ve uyarıları görün; geçmişi açın veya .xlsx dışa aktarın. Aynı Qoder satırında “Uluslararası” ve “Çin” seçeneklerini ayrı ayrı işaretleyebilirsiniz. Her web sitesinin kimlik bilgileri için başlık, giriş alanı ve düğmeler tek satırda kalır. Kaydırırken genişletilen satırlar üst kenarda biraz küçülür ve alt kenarda biraz büyür. “Hareketi Azalt” bu efekti kapatır.",
          "Yapay zekâ izleme, çalışan Rakazo Desktop botlarını gösterir. Zisla, masaüstü uygulaması kapalıyken de yerel kurulumdaki kayıtlı token kullanımını Pi altında içe aktarır. Grok Build, tamamlanan turları ~/.grok/sessions dizininden içe aktarır. Özgün tarihler ve modeller korunur; tekrar taramalar kullanımı iki kez saymaz.",
          "zislactl ile gönderilen durum kartları, isteğe bağlı bir hızlı eylemle birlikte doğrudan adanın Ana sayfa sekmesinde görünür. Aynı kimliğe sahip kartı güncellemek için card-update, etkin kartları listelemek için card-list ve kartı kaldırmak için card-remove kullanın. Kart, süresi dolana veya kaldırılana kadar görünür.",
          "Ayarlar → AI → CLI ve Skills bölümünde sürüm denetimini destekleyen kurulu CLI’lar için gerektiğinde otomatik güncellemeyi açın. Skills altında hedefleri ve “Sembolik bağlantı” veya “Dosya kopyalama” seçeneğini belirleyin; kopyaları yenilemek için “Skills'i Şimdi Senkronize Et” kullanın. Yeni yapılandırmalarda CLI otomatik güncellemeleri ve eşitleme hedefleri kapalıdır. Eşitleme hedeflerinin ve bulunan Skills öğelerinin anahtarları her satırın sonundadır.",
          "Skills eşitleme hedefleri, yönetilen her Agent’ın varsayılan kullanıcı dizinini kapsar ve varsayılan olarak kapalı kalır. GLM Coding, Claude Code (~/.claude/skills) dizinini paylaşır. Grok ~/.grok/skills, OpenCode ~/.config/opencode/skills, Pi ise ~/.pi/agent/skills kullanır.",
          "“Düşük kota uyarıları” geçicidir ve otomatik olarak kapanır. Kotayı görünür tutmak için Ayarlar → AI bölümünde “Kalıcı kota bilgisi” seçeneğini açın. Bu seçenek, özel konumdaki adalarda ve “Daraltılmış durumda yüzen adalar” açıkken Çentik modu veya Kamera konumu için kullanılabilir. Kalıcı gösterim, yapay zekâ görevleri bittiğinde de açık kalır.",
          "İsteğe bağlı “Ada içinde AI onayı ve hızlı yanıt” (Ayarlar → AI) varsayılan olarak kapalıdır. Etkinleştirildiğinde bekleyen (`blocked`) AI görev satırları İzin ver, Reddet ve hızlı yanıt denetimlerini gösterir ve istemleri ya da yanıt gövdelerini okumadan `zislactl` hook için yapılandırılmış yanıtları yerel kuyruğa yazar. Kuyruktaki kararları okumak için --consume ile response-poll, hook içinde beklemek için response-wait --id <id> --timeout <1-3600> ve eski kayıtları silmek için response-clear kullanın."
        ],
        "shortcuts": "İzleyici veya Ayarlar’ı kullanın; sabit genel kısayol gerekmez. zislactl belgelenmiş bağımsız değişkenleri kullanır.",
        "permissions": "Yerel algılama yapılandırılmış durum okur. Kota kontrolü sağlayıcıya bağlanır; isteğe bağlı AI düzenlemesi seçilen model veya CLI’ı kullanır.",
        "output": "Görev/kullanım: ~/Library/Application Support/zisla/ai-state.sqlite. Kotalar sağlayıcı örnekleridir, token tahmini değildir; eksik veri kullanılamaz kalır."
      },
      "orbit": {
        "title": "Orbit · Masaüstü asistanları (geçici ad)",
        "summary": "Uzun süreli sohbet, kalıcı bellek, görsel/GIF avatar, ses, ekler, zamanlanmış görevler ve otomatik masaüstü kontrolüne sahip botlar oluşturun.",
        "entry": "Orbit’i Ayarlar → Eklentiler bölümünde etkinleştirin (varsayılan kapalı), ardından Dinamik Ada Orbit sayfasını veya Komut Paleti’ni açın.",
        "steps": [
          "Bot düzenleyicisini açın. Yerleşik official.json çevrimdışı resmî şablonlar sunar; kaydetmeden önce kaynak, avatar ve talimatları önizleyin.",
          "~/Library/Application Support/zisla/Orbit/bots/third-party.json içine göreli yol veya doğrudan HTTPS .md bağlantıları ekleyip düzenleyicide Yenile’ye tıklayın. Uzak .md dosyaları yalnızca seçildiğinde ve yönlendirme olmadan yüklenir.",
          "Adı, talimatları, Uzun süreli bellek alanını ve yerleşik ya da özel görsel/GIF avatarı özelleştirin. Avatarlar çalışırken hareket eder, arşivde uyur ve Hareketi Azalt’a uyar; bellek her iletiyle gönderilir ve `update_memory` ile güncellenebilir.",
          "“Zamanlanmış görev” metni ve saati girin, günlük tekrar için “Her gün” seçeneğini işaretleyip Zisla’yı açık bırakın. Arşivleme zamanlamayı duraklatır.",
          "+ menüsünden “Ek ekle” (görsel, PDF veya UTF-8 metin), “Uygulama Anlık Görüntüsü” (ön pencere görseli ve Erişilebilirlik metni), “Anlık Görüntü Seç” (Glider tarzı yapışmalı seçici), “Sesli sohbet” (duraklamadan sonra gönderir) veya “Toplantı notları” (metin inceleme için taslakta kalır) başlatın.",
          "Modeli giriş alanının altından seçin. Dosya ekleri, “Uygulama Anlık Görüntüsü” ve “Anlık Görüntü Seç” (Glider tarzı yapışmalı seçici) için soldaki + işaretini, dikte için Gönder düğmesinin yanındaki mikrofonu kullanın (⌘D). Varsayılan Uygulama Anlık Görüntüsü kısayolları: Luma için üç kez U ve Orbit için üç kez R. Bunları Luma veya Orbit ayarlarında yeniden kaydedin (tek bir normal tuş üç dokunuşla, tek bir değiştirici tuş çift dokunuşla ve tuş kombinasyonu basıldığında çalışır; tek tuşlu kısayollar Giriş İzleme izni gerektirir ve basılan tuşlar yine öndeki uygulamaya yazılır). Yakalamalar Ekran Kaydı izni, Erişilebilirlik (AX) metni ise Erişilebilirlik izni gerektirir. Alan 1 satırdan 5 satıra kadar genişler, ardından metni alan içinde kaydırabilirsiniz.",
          "Masaüstü kontrolü gerektiğinde bot, izin moduna göre `operate_mac` aracını otomatik çağırır: Glider açık ve yapılandırılmışsa Glider’ı, kapalıysa botun seçili modeliyle yerleşik Computer Use’u kullanır.",
          "Modeller ve kontroller: Luma ve Orbit tamamen kendi Swift HTTP altyapımız üzerinde çalışır; yerel modelleri ve 4 uzak protokolü (OpenAI uyumlu, OpenAI Responses, Anthropic Uyumlu, Gemini Uyumlu) destekler. Magpie tarzı düzenleyici protokol algılama, test modeli, model bazlı deneme, çoklu model listesi, özel/alınan simge, API anahtarını göster/gizle ve bağlam penceresi algılama sunar; her sohbette düşünme düzeyi (veya kapalı), bağlam boyutu ve 3 izin modu ayarlanır. “Yerel ağ geçidi” altında CC Switch (15721) veya magpie (3425) seçip listeyi yenileyin ya da model adını girin; Zisla kimlik bilgilerini kopyalamaz."
        ],
        "shortcuts": "⌘D Sesle Giriş’i açıp kapatır; ⌘N Yeni bot; ⌘Return gönderir; Esc üretimi durdurur.",
        "permissions": "Ses için mikrofon ve konuşma tanıma gerekir. “Uygulama Anlık Görüntüsü”, “Anlık Görüntü Seç”, Glider ve yerleşik Computer Use (`operate_mac`) için Ekran Kaydı ve Erişilebilirlik gerekir; tek tuşlu Uygulama Anlık Görüntüsü kısayolları ayrıca Giriş İzleme gerektirir. İletiler, bellek ve ekler seçilen modele gönderilir.",
        "output": "Botlar, uzun süreli sohbetler, avatarlar ve bellek Luma/sessions.sqlite’dan ayrı olarak yerel SQLite ~/Library/Application Support/zisla/Orbit/bots.sqlite dosyasına kaydedilir. Özel şablonlar ~/Library/Application Support/zisla/Orbit/bots/third-party.json konumundadır. Orbit’te arşiv yoktur; Ayarlar → Orbit sayfasında Uygulama Anlık Görüntüsü kısayolu ayarlanır ve grubu silmek botları Grupsuz bölümüne taşır."
      },
      "media-tools": {
        "title": "Resim, ses ve PDF işleyin",
        "summary": "Bağımsız yerel araçları örneklerle kullanın.",
        "entry": "Ayarlar → Resim / Ses / PDF araçları.",
        "steps": [
          "Resim ekleyin, işlem ve seçenekleri seçin, çalıştırıp sonucu veya ZIP dışa aktarın.",
          "Raftan resim seçip boyutlandırma veya biçim dönüştürmeyi seçin; resim araçlarını çalıştırın ve başarılı çıktılar rafa dönsün.",
          "Bileşenlerden FFmpeg ve ffprobe kurun, ses ekleyin, kesme veya karıştırma seçip çıktı dosyası ya da klasörü belirleyin. İşlem listesini kaydırırken etiketler ve simgeler üstte küçülür, altta büyür.",
          "PDF’leri sırayla ekleyin, çalıştırıp kaydedin. Office dönüşümü yerel LibreOffice veya OpenOffice ister."
        ],
        "shortcuts": "Araç düğmeleri; sabit genel kısayol yok.",
        "permissions": "Seçici, seçili dosya ve klasörlere erişim verir. İşlem yerel; bileşen kurulumu indirme yapar.",
        "output": "Yeni varsayılanlar: resim ~/Downloads/picture, PDF ~/Downloads/pdf; ayrı ayarlanır. Ses, dışa aktarma penceresini kullanır."
      },
      "daily-briefing": {
        "title": "Günlük özet oluşturun",
        "summary": "İstatistikleri önizleyip PNG aktarın.",
        "entry": "Ayarlar → Günlük özet.",
        "steps": [
          "Şablon ve istatistik seçin.",
          "Önizlemeyi açıp mevcut verileri ve çıktı klasörünü kontrol edin.",
          "Bugünü aktarın veya günlük aktarımı açıp saat seçin."
        ],
        "shortcuts": "Önizleme ve aktarım düğmeleri; sabit kısayol yok.",
        "permissions": "İlgili istatistikleri açın. Ekran Süresi geçmişi Tam Disk Erişimi isteyebilir; kotalar sağlayıcıdan sorgulanır.",
        "output": "PNG özet klasöründe; yeni varsayılan ~/Downloads/daily. Eksik veri ölçülmüş sıfır değildir."
      },
      "desktop": {
        "title": "Pencereleri önizleyip bağlam notu yazın",
        "summary": "Pencereye geçip o konuma not bırakın.",
        "entry": "Ayarlar → Pencere önizleme / Bağlam notları; Dock, Command+Tab ve raf.",
        "steps": [
          "Önizleme ve izinleri açın, Dock uygulamasına gidin veya Command+Tab kullanıp karta tıklayın.",
          "Örnek sayfa, pencere veya masaüstünde ayarlı tuşu tutup sallayın; yazıp kaydedin.",
          "Konuma dönün veya raftan açın; isterseniz yinelenen hatırlatma ya da pencere resmi ekleyin."
        ],
        "shortcuts": "Command+Tab uygulama değiştirir. Notlar varsayılan olarak Command tutar; değiştirilebilir.",
        "permissions": "Önizleme Erişilebilirlik ve Ekran Kaydı ister. Pencere algılama Erişilebilirlik, ek resimler Ekran Kaydı kullanır.",
        "output": "Notlar ve resimler ~/Library/Application Support/zisla altındaki yerel raf verisindedir."
      },
      "timed-idle-sleep": {
        "title": "Mac ve ekran uyanık kalsın (süreli)",
        "summary": "Seçtiğiniz süre boyunca ekranı açık tutun ve Mac’in boştayken ya da kapağı kapalıyken uykuya geçmesini önleyin.",
        "entry": "Ayarlar → Özellikler → Araçlar ve izleme",
        "steps": [
          "“Mac ve ekran uyanık kalsın (süreli)” özelliğini kullanmak için “Araç Kutusu”nu açın; ayrı bir anahtar yoktur.",
          "Araç Kutusu’nu açıp “Mac ve ekran uyanık kalsın (süreli)” seçeneğine tıklayın. Süreyi seçip “Başlat” düğmesine tıklayın. Varsayılan süre 30 dakikadır.",
          "Kalan süreyi Araç Kutusu’nda görün. “Uyanık Tut” seçeneğini kapattığınızda sayaç ekranı açık tutmaya ve Mac’in boştayken ya da kapağı kapalıyken uykuya geçmesini önlemeye devam eder. Erken bitirmek için × düğmesine tıklayın veya sürenin dolmasını bekleyin."
        ],
        "shortcuts": "Başlatmak için bir süre alanında Return tuşuna basın.",
        "permissions": "İstenirse yönetici izni verin. Kapak kapalıyken yerleşik ekran kapanabilir.",
        "output": "Süre dolduğunda, sayacı iptal ettiğinizde, özelliği kapattığınızda veya zisla’dan çıktığınızda sayaç değiştirdiği uyku ayarını geri yükler, ancak “Uyanık Tut” seçeneği kapalıysa. Uygulama çalışırken diğer güç istekleri etkin kalır. “Uyanık Tut”, çıkıştan sonra sistemin uyku ayarını devre dışı bırakabilir."
      },
      "desktop-pins": {
        "title": "Masaüstü sabitlemeleri",
        "summary": "Raf, pano geçmişi, hızlı notlar ve takvim öğelerini masaüstünde tutun.",
        "entry": "Ayarlar → Özellikler → Pencere → Masaüstü sabitlemeleri",
        "steps": [
          "“Raf”, “Pano geçmişi”, “Hızlı Notlar” veya “Takvim Etkinlikleri” bölümündeki bir öğeye sağ tıklayıp “Masaüstüne sabitle” seçeneğini belirleyin.",
          "Kartı başlığından sürükleyin. Kartı yeniden boyutlandırmak için sağ alt köşedeki tutamacı veya kartın kenarını sürükleyin. Görüntüler özgün oranlarını korur. Sabitlenmiş bir dosyanın önizlemesini Finder’a veya başka bir uygulamaya sürükleyin. Kopyalamak için karttaki metni seçip Command+C tuşlarına basın. Bir kartı vurgulamak için karta tıklayın. Tüm kartları vurgulamak için masaüstünde boş bir yere tıklayın. Saydamlık açıkken bir uygulama penceresine döndüğünüzde kartlar macOS 26 ve sonraki sürümlerde Liquid Glass, önceki sürümlerde buzlu cam görünümünü kullanır. Kısa önizlemede metnin başı ve sonu görünür. Uzun metnin tamamını okumak için kartı tıklayıp kartın içinde kaydırın. İçeriğin tamamını değiştirmek için “Düzenle” seçeneğini belirleyin.",
          "Kartı uygulama pencerelerinin önünde tutmak için “Her zaman üstte” seçeneğini belirleyin. Masaüstüne döndürmek için “Üstte tutmayı kaldır” seçeneğini belirleyin. Kartı kaldırmak için “Kapat” seçeneğini belirleyin. Tüm kartları gizlemek için “Masaüstü sabitlemeleri” ayarını kapatın. Kartları geri getirmek için ayarı yeniden açın."
        ],
        "shortcuts": "Karttaki metni düzenlerken kaydetmek için Command+S veya Command+Return, iptal etmek için Esc tuşlarına basın. Command+C ile kopyalayın ve Command+V ile yapıştırın. Command+Z ile geri alın ve Command+Shift+Z ile yineleyin. Kartı kapatmak için Command+W tuşlarına basın.",
        "permissions": "Notlar, Takvim ve Anımsatıcılar için mevcut izinleri kullanır.",
        "output": "Bir pano kartındaki değişiklikleri kaydettiğinizde kart güncellenir ve geçmişe yeni bir kayıt eklenir. Raf metni, hızlı not ve takvim değişiklikleri özgün öğeye yazılır. Görüntüler, videolar ve diğer dosyalar salt okunurdur."
      },
      "playback": {
        "title": "Oynatmayı seçip uygulama sesini karıştırın",
        "summary": "Çıkışı seçin ve ses çalan uygulamaları ayarlayın.",
        "entry": "Medya alanı → Çıkış; Ayarlar → Medya kaynağı; ada → Mikser.",
        "steps": [
          "Örnek ses oynatıp mevcut çıkışı seçin.",
          "Otomatik kaynak veya tercih edilen oynatıcı seçin, atlama aralığını ayarlayın (5, 10, 15, 30, 60 sn veya kapalı; varsayılan 15 sn) ve oynatma ile atlama düğmelerini deneyin.",
          "macOS 14.4+ üzerinde mikseri açın, Sistem Sesi Kaydı izni verip uygulamayı ayarlayın veya susturun."
        ],
        "shortcuts": "Düğmeler ve kaydırıcılar; sabit kısayol yok.",
        "permissions": "Mikser macOS 14.4+ ve Sistem Sesi Kaydı ister. Cihazlar bağlantıya bağlıdır; Bluetooth izin isteyebilir.",
        "output": "Çıkış sistem seçimidir. Uygulama sesleri yerelde hatırlanır; dosya aktarılmaz."
      },
      "system-av": {
        "title": "Sistem ses ve video denetimleri",
        "summary": "Adadaki mikserde yan yana bulunan denetimlerle çıkış sesini ve ekran parlaklığını ayarlayın veya varsayılan mikrofonu susturun. Kamera ve mikrofon kullanım uyarıları daraltılmış adada görünür. Mikrofon susturulmuşken başka bir uygulama onu kullanırsa ada, susturulmuş durumunu kısa süre gösterir. Her uygulama simgesini, adını, ses sürgüsünü ve susturma düğmesini tek satırda gösterir. Harici ekranlarda aynı satırın solunda ses, sağında parlaklık bulunur.",
        "entry": "Ayarlar → Sistem Ses ve Video Ayarları",
        "steps": [
          "Anahtarlar varsayılan olarak açıktır. Tüm özelliği açmak veya kapatmak için «Ayarlar → Özellikler → Uygulama ses düzeyi mikseri» yolunu kullanın. Uygulama Sesi dahil her denetimi bu sayfadan ayrı ayarlayın.",
          "Harici ekranın menüsünde DDC/CI’yi açın. Yalnızca ekranın ve bağlantısının desteklediği parlaklık ve hoparlör sesi denetimleri görünür.",
          "Ses ve parlaklık göstergesi için «Görünüm Stili» altında «Daraltılmış» veya «Küçük Açılmış» seçeneğini seçin. Klavye arka ışığı ve Caps Lock için ayrı anahtarlar vardır. Ada göstergeyi sunamadığında tuşları macOS işler. Klavye aydınlatması ayarlandığında ada parlaklığı gösterir. Aydınlatma düzeyi okunabilen bir klavye gerekir. Caps Lock değiştirildiğinde ada açık veya kapalı durumunu gösterir. Ses ve parlaklık göstergeleri «Geçici ipucu» önceliğine uyar. Hedef ekrandaki daha düşük öncelikli daraltılmış içeriği geçici olarak değiştirir ve gösterim sona erdiğinde geri yükler. Çentik modu ve Dynamic Island modu desteklenir."
        ],
        "shortcuts": "Mikrofonu susturmak veya yeniden açmak için Control–Option–Command–X tuşlarına basın. Aynı bölümde yeni kestirme kaydedebilirsiniz. Kaydedilen kestirmeler korunur.",
        "permissions": "Ses ve parlaklık göstergesini değiştirmek için Giriş İzleme ve Erişilebilirlik gerekir. Klavye göstergeleri Giriş İzleme, uygulama karıştırıcısı ise Sistem Sesi Kaydı iznini kullanır. İzin durumunu görmek ve Sistem Ayarları’nı açmak için Ayarlar → İzinler yolunu kullanın.",
        "output": "Uyarılar yalnızca aygıtın kullanım durumunu okur. Üzeri çizili kırmızı mikrofon, varsayılan girişin susturulduğunu doğrular. Karıştırıcı açıkken ve mikrofon susturma denetimi etkinken, önceden verilmiş mikrofon izni konuşma sesine göre dolan ve ulaşılmayan çizgileri gri kalan yatay bir seviye göstergesini gösterir. Sayfa kapatıldığında, denetim kapatıldığında, mikrofon susturulduğunda, ekran kilitlendiğinde veya izin kaldırıldığında yakalama durur. Ses kaydedilmez. Gösterge, dar çizgilerle satırın kullanılabilir genişliğini doldurur. Mikrofonu susturmak veya yeniden açmak için mikrofon simgesini kullanın. Mikrofon kullanım uyarısı solda beyaz bir simge, sağda yalnızca “Kullanımda” gösterir; kapatma düğmesi yoktur. Kullanım durumundaki kısa kesintiler uyarıyı yinelemez. Ada genişletildiğinde mikrofonu susturma veya yeniden açma onayı adanın içinde görünür. Mikrofon göstergesi giriş durumunu gösterir: susturulduğunda kapalı, sesi yeniden açıldığında açık."
      }
    },
    "workflowsTitle": "Kısa iş akışı gösterimleri",
    "workflows": {
      "copy-next": {
        "title": "Bulun, kopyalayın ve yeniden kullanın",
        "steps": [
          "Geçmişte örnek “brew” sözcüğünü arayın.",
          "Eşleşen öğeyi kopyalayın.",
          "Hedef uygulamaya yapıştırın. Kesit arama ve kopyalamayı gösterir; yeni kopyalarda ayrı hızlı işlemler vardır."
        ]
      },
      "drop-output": {
        "title": "Dosya bırakın ve çıktıyı hazırlayın",
        "steps": [
          "Finder’dan örnek resmi üst rafa sürükleyin.",
          "Rafı açıp resmi seçin.",
          "Hedefe sürükleyin veya ekran görüntüsünü PNG kaydedin. Kesit rafa bırakmayı gösterir."
        ]
      },
      "meeting-note": {
        "title": "Toplantıdan nota",
        "steps": [
          "Katılma bağlantısı olan toplantıyı açın.",
          "Yeni toplantı notu veya mevcut notu ilişkilendirmeyi seçin.",
          "Kaydedip etkinlikten ya da raftan açın. Kesit oluşturma ve ilişkilendirmeyi gösterir."
        ]
      }
    },
    "excerptLabel": "Kesiti oynat",
    "guideLinkLabel": "Kılavuzu oku",
    "videoNotice": "Mevcut özellik turundan, gösterim verili kesitler. Video yazıları İngilizce; buradaki adımlar seçtiğiniz dilde. Tam 2:40 tur ve müzik bilgileri aşağıdadır.",
    "preferencesTitle": "Yararlı tercihler",
    "preferences": [
      "Ayarlar → Bildirimler ve Sağlık bölümünde “Boştayken adayı göster” seçeneğini açın. Etkinlik olmadığında çentik modunda veya kamera konumunda daraltılmış durum için seçilen malzemeyle bir ada görünür. Boştaki adayı gizlemek için seçeneği kapatın. Özel konumdaki adalar görünür kalır. Ekranlar farklı modlar kullanıyorsa ayar, hangi ekranlarda geçerli olduğunu gösterir.",
      "Ayarlar → Evcil Hayvan bölümünde yerleşik ve içe aktarılmış hayvanların önizlemesine bakabilirsiniz. “Sabit evcil hayvan” seçtiğiniz hayvanı gösterir. “Rastgele değişim” varsayılan olarak yerel saatle gece yarısında tüm hayvanlar arasından seçim yapar. Adayları “Rastgele seçim listesi” ile sınırlandırabilirsiniz. “Değişim aralığı” altında “Özel” seçeneğiyle 1 saniye ile 99:59:59 arasında bir süre belirleyebilirsiniz. Başlangıç değeri 1 saattir. Evcil hayvanı içe aktarmadan önce ilk karenin önizlemesini inceleyin. Evcil hayvanlar, içe aktarılanlar önde olacak şekilde 6 sütunlu bir ızgarada görünür; 300 punto yüksekliğindeki alanın içinde dikey kaydırma yapılır. Hayvanları bu alanın üstünden içe aktarın ve içe aktarılanları kendi kartlarından kaldırın. Seçilen kartlar, görünüm ayarlarıyla aynı nötr Liquid Glass yüzeyini kullanır. İç kaydırma çubuğu görünür kalır; üst ve alt kenarlar ayarlar sayfasıyla aynı solma ve ölçekleme efektlerini kullanır. Rastgele geçişte Değişim aralığı, Evcil hayvan modu ayarının hemen altında yer alır; ardından taraf seçimi gelir. Rastgele geçişte tüm hayvanlar seçildiğinde Tümünü Seç düğmesi Tümünün Seçimini Kaldır olarak değişir. Seçimi boşaltmak, yeniden bir hayvan seçene kadar hayvanı gizler.",
      "Sürüklerken sallamayı açarak rafı gösterin. Bağlam notları kendi basılı tutma tuşunu kullanır.",
      "Medya alanında ses çıkışı, Ayarlar’da otomatik kaynak veya tercih edilen oynatıcı seçin. Bu seçim uygulamalara ayrı cihaz atamaz.",
      "Tuş sesleri ve yazma istatistikleri bağımsızdır, Giriş İzleme kullanır. Uygulama mikseri macOS 14.4+ ve Sistem Sesi Kaydı ister.",
      "Günlük özet 8 şablon, önizleme ve bağımsız klasöre elle veya günlük PNG aktarımı sunar.",
      "Ayarlar → Sistem Bilgileri bölümünde “Ayrı”, “Birleştirilmiş” (iki satır) veya ikisini birden açın. “Birleşik Durum Simgesi”, pil, Wi-Fi ve canlı bir ölçümü birleştirir; tıklayınca sistem izleme açılır. Özel konumlu adalar da bu simgeleri gösterebilir.",
      "Ayarlar → Ağ bölümünde AI CLI komutları ve güncelleme denetimleri, bağımlılık bileşenleri ve önerilen araçların yönetimi ile medya indirmeleri için http, https, socks5 veya socks5h vekil sunucusunu açın. Bağlantı durumu, vekil sunucunun ana makinesini ve bağlantı noktasını denetler. Etkinleştirildiğinde bu proxy GPT ve Codex kota sorgularında da kullanılır.",
      "Ayarlar açıldığında, kenar çubuğunun içeriği görünür alanı aşıyorsa ince bir kaydırma çubuğu görünür. Tüm içerik alana sığıyorsa kaydırma çubuğu gizli kalır. Ayarlar kenar çubuğunun altından Çık’ı seçin. Bekleyen yazma istatistikleri ve Günlük Özet etkinlikleri kapatmadan önce kaydedilir. Kaydetme başarısız olursa yeniden deneyebilmeniz için uygulama açık kalır.",
      "Yapay zekâ etkinlik izleme, başarısız olanlar da dahil her algılayıcı çalışmasından sonra geçici belleği serbest bırakır. Kapak animasyonunu kapatmak sensör sorgulamayı durdurur; medya algılama ve uygulama mikseri oynatma izlemeyi paylaşır. Aksesuar pilleri, uygulama kataloğu ve takvimler farklı zamanlarda 180 saniyede bir yenilenir. Hatırlatmalar seçilen aralığı izler, varsayılan süre 45 dakikadır ve uyanma ile kilit olaylarına yanıt verir.",
      "Temizlik, yokluğu doğrulanan öğeleri atlar ve kesintiye uğrayan Çöp Kutusu taşımasını güvenlik denetimlerinden sonra bir kez yineler. Erişim hataları görünür kalır.",
      "Temizlik, silmeye karşı korunan öğeleri, soket gibi iletişim dosyalarını ve başka hesapların erişilemeyen dizinlerini dışlar. Tam Disk Erişimi bu kısıtlamaları kaldırmaz. Korunan dizinler özyinelemeli olarak boşaltılmaz; gerçek erişim hataları görünür kalır.",
      "Temizlik sırasında erişim hatası oluşursa yetkilendirme yardımcısını göstermeden önce mevcut Tam Disk Erişimi durumunu kontrol eder. Verilmiş bir izin yeniden istenmez; dosya hataları temizlik sonuçlarında görünür kalır.",
      "Çıkışta yazma istatistikleri ve Günlük Özet etkinlikleri kaydedilir; uygulama mikserinin takılan donanım durdurması beklenmez. zisla açıkken miksajı kapatmak, işlem dönmeden önce oynatmayı geri yüklemeye devam eder.",
      "Kopyalamak için pano geçmişindeki öğenin içeriğine çift tıklayın; satırda kısa süreli bir onay işareti görünür. Force Touch izleme dörtgeni de hafif dokunsal geri bildirim verebilir. Favori eklemek veya kaldırmak, son favori kaybolsa bile üstte kısa bir onay gösterir. Hızlı Notlar, Ayarlar kenar çubuğuyla aynı hareketli cam seçimini kullanır. Düz işlem düğmeleri basıldığında arka plan gösterip küçülür; sessize alınmamış mikser yüzdeleri daha belirgin metinle gösterilir. Pano filtreleri başlık çubuğunun ortasındadır. Liquid Glass modunda sürükleme, Ayarlar ile aynı renkli kırılmayı gösterir. Ada genişlerken sayfa doğrudan görünür ve modül değişikliklerinde kayma ile solma efektleri korunur. Pil panelinde yumuşak bir renk dalgası enerji akışının yönünü gösterir. Hareketi Azalt açıkken akış sabit kalır, değerler güncellenir ve düğmeler boyut değiştirmeden basılı arka planını korur. Konum alındıktan sonra yer adı sorgusu başarısız olursa hava durumu koordinatları korur; iptal etmek isteği durdurmaya devam eder."
    ]
  },
  download: {
    eyebrow: 'SİZ HAZIR OLDUĞUNUZDA HAZIR',
    title: 'zisla indir',
    copy: 'Apple Silicon Mac\'ler içindir. Sürümler, diğer mimariler ve sağlama toplamları sürüm sayfasındadır. Kurulumdan sonra zisla, seçtiğiniz güncelleme kanalında yeni sürümleri kontrol edebilir: Sparkle önce imzayı doğrular, ardından ayarlarınıza göre elle veya otomatik olarak indirir, kurar ve yeniden başlatır; güncellemeler zaten verilmiş izinleri korur. Ayarlar → Geri Bildirim ve Güncellemeler; geri bildirimi, GitHub ve Gitee bağlantılarını, güncelleme politikasını, sürüm bilgisini ve güncelleme işlemlerini bir araya getirir. Bu sayfadaki sürüm notları zaman çizelgesinde sayfa başına 3 sürüm gösterilir ve metin, 17 dil arasından seçilen dili izler. Güncelleme tamamlandığında yalnızca kısa bir bildirim görünür; notları okumak için bu sayfayı açın, başlangıçta not penceresi artık otomatik açılmaz. İndirmeyi iptal etmek için × simgesine tıklayın. Güncelleme hazır olduğunda “Güncellemeyi tamamlamak için yeniden başlat” seçeneğini seçin. Bu sayfadaki kompakt denetimde “Güncellemeleri Kontrol Et” seçeneğini, yeni sürüm bulunursa “Güncellemeyi indir” seçeneğini seçin; kontrol, indirme ilerlemesi ve yeniden başlatma ayrı güncelleme pencereleri açmadan bu sayfada kalır.',
    primaryCta: 'İndir',
    primaryCtaAriaLabel: 'zisla indir',
    releaseCta: 'Sürümü görüntüle',
    releaseCtaAriaLabel: 'Sürüm ayrıntılarını GitHub\'da görüntüle',
    brewMono: 'HOMEBREW / TEK KOMUT',
    brewNote: 'zisla güncellemelerini Sparkle üstlenir; bu yüzden brew upgrade uygulamayı yalnızca kurulu kopya tap içindeki sürümden gerçekten eskiyse değiştirir — Homebrew 5.1.6 ve sonrası uygulamanın kendi sürümünü okur. Cask adını açıkça vermek, örneğin brew upgrade --cask zisla, Homebrew tarafındaki kurulum kayıtlarına dayanır ve Sparkle güncellemesinden sonra seni tap içindeki sürüme geri götürebilir. Tap yalnızca kararlı sürümleri sunar. Bu tap üçüncü tarafa ait ve uygulama noter onaylı değil; bu nedenle ilk açılışta Sistem Ayarları → Gizlilik ve Güvenlik bölümünden "Yine de Aç" seçilmelidir.',
    copyBrewCommandAriaLabel: 'Homebrew kurulum komutunu kopyala',
    notes: {
      system: { term: 'Sistem', value: 'macOS 14 veya sonrası · Bugün desteklenen yapılandırma Apple Silicon Mac\'lerdir' },
      install: { term: 'Kurulum', value: 'DMG\'yi bağlayın ve Applications klasörüne sürükleyin' },
      package: { term: 'Paket', value: 'Apple Silicon (arm64) · DMG' },
      architectures: { term: 'Diğer mimariler', value: 'Sürüm sayfası' },
      mirror: { term: 'Ayna', value: 'Gitee Releases' },
    },
  },
  changelog: {
    releaseNotes: {
      'v0.1.28': [
        "Kayıt çubuğundan her zaman üstte kalan bir teleprompter açın. Taşıyın veya boyutlandırın; kaydırma hızını, metin boyutunu, satır aralığını ve opaklığı ayarlayın ya da metni aynalayın. Teleprompter kaydı varsayılan olarak kapalıdır.",
        "Akıllı gizleme, seçilen hassas metin türlerini bu Mac üzerinde bulur ve ayarlanabilir bulanıklık ya da mozaikle örter. Ekran görüntüsünü paylaşmadan önce işaretleri inceleyin.",
        "Dynamic Island, yapıştırma kuyruğundaki sonraki öğeyi ve kalan öğe sayısını gösterir. Pano geçmişi üst üste binen kaydırma çubukları kullanır, sayfa değişince başa döner ve tek öğe silmeyi canlandırır.",
        "Delta kotalarını Zed ile paylaşılan bütçe üzerinden izleyin. dashboard.zed.dev hesap Cookie bilgisini Zed / Delta altında kaydedin. Cookie değişikliği iki uygulama için izlenen hesabı birlikte değiştirir.",
        "Seçiciler kompakt, sürüklenebilir Liquid Glass denetimleri kullanır. Kopyalama bir onay işareti ve desteklenen izleme dörtgenlerinde dokunsal geri bildirim sunar; favori işlemleri onay gösterir. Not seçimi cam etkisini taşır; düğmeler ve güç akışı Hareketi Azalt ayarına uyar.",
        "Görüntü ve ses araçları seçilen işleme uygun animasyonlar gösterir. Ayrıntıları incelemek için görüntü karşılaştırmalarını yakınlaştırın ve son öğeyi kesmeden ses işlemlerini kaydırın.",
        "Geçici pano öğeleri daha açık adlandırılır ve farklı baytlara sahip Unicode kopyaları ayrı korunur. Seçili Hızlı Not başlıkları beyaz kalır. Shelf düzeltmeleri çökmeleri ve yer imleri yeniden yüklendikten sonra yinelenen klasörleri giderir.",
        "Kayıt dışa aktarımları medya sonunda durur ve iptale uyar. İndirmeler birleştirme sırasında çıktı dosyalarını korur. Medya zamanları, hava durumu konumunun yedek işlemi ve çevrilmiş tanılama daha güvenilir işlenir.",
        "Boştaki izleme, simge önbelleği ve geri sayım güncellemeleri arka plan işini azaltır. Günlük özetler iç içe ekran süresini korur; yazma istatistikleri ve kısmi AI oturum dosyaları yeniden deneme davranışını korur.",
        "Web sitesi ekran dışındaki parçacıkları duraklatır ve Hareketi Azalt ayarına uyar. Yardım gezintisi görünür kılavuzu izler; duraklatılan tanıtım boyut değişince yeniden çizilir.",
      ],
      'v0.1.27': [
        'Modül, ayar ve araç aramak için ⇧⌘S tuşlarına basın. Komut paleti Apple kestirmelerini çalıştırabilir ve yapılandırılmış bir yapay zekâ CLI aracına soru gönderebilir.',
        'Raftaki dosyaları aynı ağda QR koduyla veya 1–60 dakika geçerli bir bağlantıyla paylaşın. Dosyaları taşımak, sıkıştırmak veya dönüştürmek için bir ön ayara sürükleyin.',
        'Metinleri, resimleri ve dosyaları tekrarlar dahil kopyalama sırasıyla yapıştırın. Hızlı eylemler kopyalanan sözcükleri hızlı notlarda ve pano geçmişinde arar.',
        'Her ekran için kapalı adanın malzemesini seçin. Çentik veya kamera konumunda boşta kalan adayı gizleyin ya da indirmeleri ve kotaları yanlarda gösterin. Yeni gerçekçi stil mekanik bir zamanlayıcı içerir.',
        'Raftaki ekran görüntüsünü düzenlemeye devam edin veya seçimi sabitlenmiş resme hizalayın. Değişken kalınlıklı okları kullanın. Dikdörtgen veya vurgulayıcıyla Control+C tuşları birden çok satırı seçer. Renk seçici kopyalama kestirmesini gösterir.',
        'Resimlere ve PDF’lere tekrarlanan metin veya resim filigranları ekleyin. PDF iç bağlantıları hedeflerini korur. Ekran veya bölge kaydına adayı dahil edebilirsiniz.',
        'Mikserde ses düzeyini ve parlaklığı ayarlayın veya varsayılan mikrofonu sessize alın. Mac’i belirli bir süre uyanık tutun. Oynatıcı tüm sanatçıları ve eşzamanlı şarkı sözlerini gösterir.',
        'Klasörden veya ZIP dosyasından yerel eklenti yükleyin. zislactl ile ana sayfada eylem içeren durum kartları yayımlayın. Skills’i tüm yönetilen aracılarla eşitleyin.',
        'Kotaların sürekli görünüp görünmeyeceğini seçin. Yapay zekâ izleyicisi Rakazo ve Grok Build kullanımını yeniden gösterir ve görevlere daha fazla alan ayırır.',
        'İlk açılışta gökyüzü sabahtan geceye değişir. Hatırlatıcılar günün saatine göre çeşitlenir. Çok dilli sürüm geçmişi ve güncelleme sonrası kısa bildirim eklendi.',
        'Ada daha akıcı açılıp kapanır. Arka plan denetimleri ve bellek kullanımı azaldı. Geliştiriciler CPU, bellek, disk, ağ ve iş parçacığı ölçümlerini JSONL olarak kaydedebilir.',
      ],
      'v0.1.26': [
        'Raftaki öğeleri, pano geçmişini, hızlı notları ve takvim etkinliklerini masaüstüne sabitleyin. Kartları taşıyın, boyutlandırın, desteklenen metni düzenleyin veya bir kartı pencerelerin üzerinde tutun.',
        'Mac’inizde tanınan metinle pano görsellerini bulun. Raftaki seçili öğeleri ZIP olarak sıkıştırın, görselleri yeniden boyutlandırın veya dönüştürün ya da medyayı kayıt stüdyosuna gönderin.',
        'Her ekran için adanın modunu ve konumunu seçin ya da bir ekranda adayı gizleyin. Görünür modüller arasında Command+Sol Ok veya Command+Sağ Ok ile geçiş yapın. Hareketi Azalt kapalıyken geçişte yumuşak bir geçiş efekti görünür. Hızlı notlarda Command+Yukarı Ok ilk nottan son nota, Command+Aşağı Ok ise son nottan ilk nota geçer.',
        'Pomodoro ile birlikte birden fazla adlandırılmış geri sayım çalıştırın. Her sayacı ayrı ayrı duraklatın, sürdürün veya iptal edin. Ada kapalıyken güneş ekranın açık kalacağını, dizüstü simgesi ise boşta uykuya geçmenin önlendiğini gösterir.',
        'Evcil hayvanları önizleyin. Birini sabit tutun veya yerel saatle gece yarısında ya da belirlediğiniz aralıklarla rastgele seçilecek bir grup oluşturun.',
        'Antigravity’deki Gemini ve Claude/GPT kotalarını ayrı ayrı izleyin. Gemini App sohbet kotası Gemini CLI’dan ayrıdır. Token geçmişi, Antigravity, yerel Gemini CLI günlükleri ve arşivlenmiş Codex oturumlarındaki kullanımı geri getirir.',
        'Hızlı Eylemler’e Yuanbao Arama eklendi. Yeni yapılandırmalarda macOS bölgesi Çin anakarasıysa varsayılan motor Yuanbao Arama, diğer bölgelerde Google’dır. Güncellemeler daha önce seçtiğiniz arama motorunu korur.',
        'Hava durumu eksik verileri diğer kaynaklardan tamamlar ve zamanı yenileme düğmesinin yanında gösterir. Mail arka planda yenilenirken kullanılabilir. QQ Music duraklatılırken ada yanıt vermeye devam eder.',
        'İndirme kartları eski olayları ve geçici sistem dosyalarını atlar. Ada etkin tam ekran alanında açılır. Disk temizliği daha fazla ajan görevi yedeği ve gizli kopya bulur. Yazma istatistikleri her tuş vuruşunda daha az işlem yapar.',
        'Web sitesinde 17 dilde adım adım yardım ve güncellenmiş iki dakikalık tanıtım videosu var.',
      ],
      'v0.1.25': [
        'Yardımcı araçlardan mevcut ayarlarınızla gereksiz dosyaları temizlemeyi başlatın. İlerleme ve sonuçlar adada görünür; temizleme bilgileri geri gelmeden önce AI sonuç mesajları okunabilir kalır.',
        'Sabitlenen ekran görüntülerinin içeriği, araç çubuğu, izleme dörtgeni veya köşeler kullanıldığında HDR görüntüler de dahil çerçeveyle birlikte ölçeklenir.',
        'Hava durumu listesi tek bir güncelleme zamanı gösterir ve kaynak bilgilerini yinelenen kayıtlar olmadan gruplar.',
        'Yazma istatistiklerinin dikey kaydırma çubuğu geri gelir ve gösterge paneli görünür alanın içinde kalır.',
        'Ses araçları ayarların görünür alanına sığar; işlem listesi ve düzenleme paneli ayrı ayrı kaydırılır.',
        'Uygulama ses mikseri etkin olmayan ses kaynaklarını gizler, kayıtlı ses düzeyi ve sessize alma kontrollerini korur ve ses algılama başarısız olduğunda yeniden denemeyi sağlar.',
      ],
      'v0.1.24': [
        'Pano Geçmişi, kayıtları kaynak uygulamaya göre arayabilir ve gruplayabilir. Hızlı Eylemler, here-document içeren komutları tanır.',
        'Sistem temizliği, ada üzerinde ilerleme ve sonuçlarla arka planda çalışabilir. Disk Temizliği, yinelenen uygulama kurulumlarını ve uygulama güncellemelerinin artıklarını bulur.',
        'Kayıt Konumları tüm çıktı klasörlerini varsayılan konumlarına döndürebilir. Ayar grupları ve sayfa sırası yeniden düzenlendi.',
        'Desteklenen cihazlarda HDR kaydedin. Ekran görüntüsü metin tanıma, çeviri ve HDR önizlemeleri düzeltildi; yakalama alanını pencereye hizalama ayarlar penceresini de kapsar.',
        'Hızlı Notlar, Command ve ok tuşlarıyla gezinmeyi destekler. Yapıştırılan metin gövde metninin yerel tipografisini korur.',
        'AI kota ayarları bağımsız bölgeleri destekler. Günlük kullanım geçmişi ve kalan kota renkleri genişletilmiş kartlarla kompakt bildirimlerde tutarlı kalır. İptal edilen Kimi turları hataları temizler ve abonelik yenilemesi kimlik bilgileri okunmadan önce iptal edilir.',
        'Pencere önizlemeleri kapalı ve yinelenen pencereleri filtreler, yedek yöntemde pencere kimliğini korur ve Dock bağlam menüleri açıkken gizli kalır.',
        'Medya izleme eski kaynakları yeniler ve örnekler durduktan sonra ses etkinliğini sona erdirir. Uygulama ses ayarları korunur; ses geçişleri çözümlenen örneklerin zamanını izler. Klavye sesi ve istatistikleri, oynatmanın olmamasını ve boş verileri işler.',
        'Erişim verildikten sonra izin değişiklikleri yenilenir; kurulumda uygulama sürükleme yardımcısı bulunur. Önerilen araçların hataları okunabilir kalır.',
      ],
      'v0.1.23': [
        'Görüntü araçları dokuz yerel işlem ekler: sıkıştırma, beş biçim arasında dönüşüm, boyut ve kırpma, en küçük biçimi karşılaştırma, döndürme ve yansıtma, filigran, mozaik ve bulanıklık, metin ve tablo tanıma ve arka plan kaldırma. Toplu ve ZIP dışa aktarımı ile PDF ve görüntü araçlarına ayrı kayıt klasörleri sunulur.',
        'Ses araçları dönüştürme, düzenleme, bölme, birleştirme, miks, ses çıkarma, LUFS normalizasyonu, efektler, kanallar ve etiketler için 27 yerel işlem ekler. FFmpeg ve ffprobe gerekir; dışa aktarılacak dosyayı veya klasörü seçin.',
        'AI hesap izleme, ada düzenlerinde kalan kota halkaları, sıfırlanma saatleri ve düşük kota uyarıları gösterir. Veri varsa 5h/7d pencereleri ve Cursor USD bütçeleri de sunulur. Günlük özetler gerçek kotaları ve ölçüm zamanlarını içerebilir.',
        'AI kullanım grafiğinden veya ısı haritasından tarih seçerek sağlayıcı ve modele göre giriş, çıkış ve toplam tokenları görün. Ayarlar’da geçmişi görüntüleyin, tamamını .xlsx olarak aktarın veya temizleyin. Ana sayfa çalışan AI işlerini uygulamaya göre gruplar, özet dışa aktarma sonuçları adada görünür.',
        'Toplantı bağlantısı içeren takvim olayları başlangıçtan 10 dakika önce geri sayım ve tek tıkla katılma sunar. Toplantı notu oluşturun ya da bağlamsal notları bağlayıp ayırın. Mail, tüm gelen kutusunu okundu olarak işaretleyebilir.',
        'Raf; kopyalama, paylaşma veya Hızlı Notlara gönderme için arama, filtre ve çoklu seçim ekler. Görüntüleri PDF’ye çevirin, metinlerini notlara aktarın ve seçilen videoları kayıt stüdyosunda açın.',
        'Fişe bağlı ve pilde kullanım için ayrı otomatik güç modları seçin; isterseniz %20 ve altında düşük güç modunu koruyun. macOS eylemi sunduğunda hemen %100’e şarj edin. Sistem geçmişi, .xlsx aktarımı ve temizleme Ayarlar’dan erişilir.',
        'Yatay ve dikey kompakt Pomodoro düzenleri ilerleme, duraklatma, devam ve sıfırlama ekler. Kontrollerin üzerine gelmek adayı kapalı tutar; daha fazla bilgi içeren dikey düzenlerde de geçerlidir.',
        'Uzun ekran görüntüleri seçilen pencere için yavaş otomatik kaydırma ekler. Desteklenen cihazlarda HDR yakalama kullanılabilir; düzenleme, görüntü işleme ve dışa aktarım ayarlarını korur.',
        'Hızlı Eylemler bütünlük, imza ve macOS güvenlik politikasını denetledikten sonra açılmayan uygulamaları onarabilir. Tür başına sıralama, yeni örnekler, bölgesel para simgeleri ve önekli kodlar desteklenir. Uçuş, tren ve paket sorgularına öncelik verilir.',
        'Ayarlar; Dynamic Island Düzeni, Günlük Özet, Bildirimler ve İlgi ve İş Akışı için ayrı sayfalar sunar. Kompakt durum önceliklerini değiştirin ve kurulu bileşenleri isteğe bağlı günlük güncelleyin. Kayıt temizliği Sistem İzleme ve Temizlik’e taşınır, metinler saklanır.',
        'Tarayıcı indirmeleri mevcut olduğunda gerçek hedef dosya adlarını gösterir. Boşta çizim, AI taramaları, sistem geçmişi yükleme ve stüdyo oynatma daha az kaynak kullanır. Kompakt AI logoları, kota kartları ve sonuç animasyonları düzenlendi; hava durumu kaydırma, raf bırakma, Mail yazma ve pano geçmişini koruma sorunları giderildi.',
        'Ana sayfa tıkla başlayan 160 saniyelik özellik turu ve özgün video bağlantısı ekler. WebGL kullanılamadığında site çalışır; önerilen uygulamalar arasına Zshell terminal çalışma alanı eklendi.',
      ],
      'v0.1.22': [
        'Stüdyo cilt yumuşatma, parlaklık, yüz ve vücut inceltme, ayarlanabilir ses önayarları ve isteğe bağlı mikrofon dinleme ekler. Efektler kayıttan önce ve düzenleme sırasında ayarlanabilir.',
        'Akıcı imleç izlerinin rengi seçilebilir. Stüdyo oynatımı düzenlenmiş sonucu izler, efektler ve sesle gösterir.',
        'Ayarlar → Kayıt Konumu; indirmeler, ekran görüntüleri, kayıtlar, Hızlı Eylemler ve günlük özetleri ayırır. Güncelleme eski konumları korur, ardından klasörler bağımsız değiştirilebilir.',
        'İsteğe bağlı sistem temizliği öğeleri 7, 15 veya 30 günde bir Çöp’e taşır. Güvenilir öğeleri ya da inceleme gerektirenler dahil tüm işlenebilir öğeleri seçin; varsayılan kapalıdır. Disk temizliği korunmuş oturuma bağlı olmayan AI çalışma klasörlerini incelemeye ekler, korunmuş oturumları ve yeni klasörleri korur.',
        'Pano geçmişi 7, 15 veya 30 günden eski öğeleri otomatik silip favorileri koruyabilir. Otomatik silme varsayılan kapalıdır.',
        'Hızlı Notlar el yazısı eklerini önizler; özgün ekleri koruyarak öncesindeki veya sonrasındaki metni Notlar üzerinden düzenlemeyi destekler.',
        'AI izleme kalan abonelik kotalarını gizler, günlük kullanımı korur ve grafik kaydırma ile ay etiketlerini düzeltir. Pil ayarları Sistem durumu altında toplanır.',
        'Quiet.md yerel notlar için önerilen masaüstü uygulamalara katılır; Ayarlar’da kurulabilir ve yönetilebilir.',
        'Bilibili seçilen video bölümünü indirir ve daha fazla bağlantı biçimini işler. Takvim silme seçilen tekrar oluşumunu hedefler. Sabit görüntüler yeni yakalamalarda görünür kalır; araç etiketleri ve boyut rozetleri daha güvenilirdir.',
      ],
      'v0.1.21': [
        'Sistem izleme, mevcut ve yeni tüm dakikalık geçmişi siz temizleyene kadar varsayılan olarak saklar. Her zaman aralığı için grafikler ve .xlsx dışa aktarımı kullanılabilir.',
        'İndirmeler, kayıtlar ve ekran görüntüleri tek kayıt konumunu paylaşır. Ekran görüntüsü kaydetme iletişim kutuları geçerli indirme klasöründe açılır; yinelenen kayıt konumu ayarı kaldırılmıştır.',
        'Durum göstergesi konumu ve arama girdisi yalnızca özel konumlu kapsül düzenlerinde görünür. Çentik veya kamera konumlu kapsül yalnızca menü çubuğunu kullanabiliyorsa satır gizlenir.',
        'Hızlı Eylem geri sayımı, çentik düzeninde alttaki ilerleme çubuğunu kullanır. Kapsül düzenleri tüm çevre boyunca ilerlemeyi korur.',
      ],
      'v0.1.20': [
        'Sekiz şablondan seçin; kullanım, yazma, sistem ve zisla etkinlik verilerini belirleyip önizleyin. PNG’yi elle veya günlük seçilen saatte dışa aktarın. Ekran Süresi geçmişi açık ve kullanılabilir olduğunda kullanılır; eksik veriler ölçülen sıfır sayılmaz.',
        'Mola, su, hareket ve göz dinlendirme aralığını ayarlayın. İletiler günün saatine uyar. Doğal molalar, kilit ve uyku sayacı sıfırlar. Odak bitişi ve not eylemleri kısa geri bildirim gösterebilir. Ayarlar’dan açıp kapatın. Web sayfası, uygulama penceresi veya masaüstüne düzenlenebilir not kaydedin ve dönünce görün. Pencere görüntüsü ekleyin, rafta yönetin ve bir saatten üç güne tekrarlanan hatırlatmalar ayarlayın ya da kapatın.',
        'Kamera konumunu kullanın veya ekran kenarında özel bir konum seçin. Mod değiştirildiğinde özel konum hatırlanır. Yatay ve dikey kompakt düzenler uzunluklarını durum simgeleri, AI görevleri, indirmeler ve medyaya göre ayarlar; daha fazla bilgi gösterilebilir. Dalga biçimi veya kapak parıltısını seçin; oynatma ilerlemesi kompakt ve yüzen görünümlerde de yer alır.',
        'Genişletilmiş hayvan ve karakter kataloğundan seçin ya da desteklenen görüntü, animasyon veya videoyu adlandırarak içe aktarın. Adanın iki yanına yerleştirin ve içe aktarılanları Ayarlar’dan kaldırın. Animasyonlar en fazla 30 saniye, dosyalar en fazla 100 MB olabilir.',
        'Ekran, pencere veya bölgeyi isteğe bağlı sistem sesi, mikrofon ve kamerayla kaydedin. Çoklu izlerde video, ses, görüntü ve metin düzenleyin; animasyon, yakınlaştırma ve altyazı ekleyip net önizlemeyi görün. Özgün oran, 16:9, 9:16, 1:1 veya 4:3 seçin. Video, GIF, Live Photo veya ses aktarın; bazı biçimler FFmpeg gerektirir. İsteğe bağlı AI önerileri uygulanmadan önce önizlenir.',
        'Özelleştirilebilir kısayollarla ekran görüntüsü alın, sabitleyin veya kaydırmalı görüntüleri birleştirin. Vurgulayın, görüntü bölgelerini çıkarın, köşeleri yuvarlayın ve dışa aktarırken açıklamaları koruyun. Metni tanıyıp kopyalayın, çevirip sonucu kopyalayın veya tabloları .xlsx olarak aktarın. Görüntüleri rafa alın. Ayarlar ses ve Hızlı Eylem çakışmalarını denetler.',
        'Cursor görev algılama ve Cursor ile Muse Code için sayısal kullanım ile mevcut abonelik kotaları eklenir. Cursor görevleri uzun araç çalışmaları sırasında görünür kalır. IP adreslerinde sorgulama ve bağlantı açma ayrı eylemlerdir. Dönüşüm yerel küçük para birimlerini tanır; katalog Emoji 18.0 içerir.',
        'Ses çalan uygulamaların sesini ve sessize alınmasını ayrı ayarlayın. macOS 14.4 veya sonrası ve sistem sesi kaydı izni gerekir. Ada modül karuselinin dışında, Ayarlar’da kullanılabilir. Ayarlar → İzinler bölümünde durumu inceleyin, desteklenen istekleri başlatın veya ilgili sistem sayfasını açın. İlk karşılama aynı listeyi kullanır ve elle ayarlanacak izinleri belirtir. Ses toplamı, dikte süresi, hız ve kazanılan zaman klavye panosunda da yer alır. Yeni yapılandırmalar sesleri ve yazma istatistiklerini açar; ayrı kapatılabilir. İleti yazarken eklemek için dosya seçebilirsiniz. Kurulumdan önce ve yeniden başlattıktan sonra sürüm notlarını okuyun.',
      ],
    },
    eyebrow: 'Değişiklik günlüğü',
    title: 'Her zisla sürümündeki değişiklikler: yeni özellikler, iyileştirmeler ve düzeltmeler.',
    lede: 'Her zisla sürümündeki değişiklikler: yeni özellikler, iyileştirmeler ve düzeltmeler.',
    ariaLabel: 'zisla sürüm geçmişi',
    releaseCountLabel: 'sürüm',
    latestLabel: 'en yeni',
    shippedLabel: 'yayınlandı',
    latestBadge: 'En yeni',
    noteLabel: 'sürüm',
    pagerAriaLabel: 'Değişiklik günlüğü sayfaları',
    pageLabel: 'Sayfa {page}',
    prevPageLabel: 'Önceki',
    nextPageLabel: 'Sonraki',
  },
  faq: {
    eyebrow: 'BİRKAÇ NET YANIT',
    title: 'Sık sorulan sorular.',
    lede: 'İzinler, gizlilik ve uyumluluk.',
    items: {
      audience: { question: 'zisla kimler için?', answer: 'AI, medya, dosyalar ve gündemini tek yerde görmek isteyen Mac kullanıcıları için. Çentiksiz ekranlar da desteklenir.' },
      aiPrivacy: { question: 'zisla AI konuşmalarımı okur mu?', answer: 'Hayır. AI durum izleyicisi yalnızca görev durumunu okur; istem veya yanıt metnini okumaz.' },
      copyAssistant: { question: 'Hızlı Eylemler kopyaladıklarımı açar veya yükler mi?', answer: 'Hayır. Etkinleştirildiğinde tanıma ve önizleme tamamen Mac\'inizde gerçekleşir; zisla sonraki adımı yalnızca tıkladığınızda veya hızlı kısayola bastığınızda yürütür.' },
      permissions: {
        question: 'zisla hangi sistem izinlerine ihtiyaç duyar?',
        answer: '<p>Ayarlar → İzinler durumları, istekleri ve Sistem Ayarları bağlantılarını birleştirir. Bazı izinler elle ayarlanır. Başlatılacak istekleri siz seçersiniz; ilk karşılama ekranında aynı denetimler vardır.</p><p>Ekran ve sistem sesi kaydı, mikrofon ve kamera ilgili çekim, kayıt, mikser ve ayna özelliklerinde kullanılır. Dikte ayrıca konuşma tanıma kullanır. Takvim, Anımsatıcılar, Konum, Bluetooth ve Otomasyon ilgili işlevlere hizmet eder. Hava durumu şehrini elle eklemek konum gerektirmez.</p><p>Yeni yapılandırmalar klavye seslerini ve istatistikleri açar; ayrı kapatılabilir. Genel tuş olayları giriş izleme gerektirir. İstatistikler yalnızca sayıları, tuş kodlarını, saatleri ve uygulama adlarını saklar; yazılan metni saklamaz. Erişilebilirlik ekleme, hareketler, temizlik ve pencere kontrolüne hizmet eder.</p><p>Yerel posta dizini ve günlük özetlerdeki Ekran Süresi geçmişi Tam Disk Erişimi gerektirebilir. Dosya seçici seçilen klasöre erişim verir. zisla’da özellikleri kapatın veya Sistem Ayarları → Gizlilik ve Güvenlik bölümünden izinleri kaldırın.</p>',
      },
      localVoice: {
        question: 'Ses dökümünü düzenlemek için yerel modeli nasıl kullanırım?',
        answer: `
      <p>Ollama, LM Studio ve OpenAI uyumlu diğer yerel hizmetler desteklenir.</p>
      <ol>
        <li>İstediğiniz modeli yerel model uygulamanızda indirin veya yükleyin, ardından hizmeti başlatın.</li>
        <li>“Ayarlar → Ses → Yerel Modeller” bölümünü açın, bir yapılandırma ekleyip etkinleştirin, Ollama veya LM Studio’yu seçin ve hizmet URL’sini girin. OpenAI uyumlu diğer hizmetler için de LM Studio’yu seçin. Hizmet kimlik doğrulama gerektirmiyorsa API Key alanını boş bırakın.</li>
        <li>Otomatik keşfedilen bir modeli seçin, ardından “Ses Organizasyon Modeli → Model Kullan” altında bu yapılandırmayı seçin.</li>
      </ol>
      <p>zisla, çipinize ve toplam RAM miktarına göre bir Gemma 4 QAT modeli önerir. Önerilen modeli otomatik olarak indirmez veya yüklemez.</p>
    `.trim(),
      },
      network: { question: 'zisla internete bağlanır mı?', answer: 'Hava durumu, imzalı güncelleme kontrolleri, başlattığınız indirmeler ve isteğe bağlı uzak ses temizleme gerektiğinde ağı kullanır. Şarkı sözü ve sanatçı araması, parça adını ve sanatçıyı gerektiğinde LRCLIB, NetEase Cloud Music, Kuwo Music, Kugou Music ve QQ Music hizmetlerine gönderir. Pano bağlantısı algılama tamamen Mac\'inizde çalışır. Yerel model, dökümden sonra metni düzenler; Apple konuşma tanıma, dile ve sistem desteğine bağlı olarak ağı kullanmaya devam edebilir. AI hesap kotası izleme açıldığında seçilen sağlayıcıların hizmetleri de sorgulanır.' },
      multiDisplay: { question: 'zisla birden çok ekranı destekler mi?', answer: 'Evet: birden çok ekran, Spaces ve normal tam ekran uygulamaları desteklenir; genişletme odağı almaz. Tarayıcı tam ekrandayken adayı aynı masaüstünde genişletmek için imleci adanın üzerine getirin. Birden çok ekran bağlıyken Ayarlar → Genel → Ekran Modları bölümünde her ekran için Dynamic Island modu (kamera veya özel konum), çentik modu ya da gizleme seçilebilir. Tek ekranda bu ayar gizlenir ve genel görünüm kullanılır; yeniden bağlanınca her ekranın kayıtlı yapılandırması geri yüklenir. Genişletme, hızlı işlemler, kayıt ve geçici mesajlar yalnızca kendi ekranlarındaki adanın yerini alır. Etkinlik bildirimlerinin görüneceği ekranları ayrıca seçebilirsiniz. Adanın göründüğü her ekran için daraltılmış durumun malzemesini ayrı seçin: siyah, buzlu cam veya Liquid Glass. Ayrı malzeme seçilmeyen ekranlar genel malzemeyi kullanır.' },
      intel: { question: 'Intel Mac\'te kullanabilir miyim?', answer: 'Intel makineler için bir derleme bulunabilir ancak uyumluluk garanti edilmez. Günümüzde desteklenen yapılandırma Apple Silicon Mac\'lerdir.' },
      storage: { question: 'zisla verilerini nereye kaydeder?', answer: 'Yerel veriler ~/Library/Application Support/zisla/ konumundadır. Yazma istatistikleri ayrı olarak ~/Library/Application Support/zisla/typing-stats.sqlite3 konumunda saklanır. Hızlı Notlar sistem Notlar uygulamasını kullanır. Ayarlar → Kayıt Konumu; indirmeler, PDF araçları, görüntü araçları, ekran görüntüleri, kayıtlar, Hızlı Eylemler ve günlük özetler için ayrı klasörler sunar. Güncelleme önceden seçilen konumları korur; daha sonra her klasör bağımsız değiştirilebilir. Tüm kayıt klasörlerini tek işlemle varsayılan konumlarına döndürün.' },
    },
  },
  developers: {
    eyebrow: 'VARSAYILAN OLARAK AÇIK KAYNAK',
    title: 'Geliştirici kaynakları.',
    lede: 'PolyForm Noncommercial 1.0.0 lisanslıdır — yalnızca ticari olmayan kullanım için; olduğu gibi kullanın veya kaynak koddan derleyin.',
    docs: {
      macos: { title: 'macOS geliştirme kılavuzu', description: 'Özellikler, derleme, testler ve hata ayıklama/resmî sürüm için CPU/CPI, bellek, ağ, disk ve iş parçacıklarını JSONL kaydı' },
      architecture: { title: 'Mimari ve performans', description: 'Ekran üstü tetikleme, pencereler ve performans tasarımı' },
      cli: { title: 'CLI entegrasyonu', description: 'zislactl komutları ve alanları' },
      releasing: { title: 'İmzalama ve yayınlama', description: 'İmzalama, noterleme ve yayın süreci' },
      contributing: { title: 'Katkı kılavuzu', description: 'Ortam, dallar, commit\'ler ve pull request beklentileri' },
    },
    quickStartMono: 'HIZLI BAŞLANGIÇ / KAYNAK',
    quickStartHeading: 'Kaynak koddan çalıştırın veya kendi görevlerinizi bağlayın.',
    copyRunCommandAriaLabel: 'Kaynak koddan çalıştırma komutunu kopyala',
    githubRepoLabel: 'GitHub deposu',
    giteeRepoLabel: 'Gitee deposu',
    checksumLabel: 'SHA-256',
    performancePoints: [
      'Birden çok ekranı, Spaces\'i ve normal tam ekran uygulamalarını destekler; genişletme uygulamayı etkinleştirmez veya odağı almaz',
      "Saydamlığı Azalt açıkken opak bir arka plan kullanır",
      'macOS 26+ üzerinde Liquid Glass kullanır; macOS 14 ve 15\'te yerel sistem malzemelerine otomatik olarak geri döner',
    ],
  },
  film: {
    title: "Tanıtım filmi",
    videoAriaLabel: "zisla tanıtım filmi",
    openVideoLabel: "Videoyu aç",
    playbackError: "Video oynatılamıyor.",
    musicLabel: "Müzik",
    excerptLabel: "Alıntı",
  },
  footer: {
    brandHomeAriaLabel: 'zisla ana sayfasına dön',
    previewChannelLabel: 'Preview kanalı',
    tagline: 'Açık kaynak, yerel ve kontrol sizin elinizde.',
  },
  pageLoadError: { message: "Bu sayfa yüklenemedi. Yeniden denemek için sayfayı yenileyin.", reloadLabel: "Yenile" },
  common: { copyCommandTitle: 'Komutu kopyala', copiedAriaLabel: 'Kopyalandı' },
  toast: { runCommandCopied: 'Kaynak çalıştırma komutu kopyalandı', zislactlCopied: 'zislactl komutu kopyalandı', brewCommandCopied: 'Homebrew kurulum komutu kopyalandı' },
});
