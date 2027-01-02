# macOS için zisla

Görsel, PDF ve ses görevleri işleme özgü animasyonlar gösterir: şifrelemede kapanan kilit, filigranda damga, sıkıştırmada daralan içerik ve ses düzenlemede değişen dalga biçimleri. İlerleme sayıları görünür kalır. Hareketi Azalt açıkken çizim sabit kalır. Depo kökünde `ZISLA_DEBUG_MOTION=processing make update` komutunu çalıştırarak Görsel Araçları seçili Ayarlar sayfasını açın. Her işlem sayfası kendi işleme animasyonunu gösterir. 49 animasyonu görmek için kenar çubuğunda görsel, PDF ve ses araçları arasında geçiş yapın. Bu mod dosyaları işlemez. Normal duruma dönmek için değişkensiz `make update` çalıştırın.

**Türkçe** | [Belge dilleri](../../README.md)

Bu dizin zisla'nın macOS uygulamasını içerir. Adayı genişletmek için işaretçiyi ekranın üst ortasına götürün; gizlemek için uzaklaştırın. AppKit `NSPanel`, SwiftUI ve olay güdümlü hizmetler kullanılır. Gizliyken kalıcı saydam tetikleme penceresi veya kare döngüsü bulunmaz.

Bu özellikler, henüz yayımlanmamış çalışmalar dahil güncel kaynak kodunu yansıtır. Kullanılabilirlik için kurulu sürümünüzün sürüm notlarını kontrol edin.

Swift hedefleri, paket kimliği, yerel veri dizini ve `zislactl`, zisla adını kullanır. Yükseltmeler eski sürümlerin verilerini ve tercihlerini otomatik taşır.

macOS 14 ve sonrası desteklenir. macOS 26 Liquid Glass kullanır; macOS 14/15 yerel sistem malzemesine döner.

Ayarlar açıldığında, kenar çubuğunun içeriği görünür alanı aşıyorsa ince bir kaydırma çubuğu görünür. Tüm içerik alana sığıyorsa kaydırma çubuğu gizli kalır. Ayarlar kenar çubuğunun altından Çık’ı seçin. Bekleyen yazma istatistikleri ve Günlük Özet etkinlikleri kapatmadan önce kaydedilir. Kaydetme başarısız olursa yeniden deneyebilmeniz için uygulama açık kalır.

## Özellikler

### Adanın 12 modülü

Mikrofon susturulmuşken başka bir uygulama onu kullanırsa ada, susturulmuş durumunu kısa süre gösterir.

Aynı Qoder satırında “Uluslararası” ve “Çin” seçeneklerini ayrı ayrı işaretleyebilirsiniz. Her web sitesinin kimlik bilgileri için başlık, giriş alanı ve düğmeler tek satırda kalır. Kaydırırken genişletilen satırlar üst kenarda biraz küçülür ve alt kenarda biraz büyür. “Hareketi Azalt” bu efekti kapatır.

| Modül | Uygulanan işlevler |
| --- | --- |
| Ana Sayfa | Geçerli Pomodoro'yu, ilk etkin yapay zekâ görevini, yerel indirmeleri ve birden çok tarayıcı indirmesinin ilerlemesini gerektiğinde özetler. |
| Klavye sesleri ve istatistikler | 20 yerleşik klavye sesi; yerel yazma istatistikleri, eğilimler, uygulama zaman çizelgesi ve tuş bazlı ısı haritası bağımsız açılır. |
| Aktarım | Dosya, medya veya bağlantıları üst alana sürükleyerek tepside tutun, Finder'da gösterin veya paylaşın. Saklanan ekran görüntüleri mavi çift genişlikli kartlar ve ayrı kategori kullanır; görüntü kopyalama, PNG dışa aktarma ve silme sunar. Seçilen dosya ve klasörleri ZIP'e sıkıştırın, Görüntü Araçları'nda seçilen görüntüleri boyutlandırın veya dönüştürün ve başarılı çıktıları tepsiye geri alın; ya da görüntü, video ve sesi mevcut proje ve zaman çizelgesini koruyarak kayıt medya kitaplığına aktarın. Akıllı gizleme, seçilen hassas metni bu Mac üzerinde bulur ve bulanıklaştırma veya mozaikle kapatır. Yoğunluk ayarlanabilir; bulanıklaştırma varsayılan olarak orta düzeydedir. Mozaik, özgün pikselleri örneklemek yerine kapatılan alanı opak sentetik bloklarla değiştirir. |
| Pano | Aranabilir yerel geçmiş tutar, görüntü/URL/dosya filtreleri ve favoriler sunar; geçmiş ve Hızlı Eylemler (yerel bağlantı algılama dahil) ayrı anahtarlara sahiptir. Yeni geçmiş görüntüleri cihazda metin tanımaya alınır; metinle özgün görüntüyü bulun veya sağ tıklayarak tanıyın ya da kopyalayın. Devam eden tanıma iptal edilebilir; arka plan tanıma metni otomatik kopyalamaz. |
| Yapay Zekâ İzleme | Desteklenen CLI, masaüstü uygulaması ve IDE'lerden görevleri, durumları, token eğilimlerini, katkı haritalarını ve yan bildirimleri toplar. |
| İndirmeler | Video ve ses için `yt-dlp`; `ffmpeg` yoksa AVFoundation uyumlu kanalları paketler ve Bilibili salt okunur alternatif sunar. İndirmeler ilerlemeyi yüzde olarak ve tamamlandığında su dalgası animasyonuyla gösterir. |
| Ajanda | Geçerli konum ve en fazla altı kayıtlı yer için hava durumu; etkinlik ve anımsatıcıları görüntüleme, oluşturma, silme ve anımsatıcı tamamlama. Hava durumu listesinin güncelleme zamanı, başlık satırında yenileme düğmesinin solunda görünür. Hava durumu verileri eksikse diğer kaynaklar en kapsamlı sonucu tamamlar; kalan veriler alınamazsa mevcut veriler korunur. |
| Posta | Seçilen Mail.app hesaplarının gelen kutularını okur; okundu işareti, yanıt, yeni posta ve çöp kutusuna taşıma sunar. Gelen kutusu arka planda 5 dakikada bir yenilenir. Toplu işlem, geçerli listede gösterilen iletileri okundu olarak işaretler. Posta listesi yalnızca dikey kayar; uzun gönderen adları, konular ve önizlemeler satır sonunda kısaltılır. Liste kaydırılabiliyorsa kaydırma çubuğu görünür kalır ve satır genişliği değişmez. Seçili ileti hâlâ listedeyse ada yeniden açıldığında yine o ileti gösterilir. |
| Notlar | Markdown notlarını görüntüleme, düzenleme, oluşturma ve silmede tek kaynak Apple Notlar'dır; canlı önizleme ve otomatik yazma sunar. |
| Uygulama ses düzeyi karıştırıcısı | macOS 14.4+ üzerinde ses üreten her uygulamanın düzeyini ve sessizliğini ayarlayıp hatırlar; Sistem Sesi Kaydı izni gerekir. |
| Araçlar | Oturum sonunda bir sesli uyarı ve yerel bildirim veren Pomodoro, uyanık tutma, boşta uyku önleme, ekran/klavye temizliği, teleprompter, kamera aynası ve onaylı çöp boşaltma. Zamanlayıcı adı yalnızca geçerli oturum için kullanılır ve oturum bittiğinde veya iptal edildiğinde varsayılan ada döner. Ada daraltıldığında güneş simgesi ekranın açık kaldığını, dizüstü bilgisayar simgesi ise Mac’in boşta kaldığında uyumasının engellendiğini gösterir. Uyanık Tut özelliği açıldığında sistemin uyku ayarı devre dışı kalır. Özellik kapatıldığında, Mac ve ekranı uyanık tutan sayaç çalışmıyorsa ayar yeniden etkinleşir. Bu ayar zisla’dan çıktıktan sonra da etkin kalır; normal uykuya dönmek için zisla’yı yeniden açıp özelliği doğrudan kapatın. Ayarlar → Özellikler → Araçlar ve izleme. “Mac ve ekran uyanık kalsın (süreli)” özelliğini kullanmak için “Araç Kutusu”nu açın; ayrı bir anahtar yoktur. Araç Kutusu’nu açıp “Mac ve ekran uyanık kalsın (süreli)” seçeneğine tıklayın. Süreyi seçip “Başlat” düğmesine tıklayın. Varsayılan süre 30 dakikadır. Kalan süreyi Araç Kutusu’nda görün. “Uyanık Tut” seçeneğini kapattığınızda sayaç ekranı açık tutmaya ve Mac’in boştayken ya da kapağı kapalıyken uykuya geçmesini önlemeye devam eder. Erken bitirmek için × düğmesine tıklayın veya sürenin dolmasını bekleyin. İstenirse yönetici izni verin. Kapak kapalıyken yerleşik ekran kapanabilir. Süre dolduğunda, sayacı iptal ettiğinizde, özelliği kapattığınızda veya zisla’dan çıktığınızda sayaç değiştirdiği uyku ayarını geri yükler, ancak “Uyanık Tut” seçeneği kapalıysa. |
| Sistem | CPU, GPU, bellek, disk, ağ, sıcaklık ve fan; belleği boşaltma, güvenli önbellek/günlük/geçici veri tarama, pil sağlığı ve aksesuar düzeyleri. | Grafikler seçilen tarih aralığını yükler; dışa aktarma tam geçmişi korur. Otomatik güç modu geçişini Ayarlar → Sistem durumu ve temizleme → Güç modu bölümünden yapılandırın. |

Ayna gibi teleprompter da sağ üst köşedeki × düğmesiyle kapatılır. Ayna veya teleprompter kapatıldığında araç içeriği yavaşça kaybolur ve ada içeriği belirir. Genişlik ve yükseklik değişirken yüzey yatay olarak ortalanmış kalır. Hareketi Azalt açıkken içerik anında değişir. Hem Araçlar hem de Kayıt Stüdyosu teleprompter'ı isteğe bağlı sesle takibi düğmenin yanındaki mod menüsünden seçilebilen üç modla destekler: Yalnızca ses, Ses + dudak okuma ve Yalnızca dudak okuma. Ses modları macOS 26+ üzerinde senaryo bağlamı destekli sistem diktesini tercih eder (kullanılamazsa otomatik olarak `SFSpeechRecognizer`'a geçer), geleneksel-basitleştirilmiş normalizasyonu, Mandarin pinyin eşsesli ve bulanık eşleştirme, uzun metinlerde kademeli kurtarma ve kesintisiz otomatik yeniden başlatma uygular. Dudak okuma modları kayan kamera penceresiyle LipSense'i yeniden kullanır (birleşik modda LipSense kapalıysa, model yoksa veya kamera izni reddedilirse yalnızca sesle devam eder). Mikrofon, konuşma tanıma veya kamera izinleri yalnızca ilgili mod başlatılırken istenir; ses veya video asla kaydedilmez. Etkinleştirildiğinde sabit hızlı otomatik kaydırma duraklatılır ve tersi de geçerlidir; sessizlikte duraklar, Hareketi Azalt ayarını uygular ve yalnızca gerçek elle kaydırmada yeniden sabitlenir.

**Sistem ses ve video denetimleri**

Ayarlar → Sistem Ses ve Video Ayarları

Anahtarlar varsayılan olarak açıktır. Tüm özelliği açmak veya kapatmak için «Ayarlar → Özellikler → Uygulama ses düzeyi mikseri» yolunu kullanın. Uygulama Sesi dahil her denetimi bu sayfadan ayrı ayarlayın. Harici ekranın menüsünde DDC/CI’yi açın. Yalnızca ekranın ve bağlantısının desteklediği parlaklık ve hoparlör sesi denetimleri görünür. Ses ve parlaklık göstergesi için «Görünüm Stili» altında «Daraltılmış» veya «Küçük Açılmış» seçeneğini seçin. Klavye arka ışığı ve Caps Lock için ayrı anahtarlar vardır. Ada göstergeyi sunamadığında tuşları macOS işler. Her uygulama simgesini, adını, ses sürgüsünü ve susturma düğmesini tek satırda gösterir. Harici ekranlarda aynı satırın solunda ses, sağında parlaklık bulunur. Ses ve parlaklık göstergeleri «Geçici ipucu» önceliğine uyar. Hedef ekrandaki daha düşük öncelikli daraltılmış içeriği geçici olarak değiştirir ve gösterim sona erdiğinde geri yükler. Çentik modu ve Dynamic Island modu desteklenir.

Mikrofonu susturmak veya yeniden açmak için Control–Option–Command–X tuşlarına basın. Aynı bölümde yeni kestirme kaydedebilirsiniz. Kaydedilen kestirmeler korunur. Ses ve parlaklık göstergesini değiştirmek için Giriş İzleme ve Erişilebilirlik gerekir. Klavye göstergeleri Giriş İzleme, uygulama karıştırıcısı ise Sistem Sesi Kaydı iznini kullanır. İzin durumunu görmek ve Sistem Ayarları’nı açmak için Ayarlar → İzinler yolunu kullanın. Ayarlar → İzinler bölümündeki halka, verilen izin sayısını toplam izin sayısına göre gösterir. Kamera ve mikrofon kullanım uyarıları daraltılmış adada görünür. Uyarılar yalnızca aygıtın kullanım durumunu okur. Üzeri çizili kırmızı mikrofon, varsayılan girişin susturulduğunu doğrular. Karıştırıcı açıkken ve mikrofon susturma denetimi etkinken, önceden verilmiş mikrofon izni konuşma sesine göre dolan ve ulaşılmayan çizgileri gri kalan yatay bir seviye göstergesini gösterir. Sayfa kapatıldığında, denetim kapatıldığında, mikrofon susturulduğunda, ekran kilitlendiğinde veya izin kaldırıldığında yakalama durur. Ses kaydedilmez. Gösterge, dar çizgilerle satırın kullanılabilir genişliğini doldurur. Mikrofonu susturmak veya yeniden açmak için mikrofon simgesini kullanın. Mikrofon kullanım uyarısı solda beyaz bir simge, sağda yalnızca “Kullanımda” gösterir; kapatma düğmesi yoktur. Kullanım durumundaki kısa kesintiler uyarıyı yinelemez. Ada genişletildiğinde mikrofonu susturma veya yeniden açma onayı adanın içinde görünür. Mikrofon göstergesi giriş durumunu gösterir: susturulduğunda kapalı, sesi yeniden açıldığında açık.

Klavye aydınlatması ayarlandığında ada parlaklığı gösterir. Aydınlatma düzeyi okunabilen bir klavye gerekir. Caps Lock değiştirildiğinde ada açık veya kapalı durumunu gösterir.
- “Sistem Bildirimlerini Yansıt” (varsayılan olarak kapalı, Ayarlar → Bilgi → Diğer altında), yoklama yapmadan olay tabanlı Erişilebilirlik izniyle diğer uygulamaların macOS bildirim şeritlerini Dynamic Island’a yansıtır. Kaynak uygulamayı açmak için tıklayın veya kapatmak için × düğmesine basın; Zisla’nın kendi uyarıları hariç tutulur. Genişletilmiş Ana Sayfa son bildirimleri 30 dakika saklar (açıkken duraklatılır), aynı kaynaktan gelenleri yığınlayıp genişletir ve Ana Sayfa araç çubuğuna tek tıkla tümünü temizleme düğmesi ekler.

### Yerel Ağ Aktarımı

1. Yerel Ağ Aktarımı varsayılan olarak açıktır. Ayarlar → Bilgi → Diğer → Raf bölümünden kapatabilirsiniz. Rafta bir dosyaya, klasöre veya kaydedilen ekran görüntüsüne sağ tıklayın ya da birden fazla öge seçtikten sonra İşlemler’i açın. Yerel Ağ Aktarımı’nı seçin, 1 ile 60 dakika arasında bir süre girin (varsayılan 10 dakika) ve Paylaşımı Başlat’a tıklayın. Paylaşım penceresi işaretçinin bulunduğu ekranın ortasında açılır ve içeriğin boyutu değiştiğinde ortada kalır.
2. URL’yi paylaşmak için Bağlantıyı Kopyala’ya tıklayın. Aynı güvenilir yerel ağdaki iPhone, Android cihaz veya Windows bilgisayarla QR kodunu tarayın ya da kopyalanan bağlantıyı tarayıcıda açın ve İndir’e tıklayın. Klasör veya birden fazla öge ZIP olarak indirilir.

Bağlantıyı süresi dolana kadar yeniden kullanabilirsiniz. Cihazlardan biri yerel ağdan ayrılırsa bağlantıya erişilemez. Süre dolmadan her iki cihaz aynı ağa yeniden bağlanır ve Mac aynı adreste kalırsa bağlantı tekrar çalışabilir. Bağlantıyı iptal etmek için başlık çubuğundaki kapatma düğmesine tıklayın, Esc tuşuna basın veya özelliği kapatın. Dosyalar şifrelenmemiş HTTP üzerinden gönderilir.

### Sırayla Yapıştır

Metinleri, görselleri ve dosyaları tekrarlarıyla birlikte toplayıp kopyalandıkları sırada tek tek yapıştırın. Sırayla Yapıştır varsayılan olarak kapalıdır. Toplama sona erdiğinde ve her yapıştırmadan sonra Dinamik Ada sıradaki öğenin önizlemesini ve kalan öğe sayısını gösterir.

Ayarlar → Özellikler → Ortam ve dosyalar bölümünden Sırayla Yapıştır’ı etkinleştirin. Kısayolları Ayarlar → Bilgi → Diğer bölümünden özelleştirin.

1. “Toplamayı başlat veya durdur” kısayoluna bir kez basın ya da menü çubuğundaki zisla simgesinden “Toplamayı Başlat”ı seçin.
2. Öğeleri istediğiniz sırayla kopyalayın, sonra aynı kısayola tekrar basın veya menü çubuğundan toplamayı bitirin. Dinamik Ada, toplamanın başladığını, her bir öğenin kuyruğa eklendiğini ve toplamanın durduğunu bildirir.
3. Yapıştırmayı destekleyen bir hedefe odaklanın ve her öğe için menü çubuğundan “Sonraki Öğeyi Yapıştır”ı seçin veya kısayoluna bir kez basın. Kalan öğeleri silmek için menü çubuğunu veya “Kuyruğu Temizle” kısayolunu kullanın.

Varsayılan kısayollar “Toplamayı başlat veya durdur” için ⌃⇧⌘D, “Sonraki Öğeyi Yapıştır” için ⌃⇧⌘P ve “Kuyruğu Temizle” için ⌃⇧⌘R’dir. Her kısayol Control, Shift, Command ve kullanılabilir bir harf gerektirir ve istenildiğinde temizlenebilir. Geçersiz, çakışan veya kullanılamayan kısayollar otomatik olarak temizlenir ve Dinamik Ada’da hata bildirimi gösterilir. Command+V sistemin yapıştırma kısayolu olarak kalır. Yapıştırma için macOS Erişilebilirlik izni gerekir. Command+V, parola alanları ve özel düzenleyiciler dahil geçerli giriş alanına yapıştırır. Toplama sırasında Hızlı Eylemler’de hariç tutulan kaynak uygulamalar ile özel veya geçici olarak işaretlenen kopyalar atlanır.

Kopyalanan içerik için Hızlı Eylemler toplama sırasında duraklatılır ve toplama bittikten sonraki ilk kopyalamada devam eder. Kuyruk bellekte kalır ve özellik kapatılınca temizlenir. Göndermeden önce hedef veya pano değişirse ya da gönderim başarısız olursa öğe yeniden denemek için kuyrukta kalır. En yeni kopya korunur. Pano denetimleri arasında üzerine yazılmış kopyalar geri getirilemez.

### Modüller arası işlevler

- **Masaüstü sabitlemeleri** — Ayarlar → Özellikler → Pencere → Masaüstü sabitlemeleri. “Raf”, “Pano geçmişi”, “Hızlı Notlar” veya “Takvim Etkinlikleri” bölümündeki bir öğeye sağ tıklayıp “Masaüstüne sabitle” seçeneğini belirleyin. Kartı başlığından sürükleyin. Kartı yeniden boyutlandırmak için sağ alt köşedeki tutamacı veya kartın kenarını sürükleyin. Görüntüler özgün oranlarını korur. Sabitlenmiş bir dosyanın önizlemesini Finder’a veya başka bir uygulamaya sürükleyin. Kopyalamak için karttaki metni seçip Command+C tuşlarına basın. Bir kartı vurgulamak için karta tıklayın. Tüm kartları vurgulamak için masaüstünde boş bir yere tıklayın. Saydamlık açıkken bir uygulama penceresine döndüğünüzde kartlar macOS 26 ve sonraki sürümlerde Liquid Glass, önceki sürümlerde buzlu cam görünümünü kullanır. Kısa önizlemede metnin başı ve sonu görünür. Uzun metnin tamamını okumak için kartı tıklayıp kartın içinde kaydırın. İçeriğin tamamını değiştirmek için “Düzenle” seçeneğini belirleyin. Karttaki metni düzenlerken kaydetmek için Command+S veya Command+Return, iptal etmek için Esc tuşlarına basın. Command+C ile kopyalayın ve Command+V ile yapıştırın. Command+Z ile geri alın ve Command+Shift+Z ile yineleyin. Kartı uygulama pencerelerinin önünde tutmak için “Her zaman üstte” seçeneğini belirleyin. Masaüstüne döndürmek için “Üstte tutmayı kaldır” seçeneğini belirleyin. Kartı kaldırmak için “Kapat” seçeneğini belirleyin. Tüm kartları gizlemek için “Masaüstü sabitlemeleri” ayarını kapatın. Kartları geri getirmek için ayarı yeniden açın. Kartı kapatmak için Command+W tuşlarına basın. Bir pano kartındaki değişiklikleri kaydettiğinizde kart güncellenir ve geçmişe yeni bir kayıt eklenir. Raf metni, hızlı not ve takvim değişiklikleri özgün öğeye yazılır. Görüntüler, videolar ve diğer dosyalar salt okunurdur.
- **Şimdi çalıyor:** MediaRemote kapak, başlık, ilerleme, kayan şarkı sözleri ve denetimler ile geri/ileri atlama düğmeleri sağlar (varsayılan 15 sn; Ayarlar → Sistem Bilgileri → Atlama aralığı içinden 5, 10, 15, 30, 60 sn veya kapalı seçilebilir); Core Audio gerçek ses kaynağını alternatif olarak belirler. Duraklatılan, durdurulan ve sessiz kaynaklar gizlenir. Daraltılmış durumda eşzamanlı şarkı sözü yoksa veya video oynatılıyorsa ayrıntılı mod otomatik olarak kompakt moda döner. Genel MediaRemote meta verileri eksikse veya başka bir uygulamayı gösteriyorsa, uygulama adına dönmeden önce oynatılan içeriğin başlığını göstermek için zisla etkin ses uygulamasını paket kimliğiyle sorgular.
- **Bluetooth kontrolleri ve kilit ekranı:** CPU → Cihaz Pili, ek sorgulama yapmadan Bluetooth izniyle hızlı bağlan/kes ve AirPods dinleme modlarını (gürültü engelleme, şeffaf, uyarlanabilir, kapalı) sunar. Ayarlar → Bildirimler ve Sağlık bölümünde—yalnızca Ayarlar → Özellikler → Bilgi ve Bildirimler altında “Kilit Ekranı Bilgisi” açıkken—Pomodoro kartı (varsayılan açık, özel adlar gizli), AI görev durumu özeti (varsayılan kapalı, yalnızca simge, durum ve sayı) ve bağlı Bluetooth pil rozetleri (varsayılan açık) için bağımsız anahtarlar yer alır.
- **Tarayıcı indirmeleri:** Safari, Chrome, Edge, Firefox, Brave, Vivaldi, Opera ve Arc kaynak ve ilerlemesini ana sayfada, daraltılmış durumda ve yan bildirimlerde gösterir. Sistemin geçici klasöründe bir `.crdownload` dosyasının bulunması tek başına indirme kartının görünmesine yol açmaz.
- **Sesli giriş:** Aç/kapat veya bas-konuş kısayolları, özel genel kısayollar, sistem konuşma tanıma, yerel/uzak transkript düzenleme ve yerel kayıt geçmişi. İsteğe bağlı resmi “LipSense” eklentisi (`dev.zisla.lip-reading`, varsayılan olarak kapalı) İngilizce ve Mandarin dudak okuma modellerini ayrı ayrı indirmeyi destekler. LipSense, INT8 ONNX çıkarımını yerel olarak yapar ve boşta kalan modeli otomatik olarak bellekten kaldırır. Kısayolu ve kayıt modunu Ayarlar → Sesli Giriş bölümünde ayarlayın. LipSense’i Ayarlar → Eklentiler bölümünde yalnızca bir kez etkinleştirin. Sesli Giriş sayfası birleştirme durumunu ve model yönetimi bağlantısını gösterir. Sistem konuşma tanıma Çince ve İngilizceyi destekler. LipSense her iki dil için dudak okuma modeli sunar. Çince model yaklaşık 1,1 GB boyutundadır ve yalnızca ticari olmayan araştırmalar için lisanslanmıştır. Dudak okuma modelini ve sözcük listesini indirmek için zisla, Mac’in bölgesi Çin ana karası olarak ayarlandığında önce ModelScope’u, diğer bölgelerde Hugging Face’i dener. İndirme başarısız olursa diğer kaynağı dener. Modeli Ayarlar → Sesli Giriş bölümünden indirin. Ayarları kapattığınızda indirme devam eder. İlerlemeyi Dinamik Ada’nın Ana sayfa sekmesindeki ayrı karttan izleyin Ayarlar → Sesli Girdi bölümünde tanıma dilini seçin veya sistem ayarını izleyin. Dudak okuma modellerini diller için ayrı ayrı indirin. Uygun model yüklendiğinde ve kamera erişimi verildiğinde LipSense, genel sesli girişte, Glider ve Luma / Orbit içinde sesi ve dudak okumayı birleştirir. Sesli giriş ayarlarına varsayılan mod ile birleşik, yalnızca ses ve yalnızca dudak okuma kısayollarını da ekler. Mandarin modelinin ağırlıkları yalnızca ticari olmayan araştırmalar içindir. Ayrıca doğrudan sesli çeviri (hedef dil ve varsayılanı ⌥T olan özel kısayol; yapılandırılmış ses modelini öncelikli kullanır, yoksa veya başarısız olursa otomatik olarak yerleşik/sistem çevirisine geçer, Dynamic Island üzerinde çeviri rozeti gösterir ve geçmişte hem ham hem çevrilmiş metni saklar) ve uygulamaya göre stil (yalnızca bir yapay zekâ modeli seçildiğinde ses temizleme modelinin altında gösterilir; kayıt başladığında öndeki uygulamanın bundle ID değeriyle Varsayılan, Sohbet, Resmî E-posta, Teknik Kod, Kısa Not veya güvenilmeyen ipucu olarak 300 karakterle sınırlı Özel ön ayarlarını eşleştirir) özelliklerini destekler.
- **Hızlı İşlemler:** Her kopyalamadan sonra zengin önizlemeli küçük bildirim gösterir: bağlantı açma, Finder'da dosya gösterme, seçilebilir arama motoru, çeviri, hesaplama, tanınan tarihlerden etkinlik oluşturma ve uzun metin/görüntü kaydetme. İndirme veya AirDrop tamamlanınca aynı kısayol klasörü açar; Hızlı İşlemler bunu tarayıcı ilerlemesinden bağımsız denetler. URL, dosya yolu, e-posta, telefon, canlı örnekli CSS rengi, aritmetik, tarih/saat, sistemden farklı dilde metin, kod, sayımlı düz metin, küçük resimli görüntü ve dosya başvurularını tanır. Düğmeler, ek varsayılan Command+N veya ayarlı değiştirici/fare yan tuşu tetikler. Sol tuşu tutup sağ tıklama hızlı kopya hareketi varsayılan kapalıdır; uygulama engel listesi, tür anahtarları ve hafif anımsatma modu da vardır.
  “macOS Bir Uygulamayı Açamadığında Bildir” varsayılan olarak açıktır ve Erişilebilirlik izni gerektirir.
  Ayarlar → Hızlı Eylemler → Arama motoru bölümünden arama motorunu seçin. macOS bölgesi Çin anakarası olduğunda varsayılan motor Yuanbao Arama’dır. Diğer bölgelerde Google kullanılır. Güncellemeler kayıtlı seçimi korur.
  Hızlı Eylemler «Hızlı Notlar ve Pano Eşleştirme» özelliğini destekler: bir anahtar sözcük kopyalandığında, Ayarlar → Hızlı Eylemler altındaki Eşleştirme Önceliği (Önce Hızlı Notlar veya Önce Pano) sırasına göre Hızlı Notlar ve pano geçmişinde bu metni içeren kayıtları arar (birebir aynı kayıtları hariç tutar). Varsayılan eylem eşleşen içeriği Hızlı Eylemler’i yeniden tetiklemeden panoya kopyalar; siz de dilediğiniz yere yapıştırabilirsiniz.
- **CLI ve Skills yönetimi:** Ayarlar'da yaygın yapay zekâ CLI'larını algılar, kurar, günceller, kaldırır ve yerel Skills öğelerini yönetir.
- **Masaüstü evcil hayvanları:** Ayarlar → Evcil Hayvan bölümünde yerleşik ve içe aktarılmış hayvanların önizlemesine bakabilirsiniz. “Sabit evcil hayvan” seçtiğiniz hayvanı gösterir. “Rastgele değişim” varsayılan olarak yerel saatle gece yarısında tüm hayvanlar arasından seçim yapar. Adayları “Rastgele seçim listesi” ile sınırlandırabilirsiniz. “Değişim aralığı” altında “Özel” seçeneğiyle 1 saniye ile 99:59:59 arasında bir süre belirleyebilirsiniz. Başlangıç değeri 1 saattir. Evcil hayvanı adanın soluna veya sağına yerleştirin. Adayı bir ekranda genişlettiğinizde diğer ekranlardaki evcil hayvanlar yerinde kalır. Evcil hayvanı içe aktarmadan önce ilk karenin önizlemesini inceleyin. Evcil hayvanlar, içe aktarılanlar önde olacak şekilde 6 sütunlu bir ızgarada görünür; 300 punto yüksekliğindeki alanın içinde dikey kaydırma yapılır. Hayvanları bu alanın üstünden içe aktarın ve içe aktarılanları kendi kartlarından kaldırın. Seçilen kartlar, görünüm ayarlarıyla aynı nötr Liquid Glass yüzeyini kullanır. İç kaydırma çubuğu görünür kalır; üst ve alt kenarlar ayarlar sayfasıyla aynı solma ve ölçekleme efektlerini kullanır. Rastgele geçişte Değişim aralığı, Evcil hayvan modu ayarının hemen altında yer alır; ardından taraf seçimi gelir. Rastgele geçişte tüm hayvanlar seçildiğinde Tümünü Seç düğmesi Tümünün Seçimini Kaldır olarak değişir. Seçimi boşaltmak, yeniden bir hayvan seçene kadar hayvanı gizler.
- **Güncellemeler:** Seçilen Release veya Preview kanalı genel çıkış ülkesini her çalışmada bir kez çözer. `CN` önce imzalı Gitee appcast'ini, sonra bir kez GitHub'ı dener; diğerleri GitHub sonra bir kez Gitee. Sorgu yoksa Gitee önceliği korunur. Sparkle indirir, doğrular, kurar ve yeniden başlatır. Kanal değişimi otomatik ve elle denetimi etkiler. Uygulama ve CLI otomatik sürüm denetimleri günlük çalışır; CLI’lar tek planı paylaşır. Elle denetimler kullanılabilir olmaya devam eder. Ayarlar → Geri Bildirim ve Güncellemeler; geri bildirimi, GitHub ve Gitee bağlantılarını, güncelleme politikasını, sürüm bilgisini ve güncelleme işlemlerini bir araya getirir. Bu sayfadaki sürüm notları zaman çizelgesinde sayfa başına 3 sürüm gösterilir ve metin, 17 dil arasından seçilen dili izler. Güncelleme tamamlandığında yalnızca kısa bir bildirim görünür; notları okumak için bu sayfayı açın, başlangıçta not penceresi artık otomatik açılmaz. İndirmeyi iptal etmek için × simgesine tıklayın. Güncelleme hazır olduğunda “Güncellemeyi tamamlamak için yeniden başlat” seçeneğini seçin. Bu sayfadaki kompakt denetimde “Güncellemeleri Kontrol Et” seçeneğini, yeni sürüm bulunursa “Güncellemeyi indir” seçeneğini seçin; kontrol, indirme ilerlemesi ve yeniden başlatma ayrı güncelleme pencereleri açmadan bu sayfada kalır.
- **Görünüm ve etkileşim:** Ayarlar sistem/açık/koyu görünümü seçer. Ada saydam veya buzlu yüzey, sabit genişleme, çoklu ekran, Spaces ve çentiksiz harici ekran sunar. Tarayıcı tam ekrandayken adayı aynı masaüstünde genişletmek için imleci adanın üzerine getirin. “Daraltılmış durumda yüzen adalar” varsayılan olarak kapalıdır. Çentik veya kamera konumunda geçici bildirimler, kotalar ve indirme ilerlemesi yan kapsüllerde gösterilir. Her yanda en fazla bir kapsül bulunur. Mikrofonu sessize alma, geçici hatırlatıcıların önceliğini izleyen geçici bir bildirimdir ve mevcut geri bildirim süresi sonunda otomatik olarak geri çekilir. Sessize alınmış cihaz için kalıcı bir simge gösterilmez. Uzun süren AI görevleri ve medya ana adada kalır. Her iki kota stilinde de sağlayıcının kendi simgesi halkanın ortasında yer alır. Kompakt stil yalnız halkayı ve simgeyi gösterir; ayrıntılı stil değerleri de gösterir. Evcil hayvan bulunduğu tarafta dışa kayar. Kapsüller ana ada tarafındaki kalın uçtan kapsüle doğru incelen, iki yanda ayna simetrisi oluşturan köprülerle iPhone tarzında ayrılıp birleşir ve ekran görüntülerinde görünür kalır. Tüm yüzen adalar ve geçici köprüler, ekran başına seçim dahil, seçili daraltılmış ada malzemesini — siyah, buzlu cam veya Liquid Glass — kullanır.
- Ayarlar → Genel → Dynamic Island Stili bölümündeki “Dynamic Island Görünümü”, “Gerçekçi” veya “Düz” (varsayılan) seçeneklerini sunar; Gerçekçi, sürükleme veya kaydırmayla ayarlanan ölçekli metal tamburlu ve sabit göstergeli mekanik zamanlayıcının yanı sıra sade düğme biçimlerini koruyarak ince cam gölgeleme, üzerine gelindiğinde veya etkinken yumuşak ışık vurgusu ve basıldığında çökme efekti sunar; parlamalar ölçülü tutulur. Zamanlayıcı çalışırken veya duraklatılmışken tamburla süre değiştirilemez. “Ekranı Temizle” tıklama noktasından tüm ekrana siyah yayar (Hareketi Azalt açıkken anında); gerçekçi “Uyanık Tut” solda güneş ve metni, sağda yumuşak altın ışık akışını korur, yalnızca etkinken hafifçe akmayı sürdürür ve Hareketi Azalt açıkken sabit kalır. Skeuomorfik Araç Kutusu’nda ekran temizleme, klavye temizleme, dosya temizleme ve Çöp Sepeti simgeleri boşta saf beyaz görünür. Ekran, klavye ve Çöp Sepeti simgelerinin iç kısmı; üzerine gelinene, etkinleştirilene veya animasyon başlayana kadar saydam kalır.
- **Varsayılanlar:** Yeni kurulumlarda modüller açıktır. Her özellik, daraltılmış gösterge, yan bildirim, menü ölçümü ve güncelleme davranışı ayrıdır; mevcut kurulumlar ayarlarını korur.
- Birden çok ekran bağlıyken Ayarlar → Genel → Ekran Modları bölümünde her ekran için Dynamic Island modu (kamera veya özel konum), çentik modu ya da gizleme seçilebilir. Tek ekranda bu ayar gizlenir ve genel görünüm kullanılır; yeniden bağlanınca her ekranın kayıtlı yapılandırması geri yüklenir. Genişletme, hızlı işlemler, kayıt ve geçici mesajlar yalnızca kendi ekranlarındaki adanın yerini alır. Etkinlik bildirimlerinin görüneceği ekranları ayrıca seçebilirsiniz. Adanın göründüğü her ekran için daraltılmış durumun malzemesini ayrı seçin: siyah, buzlu cam veya Liquid Glass. Ayrı malzeme seçilmeyen ekranlar genel malzemeyi kullanır.
- Ayarlar → Bildirimler ve Sağlık bölümünde “Boştayken adayı göster” seçeneğini açın. Etkinlik olmadığında çentik modunda veya kamera konumunda daraltılmış durum için seçilen malzemeyle bir ada görünür. Boştaki adayı gizlemek için seçeneği kapatın. Özel konumdaki adalar görünür kalır. Ekranlar farklı modlar kullanıyorsa ayar, hangi ekranlarda geçerli olduğunu gösterir.

### Bağımsız araçlar ve iş akışları

- **Eklenti dizini:** Ayarlar → Eklentiler sayfasında resmî ve üçüncü taraf eklenti bağlantılarını ada, kimliğe veya URL’ye göre arayın. Katalog dosyası `mac/Resources/PluginDirectory.json` konumundadır. Bir klasörü veya ZIP dosyasını içe aktarın. Bildirim dosyasındaki iletiyi görmek için Dene’yi, yerel kaydı kaldırmak için Sil’i seçin. `plugin.json` dosyasını klasörün köküne koyun. ZIP, manifesti kökte veya tek bir üst klasörün içinde barındırabilir. GitHub, Gitee, GitLab, Codeberg, Bitbucket veya GitCode depolarına bağlanan üçüncü taraf eklentiler, depo bağlantısını açan bir Star düğmesini eylemlerinin yanında gösterir. Bu sayfa ayrıca kategori filtrelerini (Yapay Zekâ, Verimlilik, Geliştirici, Medya, Sistem, Araçlar), ayrıntı panelini, isteğe bağlı meta verileri (`summary`, `category`, `tags`, `capabilities`) içerir. **Canlı Etkinlik**, varsayılan olarak kapalı resmî bir eklentidir (Geliştirici kategorisi): isteğe bağlı `127.0.0.1` HTTP API, Bearer belirtecini gösterme/kopyalama/yenileme ve daraltılabilir bağlantı kılavuzu (`0600` izinli `live-activity.sock` ve uygulama içi `Contents/Helpers/zislactl`) için Ayarlar → Eklentiler’den etkinleştirin.
- **Glider (resmî eklenti, varsayılan olarak kapalı):** Glider’ı (geçici ad) Ayarlar → Eklentiler bölümünden etkinleştirin. Varsayılan kısayollar ses için ⌃⇧A, metin için ⌃⇧B ve hedef seçmek için ⌃⇧C’dir. Giriş alanı Dinamik Ada’nın hemen altında ortalanır. Giriş alanı yerel bağlam ve geçmişe göre sonraki işlemi tahmin eder; doldurmak için Tab tuşuna basın. macOS 27 veya daha yeni bir sürümü çalıştıran Apple çipli bir Mac’te Qwen3-VL 2B modelini Ayarlar → Glider bölümünden indirin. Dinamik Ada’nın Ana sayfa sekmesinde her indirme için ayrı bir ilerleme kartı görünür. Glider belirttiğiniz uygulamayı açar ve her adımdan önce hedef pencerenin görüntüsünü ve erişilebilirlik denetimlerini kontrol eder. Glider’ın durumunu AI bilgisi → Görevi çalıştır bölümünde izleyin. Görsel girişini destekleyen yerel bir model veya API anahtarlı kanal seçerek Mac’inizi metin veya sesle (`⌘D`, panel odaktayken) yönlendirin ya da kontrol edin. Ekran Kaydı ve Erişilebilirlik izinleri gerekir. Model yalnızca hedef pencerenin görüntüsünü alır. Görsel istekleri HTTP yönlendirmelerini engeller, hassas işlemler varsayılan olarak onay gerektirir ve Esc tuşuna basmak Glider’ı kapatır ve görevi yalnızca Glider paneli klavye odağındayken durdurur. Varsayılan olarak kapalıdır. Yerel manifestlerin üzerine yazamayacağı resmî `dev.wzz.zisla.desktop-assistant` kimliğini kullanır. Eylem hızı Yavaş, Dengeli (varsayılan) ve Hızlı seçeneklerini destekler. Siz başka uygulamaları kullanırken Glider çalışmaya devam eder. Esc görevi yalnızca Glider paneli klavye odağındayken durdurur. Ses girişi yalnızca yazıya döker ve ses dosyası kaydetmez. OpenAI uyumlu, OpenAI Responses, Anthropic Uyumlu ve Gemini Uyumlu protokolleri desteklenir. Hassas işlemler (gönderme, silme, satın alma, paylaşma, Terminal/Ayarlar/Parolalar uygulamaları, Return/Delete/Save/Close tuşları, sürükleme veya modelin işaretlediği adımlar) onay bekler. Güvenli giriş, ekran kilidi, uyku veya ekran değişikliklerinde görev durur ve Zisla yakalamadan hariç tutulur. Ayarları olan etkin eklentiler, Diğer grubunun altındaki Eklentiler grubunda görünür. “İşlem onayı” bölümünde “Akıllı onay” (varsayılan) veya “Doğrudan uygula” seçeneğini belirleyin. Sesli komutlar gönderilmeden önce yazıya aktarmanın tamamlanması için kısa bir duraklama bekler ve işlem bittikten sonra Glider’ı durdurana veya kapatana kadar sonraki komutu dinlemeye devam eder.
  - “İşlem İmleci Göster” (`showCursor`) varsayılan olarak açıktır ve hedef ile geçerli adımı gösterir. Bu gösterge ekran görüntülerine dahil edilmez. Görev durduğunda, Esc tuşuna bastığınızda veya güvenli giriş başladığında kaybolur.
  - Glider, desteklenen uygulamalarda arka planda çalışabilir. Fare işaretçisini hareket ettirmeden girdiyi yalnızca doğrulanmış hedefe gönderir. Hedefi doğrulayamazsa durur.
  - Hedefi seçip “click here 10 times” veya “keep clicking here” yazın. Glider tıklarken yeni bir komut verebilir veya “pause”, “resume” ya da “stop” kullanabilirsiniz. Sesle başlatırsanız Glider tıklarken dinlemeye devam eder. Mikrofonu sessize almak için paneli daraltın.
  - Glider ayarlarında “Skill İçe Aktar” düğmesine tıklayın ve bir dosya (`.md`/`.markdown`/`.txt`) veya klasör seçin. Her skill’i ayrı ayrı etkinleştirebilir, devre dışı bırakabilir veya silebilirsiniz. İsteğe bağlı YAML başlığındaki `apps` alanına uygulama adlarını veya paket kimliklerini yazın. Tüm uygulamalar için alanı boş bırakın. Skill’ler yalnızca ipucu sağlar. Güvenlik, gizlilik ve onay kuralları geçerliliğini korur.
  - Glider ayarlarında “Engellenen uygulamalar” bölümüne `.app` paketleri ekleyerek Glider’ın bu uygulamaları yakalamasını, başlatmasını veya kontrol etmesini engelleyebilirsiniz (Bundle ID büyük/küçük harf duyarsız eşleştirilir).
- **Luma · Ajan Sohbeti** (`dev.zisla.agent-chat`) Varsayılan olarak kapalı resmî eklenti. Ayarlar → Eklentiler bölümünde etkinleştirip Dinamik Ada Luma sayfasından veya Komut Paleti’nden açın. Araçlar otomatik etkinleşir ve girdi ile sonuçlar genişletilebilir zaman çizelgesinde görünür; masaüstü denetimi gerektiğinde `operate_mac`, Glider etkin ve yapılandırılmışsa sohbetin izin moduna göre Glider’ı otomatik çağırır, her sohbet için düşünme düzeyini (veya kapalı), bağlam penceresini ve 3 izin modunu (Her Seferinde Sor / Otomatik Onayla / Tam Erişim) ayarlayabilirsiniz. Sağ tıklayıp yeniden adlandırın, Finder klasör yoluna göre gruplayın veya arşivleyin; “Arşivlenen sohbetler” bölümünden geri yükleyin veya silin. Tamamen kendi Swift HTTP altyapımızla çalışır; yerel modelleri, 4 uzak protokolü (OpenAI uyumlu, OpenAI Responses, Anthropic Uyumlu, Gemini Uyumlu) ve Magpie tarzı düzenleyiciyi (protokol algılama, test modeli, model bazlı deneme, çoklu model listesi, özel/alınan simge, API anahtarını göster/gizle, algılanan bağlam pencereleri) ile kimlik bilgisi kopyalamayan CC Switch (15721) ve magpie (3425) yerel ağ geçitlerini destekler. Otomasyonlar (zamanlanmış görevler) Luma kenar çubuğundan erişilebilir; görev başına model, izin modu, etkinleştirme/devre dışı bırakma anahtarı, “Şimdi Çalıştır” ve özel sohbet dizisi geçmişiyle (`Luma/sessions.json` içinde saklanır) bir kez, aralık (her N dakikada bir), günlük ve haftalık zamanlamaları destekler. Sohbetler ve arşivler bu Mac’te saklanır. Yorum veya yanıt için mesaj metnini seçin, bir turdan yeni dal oluşturun ve görselleri ya da dosyaları yapıştırın veya ekleyin. Yeni sohbet kısayolu (varsayılan: ⌃⇧N) Dinamik Ada’yı genişletir ve Luma’da yeni bir sohbet açar. Modeli giriş alanının altından seçin. Dosya ekleri, “Uygulama Anlık Görüntüsü” ve “Anlık Görüntü Seç” (Glider tarzı yapışmalı seçici) için soldaki + işaretini, dikte için Gönder düğmesinin yanındaki mikrofonu kullanın (⌘D). Varsayılan Uygulama Anlık Görüntüsü kısayolları: Luma için üç kez U ve Orbit için üç kez R. Bunları Luma veya Orbit ayarlarında yeniden kaydedin (tek bir normal tuş üç dokunuşla, tek bir değiştirici tuş çift dokunuşla ve tuş kombinasyonu basıldığında çalışır; tek tuşlu kısayollar Giriş İzleme izni gerektirir ve basılan tuşlar yine öndeki uygulamaya yazılır). Yakalamalar Ekran Kaydı izni, Erişilebilirlik (AX) metni ise Erişilebilirlik izni gerektirir. Alan 1 satırdan 5 satıra kadar genişler, ardından metni alan içinde kaydırabilirsiniz.
- **Orbit · Masaüstü asistanları (geçici ad)** (`dev.zisla.orbit`) Resmî eklenti, varsayılan olarak kapalıdır. Ayarlar → Eklentiler’den açıp Dynamic Island’da Orbit ile resmî (çevrimdışı official.json) veya üçüncü taraf (third-party.json) şablonlarla botlar oluşturabilirsiniz. Her bot tek bir uzun süreli sohbet, düzenlenebilir «Uzun süreli bellek» (`update_memory` ile güncellenebilir) ve yerleşik ya da özel görsel/GIF avatar (çalışırken hareketli, arşivde uykuda, Hareketi Azalt’a uyar), sesli sohbet, toplantı taslakları, ekler, “Uygulama Anlık Görüntüsü” / “Anlık Görüntü Seç” (Glider tarzı yapışmalı seçici; varsayılan: Luma için üç kez U ve Orbit için R; Luma veya Orbit ayarlarında yapılandırılabilen kısayolda tek normal tuş üç dokunuşla ve tek değiştirici tuş Giriş İzleme izniyle çift dokunuşla çalışırken basılan tuşlar yine öndeki uygulamaya yazılır, kombinasyon ise basıldığında çalışır; Ekran Kaydı ve Erişilebilirlik izinleri gerekir) ve zamanlanmış görevler sunar. Luma’dan ayrı olarak yerel SQLite Orbit/bots.sqlite dosyasına kaydedilir. Her bot düşünme düzeyi, bağlam penceresi ve 3 izin modunu destekler; masaüstü gerektiğinde `operate_mac` aracını Glider açık ve yapılandırılmışsa Glider ile, kapalıysa yerleşik Computer Use ile otomatik çalıştırır. Özel şablonları ~/Library/Application Support/zisla/Orbit/bots/third-party.json dosyasına göreli yol veya doğrudan HTTPS .md bağlantısı olarak ekleyip düzenleyicide Yenile’ye tıklayın. [Rehber](https://wzz6423.github.io/zisla/help.html?lang=tr#guide-orbit)
- **Kestirmeler Paneli** (`dev.zisla.shortcuts-panel`) Resmi eklenti, varsayılan olarak kapalıdır. Ayarlar → Eklentiler’den etkinleştirin, ardından Apple Kestirmeleri’ni isteğe bağlı yüklemek için Ayarlar → Kestirmeler Paneli veya ada modülünde Yenile’ye tıklayın (başlangıçta otomatik çalışmaz). Sabitleme, kaldırma, yeniden sıralama, SF Symbol ve vurgu rengi seçimi, kompakt ızgara ve liste görünümü, arama ve yüklenme göstergesi, çift çalıştırma koruması ile daraltılmış adada geçici durum bildirimleriyle tek tıkla çalıştırma sunar. Yapılandırma `~/Library/Application Support/zisla/ShortcutsPanel/pins.json` dosyasına atomik olarak kaydedilir.
- **Beam** (`dev.zisla.cloud-share`) Resmi eklenti, varsayılan olarak kapalıdır. Rafın sağ tık ve çoklu seçim menülerinde LAN Aktarımı yanında Beam seçeneğini göstermek için Ayarlar → Eklentiler’den etkinleştirin. Dosyaları (veya klasör/çoklu seçim için otomatik temizlenen geçici ZIP arşivlerini) saf Swift AWS SigV4 ile kendi S3 uyumlu / Cloudflare R2 kovanıza (yalnızca HTTPS, yönlendirmeler engellenir, Secret Access Key yalnızca macOS Anahtar Zinciri’nde saklanır, isteğe bağlı CDN URL veya 15dk/1sa/24sa/7g imzalı GET bağlantıları — özel CDN yoksa gizli olmayan Access Key ID’yi yerel geçmişte içerir — ve uzaktan silme) yükleyin, ardından bağlantıyı kopyalayın veya QR kodu tarayın. Merkezi sunucu yok. Tekli PUT yüklemeleri 5 GiB ile sınırlıdır ve S3 / R2 kimlik bilgileri tek bir Anahtar Zinciri öğesinde atomik olarak saklanır.
- **Harbor** (`dev.zisla.dev-ports`) Resmî eklenti, varsayılan olarak kapalıdır. Ayarlar → Eklentiler’den açarak yerel Darwin `libproc` (alt süreç ve kabuk olmadan) ile yerel TCP portlarını ve çalışma ortamı ipuçlarını (Next.js, Vite, Node.js, Bun, Deno, Python/Uvicorn/Django/Flask, Ruby/Rails, Go, Rust, Swift, Docker, Java, PHP, PostgreSQL, Redis) inceleyebilir, arayabilir/filtreleyebilir, geri döngü URL’sini (`http://127.0.0.1:<port>`, `http://[::1]:<port>` veya `http://localhost:<port>`) açabilir, URL’yi kopyalayabilir, doğrulanmış proje klasörünü Finder’da gösterebilir ve aynı UID’ye ait işlemleri onay penceresi ve güvenlik korumalarıyla durdurabilirsiniz. Port aralığı (`1024–65535`), yok sayılan portlar, sistem portları, ve daraltılmış sayaç rozeti Ayarlar → Harbor’da ayarlanır. Panel veya rozet etkinken arka plan yenilemesi sabit olarak 15 saniyede bir çalışır ve elle yenileme düğmesi bulunur.
- **Relay** (`dev.zisla.shortcuts-panel`) Resmi eklenti, varsayılan olarak kapalıdır. Ayarlar → Eklentiler’den etkinleştirin; Ayarlar → Relay veya ada modülü ilk açıldığında Apple Kestirmeleri otomatik olarak bir kez yüklenir (başlangıçta veya kapalıyken çalışmaz) ve elle Yenile seçeneği sunulur. İki sütunlu liste düzeninde sabitleme, kaldırma, yeniden sıralama, SF Symbol ve vurgu rengi seçimi, arama ve sahte terminal (stdin/stdout için TTY) üzerinden yüklenme göstergesi, çift çalıştırma koruması, kapatılabilir hata bandı ile daraltılmış adada geçici durum bildirimleriyle tek tıkla asenkron çalıştırma sunar. Yapılandırma `~/Library/Application Support/zisla/ShortcutsPanel/pins.json` dosyasına atomik olarak kaydedilir (eski `layout` anahtarı yoksayılır).
- **Invert** (`dev.zisla.scroll-reverser`) Resmî eklenti, varsayılan olarak kapalı. Fare tekerleği ve izleme dörtgeni/Magic Mouse için dikey ve yatay kaydırmayı ayrı ayrı ters çevirmek ve hedef pencere PID’sine göre (bulunamazsa ön plandaki uygulamaya geri dönerek, büyük/küçük harfe duyarsız paket kimliğiyle) uygulama hariç tutmak için Ayarlar → Eklentiler’den açın; uyarı şeridi yalnızca Erişilebilirlik izni eksikse veya başlatma başarısız olursa gösterilir.
- **Folio · Yerel Markdown ve Obsidian Kasaları** (`dev.zisla.markdown-vault`) Varsayılan olarak kapalı resmî eklenti. Ayarlar → Eklentiler’den etkinleştirerek güvenli kapsamlı klasör seçimiyle yerel Markdown klasörleri veya Obsidian kasaları ekleyin (Tam Disk Erişimi gerekmez; `.obsidian` salt okunur algılanır). Kasa sınırlarını sıkı korur (`../`, mutlak yollar, geçersiz karakterler ve dışarı çıkan sembolik bağlantıları reddeder; `.git`/`.obsidian`/`.trash` atlanır; 2 MiB sınırı), YAML frontmatter, `#tags` ve `[[wikilink]]` ayrıştırır, temiz düz metin özetleri, `⌘1`–`⌘9` ve `⌘↑`/`⌘↓`, odaklı anında 0 bayt boş not oluşturma, üzerine yazmayan güvenli yeniden adlandırma, Çöp Sepeti, Finder, varsayılan uygulama, Markdown/düz metin kopyalama, IME güvenli renklendirme, biçimlendirme çubuğu, akıllı Enter, anahat ve geri bağlantılı yerel düzenleyici, çevrimdışı JS’siz `WKWebView` önizleme (GFM tabloları, tıklanabilir görevler, uyarı kutuları, kopyalanabilir kod blokları, kasa içi yerel/`![[...]]` görseller, vikibağlantılar, otomatik bağlantılar, vurgulama, matematik, dipnotlar), çakışma algılamalı atomik kayıt ve hataları Zisla bildirimlerine iletir.
- **Kayıt stüdyosu:** Menü çubuğu veya Ayarlar'dan açın. Ekran, pencere veya bölgeyi sistem sesi, mikrofon ve kamerayla isteğe bağlı kaydedin. Video, ses, görüntü ve metni altyazı, zoom, animasyon, portre ve ses efektleriyle kanallarda düzenleyin; video, GIF, Live Photo veya ses aktarımından önce önizleyin. Bazı biçimler FFmpeg gerektirir; HDR cihaz desteğine bağlıdır. Raftan görüntü, video ve sesi mevcut proje ve zaman çizelgesini koruyarak medya kitaplığına aktarın. Stüdyonun zaman çizelgesinde Delete/Forward Delete/Command+Delete seçili klipleri siler; Command+A tümünü seçer, Command+C kopyalar, Command+X keser, Command+V yapıştırır, Command+Z geri alır ve Command+Shift+Z yineler. Command+S projeyi kaydeder. Bir metin alanı odaktayken düzenleme kısayolları metne uygulanır. Command tuşunu basılı tutarak tıklamak klibin seçim durumunu değiştirir.
  Kayıt çubuğundan teleprompteri açıp metni yazın veya yapıştırın. Taşımak için üst tutamacı, boyutlandırmak için kenarları sürükleyin. Hızı, yazı boyutunu, satır aralığını ve metin ile arka plan opaklığını ayarlamak, metni ortalamak veya yatay çevirmek için imleci panelin üzerine getirin. Panel varsayılan olarak kayda girmez. Bu ekran veya bölge kaydına eklemek için başlamadan önce “Teleprompteri kaydet” seçeneğini işaretleyin.
- **Görüntü, ses ve PDF:** Ayarlar'dan açın. Görüntüde 9 yerel işlem ve toplu/ZIP aktarım; seste karıştırma, LUFS normalleştirme ve gürültü dahil 27 işlem vardır, FFmpeg/ffprobe gerekir. Ses işlemleri listesi kaydırılırken etiketler ve simgeler üstte küçülür, altta büyür. PDF'de 13 işlem; Office dönüşümü LibreOffice/OpenOffice gerektirir. Görüntü veya PDF araçlarında Filigran ekle sayfasını açın, metin ya da görseli ve tek konumu veya tüm sayfaya tekrarlı yerleştirmeyi seçin. Renk (yalnızca metin), konum (tek yerleştirme), boyut, opaklık, dönme açısı ve aralığı (tekrarlı yerleştirme) ayarlayıp ayrı bir dosya aktarın; PDF metni seçilebilir kalır. Filigranlı dışa aktarma, PDF iç bağlantılarının hedef sayfasını, konumunu ve yakınlaştırma düzeyini korur.
- **Günlük özet:** 8 şablon ve Ayarlar'dan ölçüm seçin, önizleyin, PNG'yi elle veya günlük saatte aktarın. Eksik ölçümler ölçülmüş sıfır olarak sunulmaz. Otomatik dışa aktarma seçilen saate planlanır ve mevcut sistem ölçümlerini yeniden kullanır.
- **Pencere önizlemeleri:** Dock üzerinde bekleyin veya Command+Tab ile değiştirin, önizlemeye tıklayarak pencereyi etkinleştirin. Önizlemeler eskiden (solda) yeniye (sağda) sıralanır; bir Dock önizleme kartının üzerine gelmek tıklamadan önce pencereyi ekranda geçici olarak gösterir. İşlev ve izinleri Ayarlar'da yönetin.
- **Bağlam notları ve toplantılar:** Not kısayolunu tutup işaretçiyi sallayarak sayfa/pencere/masaüstüne not bağlayın. Toplantı bağlantılı etkinlikler başlamadan 10 dakika önce geri sayar; katılın, not oluşturun veya mevcut not bağlayın. Notları rafta yönetin.
- **Sallayarak bırakma:** Dosya sürüklerken işaretçiyi sallayarak hedefi gösterin; bu hareketi ayrı açıp kapatın.
- **Ses çıkışı ve oynatıcı tercihleri:** Medya alanında aygıt seçin. Ayarlar otomatik kaynak/tercih edilen oynatıcı, kompakt düzen ve ortam sesi durma koşullarını seçer.
- **Yapay zekâ kotası ve yenilenme:** İzleme ve Ayarlar kota, örnekleme ve yenilenme saatleri ile düşük kota uyarılarını gösterir; mevcut 5h/7d pencereleri ve Grok Build USD bütçeleri dahildir. Yerel token geçmişinden ayrıdır. Antigravity Gemini ve Claude/GPT kotalarının izleme, gösterim ve uyarıları ayrıdır. Gemini App sohbet kotası seçilen Google hesabının web Cookie bilgisiyle sorgulanır; Gemini CLI ayrı izlenir. Token geçmişi, Antigravity’nin yerel konuşma veritabanlarında kayıtlı kullanımı içerir. Yapay zekâ izleme, çalışan Rakazo Desktop botlarını gösterir. Zisla, masaüstü uygulaması kapalıyken de yerel kurulumdaki kayıtlı token kullanımını Pi altında içe aktarır. Grok Build, tamamlanan turları ~/.grok/sessions dizininden içe aktarır. Özgün tarihler ve modeller korunur; tekrar taramalar kullanımı iki kez saymaz. Grok Build ilk seferde en fazla 168 günlük kullanımı içe aktarır, ardından değişiklikleri 24 saatlik örtüşmeyle artımlı okur. “Düşük kota uyarıları” geçicidir ve otomatik olarak kapanır. Kotayı görünür tutmak için Ayarlar → AI bölümünde “Kalıcı kota bilgisi” seçeneğini açın. Bu seçenek, özel konumdaki adalarda ve “Daraltılmış durumda yüzen adalar” açıkken Çentik modu veya Kamera konumu için kullanılabilir. Kalıcı gösterim, yapay zekâ görevleri bittiğinde de açık kalır. Kimlik bilgileri olmasa da kota anahtarları değiştirilebilir. Sağlayıcı durumu oturum açma veya faturalandırma için bağlı hesap gerekip gerekmediğini açıklar. İzlemeyi açmadan önce uygulamayı veya CLI’ı yükleyin. İlgili kota anahtarını açmadan önce web sitesi Cookie bilgilerini kaydedin. Antigravity Gemini ile Claude/GPT izleme ve gösterimi ayrı kalır. Gemini App için izlemek istediğiniz herhangi bir Google hesabının gemini.google.com/usage Cookie bilgisini kaydedin; Gemini CLI bağımsızdır. Delta ve Zed, barındırılan modeller için aynı bütçeyi kullanır. “Zed / Delta” bölümünde, Delta’da kullandığınız hesabın dashboard.zed.dev sitesindeki Cookie bilgisini kaydedin. Yeni Cookie öncekinin yerini alır ve hem Zed hem de Delta için izlenecek hesabı belirler. Kota izleme kapalıyken de Ayarlar algılanan oturum durumunu gösterir. GPT ve Codex, Ayarlar → Ağ bölümündeki proxy etkinse onu kullanır. Cursor, Grok Build olarak görünür ve mevcut ayarları korunur. Antigravity CLI (agy) ve Gemini CLI uygulamalarını ayrı ayrı yükleyip güncelleyebilirsiniz. agy kotasını Antigravity altında kontrol edin. Copilot CLI ve Qoder yerel oturumları kullanabilir. Seçilen hesap veya bölge için erişim izni vermek üzere anahtar simgesine tıklayın. Her ikisi de çalışırken Antigravity.app, Gemini.app’ten önce gelir ve yalnızca Antigravity.app kullanılamadığında Gemini.app veya agy CLI’ye dönülür. Bağlı Google AI Ultra üçüncü taraf aylık kotaları OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini ve fx · Gemini olarak ayrı gösterilir (fx anahtar zinciri için anahtar simgesiyle izin verilebilir); Amp · Gemini için doğrulanmış yerel uç nokta yoktur. Etkin Antigravity sohbetleri (conversation_summaries.db, etkin alt ajanları kök sohbete toplayarak) ve OpenCode v2 oturumları (session_v2) doğrudan yerel salt okunur SQLite veritabanlarından izlenir.
- **Bırakma Ön Ayarları** — Bırakma Ön Ayarları varsayılan olarak açıktır. Ayarlar → Bilgi → Diğer → Raf bölümünde yapılandırın. Bir ad verin ve klasöre kopyalama, klasöre taşıma, Çöp Sepeti, ZIP, görüntü dönüştürme, görüntü boyutlandırma, ses dönüştürme veya Yerel Ağ Aktarımı işlemini seçin. Dosya üreten işlemler için hedef klasör seçin. Dosyaları raftaki veya sallamayla açılan penceredeki ön ayara bırakın ya da rafta dosyaları seçip ön ayara tıklayın. Taşı ve Çöp Sepeti yalnızca orijinal dosyaları kabul eder. Çöp Sepeti’ne taşıma onay ister. Başarılı taşımadan sonra raf başvuruları kaldırılır. Görseller seçilen en uzun kenara göre orantılı küçültülür, küçük görsellerin boyutu korunur ve sonuç PNG olarak kaydedilir. Ses seçilen biçime dönüştürülür, varsayılan M4A’dır. Yerel Ağ Aktarımı paylaşım penceresini açar. Bağlantıyı oluşturmak için Paylaşımı Başlat’a tıklayın. Mevcut hedef dosyalar korunur ve yeni dosya adlarına numara eklenir. Görüntü dönüştürme ve boyutlandırma, bağımlılık bileşenlerindeki libvips’i gerektirir. Ses dönüştürme FFmpeg ve ffprobe gerektirir.
- Raf araç çubuğunda “Rafı Temizle”ye tıklayın ve tüm öğeleri kaldırmak için onaylayın. Özgün dosyalar Finder’da kalır.

- Komut Paleti varsayılan olarak açıktır. Ana anahtarı Ayarlar → Özellikler → Pencere bölümünden yönetin. Kestirmeyi ve Apple Kestirmeleri’ni Bilgi grubunun son sayfası olan Ayarlar → Bilgi → Diğer bölümünde yapılandırın. Kaydedilmiş seçimler ve kestirmeler korunur. Varsayılan kestirme ⇧⌘S’dir. ⌘K gibi başka bir genel kestirme kaydedebilirsiniz. Komut Paleti’ni kapatmak için bu kestirmeye tekrar basın veya Esc tuşuna basın. ↑ ve ↓ ile ilerleyin, Return ile seçin. Desteklenen dillerden herhangi birinde arayın veya baochiliangping, bao chi liang ping ya da bclp baş harfleri gibi Çince pinyin kullanın. Araç Kutusu’ndaki ilgili anahtarı açmak için Uyanık Tut’u seçin. Aramayı temizlemek ve tam listeyi görmek için × simgesine tıklayın. Palet, adanın buzlu cam veya Liquid Glass ayarını izler. Üst kısmı siyah, alt kısmı yarı saydamdır. Açık paleti ekran görüntüsüne almak için Zisla’nın ekran görüntüsü kestirmesine basın ve sürükleyerek paletin alanını seçin. [Komut Paleti](https://wzz6423.github.io/zisla/help.html?lang=tr#guide-command-palette) Arama boşken × düğmesi görünür kalır. Temizledikten sonra odak arama alanında kalır. Ayarlar → Bilgi → Diğer bölümünde Apple Kestirmeleri’ni açarak bu Mac’teki mevcut kestirmeleri listeleyin. Çalıştırmak istediğiniz kestirmeyi seçin.

- Genişletilmiş ada ve paylaşılan cam yüzeyler (Komut Paleti ve Hızlı Eylemler gibi), hem Liquid Glass hem de Buzlu Cam modlarında Ayarlar → Genel → Görünüm ayarını izler: Açık mod alt kısımda daha aydınlık kırık beyaz yarı saydam tona, Koyu mod ise dumanlı gri tona geçer (Saydamlığı Azalt açıkken eşdeğer opak geçişler korunur).
- Ayarlar → Genel → Dynamic Island Stili altındaki “Mevsim, Bayram ve Şehir Manzaraları” (varsayılan kapalı), genişletilmiş adanın kenarlarında geçerli mevsimi, bayramları ve uygulama dilini otomatik izleyen sade süslemeler gösterir (hava durumu açıkken Ayarlar arama kutusu ve üst bölümde hafif canlı hava efektleri ekler); Hareketi Azalt açıkken sabit kalır.
- Ayarlar → Genel → İzleme Dörtgeni Hareketleri altında üç iki parmak hareketi varsayılan olarak etkindir ve ayrı ayrı kapatılabilir: genişletilmiş başlıkta yatay kaydırarak etkin modüller arasında geçme (RTL uyumlu), daraltılmış medya kapsülünde yatay kaydırarak parça atlama ve daraltılmış geçici bildirimde veya HUD’da yatay kaydırarak anında kapatma. Kaydırılabilir listeler, sürgüler ve mekanik kadranlar asla engellenmez ve Hareketi Azalt ayarına uyulur.

- Ayarlar → AI → CLI ve Skills bölümünde sürüm denetimini destekleyen kurulu CLI’lar için gerektiğinde otomatik güncellemeyi açın. Skills altında hedefleri ve “Sembolik bağlantı” veya “Dosya kopyalama” seçeneğini belirleyin; kopyaları yenilemek için “Skills'i Şimdi Senkronize Et” kullanın. Yeni yapılandırmalarda CLI otomatik güncellemeleri ve eşitleme hedefleri kapalıdır. Eşitleme hedeflerinin ve bulunan Skills öğelerinin anahtarları her satırın sonundadır.
- Skills eşitleme hedefleri, yönetilen her Agent’ın varsayılan kullanıcı dizinini kapsar ve varsayılan olarak kapalı kalır. GLM Coding, Claude Code (~/.claude/skills) dizinini paylaşır. Grok ~/.grok/skills, OpenCode ~/.config/opencode/skills, Pi ise ~/.pi/agent/skills kullanır.
- Ayarlar → Sistem Bilgileri bölümünde “Ayrı”, “Birleştirilmiş” (iki satır) veya ikisini birden açın. “Birleşik Durum Simgesi”, pil, Wi-Fi ve canlı bir ölçümü birleştirir; tıklayınca sistem izleme açılır. Özel konumlu adalar da bu simgeleri gösterebilir.
- Ayarlar → Ağ bölümünde AI CLI komutları ve güncelleme denetimleri, bağımlılık bileşenleri ve önerilen araçların yönetimi ile medya indirmeleri için http, https, socks5 veya socks5h vekil sunucusunu açın. Bağlantı durumu, vekil sunucunun ana makinesini ve bağlantı noktasını denetler. Etkinleştirildiğinde bu proxy GPT ve Codex kota sorgularında da kullanılır.
- Bir kabuk komutunu kopyaladıktan sonra Terminal veya iTerm için “Ön planda çalıştır”, sessiz çalıştırma için “Arka planda çalıştır” seçin. Yalnızca kopyalamak komutu çalıştırmaz. Ön planda çalıştırma, Otomasyon izni isteyebilir.

### Hızlı İşlemler klavye sırası

Açılır pencere işlem sırasına göre `Command+1` ile `Command+9`, ardından `Command+0` atar. Yeni yapılandırmanın ek varsayılan tetikleyicisi ilk işlem için `Command+N`; `Command+Delete` pencereyi kapatır. Tetikleyici, fare yan tuşu ve sırayı Ayarlar'dan belirleyin. Yükseltmeler eski `Command+1`, özel kombinasyonlar ve temizlenmiş tetikleyiciler dahil açıkça kaydedilen her ayarı korur; yalnızca yeni yapılandırmalar veya eksik alan `Command+N` kullanır.

### Kayıt konumları

Ayarlar → Kayıt Konumu; indirme, ekran görüntüsü, görüntü araçları, kayıt, PDF, Hızlı İşlemler ve günlük özet için ayrı klasör seçer. Yeni ayarlar `~/Downloads` altındaki `picture` görüntüleri, `video` kayıtları, `pdf`, `quick` ve `daily` kullanır. Ses araçları dosya/klasör aktarım penceresi kullanır. Raf dosyaları özgünlere başvurur; saklanan görüntüler ve bağlam notu durumu `~/Library/Application Support/zisla` altında, kayıt projeleri kayıt klasöründe yönetilir. Hızlı Notlar metni Apple Notlar'dadır.

[Kullanıcı yardımı ve adım adım kılavuzlar](https://wzz6423.github.io/zisla/help.html?lang=tr#help) — Kullanıcı yardımı giriş noktalarını, adımları, izinleri ve kayıt konumlarını açıklar.

### Ekran görüntüsü kısayolları ve saklama

Bir görüntüyü sabitledikten sonra yeni bir ekran görüntüsü başlatın ve seçim alanını sabitlenmiş görüntünün penceresine hizalamak için imleci görüntünün üzerine getirin.

Metin tanıma sonuçları simgenin altında ve her iki tarafta boşluk bırakır, uzun satırları alt satıra geçirir. İletişim kutusunun yüksekliği sınırlıdır; uzun sonuçlar içinde dikey olarak kaydırılır. Kopyalama metnin tamamını korur. Sonuç simgesinin köşeleri yuvarlatılmıştır. Metin tanıma sonuçları ve ayarlardaki kaydırma kenarları giderek bulanıklaşır; başa veya sona kaydırıldığında ilk veya son satır net görünür. Dinamik Ada içindeki posta listeleri, not listeleri ve not düzenleyicileri de aynı yumuşak kaydırma kenarlarını kullanır. Bulanık metin, belirgin bir ayırıcı çizgi veya keskin bir kesilme olmadan arka plana doğru yumuşakça kaybolur. Not düzenleyicilerindeki geçiş alanı genişletildi; efekt, Dinamik Ada’nın her sayfasının üst kısmına ve her iki ayarlar paneline de uygulanır. Metin tanıma sonucu pencereleri, geçerli ekranın kullanılabilir alanının ortasında açılır. Ekran görüntülerini pencerelere hizalama, zisla ayarlar penceresini de kapsar.

Oklar varsayılan olarak “Sivrilen” stilini kullanır. Stil seçicisinde solda “Sivrilen”, sağda “Çizgi” bulunur.

Araç çubuğundaki **Sakla**, **Sabitle** ile **Kopyala** arasındadır. Açıklamalar ve tamamlanan kaydırmalı yakalamalar dahil son görüntüyü panoya kopyalamadan aktarım tepsisine koyar. PNG ve özgün uygulama/zaman dahil meta veriler yerel SQLite'ta tutulur, yeniden başlatmada kalır. **Saklanan ekran görüntüleri** sadece bu kartları gösterir.

“Saklanan ekran görüntüleri düzenlenebilir kalsın” seçeneği varsayılan olarak açıktır. Raftaki ekran görüntüsü kartında “Düzenlemeye devam et” seçeneğini seçin. “Düzenlemeleri uygula” aynı öğeyi günceller ve düzenleyiciyi açık bırakır. Bu seçenek açıkken özgün görüntü ve açıklamalar bu Mac’te kalır. Saklanan ekran görüntüsü silinince bu veriler de silinir. Kopyalama ve dışa aktarma, düzenlemeleri içeren PNG’yi kullanır. Seçeneği kapattığınızda yeni görüntüler yalnızca PNG olarak saklanır. Önceden saklanan özgün görüntüler korunur. Bir renk örneği alıp HEX kodunu kopyalamak için “Damlalık” aracını kullanın. Görüntü veya renk kopyalanınca Dinamik Ada üzerinde “Panoya kopyalandı” bildirimi görünür.

**Vurgulayıcı**, **Fırça** sonrasında yarı saydam işaret çizer; uç çizgiler ve daireler varsayılan korunur, menüde kapatılır. **Çıkar**, **Bulanıklaştır** sonrasındadır; macOS konu/arka plan çıkarma ve serbest seçim sunar. Birden çok döngü birleşik alanı korur; Tümünü Seç/Temizle vardır, seçilmeyen pikseller saydamlaşır, işlem geri alınır. Köşe yarıçapı varsayılan 0'dır. Seçim üstündeki tutamacı veya **Köşe yarıçapı** sürgüsünü kullanın; boyut etiketi `r` gösterir. PNG köşeleri saydamdır; 0'a dönmek özgün pikselleri geri getirir.

Ekran görüntüsü alanını seçerken işaretçiyi bir rengin üzerine getirip HEX değerini kopyalamak için `C` tuşuna basın; renk göstergesi bu kısayolu gösterir. Kopyalamadan sonra “Kopyalandı” kısa süreyle ipucunun yerine geçer, ardından ipucu geri gelir.

Ekran görüntüsü veya resim düzenleyicisinde Dikdörtgen ya da Fosforlu kalem aracını seçin. Akıllı bölge seçimi modunu açmak veya kapatmak için `Control+C` tuşlarına basın. Bu Mac üzerinde algılanan metin, bağlantı veya dikdörtgen alanı önizlemek için imleci üzerine getirin. Adaya tıklayın. Satır sonlarını izlemek için bir metin satırından diğerine sürükleyin. Metin aralığı seçilmediğinde elle dikdörtgen çizebilirsiniz. Dikdörtgen seçeneklerinde Köşe yarıçapı, renk ve çizgi kalınlığıyla aynı satırdadır. Köşeler varsayılan olarak diktir. PNG dışa aktarımında ve düzenlenebilir saklamada şekil korunur. Akıllı bölge seçimiyle metni seçtikten sonra aralığı ayarlamak için başlangıç ve bitişteki iki tutamacı sürükleyin; tutamaçlar metin sınırlarına oturur. Dikdörtgenler ve elipsler varsayılan olarak kırmızı kenarlıklı ve saydam dolguludur. Kenarlığı veya dolguyu seçip hazır renkleri, paleti veya damlalığı kullanın. Köşe yarıçapını seçili dikdörtgen üzerindeki tutamacı sürükleyerek de ayarlayabilirsiniz. Elipsleri döndürme tutamacıyla çevirebilirsiniz. Bir oku seçtiğinizde kalınlık kaydırıcısı geçerli çizgi kalınlığını gösterir ve değişiklikleri hemen uygular.

Ekran görüntüsü düzenleyici araç çubuğunda Bulanıklık’ı açın ve Akıllı gizleme’yi seçin. Tarama hemen başlar. Eşleşme bulunmazsa Akıllı gizleme seçili kalır ve ekran görüntüsü değişmez. Sonuçları sağdaki Kategoriler menüsünden filtreleyin. Her alanı ayrı ayrı taşıyabilir veya silebilirsiniz. E-posta, telefon numarası, IP adresi, web adresi, ödeme kartı veya erişim anahtarını seçin. Bulanıklaştırma veya Mozaik’i seçip yoğunluğu ayarlayın. Hızlı metin taraması bu Mac üzerinde yalnızca siz başlattığınızda çalışır. Metin tanıma içeriği atlayabilir; paylaşmadan önce her işareti kontrol edin. Kopyalama ve dışa aktarma işlenmiş görüntüyü kullanır. Saklanan ekran görüntülerini düzenlenebilir tutarsanız özgün görüntü ve açıklamalar bu Mac’te kalır. Mozaik, özgün pikselleri örneklemek yerine kapatılan alanı opak sentetik bloklarla değiştirir.

| Bağlam | İşlem | Varsayılan kısayol |
| --- | --- | --- |
| Genel | Ekran görüntüsü | `Control+1` |
| Genel | Kaydırmalı ekran görüntüsü | `Control+2` |
| Görüntü düzenleyicisi | Sabitle | `Control+1` |
| Görüntü düzenleyicisi | Sakla | `Control+2` |
| Görüntü düzenleyicisi | Dikdörtgen | `Control+3` |
| Görüntü düzenleyicisi | Elips | `Control+4` |
| Görüntü düzenleyicisi | Fırça | `Control+5` |
| Görüntü düzenleyicisi | Vurgulayıcı | `Control+6` |
| Görüntü düzenleyicisi | Ok | `Control+7` |
| Görüntü düzenleyicisi | Numara | `Control+8` |
| Görüntü düzenleyicisi | Metin | `Control+9` |
| Görüntü düzenleyicisi | Bulanıklaştır | `Control+0` |
| Görüntü düzenleyicisi | Çıkarma | `Control+A` |
| Görüntü düzenleyicisi | Kaydırmalı yakalama | `Control+B` |
| Görüntü düzenleyicisi | Akıllı bölge seçimi | `Control+C` |
| Görüntü düzenleyicisi | Kopyala | `Enter` |
| Görüntü düzenleyicisi | Kaydet | `Command+S` |
| Görüntü düzenleyicisi | Geri al | `Command+Z` |
| Görüntü düzenleyicisi | Yinele | `Command+Shift+Z` |

Ayarlar genel ve düzenleyici kısayollarını gösterir ve kaydeder. Kopyala, Kaydet, Geri Al ve Yinele görünür ancak yeniden kaydedilemez. Kullanıcı kısayolları korunur; Sabitle ayrı genel kısayol değil düzenleyici işlemidir, menü girişi sürer.

Düzenleyici varsayılanları araç sırasını izler: `Control+1`–`Control+9`, `Control+0`, `Control+A`, `Control+B` ve sonraki harfler. `Q`, `M`, `N`, `W` atlanır; yanlışlıkla Command uygulamayı kapatabilir, pencere küçültebilir/açabilir/kapatabilir. Kullanıcı kombinasyonları yine kabul edilir.

Yükseltmede değiştirilmemiş eski düzenler, önceki Sabitle/Sakla dahil, bir kez bu varsayılanlara geçer. Herhangi bir kısayol özelleştirildiyse düzen korunur; yeni işlemler çakışmada aynı güvenli sırada boş Control kombinasyonu seçer. İlk kombinasyonlar yeniden kaydedilebilir.


Aksesuar pilleri, uygulama kataloğu ve takvimler farklı zamanlarda 180 saniyede bir yenilenir. Bakım hatırlatmaları seçilen aralığı, varsayılan 45 dakikayı kullanır ve uyanma ile kilit olaylarına yanıt verir.

### Hareket ve dokunsal geri bildirim

Kopyalamak için pano geçmişindeki öğenin içeriğine çift tıklayın; satırda kısa süreli bir onay işareti görünür. Force Touch izleme dörtgeni de hafif dokunsal geri bildirim verebilir. Favori eklemek veya kaldırmak, son favori kaybolsa bile üstte kısa bir onay gösterir. Hızlı Notlar, Ayarlar kenar çubuğuyla aynı hareketli cam seçimini kullanır. Düz işlem düğmeleri basıldığında arka plan gösterip küçülür; sessize alınmamış mikser yüzdeleri daha belirgin metinle gösterilir. Pano filtreleri başlık çubuğunun ortasındadır. Liquid Glass modunda sürükleme, Ayarlar ile aynı renkli kırılmayı gösterir. Ada genişlerken sayfa doğrudan görünür ve modül değişikliklerinde kayma ile solma efektleri korunur. Pil panelinde yumuşak bir renk dalgası enerji akışının yönünü gösterir. Hareketi Azalt açıkken akış sabit kalır, değerler güncellenir ve düğmeler boyut değiştirmeden basılı arka planını korur. Konum alındıktan sonra yer adı sorgusu başarısız olursa hava durumu koordinatları korur; iptal etmek isteği durdurmaya devam eder. Daha fazla geçmiş yüklendiğinde kaydırma çubuğu boş bir sütun ayırmadan listenin üzerinde görünür. Sayfa değiştirildiğinde liste en üste döner. Silinen tek bir kayıt solarak kaybolur; Hareketi Azalt açıkken hemen kaldırılır.

## Hızlı başlangıç

Aksi belirtilmedikçe aşağıdaki SwiftPM ve `Scripts/` komutlarını `mac/` dizininden çalıştırın.

### Ortam

- Uygulamayı çalıştırmak için macOS 14 veya sonrası
- CI ile aynı ortamda derlemek ve test etmek için Apple çipli bir Mac’te Xcode 27.2 (Swift 6.4.2 ve macOS 27.2 SDK) ile Metal Toolchain kullanın.
- İsteğe bağlı: `yt-dlp` ve `ffmpeg`; Office'ten PDF ayrıca LibreOffice/OpenOffice gerektirir

`xcrun --find metal` derleyiciyi bulamazsa `xcodebuild -downloadComponent MetalToolchain` komutunu çalıştırın.

Homebrew ile:

```bash
brew install yt-dlp ffmpeg
brew install --cask libreoffice
```

### Kaynak koddan çalıştırma

```bash
swift run zisla
```

Uygulama menü çubuğu aksesuarı olarak açılır. Üst ortadaki 6 px alana işaretçiyi götürün veya menü simgesinden “Adayı Göster” seçin.

Hata ayıklama derlemesinde 5 saniyelik aralığı denemek için depo kökünde `ZISLA_DEBUG_PET_ROTATION_SECONDS=5 make run` komutunu çalıştırın. “Rastgele değişim” modunu açın ve en az iki hayvan seçin. Kayıtlı aralığa dönmek için `make update` komutunu değişkeni belirtmeden çalıştırın.

### Uygulama performansını kaydetme

macOS ve Python 3 ile depo kökünden çalıştırın. `make run` ile hata ayıklama sürümünü başlatın veya kurulu resmî sürümü açın. Eşleşen süreç yoksa betik `waiting` yazar ve sonraki başlatma ile yeniden başlatmaları izler.

```bash
python3 -B mac/Scripts/monitor-performance.py --variant debug --output ~/Desktop/zisla-debug.jsonl
python3 -B mac/Scripts/monitor-performance.py --variant release --interval 2 --samples 60 --output ~/Desktop/zisla-release.jsonl
```

İki sürümü de kaydetmek için `--variant` seçeneğini atlayın. Yalnızca sürüme göre seçim yeniden başlatmaları izler. `--pid 12345`, verileri okunabilen bir çalışan süreci ve alt süreçlerini kaydeder. Süreç sona ererse veya PID yeniden kullanılırsa kayıt durur. Varsayılan aralık bir saniyedir; `--samples` pencere sayısını sınırlar. `Ctrl+C` veya `SIGTERM` kaydı durdurur. Üst klasörler oluşturulur, mevcut dosyalar reddedilir ve yeni günlükler yalnızca sahibine açıktır (`0600`).

`total_fields` meta veri alanı, `totals` içindeki toplu ölçümleri listeler.

JSONL meta veriler ve hemen yazılan zaman damgalı süreç verileri ile toplamları içerir: CPU kullanımı (%100 = bir çekirdek), CPU süresi, döngüler, komutlar, aralık CPI değeri (komut başına döngü), yerleşik/fiziksel/kilitli/sanal/tepe bellek, disk okuma/yazma toplamları ve hızları, mantıksal yazmalar, TCP/UDP farkları ve hızları, iş parçacıkları/çalışan iş parçacıkları, öncelik, sayfa hataları/sayfa girişleri, bağlam değişimleri, Mach/Unix sistem çağrıları, IPC mesajları ve uyanmalar. `libproc` süreç ölçümlerini sağlar ve Mach CPU tikleri saniyeye dönüştürülür; `nettop` ayarlanan aralıktaki ağ farklarını sağlar.

Kullanılamayan sayaçlar, eksik ağ satırları ve tamamlanmamış toplamlar `null` olur; hatalar tutulur. CPI donanım ve macOS desteğine bağlıdır. Alt süreçler her aralıkta yeniden bulunur; ayrılmış/XPC hizmetleri ve örnekler arasında biten kısa süreçler tamamen ilişkilendirilmez. GPU, FPS ve watt cinsinden güç yoktur. Kayıt ek yük oluşturur. Günlüklerde çalıştırılabilir dosya yolları bulunur; komut argümanları ve ağ adresleri bulunmaz.

### `.app` derleme

```bash
Scripts/generate-icon.sh
Scripts/build-app.sh
open "dist/zisla.app"
```

Resmî `yt-dlp` yardımcı aracını paketlemek için:

```bash
Scripts/fetch-yt-dlp.sh
Scripts/build-app.sh
```

`fetch-yt-dlp.sh`, sabit sürümlü resmî bağımsız `yt-dlp_macos` dosyasını indirir, resmî `SHA2-256SUMS` ile doğrular ve `Tools/yt-dlp` altına kurmadan önce tarayıcı taklidini çevrimdışı denetler. Bu sürüm `curl_cffi` ve curl-impersonate içerir; Homebrew, kendi yt-dlp formülünün bağımlılığı olarak curl-impersonate kurar. Zisla, yönettiği Helper dosyasını değiştirmeden önce taklidi doğrular ve doğrulama başarısız olursa mevcut sürümü korur.

## Yapay zekâ araç entegrasyonu

### Otomatik algılama

zisla desteklenen araçların genel veya kararlı yerel oturum durumunu okur, yalnızca görev durumuna gereken olay ve meta verileri çıkarır. İstem ve yanıt içeriklerini okumaz.

| Ortam | Otomatik algılama |
| --- | --- |
| OpenAI / Anthropic | Codex CLI ve Desktop, Claude Code ve ana ortamları |
| GitHub / Google / xAI | GitHub Copilot CLI ve VS Code, Gemini CLI ve Desktop, Grok CLI |
| Bağımsız ve bölgesel araçlar | Pi, Kimi Code, Qwen Code, Qoder, ZCode Desktop ve CLI, TRAE, OpenCode, Harnext/Harness ve WorkBuddy |

Onay/yanıt bekleme sarı, araç/komut hatası kırmızı, normal çalışma yeşildir; eşzamanlı kaynaklar kırmızı-sarı-yeşil sıralanır. Qwen yan hizmeti PID yaşadığı sürece aktiftir; çıkıştan sonra eski rapor bırakmaz.

Sohbet uygulaması yapılandırılmış olay saklamıyorsa açık boş uygulamayla üreten model güvenilir ayırt edilemez. ChatGPT dahil bunlar aşağıdaki `zislactl` kancasını kullanmalıdır; zisla yerleşik süreçle sahte etkinlik göstermez.

### Yerel `zislactl` protokolü

`zislactl` görev durumu ve kullanım geçmişini SQLite'a yazar:

```text
~/Library/Application Support/zisla/ai-state.sqlite
```

Geçmiş yeniden başlatma, değiştiren güncelleme ve görev temizleme sonrasında korunur. Yalnızca veriler kullanıcı tarafından elle silinirse kaybolur.

Örnek:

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

Kanonik sağlayıcılar `claude`, `codex`, `gemini`, `grok`, `gpt`, `copilot`, `kimi`, `qwen`, `coder`, `zcode`, `trae`, `opencode`, `pi`, `harness`, `doubao` içerir; yaygın takma adlar otomatik normalleştirilir. Araç kancası, shell sarmalayıcı veya görev betiğinden çağırın.

Çalışma listesi ve daraltılmış durum kaynak için resmî araç logosunu kullanır.

Protokol için [CLI entegrasyon başvurusuna](Docs/cli-reference.md) bakın.

zislactl ile gönderilen durum kartları, isteğe bağlı bir hızlı eylemle birlikte doğrudan adanın Ana sayfa sekmesinde görünür.

İsteğe bağlı “Ada içinde AI onayı ve hızlı yanıt” (Ayarlar → AI) varsayılan olarak kapalıdır. Etkinleştirildiğinde bekleyen (`blocked`) AI görev satırları İzin ver, Reddet ve hızlı yanıt denetimlerini gösterir ve istemleri ya da yanıt gövdelerini okumadan `zislactl` hook için yapılandırılmış yanıtları yerel kuyruğa yazar.

## Tarayıcı indirme ilerlemesi

zisla İndirilenler'de genel macOS dosya ilerlemesini dinler; geçici uzantı, kaynak özniteliği ve çalışan tarayıcı bilgisini birleştirir. Geçmiş veritabanı okumaz veya ilerleme için ağ isteği yapmaz; tamamlanma işareti yaklaşık üç saniye kalır. Hızlı İşlemler aynı kaynaktan başarılı aktarım son konuma varınca Klasörü Aç sunar. Süre Hızlı İşlemler ayarını izler; en yeni kopya/aktarım bildirimi eskisini değiştirir.

Paylaşılan .part uzantısı, yazma erişimi olan dosya tanıtıcıları arka planda incelendikten sonra Firefox’a atanır. Süreçler incelenemiyorsa Firefox çalışıyor olmalıdır. Geçici dosya kaybolduğunda kart yaklaşık 0,5 saniye sonra gizlenir ve sonraki başarı onayı için tamamlanma bilgileri korunur.

## İndirici

Çalıştırılabilir dosyalar şu sırayla bulunur:

1. `zisla.app/Contents/Helpers/yt-dlp`
2. `/opt/homebrew/bin/yt-dlp`
3. `/usr/local/bin/yt-dlp`
4. `~/.local/bin/yt-dlp`

URL shell yerine ayrı argv olarak `Process`'e verilir. Çalışma ayarları ve eklentiler yok sayılır, `--exec` kapalıdır, tek öğe sınırı uygulanır ve son dosyanın izinli klasörde kaldığı doğrulanır.

`ffmpeg` olmadan:

- Video AVC/MP4 ve M4A kanallarını tercih eder, AVFoundation ile MP4 paketler; tek dosyalı biçim değişmez.
- Ses M4A'yı tercih eder, aksi halde özgün biçimi korur.
- yt-dlp HTTP 412 alırsa, biçim bulamazsa veya yoksa Bilibili salt okunur API ile DASH alır, başka araç kurmadan aynı yerel paketlemeyi kullanır.

## Notlar

Markdown notlarında tek kaynak Apple Notlar'dır. Mevcut notları oluşturabilir, görüntüleyebilir, düzenleyebilir ve silebilirsiniz; yalnızca yenilerini eklemekle sınırlı değildir.

- **Liste:** Girişte JXA (`osascript -l JavaScript`) silinmemiş notların başlık ve değişiklik tarihlerini okur, en yeniye göre sıralar. Geri dönüş listeyi yeniler; Son Silinenler gizlidir. Düzenlemek için seçin, yenileyin, oluşturun veya bağlam menüsünden silin.
- **Görüntüle ve düzenle:** AppleScript seçilen notun `plaintext` Markdown kaynağını okur. Yerel `TextEditor`, her tuşta çağrı yapmamak için yaklaşık 0,8 saniye boşta kaldıktan sonra yazar. Yeni notlar Apple Notlar'da oluşturulur ve seçilir.
- **Önizleme:** Yerleşik ayrıştırıcı başlık, sırasız/sıralı/görev listesi, alıntı, kod bloğu, çizgi, kalın, italik, satır içi kod, üstü çizili ve bağlantıları `AttributedString` olarak işler.
- **Saklama:** Kaynak notun `body` alanında HTML kaçışı ve boş satırlarla normal metindir. `plaintext` kaynağı geri getirir; Apple Notlar Markdown değil düz metin gösterir.
- **İzinler:** İlk okuma/yazma Apple Notlar otomasyonunu ister; ret liste veya düzenleyicide hata bildirir.

İkinci yerel kopya tutulmaz; depolama Apple Notlar'dır.

## İzinler ve gizlilik

- **Takvim:** Takvim/Anımsatıcı ilk girişte ayrı izin ister, ekleme/silme/tamamlama sonrası yenilenir.
- **Konum:** Hava bir kez konum ister, sürekli izlemez; diğer yerler Ayarlar'da aranır, kaydedilir, silinir.
- **Dosya ve indirmeler:** Seçilen klasörler güvenlik kapsamlı yer imi kullanır; aktarım özgünleri kopyalamaz.
- **Pano:** Yeni kurulumlarda geçmiş ve Hızlı Eylemler (yerel bağlantı algılamasını yönetir) ayrı anahtarlarla açıktır. Her `changeCount` en fazla bir yerel bağlantı tanır; sorgu parametresi kaydedilmez ve temizleme/tür bildirme/yazma API'si çağrılmaz, evrensel pano değiştirilmez.
- **Hızlı İşlemler:** Açıkken her `changeCount` yerel çalışır, biten indirme/AirDrop da işlenir. Değiştirici ve fare yan tuşu Giriş İzleme gerektirebilir; hızlı kopya sentetik ⌘C gönderir, Erişilebilirlik ister. Tanıma ağı kullanmaz; açma, arama, çeviri, kaydetme açık eylem gerektirir. Engel listesi/türler kopya bildirimlerini; anahtar tamamlanmış aktarımı da denetler.
- **Yapay zekâ durumu:** Yalnızca gereken yapılandırılmış olay ve yerel meta veriler okunur.
- **Ses:** Mikrofon/tanıma açık kullanıcı eyleminden sonra açılır. Kayıt, ham ve düzenlenmiş metin yereldir; düzenlenmiş metin yalnızca seçili model/sağlayıcı/CLI profiline gider, uzak kimlik bilgileri özel veritabanındadır.
- **Bluetooth ve aygıtlar:** Aksesuar ve güvenilen Apple mobil aygıtlarının pili yalnızca Sistem altındaki Pil görünümü açıkken okunur.
- **Kamera ve Giriş İzleme:** Ayna ve stüdyo önizleme/kayıt kamerayı ister. LipSense için kamera erişimini Ayarlar → İzinler bölümünden yönetin. Klavye sesi, istatistik, temizlik ve değiştirici/yan tuş tetikleyicileri Giriş İzleme kullanır; yerel istatistik ve ayrı anahtarlar vardır.
- **Ekran ve sistem sesi:** Görüntü, kayıt ve önizleme Ekran Kaydı izniyle içerik okur. Seçilen kaynaklar yerel kaydedilir; mikrofon/kamera ancak açık kaynaklara istenir. Karıştırıcı macOS 14.4+, Sistem Sesi Kaydı ve yerel Core Audio taps kullanır.
- **Tarayıcı indirmeleri:** Genel dosya ilerlemesi, geçici indirme dosyaları ve yazma erişimi olan dosya tanıtıcılarına sahip yerel süreç bilgileri incelenir. Sorgular arka planda macOS libproc API’lerini kullanır. Tarayıcı geçmişi ve sayfa içeriği okunmaz.
- **Medya:** MediaRemote meta verisi ve Core Audio çıkışı oynatmayı doğrular. Özel framework olduğundan mevcut yapı doğrudan Mac App Store gönderimine uygun değildir; eksik metaveri aktif ses uygulamasına döner. Şarkı sözü ve tüm sanatçı bilgileri için parça adı ve sanatçı gerektiğinde LRCLIB, NetEase Cloud Music, Kuwo Music, Kugou Music ve QQ Music hizmetlerine gönderilir.
- **Ağ:** Tahminler bölgeye göre China Weather, Open-Meteo ve MET Norway kaynaklarını sorgular ve eksik veriler için diğer kaynaklara başvurur. Resmî uyarılar China Weather veya WeatherKit üzerinden ayrı olarak alınır. Kanal `ipinfo.io/country` ile çıkış ülkesini bir kez çözer: `CN` Gitee→GitHub, diğerleri GitHub→Gitee, yoksa Gitee ilk. Bilibili salt okunur video bilgisi, URL ve CDN kullanır; bağlantı tanıma bağlanmaz. Kota denetimi sağlayıcılara; isteğe bağlı çeviri, kayıt düzenleme ve transkript temizliği seçili model/CLI'ya gider. Tanıma sistem/dile göre Apple hizmeti kullanabilir. Bağımlılık/CLI kurma-güncelleme, genel IP ve açık ağ eylemleri de istek yapar.
- **Otomasyon:** Notlar AppleScript/JXA ile Apple Notlar'ı listeler, okur, düzenler, oluşturur, siler. Otomasyon izni ister, ağ kullanmaz, veri Apple Notlar'da kalır.

## Testler

```bash
swift test
```

## Belgeler

- [Mimari ve performans tasarımı](Docs/architecture.md)
- [CLI entegrasyon başvurusu](Docs/cli-reference.md)
- [İmzalama ve sürüm tasarımı](Docs/releasing.md)
- [Depoya dahil edilen bağımlılıklar (İngilizce)](../../../../mac/Vendor/README.md)
- [Üçüncü taraf bildirimleri (İngilizce)](../../../../mac/Resources/ThirdPartyLicenses/README.md)

## Sistem sınırları

- macOS genel Dynamic Island API sunmaz; çentik `safeAreaInsets` ve üst yardımcı alandan anlaşılır, çentiksiz ekranlar aynı özel kaplamayı kullanır.
- DRM video, oturum açma, kilit ekranı ve bazı özel tam ekran uygulamalar medya verisi veya kaplama izni vermeyebilir.
- Sistem medyasına entegre olmayanlar ses kaynağı sunabilir, başlık/kapak/ilerleme garanti etmez; duraklayan, duran ve sessiz video gizlenir.
- Yüzde için tarayıcı genel ilerleme veya İndirilenler'de tanınan geçici dosya sunmalıdır.
- Pil sağlığı, sıcaklık, anlık güç ve aksesuar bilgisi donanım, bağlantı ve macOS'a bağlıdır; eksik alanlar kullanılamaz görünür.
- Office PDF dönüşümü LibreOffice/OpenOffice ister; diğer PDF işlemleri yereldir.
- Paketler noter onaylı değildir; ilk açılış **Yine de Aç** gerektirebilir. Kararlı sürümler izinleri korumak için aynı kendinden imzalı sertifikayı kullanır; Sparkle açmadan, değiştirmeden, başlatmadan önce EdDSA açık anahtarıyla ayrıca doğrular.

## Lisans

[PolyForm Noncommercial License 1.0.0](../../../../LICENSE.md). Ticari olmayan kullanım serbest; satış veya ticari kullanım yasaktır.
