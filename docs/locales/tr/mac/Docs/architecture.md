# Mimari ve performans tasarımı

**Türkçe** | [Belge dilleri](../../../README.md)

## Üst kenardan tetikleme

Gizli durumda saydam pencere bulunmaz. `PointerEdgeMonitor`, fare hareketleri ve sürükleme olayları için genel ve yerel `NSEvent` izleyicileri kurar. `ScreenLayoutEngine`, işaretçinin her ekranın üst ortasındaki 6 px alana girip girmediğini yalnızca geometriyle belirler.

Her ekran, `NSScreenNumber` ile `CGDirectDisplayID` eşleştirilerek kararlı bir kimlik alır. Düzen `screen.frame.maxY` noktasına bağlıdır; böylece negatif koordinatlar, dikey dizilmiş ekranlar ve çentiksiz harici ekranlar desteklenir.

Birden çok ekran bağlıyken Ayarlar → Genel → Ekran Modları bölümünde her ekran için Dynamic Island modu (kamera veya özel konum), çentik modu ya da gizleme seçilebilir. Tek ekranda bu ayar gizlenir ve genel görünüm kullanılır; yeniden bağlanınca her ekranın kayıtlı yapılandırması geri yüklenir. Genişletme, hızlı işlemler, kayıt ve geçici mesajlar yalnızca kendi ekranlarındaki adanın yerini alır. Etkinlik bildirimlerinin görüneceği ekranları ayrıca seçebilirsiniz. Adanın göründüğü her ekran için daraltılmış durumun malzemesini ayrı seçin: siyah, buzlu cam veya Liquid Glass. Ayrı malzeme seçilmeyen ekranlar genel malzemeyi kullanır.

Ayarlar → Bildirimler ve Sağlık bölümünde “Boştayken adayı göster” seçeneğini açın. Etkinlik olmadığında çentik modunda veya kamera konumunda daraltılmış durum için seçilen malzemeyle bir ada görünür. Boştaki adayı gizlemek için seçeneği kapatın. Özel konumdaki adalar görünür kalır. Ekranlar farklı modlar kullanıyorsa ayar, hangi ekranlarda geçerli olduğunu gösterir.

“Daraltılmış durumda yüzen adalar” varsayılan olarak kapalıdır. Çentik veya kamera konumunda geçici bildirimler, kotalar ve indirme ilerlemesi yan kapsüllerde gösterilir. Her yanda en fazla bir kapsül bulunur. Mikrofonu sessize alma, geçici hatırlatıcıların önceliğini izleyen geçici bir bildirimdir ve mevcut geri bildirim süresi sonunda otomatik olarak geri çekilir. Sessize alınmış cihaz için kalıcı bir simge gösterilmez. Tüm kapsüller sessize alma kapsülüyle aynı yüksekliktedir. Uzun süren AI görevleri ve medya ana adada kalır. Her iki kota stilinde de sağlayıcının kendi simgesi halkanın ortasında yer alır. Kompakt stil yalnız halkayı ve simgeyi gösterir; ayrıntılı stil değerleri de gösterir. Ayrıntılı kapsülün genişliği içeriğine göre ayarlanır. Evcil hayvan bulunduğu tarafta dışa kayar. iPhone tarzı animasyonda kapsül ana adadan uzaklaşır. Aradaki köprü uzar, ana ada tarafında kalın kalıp kapsüle doğru incelir ve iki yanda ayna simetrisi oluşturur; ardından daralıp kopar. Kapsül durduğunda tamamen ayrıdır. Kaybolurken hareket tersine döner ve kapsül ana adayla yeniden birleşir. Kapsüller ekran görüntülerinde görünür kalır. Tüm yüzen adalar ve geçici köprüler, ekran başına seçim dahil, seçili daraltılmış ada malzemesini — siyah, buzlu cam veya Liquid Glass — kullanır.

Hata ayıklama derlemelerinde `ZISLA_DEBUG_COLLAPSED_BUBBLES=1 make run` yapay AI, kota ve indirme etkinliği ekler. Ayrıntılı kota değerleri için `ZISLA_DEBUG_COLLAPSED_BUBBLES=detailed make update` kullanın. `make run` ve `make update` bu ortam değişkenini yalnızca hata ayıklama derlemelerine iletir. Giriş ve çıkış yolunu aşamalar arasında duraklayarak tekrarlamak için `ZISLA_DEBUG_COLLAPSED_BUBBLES_LOOP=1 make update` komutunu kullanın. Kota değerlerini göstermek için `ZISLA_DEBUG_COLLAPSED_BUBBLES=detailed` ile birlikte çalıştırabilirsiniz. Bu animasyon macOS Hareketi Azalt ayarını değiştirmez.

Çentik modunda veya kamera konumunda bir indirmeyi simüle etmek için `ZISLA_DEBUG_DOWNLOAD_PROGRESS=1 make update` komutunu çalıştırın. İlerleme çizgisi soldan başlayıp saat yönünde 4 saniyede bir tur atar. Çizgi 1 saniye boyunca tam dolu kalır, ardından döngü tekrarlanır. Önizlemeyi kapatmak için `make update` komutunu çalıştırın.

Hata ayıklama derlemelerinde boşta iken Glider yürütme imlecini ana ekranın ortasında tutmak için `ZISLA_DEBUG_GLIDE_CURSOR=1 make update` komutunu çalıştırın (görevler sırasında normal imleç takibi devreye girer). Önizlemeyi kapatmak için `make update` komutunu çalıştırın.

## Pencere

Yeni bir kulaklık bağlantısı bekleyen önceki bağlantı bildirimini değiştirir. Aynı bildirim iki yan kapsülü birden kullanmaz.

Ana ada tek bir `.borderless + .nonactivatingPanel` kullanır:

- `.statusBar` düzeyindedir ve sistem kilit ekranını ya da sistem menüsünü örtmez.
- `.canJoinAllSpaces + .fullScreenAuxiliary`, Spaces ve normal tam ekran uygulamalarını destekler.
- İşaretçiyle genişleme hiçbir zaman `NSApp.activate` çağırmaz; geçerli uygulamanın odağını almaz.
- Gizli durumda `orderOut` kullanılır; menü çubuğu alanını saydam bir pencere işgal etmez.

Sol ve sağ bildirim panelleri gerektiğinde oluşturulur ve kuyrukları boşalır boşalmaz gizlenir.

Kartlar, uygulamayı etkinleştirmeyen paneller kullanır. Varsayılan olarak masaüstü simgelerinin üstünde, normal pencerelerin altında görünür. Zisla, kayıtları uygulama destek klasöründeki desktop-pins dizininde tutar. Raf, not ve takvim kartları özgün öğeye başvurur. Pano kartları yerel kopyayı saklar.

Komut Paleti, uygulamayı etkinleştirmeyen ayrı bir panel kullanır. Kullanıcı paneli açtığında klavye odağını alır. Entegrasyon açıkken seçilen UUID, `/usr/bin/shortcuts` komutuna ayrı bir argüman olarak aktarılır. Zisla paleti ekran görüntülerine alır ve alan seçimini göstermeden önce açık paneli kapatır.

## Yerel Ağ Aktarımı

Raf, kullanıcı paylaşımı başlatınca HTTP dinleyicisini açar. Dinleyici Wi-Fi veya Ethernet IPv4 adresine bağlanır ve alıcının alt ağını kontrol eder. Rastgele URL, seçili öğelerin süre dolana kadar birden çok kez indirilmesini sağlar. Her indirme kendi bağlantısını kapatır. Süre dolduğunda, paylaşım iptal edildiğinde, dinleyici veya dosya okuma hatasında ya da uygulamadan çıkıldığında dinleyici ve dosya tanıtıcısı serbest bırakılır. Geçici ZIP dosyalarının dizin girdileri açıldıktan sonra kaldırılır.

## Durum ve eşzamanlılık

Aynı Qoder satırında “Uluslararası” ve “Çin” seçeneklerini ayrı ayrı işaretleyebilirsiniz. Her web sitesinin kimlik bilgileri için başlık, giriş alanı ve düğmeler tek satırda kalır. Kaydırırken genişletilen satırlar üst kenarda biraz küçülür ve alt kenarda biraz büyür. “Hareketi Azalt” bu efekti kapatır.

- AppKit, SwiftUI durumu ve pencere denetimi `MainActor` üzerinde kalır.
- Temizlik, silmeye karşı korunan öğeleri, soket gibi iletişim dosyalarını ve başka hesapların erişilemeyen dizinlerini dışlar. Tam Disk Erişimi bu kısıtlamaları kaldırmaz. Korunan dizinler özyinelemeli olarak boşaltılmaz; gerçek erişim hataları görünür kalır.
- Çıkışta yazma istatistikleri ve Günlük Özet etkinlikleri kaydedilir; uygulama mikserinin takılan donanım durdurması beklenmez. zisla açıkken miksajı kapatmak, işlem dönmeden önce oynatmayı geri yüklemeye devam eder.
- Arka plan izleme, kapak sensörünü ve animasyon katmanını yalnızca kapak animasyonu açıkken oluşturur; kapatmak veya oturumu askıya almak sorgulamayı durdurur. Medya algılama ve uygulama miksajı tek oynatma izleyicisini paylaşır. Etkin olmayan ses süreçleri mikrofon PID sorgularını atlar.
- Temizlik, yokluğu doğrulanan öğeleri taşınan öğe sayısına veya boşaltılan baytlara eklemeden kaydeder. Kesintiye uğrayan Çöp Kutusu taşıması, özgün dosya kimliği ve temizleme uygunluğu yeniden denetlendikten sonra bir kez yinelenir. İzin hataları hata olarak kalır.
- Debug LaunchAgent `make run` veya `make update` ile başlar, anormal çıkışlardan sonra yeniden başlar ve başarılı çıkıştan sonra durur. `make stop` yönetilen çalışma kaynaklarını kaldırmaya devam eder.
- `CodexSessionActivityDetector`, her ortak üst süreci tarama başına bir kez sorgular. Sonuçlar sonraki taramaya taşınmaz; böylece süreç değişiklikleri yeniden kontrol edilir.
- Dosya erişimi başarısız olunca temizlik mevcut Tam Disk Erişimi durumunu kontrol eder. Yardımcı yalnızca erişim reddedilmişse veya henüz istenmemişse açılır; verilmiş izinler ve bilinmeyen durumlar yeni istek olmadan dosya hatasını korur.
- `AIStateMonitor`, başarısız olanlar da dahil her etkinlik algılayıcısı çalışmasından sonra geçici Foundation nesnelerini serbest bırakır. Algılama sonuçları ve izlenen yollar serbest bırakma sonrasında kullanılabilir kalır.
- İndirmeler, hava durumu ve GitHub istekleri actors kullanır.
- `VideoDownloadFaviconStore`, normalleştirilmiş her ana makine için devam eden isteği paylaşır. Bir bekleyenin iptali ortak isteği iptal etmez; tamamlanınca istek kaydı silinir. Önbellek ve yedek seçenek sırası korunur.
- `FocusModeStatusStore.Reader`, dosya kimliği, boyutu, içerik değişiklik zamanı ve durum değişiklik zamanı aynı kaldıkça ayrıştırılmış JSON’u yeniden kullanır. Her yoklama, süre dolumunu yine güncel zamana göre değerlendirir. Sorgulama sırasında kullanılabilirlik yalnızca değiştiğinde yayımlanır; durumu değiştirmeyen sorgular uygulama görünümlerinin yenilenmesini tetiklemez.
- Kancaların yazdığı yapay zekâ durumu, dizinin dosya sistemi olayları üzerinden izlenir. Her yapay zekâ oturum kaynağı, en son yerel oturum veya etkinlik dosyasının değişiklik zamanını ve boyutunu karşılaştırır. Hiçbir şey değişmediyse ayrıştırma önbelleğini yeniden kullanır.
- Otomatik algılama yalnızca görev durumunu belirlemek için gereken yapılandırılmış olayları, sabit durum işaretlerini ve etkinlik meta verilerini okur. İstem veya yanıt içeriklerini okumaz; bir sağlayıcının ayrıştırma hatası diğer sağlayıcıları engellemez.
- Zed ve Delta birlikte izlenirken ortak bütçe her yenilemede yalnızca bir kez sorgulanır. Antigravity Gemini ve Claude/GPT kotaları ayrı yenilenme pencerelerini ve uyarılarını korur. Gemini App normal sohbet kotası seçilen Google hesabının kayıtlı web Cookie bilgisiyle sorgulanır; Gemini CLI yerel OAuth kaynağını korur. Eksik kotalar tahmin edilmez. “Düşük kota uyarıları” geçicidir ve otomatik olarak kapanır. Kotayı görünür tutmak için Ayarlar → AI bölümünde “Kalıcı kota bilgisi” seçeneğini açın. Bu seçenek, özel konumdaki adalarda ve “Daraltılmış durumda yüzen adalar” açıkken Çentik modu veya Kamera konumu için kullanılabilir. Kalıcı gösterim, yapay zekâ görevleri bittiğinde de açık kalır. Kimlik bilgileri olmasa da kota anahtarları değiştirilebilir. Sağlayıcı durumu oturum açma veya faturalandırma için bağlı hesap gerekip gerekmediğini açıklar. İzlemeyi açmadan önce uygulamayı veya CLI’ı yükleyin. İlgili kota anahtarını açmadan önce web sitesi Cookie bilgilerini kaydedin. Antigravity Gemini ile Claude/GPT izleme ve gösterimi ayrı kalır. Gemini App için izlemek istediğiniz herhangi bir Google hesabının gemini.google.com/usage Cookie bilgisini kaydedin; Gemini CLI bağımsızdır. Delta ve Zed, barındırılan modeller için aynı bütçeyi kullanır. “Zed / Delta” bölümünde, Delta’da kullandığınız hesabın dashboard.zed.dev sitesindeki Cookie bilgisini kaydedin. Yeni Cookie öncekinin yerini alır ve hem Zed hem de Delta için izlenecek hesabı belirler. Kota izleme kapalıyken de Ayarlar algılanan oturum durumunu gösterir. GPT ve Codex, Ayarlar → Ağ bölümündeki proxy etkinse onu kullanır. Cursor, Grok Build olarak görünür ve mevcut ayarları korunur. Antigravity CLI (agy) ve Gemini CLI uygulamalarını ayrı ayrı yükleyip güncelleyebilirsiniz. agy kotasını Antigravity altında kontrol edin. Copilot CLI ve Qoder yerel oturumları kullanabilir. Seçilen hesap veya bölge için erişim izni vermek üzere anahtar simgesine tıklayın. Otomatik güç modu geçişini Ayarlar → Sistem durumu ve temizleme → Güç modu bölümünden yapılandırın.
- Daraltma gecikmeleri iptal edilebilir `Task` nesneleri ve nesil belirteci kullanır; eski bir görev yeniden açılmış adayı gizleyemez.
- Gizli durumda `TimelineView`, 60 Hz sayaç veya sürekli animasyon gönderimi bulunmaz.
- Hızlı Eylemler kayıtlı içerik eşleştirmesi (`ClipboardAssistantSavedContentMatcher`) yalnızca daha özgül bir algılayıcı eşleşmediğinde gecikmeli çalışır; Hızlı Notlar ile SQLite tabanlı pano geçmişini seçilen öncelik sırasıyla tarar ve birebir kendi eşleşmelerini dışlar; arka planda Apple Notlar’a sessiz erişimden önce mevcut Otomasyon iznini denetleyerek izin istemini veya uygulamanın açılmasını önler ve sonuç kopyalanırken pano `changeCount` değeriyle döngüsel tetiklemeyi engeller.

## Medya algılama

MediaRemote başlık, kapak, ilerleme ve oynatma denetimlerini sağlar. Core Audio 14.4+ süreç nesnesi özellikleri, uygulamanın etkin bir çıkış akışı olduğunu doğrular ve meta veri yoksa alternatif kaynak uygulamayı belirler. Süreç listeleri ve çıkış durumu, özellik dinleyicileri ile sınırlandırılmış periyodik doğrulamayı birlikte kullanır. Ses içeriği hiçbir zaman yakalanmaz; Ekran Kaydı veya Erişilebilirlik izni istenmez. Duraklatılmış, durdurulmuş ve sessize alınmış kaynaklar medya alanında tutulmaz. Süreç listesi ve çıkış için Core Audio dinleyicileri ana iş parçacığı dışında sırayla kaydedilip kaldırılır ve eski oturumların sonuçları atılır.

## Kayıt ve uygulama karıştırma

Ekran kaydı ve uygulama ses düzeyi karıştırıcısı, meta veri algılamadan ayrıdır. Kayıt, Ekran Kaydı ve açık mikrofon/kamera kaynaklarının izinlerini ister, seçilen medyayı yerel olarak saklar ve projeleri seçilen kayıt klasöründe yönetir. Uygulama karıştırıcısı macOS 14.4+ üzerinde Core Audio taps kullanır ve Sistem Sesi Kaydı izni gerektirir.

Kayıt teleprompteri metnini yerel olarak ayrı tutar. ScreenCaptureKit filtresi panelin pencere kimliğini yalnızca o kayıt için açıkça izin verildiğinde ekler. Pencere kaydı yalnızca seçili pencereyi içerir.

Tek ve çok izli GIF dışa aktarımları, kareleri okumak ve birleştirmek için `RecordingExportFrameProviding` kullanır. `RecordingExportGIFWriter` kare döngüsünü, ilerlemeyi ve sonlandırmayı ortaklaştırır; çıktı ve kayıt kuralları değişmez. GIF sıkıştırması, 12 bit ile sınırlı kodlar için sabit 32 KiB arama tablosu kullanır; mevcut palet, zamanlama ve iptal kontrollerini korur.

Ses videodan önce bitse de MP4 dışa aktarımı tamamlanır; düzenlenen sürenin tamamı ve sessiz aralıklar korunur.

Ses ve parlaklık göstergesini değiştirmek için Giriş İzleme ve Erişilebilirlik gerekir. Klavye göstergeleri Giriş İzleme, uygulama karıştırıcısı ise Sistem Sesi Kaydı iznini kullanır. İzin durumunu görmek ve Sistem Ayarları’nı açmak için Ayarlar → İzinler yolunu kullanın. Kamera ve mikrofon kullanım uyarıları daraltılmış adada görünür. Uyarılar yalnızca aygıtın kullanım durumunu okur. Üzeri çizili kırmızı mikrofon, varsayılan girişin susturulduğunu doğrular. Karıştırıcı açıkken ve mikrofon susturma denetimi etkinken, önceden verilmiş mikrofon izni konuşma sesine göre dolan ve ulaşılmayan çizgileri gri kalan yatay bir seviye göstergesini gösterir. Sayfa kapatıldığında, denetim kapatıldığında, mikrofon susturulduğunda, ekran kilitlendiğinde veya izin kaldırıldığında yakalama durur. Ses kaydedilmez. Gösterge, dar çizgilerle satırın kullanılabilir genişliğini doldurur. Mikrofonu susturmak veya yeniden açmak için mikrofon simgesini kullanın. Mikrofon kullanım uyarısı solda beyaz bir simge, sağda yalnızca “Kullanımda” gösterir; kapatma düğmesi yoktur. Kullanım durumundaki kısa kesintiler uyarıyı yinelemez. Ada genişletildiğinde mikrofonu susturma veya yeniden açma onayı adanın içinde görünür. Mikrofon göstergesi giriş durumunu gösterir: susturulduğunda kapalı, sesi yeniden açıldığında açık.

Mikrofon susturulmuşken başka bir uygulama onu kullanırsa ada, susturulmuş durumunu kısa süre gösterir.

## Malzemeler

Ayarlar → Genel → Dynamic Island Stili bölümündeki “Dynamic Island Görünümü”, “Gerçekçi” veya “Düz” (varsayılan) seçeneklerini sunar; Gerçekçi, sürükleme veya kaydırmayla ayarlanan ölçekli metal tamburlu ve sabit göstergeli mekanik zamanlayıcının yanı sıra sade düğme biçimlerini koruyarak ince cam gölgeleme, üzerine gelindiğinde veya etkinken yumuşak ışık vurgusu ve basıldığında çökme efekti sunar; parlamalar ölçülü tutulur. Zamanlayıcı çalışırken veya duraklatılmışken tamburla süre değiştirilemez. “Ekranı Temizle” tıklama noktasından tüm ekrana siyah yayar (Hareketi Azalt açıkken anında); gerçekçi “Uyanık Tut” solda güneş ve metni, sağda yumuşak altın ışık akışını korur, yalnızca etkinken hafifçe akmayı sürdürür ve Hareketi Azalt açıkken sabit kalır. Skeuomorfik Araç Kutusu’nda ekran temizleme, klavye temizleme, dosya temizleme ve Çöp Sepeti simgeleri boşta saf beyaz görünür. Ekran, klavye ve Çöp Sepeti simgelerinin iç kısmı; üzerine gelinene, etkinleştirilene veya animasyon başlayana kadar saydam kalır.

macOS 26 tek katmanlı SwiftUI `glassEffect`; macOS 14/15 tek katmanlı `NSVisualEffectView` kullanır. Saydamlığı Azalt, opak arka plana geçer. Ada birden fazla bulanıklık veya malzeme katmanını üst üste koymaz.

Genişletilmiş ada ve paylaşılan cam yüzeyler (Komut Paleti ve Hızlı Eylemler gibi), hem Liquid Glass hem de Buzlu Cam modlarında Ayarlar → Genel → Görünüm ayarını izler: Açık mod alt kısımda daha aydınlık kırık beyaz yarı saydam tona, Koyu mod ise dumanlı gri tona geçer (Saydamlığı Azalt açıkken eşdeğer opak geçişler korunur).

Kopyalamak için pano geçmişindeki öğenin içeriğine çift tıklayın; satırda kısa süreli bir onay işareti görünür. Force Touch izleme dörtgeni de hafif dokunsal geri bildirim verebilir. Favori eklemek veya kaldırmak, son favori kaybolsa bile üstte kısa bir onay gösterir. Hızlı Notlar, Ayarlar kenar çubuğuyla aynı hareketli cam seçimini kullanır. Düz işlem düğmeleri basıldığında arka plan gösterip küçülür; sessize alınmamış mikser yüzdeleri daha belirgin metinle gösterilir. Pano filtreleri başlık çubuğunun ortasındadır. Liquid Glass modunda sürükleme, Ayarlar ile aynı renkli kırılmayı gösterir. Ada genişlerken sayfa doğrudan görünür ve modül değişikliklerinde kayma ile solma efektleri korunur. Pil panelinde yumuşak bir renk dalgası enerji akışının yönünü gösterir. Hareketi Azalt açıkken akış sabit kalır, değerler güncellenir ve düğmeler boyut değiştirmeden basılı arka planını korur. Konum alındıktan sonra yer adı sorgusu başarısız olursa hava durumu koordinatları korur; iptal etmek isteği durdurmaya devam eder. Daha fazla geçmiş yüklendiğinde kaydırma çubuğu boş bir sütun ayırmadan listenin üzerinde görünür. Sayfa değiştirildiğinde liste en üste döner. Silinen tek bir kayıt solarak kaybolur; Hareketi Azalt açıkken hemen kaldırılır.

## İndirme güvenlik sınırı

Swift, `yt-dlp` aracını `Process.executableURL` ve argüman dizisiyle başlatır. URL her zaman `--` sonrasında ayrı bir argv değeridir. Çalışma yapılandırması, eklentiler ve exec kapalıdır; çıktı kanalları eşzamanlı boşaltılır ve ilerleme bir JSON işaretçisi üzerinden ayrıştırılır.

Bir görev yalnızca çıkış kodu 0 ise, çıktı yolu mevcutsa ve çözümlenen yol yetkilendirilmiş dizin içinde kalıyorsa başarılıdır. Her görev yalnızca UUID ile adlandırılmış kendi geçici dizinini temizler.

## Güncelleme denetimleri ve indirmeler

Seçilen güncelleme kanalı, her uygulama çalışmasında genel ağ çıkışının ülke kodunu bir kez çözümler. Ardından Sparkle, kurulu yapı için imzalı appcast'i alır, belirtilen ZIP'i HTTPS üzerinden indirir, çıkarmadan önce arşiv ve akışın EdDSA imzalarını doğrular, uygulamayı değiştirir ve yeniden başlatır. `CN`, Gitee ile başlar: Release için `update-release`, Preview için `preview`. Sonra eşleşen GitHub akışını bir kez dener. Diğer ülke kodları GitHub ile başlar ve Gitee'yi bir kez dener. Ülke sorgusu kullanılamıyorsa Gitee önceliği korunur; her akış kendi sunucusundaki imzalı ZIP'e işaret eder. Bir sürüm, ortak `appcast.xml` yanında her mimari için ayrı appcast yayımlar. Tek mimarili kurulum kendi dilimine uygun akışı ister; çeviri altında çalışan x86_64 dilimi `arm64` ister. Böylece evrensel yapıyla değiştirilmez. Evrensel kurulum kendi çalıştırılabilir dosyasındaki dilimleri sayar ve `appcast.xml` kullanmayı sürdürür; bu akış, mimariye özgü güncellemelerden önce yayımlanan uygulamalara da hizmet verir. Ayarı değiştirmek otomatik ve elle denetimleri etkiler, Sparkle'ın sonraki güncelleme döngüsünü sıfırlar. Gömülü açık anahtar hesap bilgisi içermez; özel imzalama anahtarı sürüm sorumlusunun macOS Anahtar Zinciri'nde veya ayrıca korunan özel anahtar dosyasında kalır.
