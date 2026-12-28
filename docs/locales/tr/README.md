# zisla

**Türkçe** | [Belge dilleri](../README.md)

**zisla, ihtiyaç duyduğunuzda görünen ve ardından geri çekilen, macOS için yerel bir çalışma alanıdır.** İşaretçiyi ekranın üst ortasına götürerek devam eden yapay zekâ işleri, medya, dosya aktarımı, indirmeler ve masaüstü araçları için hafif bir alan açın. Çentiksiz ekranlarda aynı biçimdeki sanal durum alanı kullanılır.

Bu özellikler, henüz yayımlanmamış çalışmalar dahil güncel kaynak kodunu yansıtır. Kullanılabilirlik için kurulu sürümünüzün sürüm notlarını kontrol edin.

Güncel uygulama: **macOS 14+**. Desteklenen yapılandırma Apple Silicon'dır; Intel sürüm paketleri çalışabilir, ancak uyumluluk garanti edilmez.

[Tüm özelliklerin tanıtımını izleyin — 2:40 · 1080p / 60 fps](https://wzz6423.github.io/zisla/media/zisla-launch-1080p60.mp4)

[![zisla tanıtım filmini izleyin](../../../web/public/media/zisla-launch-poster.webp)](https://wzz6423.github.io/zisla/media/zisla-launch-1080p60.mp4)

Müzik: Kevin MacLeod'dan “Funkorama” · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) · [Kaynak](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100474).

## Neden ekranınızın üstünde yer almalı

- **Gerektiğinde açılır, odağı almaz.** Üst kenardan genişletin, gerektiğinde sabitleyin ve mevcut uygulamada çalışmayı sürdürün. “Daraltılmış durumda yüzen adalar” varsayılan olarak kapalıdır. Açıldığında çentik veya kameranın iki yanında geçici bildirimleri, kotaları ve indirme ilerlemesini gösterir.
- **Devam eden işler için tek alan.** Tam bir gösterge paneli açmadan oynatılan medyayı, yapay zekâ görevlerini, indirmeleri, sayaçları, postaları, sistem durumunu ve pil bilgilerini görün.
- **Konuşmalara erişmeden yapay zekâ etkinliği.** zisla yalnızca görev durumunu belirlemek için gereken yapılandırılmış olayları ve yerel etkinlik meta verilerini okur. İstemleri veya yanıtların içeriğini hiçbir zaman okumaz.
- **Denetimler yerel kalır.** Modüller, pano geçmişi ve Hızlı Eylemler bağımsız anahtarlara sahiptir; izinler yalnızca bir özellik ilk kez kullanıldığında istenir.

## Neler yapabilir

Ayna gibi teleprompter da sağ üst köşedeki × düğmesiyle kapatılır. Ayna veya teleprompter kapatıldığında araç içeriği yavaşça kaybolur ve ada içeriği belirir. Genişlik ve yükseklik değişirken yüzey yatay olarak ortalanmış kalır. Hareketi Azalt açıkken içerik anında değişir.

### Masaüstü işlerini akıcı tutun

| Özellik | İşlevi |
| --- | --- |
| Şimdi çalıyor | Kapak, başlık, ilerleme, şarkı sözleri ve oynatma denetimlerini gösterir; meta veriler bulunmadığında Core Audio gerçekten ses üreten uygulamayı belirleyebilir. |
| Aktarım ve paylaşım | Dosyaları, medyayı veya bağlantıları üst tetikleme alanına bırakarak aktarım tepsisinde tutun, Finder'da gösterin veya macOS paylaşım menüsünü açın. Seçilen dosya ve klasörleri ZIP olarak sıkıştırın, Görüntü Araçları'nda seçilen görüntüleri yeniden boyutlandırın veya dönüştürün ve başarılı çıktıları tepsiye geri ekleyin; ya da seçilen görüntü, video ve sesi mevcut proje ile zaman çizelgesini koruyarak kayıt stüdyosunun medya kitaplığına aktarın. “Saklanan ekran görüntüleri düzenlenebilir kalsın” seçeneği varsayılan olarak açıktır. Raftaki ekran görüntüsü kartında “Düzenlemeye devam et” seçeneğini seçin. Yerel Ağ Aktarımı, seçili dosyaları aynı ağdaki bir tarayıcıya, süresi dolana kadar yeniden kullanılabilen bir bağlantıyla gönderir. Bir görüntüyü sabitledikten sonra yeni bir ekran görüntüsü başlatın ve seçim alanını sabitlenmiş görüntünün penceresine hizalamak için imleci görüntünün üzerine getirin. Akıllı gizleme, seçilen hassas metni bu Mac üzerinde bulur ve bulanıklaştırma veya mozaikle kapatır. Yoğunluk ayarlanabilir; bulanıklaştırma varsayılan olarak orta düzeydedir. Mozaik, özgün pikselleri örneklemek yerine kapatılan alanı opak sentetik bloklarla değiştirir. |
| Pano ve bildirimler | İsteğe bağlı olarak yerel pano geçmişini kaydeder, yeni bağlantıları yerel olarak tanır ve daraltılmış durumda medya, yapay zekâ etkinliği, tarayıcı indirmeleri, sayaçlar, postalar ve güncellemeleri gösterir. İsteğe bağlı Hızlı İşlemler her kopyalamadan sonra zengin önizleme ve akıllı devam işlemleriyle küçük bir ada bildirimi gösterir: açma, Finder'da gösterme, arama, çeviri, hesaplama ve kaydetme. Tarayıcı indirmesi tamamlandığında veya AirDrop dosyası geldiğinde aynı kısayol ilgili klasörü açabilir. Geçmişe eklenen yeni görüntüler cihaz üzerinde metin tanıma için sıraya alınır; özgün görüntüyü bulmak için metninde arama yapın veya metni tanımak ya da kopyalamak için görüntüye sağ tıklayın. Hızlı Eylemler, kopyalanan anahtar sözcükleri seçtiğiniz önceliğe göre Hızlı Notlar ve pano geçmişiyle de eşleştirip yapıştırmanız için sonucu kopyalayabilir. |
| Sırayla Yapıştır | Metinleri, görselleri ve dosyaları tekrarlarıyla birlikte toplayıp kopyalandıkları sırada tek tek yapıştırın. Sırayla Yapıştır varsayılan olarak kapalıdır. Toplama sona erdiğinde ve her yapıştırmadan sonra Dinamik Ada sıradaki öğenin önizlemesini ve kalan öğe sayısını gösterir. |
| Günlük çalışma alanı | Hava durumu, takvim, anımsatıcılar, Mail.app, Apple Notlar'da tutulan Markdown notları, kilit ekranı bilgileri ve isteğe bağlı masaüstü evcil hayvanlarını içerir. Evcil hayvanı içe aktarmadan önce ilk karenin önizlemesini inceleyin. Evcil hayvanların önizlemesine bakıp birini sabit tutabilir veya zisla’nın listenizden her gece yerel saatle gece yarısında ya da belirlediğiniz aralıklarla rastgele bir hayvan seçmesini sağlayabilirsiniz. Evcil hayvanlar, içe aktarılanlar önde olacak şekilde 6 sütunlu bir ızgarada görünür; 300 punto yüksekliğindeki alanın içinde dikey kaydırma yapılır. Hayvanları bu alanın üstünden içe aktarın ve içe aktarılanları kendi kartlarından kaldırın. Hava durumu verileri eksikse diğer kaynaklar en kapsamlı sonucu tamamlar; kalan veriler alınamazsa mevcut veriler korunur. Seçilen kartlar, görünüm ayarlarıyla aynı nötr Liquid Glass yüzeyini kullanır. İç kaydırma çubuğu görünür kalır; üst ve alt kenarlar ayarlar sayfasıyla aynı solma ve ölçekleme efektlerini kullanır. Rastgele geçişte Değişim aralığı, Evcil hayvan modu ayarının hemen altında yer alır; ardından taraf seçimi gelir. Rastgele geçişte tüm hayvanlar seçildiğinde Tümünü Seç düğmesi Tümünün Seçimini Kaldır olarak değişir. Seçimi boşaltmak, yeniden bir hayvan seçene kadar hayvanı gizler. |
| Masaüstü sabitlemeleri | Raf, pano geçmişi, hızlı notlar ve takvim öğelerini masaüstünde tutun. |

### Yapay zekâ çalışmalarını görünür kılın

Aynı Qoder satırında “Uluslararası” ve “Çin” seçeneklerini ayrı ayrı işaretleyebilirsiniz. Her web sitesinin kimlik bilgileri için başlık, giriş alanı ve düğmeler tek satırda kalır. Kaydırırken genişletilen satırlar üst kenarda biraz küçülür ve alt kenarda biraz büyür. “Hareketi Azalt” bu efekti kapatır.

zisla; Codex, Claude Code, Pi, Rakazo, GitHub Copilot, Gemini, Grok, Kimi Code, Qwen Code, Qoder, ZCode, Zed Agent, Delta, Orca, TRAE, OpenCode, Harnext, WorkBuddy, WorkBuddy AI ve diğer desteklenen kaynakların yerel etkinliğini izler. Görevleri, durumları, token eğilimlerini, katkı ısı haritalarını ve yan bildirimleri gösterir. Sağlayıcı etkinliği ve kullanım anahtarları yalnızca algılanan yerel aracılara uygulanır. Bir sağlayıcıyı kapatmak etkinlik ve kullanım toplamayı durdurur; AI izlemeyi kapatmak arka plan çalışmasını durdurur. Grok Build kullanımı 24 saatlik örtüşmeyle artımlı okunur ve sınırlı önbellekler geçici verileri serbest bırakır. Kimlik bilgileri olmasa da kota anahtarları değiştirilebilir. Sağlayıcı durumu oturum açma veya faturalandırma için bağlı hesap gerekip gerekmediğini açıklar. İzlemeyi açmadan önce uygulamayı veya CLI’ı yükleyin. İlgili kota anahtarını açmadan önce web sitesi Cookie bilgilerini kaydedin. Antigravity Gemini ile Claude/GPT izleme ve gösterimi ayrı kalır. Gemini App için izlemek istediğiniz herhangi bir Google hesabının gemini.google.com/usage Cookie bilgisini kaydedin; Gemini CLI bağımsızdır. Delta ve Zed, barındırılan modeller için aynı bütçeyi kullanır. “Zed / Delta” bölümünde, Delta’da kullandığınız hesabın dashboard.zed.dev sitesindeki Cookie bilgisini kaydedin. Yeni Cookie öncekinin yerini alır ve hem Zed hem de Delta için izlenecek hesabı belirler. Kota izleme kapalıyken de Ayarlar algılanan oturum durumunu gösterir. GPT ve Codex, Ayarlar → Ağ bölümündeki proxy etkinse onu kullanır. Cursor, Grok Build olarak görünür ve mevcut ayarları korunur. Antigravity CLI (agy) ve Gemini CLI uygulamalarını ayrı ayrı yükleyip güncelleyebilirsiniz. agy kotasını Antigravity altında kontrol edin. Copilot CLI ve Qoder yerel oturumları kullanabilir. Seçilen hesap veya bölge için erişim izni vermek üzere anahtar simgesine tıklayın.

Kararlı bir yerel etkinlik kaynağı olmayan araçlarda `zislactl`, betiklerin, CI işlemlerinin ve araç kancalarının ilerleme, kullanım ve bildirim göndermesini sağlar; protokol durumu bu Mac'te kalır. Ayarlar yaygın yapay zekâ CLI'larını algılayabilir, kurabilir, güncelleyebilir ve kaldırabilir; yerel Skills öğelerini yönetebilir. Sağlayıcılar ve komutlar için [CLI entegrasyon başvurusuna](mac/Docs/cli-reference.md) bakın.

zislactl ile gönderilen durum kartları, isteğe bağlı bir hızlı eylemle birlikte doğrudan adanın Ana sayfa sekmesinde görünür.

### Yararlı küçük işleri halledin

| Alan | Dahil edilen araçlar |
| --- | --- |
| İndirmeler ve belgeler | `yt-dlp` ile video ve ses indirme; yerel PDF birleştirme, bölme, döndürme, kırpma, dönüştürme, görüntü oluşturma, metin dışa aktarma, filigran, sayfa numarası, şifreleme, kilit açma ve meta veri düzenleme. Görüntü ve PDF üzerindeki metin veya görsel filigranları tek konuma ya da tüm sayfaya tekrarlı yerleştirilebilir; renk (yalnızca metin), konum (tek yerleştirme), boyut, opaklık, dönme açısı ve aralık (tekrarlı yerleştirme) ayarlanabilir. İndirmeler ilerlemeyi yüzde olarak ve tamamlandığında su dalgası animasyonuyla gösterir. |
| Odaklanma ve sunum | Oturum bittiğinde bir sesli uyarı ve yerel bildirim veren Pomodoro sayacı, uyanık tutma, boşta uykuya geçmeyi önleme, ekran ve klavye temizliği, teleprompter ve kamera aynası. Zamanlayıcı adı yalnızca geçerli oturum için kullanılır ve oturum bittiğinde veya iptal edildiğinde varsayılan ada döner. Ada daraltıldığında güneş simgesi ekranın açık kaldığını, dizüstü bilgisayar simgesi ise Mac’in boşta kaldığında uyumasının engellendiğini gösterir. Uyanık Tut özelliği açıldığında sistemin uyku ayarı devre dışı kalır. Özellik kapatıldığında, Mac ve ekranı uyanık tutan sayaç çalışmıyorsa ayar yeniden etkinleşir. Bu ayar zisla’dan çıktıktan sonra da etkin kalır; normal uykuya dönmek için zisla’yı yeniden açıp özelliği doğrudan kapatın. Ayarlar → Özellikler → Araçlar ve izleme. “Mac ve ekran uyanık kalsın (süreli)” özelliğini kullanmak için “Araç Kutusu”nu açın; ayrı bir anahtar yoktur. Araç Kutusu’nu açıp “Mac ve ekran uyanık kalsın (süreli)” seçeneğine tıklayın. Süreyi seçip “Başlat” düğmesine tıklayın. Varsayılan süre 30 dakikadır. Kalan süreyi Araç Kutusu’nda görün. “Uyanık Tut” seçeneğini kapattığınızda sayaç ekranı açık tutmaya ve Mac’in boştayken ya da kapağı kapalıyken uykuya geçmesini önlemeye devam eder. Erken bitirmek için × düğmesine tıklayın veya sürenin dolmasını bekleyin. İstenirse yönetici izni verin. Kapak kapalıyken yerleşik ekran kapanabilir. Süre dolduğunda, sayacı iptal ettiğinizde, özelliği kapattığınızda veya zisla’dan çıktığınızda sayaç değiştirdiği uyku ayarını geri yükler, ancak “Uyanık Tut” seçeneği kapalıysa. |
| Sistem ve pil | Otomatik güç modu geçişini Ayarlar → Sistem durumu ve temizleme → Güç modu bölümünden yapılandırın. |
| Sesli giriş | Genel sesli girişte isteğe bağlı döküm temizleme ve yerel ses geçmişi bulunur. LipSense İngilizce ve Mandarin dudak okuma modellerinin ayrı indirilmesini destekler. İngilizce dudak okuma eklentisi LipSense cihazda çalışır ve varsayılan olarak kapalıdır. Kısayolu ve kayıt modunu Ayarlar → Sesli Giriş bölümünde ayarlayın. LipSense’i Ayarlar → Eklentiler bölümünde yalnızca bir kez etkinleştirin. Sesli Giriş sayfası birleştirme durumunu ve model yönetimi bağlantısını gösterir. Sistem konuşma tanıma Çince ve İngilizceyi destekler. LipSense her iki dil için dudak okuma modeli sunar. Çince model yaklaşık 1,1 GB boyutundadır ve yalnızca ticari olmayan araştırmalar için lisanslanmıştır. Dudak okuma modelini ve sözcük listesini indirmek için zisla, Mac’in bölgesi Çin ana karası olarak ayarlandığında önce ModelScope’u, diğer bölgelerde Hugging Face’i dener. İndirme başarısız olursa diğer kaynağı dener. Modeli Ayarlar → Sesli Giriş bölümünden indirin. Ayarları kapattığınızda indirme devam eder. İlerlemeyi Dinamik Ada’nın Ana sayfa sekmesindeki ayrı karttan izleyin. Ayarlar → Sesli Girdi bölümünde tanıma dilini seçin veya sistem ayarını izleyin. Dudak okuma modellerini diller için ayrı ayrı indirin. Uygun model yüklendiğinde ve kamera erişimi verildiğinde LipSense, genel sesli girişte, Glider ve Luma / Orbit içinde sesi ve dudak okumayı birleştirir. Sesli giriş ayarlarına varsayılan mod ile birleşik, yalnızca ses ve yalnızca dudak okuma kısayollarını da ekler. Mandarin modelinin ağırlıkları yalnızca ticari olmayan araştırmalar içindir. |

### Güncel giriş noktaları ve iş akışları

Mikrofon susturulmuşken başka bir uygulama onu kullanırsa ada, susturulmuş durumunu kısa süre gösterir. macOS 14.4+ gerektirir.

Adada 12 modül vardır: Ana Sayfa, Aktarım, Pano, Yapay Zekâ İzleme, Klavye Sesleri, İndirmeler, Ajanda, Posta, Notlar, Uygulama Ses Düzeyi Karıştırıcısı, Araçlar ve Sistem. Pil ayrıntıları Sistem altında bulunur; kilit ekranı sunumu ayrıdır. PDF, görüntü ve ses araçlarını Ayarlar'dan; kayıt stüdyosunu Ayarlar'dan veya menü çubuğundan açın. Adadaki mikserde yan yana bulunan denetimlerle çıkış sesini ve ekran parlaklığını ayarlayın veya varsayılan mikrofonu susturun. Kamera ve mikrofon kullanım uyarıları daraltılmış adada görünür. Her uygulama simgesini, adını, ses sürgüsünü ve susturma düğmesini tek satırda gösterir. Harici ekranlarda aynı satırın solunda ses, sağında parlaklık bulunur.

- **Kayıt ve üretim:** Ekran, pencere veya bölgeyi isteğe bağlı sistem sesi, mikrofon ve kamerayla kaydedin. Birden çok kanalda altyazıları, yakınlaştırmaları, portre ve ses efektlerini düzenleyin, önizleyin ve video, GIF, Live Photo veya ses dışa aktarın. Görüntü araçlarında 9 yerel işlem, ses araçlarında 27 işlem vardır.
  Kayıt çubuğundaki teleprompter her zaman üstte kalır ve varsayılan olarak videoda görünmez.
- **Karıştırma ve oynatma:** macOS 14.4+ uygulama başına ses düzeyi ve sessize alma sunar. Ses çıkışını medya alanından, oynatıcı tercihlerini Ayarlar'dan seçin.
- **Masaüstü ve toplantılar:** Dock ve Command+Tab pencere önizlemeleri, web sayfası/pencere/masaüstü bağlam notları, 10 dakikalık toplantı geri sayımı, toplantıya katılma ve bağlı notlar. Raf bırakma hedefini göstermek için dosya sürüklerken işaretçiyi sallayın.
- **Günlük özet:** 8 şablon, önizleme, elle veya zamanlanmış PNG dışa aktarma, seçilen ölçümler ve bağımsız kayıt klasörü. Günlük brifing yalnızca ayarlanan saatte dışa aktarılır ve mevcut sistem örnekleme olaylarını yeniden kullanır.
- **Yapay zekâ hesapları:** Desteklenen hesapların kotalarını, yenilenme zamanlarını, düşük kota bildirimlerini ve örnekleme zamanlarını görün; yerel token geçmişini `.xlsx` olarak dışa aktarın. Antigravity Gemini ve Claude/GPT kotalarının izleme, gösterim ve uyarıları ayrıdır. Gemini App sohbet kotası seçilen Google hesabının web Cookie bilgisiyle sorgulanır; Gemini CLI ayrı izlenir. Yapay zekâ izleme, çalışan Rakazo Desktop botlarını gösterir. Zisla, masaüstü uygulaması kapalıyken de yerel kurulumdaki kayıtlı token kullanımını Pi altında içe aktarır. Grok Build, tamamlanan turları ~/.grok/sessions dizininden içe aktarır. Özgün tarihler ve modeller korunur; tekrar taramalar kullanımı iki kez saymaz. “Düşük kota uyarıları” geçicidir ve otomatik olarak kapanır. Kotayı görünür tutmak için Ayarlar → AI bölümünde “Kalıcı kota bilgisi” seçeneğini açın. Bu seçenek, özel konumdaki adalarda ve “Daraltılmış durumda yüzen adalar” açıkken Çentik modu veya Kamera konumu için kullanılabilir. Kalıcı gösterim, yapay zekâ görevleri bittiğinde de açık kalır.
- **Hızlı İşlemler:** Açılır penceredeki işlemler sırasıyla `Command+1` ile `Command+0` kullanır. Yeni yapılandırmalarda ilk işlem için ek varsayılan tetikleyici `Command+N`'dir. Yükseltmeler kayıtlı kısayolları ve temizlenmiş tetikleyicileri korur. macOS bölgesi Çin anakarası olduğunda varsayılan motor Yuanbao Arama’dır. Diğer bölgelerde Google kullanılır. “macOS Bir Uygulamayı Açamadığında Bildir” varsayılan olarak açıktır ve Erişilebilirlik izni gerektirir.
- **Bırakma Ön Ayarları** — Bırakma Ön Ayarları varsayılan olarak açıktır. Ayarlar → Bilgi → Diğer → Raf bölümünde yapılandırın. Bir ad verin ve klasöre kopyalama, klasöre taşıma, Çöp Sepeti, ZIP, görüntü dönüştürme, görüntü boyutlandırma, ses dönüştürme veya Yerel Ağ Aktarımı işlemini seçin. Dosya üreten işlemler için hedef klasör seçin. Dosyaları raftaki veya sallamayla açılan penceredeki ön ayara bırakın ya da rafta dosyaları seçip ön ayara tıklayın. Taşı ve Çöp Sepeti yalnızca orijinal dosyaları kabul eder. Çöp Sepeti’ne taşıma onay ister. Başarılı taşımadan sonra raf başvuruları kaldırılır. Görseller seçilen en uzun kenara göre orantılı küçültülür, küçük görsellerin boyutu korunur ve sonuç PNG olarak kaydedilir. Ses seçilen biçime dönüştürülür, varsayılan M4A’dır. Yerel Ağ Aktarımı paylaşım penceresini açar. Bağlantıyı oluşturmak için Paylaşımı Başlat’a tıklayın. Mevcut hedef dosyalar korunur ve yeni dosya adlarına numara eklenir. Görüntü dönüştürme ve boyutlandırma, bağımlılık bileşenlerindeki libvips’i gerektirir. Ses dönüştürme FFmpeg ve ffprobe gerektirir.
- Raf araç çubuğunda “Rafı Temizle”ye tıklayın ve tüm öğeleri kaldırmak için onaylayın. Özgün dosyalar Finder’da kalır.

- **Eklenti dizini:** Ayarlar → Eklentiler sayfasında resmî ve üçüncü taraf eklenti bağlantılarını ada, kimliğe veya URL’ye göre arayın. Katalog dosyası `mac/Resources/PluginDirectory.json` konumundadır. Bir klasörü veya ZIP dosyasını içe aktarın. Bildirim dosyasındaki iletiyi görmek için Dene’yi, yerel kaydı kaldırmak için Sil’i seçin.
- **Glider (resmî eklenti, varsayılan olarak kapalı):** Glider’ı (geçici ad) Ayarlar → Eklentiler bölümünden etkinleştirin. Varsayılan kısayollar ses için ⌃⇧A, metin için ⌃⇧B ve hedef seçmek için ⌃⇧C’dir. Giriş alanı Dinamik Ada’nın hemen altında ortalanır. Giriş alanı yerel bağlam ve geçmişe göre sonraki işlemi tahmin eder; doldurmak için Tab tuşuna basın. macOS 27 veya daha yeni bir sürümü çalıştıran Apple çipli bir Mac’te Qwen3-VL 2B modelini Ayarlar → Glider bölümünden indirin. Dinamik Ada’nın Ana sayfa sekmesinde her indirme için ayrı bir ilerleme kartı görünür. Glider belirttiğiniz uygulamayı açar ve her adımdan önce hedef pencerenin görüntüsünü ve erişilebilirlik denetimlerini kontrol eder. Glider’ın durumunu AI bilgisi → Görevi çalıştır bölümünde izleyin. Görsel girişini destekleyen yerel bir model veya API anahtarlı kanal seçerek Mac’inizi metin veya sesle (`⌘D`, panel odaktayken) yönlendirin ya da kontrol edin. Ekran Kaydı ve Erişilebilirlik izinleri gerekir. Model yalnızca hedef pencerenin görüntüsünü alır. Görsel istekleri HTTP yönlendirmelerini engeller, hassas işlemler varsayılan olarak onay gerektirir ve Esc tuşuna basmak Glider’ı kapatır ve görevi yalnızca Glider paneli klavye odağındayken durdurur. Ayarları olan etkin eklentiler, Diğer grubunun altındaki Eklentiler grubunda görünür. “İşlem onayı” bölümünde “Akıllı onay” (varsayılan) veya “Doğrudan uygula” seçeneğini belirleyin. Sesli komutlar gönderilmeden önce yazıya aktarmanın tamamlanması için kısa bir duraklama bekler ve işlem bittikten sonra Glider’ı durdurana veya kapatana kadar sonraki komutu dinlemeye devam eder.
  - “İşlem İmleci Göster” (`showCursor`) varsayılan olarak açıktır ve hedef ile geçerli adımı gösterir. Bu gösterge ekran görüntülerine dahil edilmez. Görev durduğunda, Esc tuşuna bastığınızda veya güvenli giriş başladığında kaybolur.
  - Glider, desteklenen uygulamalarda arka planda çalışabilir. Fare işaretçisini hareket ettirmeden girdiyi yalnızca doğrulanmış hedefe gönderir. Hedefi doğrulayamazsa durur.
  - Hedefi seçip “click here 10 times” veya “keep clicking here” yazın. Glider tıklarken yeni bir komut verebilir veya “pause”, “resume” ya da “stop” kullanabilirsiniz. Sesle başlatırsanız Glider tıklarken dinlemeye devam eder. Mikrofonu sessize almak için paneli daraltın.
  - Glider ayarlarında “Skill İçe Aktar” düğmesine tıklayın ve bir dosya (`.md`/`.markdown`/`.txt`) veya klasör seçin. Her skill’i ayrı ayrı etkinleştirebilir, devre dışı bırakabilir veya silebilirsiniz. İsteğe bağlı YAML başlığındaki `apps` alanına uygulama adlarını veya paket kimliklerini yazın. Tüm uygulamalar için alanı boş bırakın. Skill’ler yalnızca ipucu sağlar. Güvenlik, gizlilik ve onay kuralları geçerliliğini korur.
- **Luma · Ajan Sohbeti** (`dev.zisla.agent-chat`) Varsayılan olarak kapalı resmî eklenti. Ayarlar → Eklentiler bölümünde etkinleştirip Dinamik Ada Luma sayfasından veya Komut Paleti’nden açın. Araçlar otomatik etkinleşir ve girdi ile sonuçlar genişletilebilir zaman çizelgesinde görünür; masaüstü denetimi gerektiğinde `operate_mac`, Glider etkin ve yapılandırılmışsa sohbetin izin moduna göre Glider’ı otomatik çağırır, her sohbet için düşünme düzeyini (veya kapalı), bağlam penceresini ve 3 izin modunu (Her Seferinde Sor / Otomatik Onayla / Tam Erişim) ayarlayabilirsiniz. Sağ tıklayıp yeniden adlandırın, Finder klasör yoluna göre gruplayın veya arşivleyin; “Arşivlenen sohbetler” bölümünden geri yükleyin veya silin. Tamamen kendi Swift HTTP altyapımızla çalışır; yerel modelleri, 4 uzak protokolü (OpenAI uyumlu, OpenAI Responses, Anthropic Uyumlu, Gemini Uyumlu) ve Magpie tarzı düzenleyiciyi (protokol algılama, test modeli, model bazlı deneme, çoklu model listesi, özel/alınan simge, API anahtarını göster/gizle, algılanan bağlam pencereleri) ile kimlik bilgisi kopyalamayan CC Switch (15721) ve magpie (3425) yerel ağ geçitlerini destekler. Otomasyonlar (zamanlanmış görevler) Luma kenar çubuğundan erişilebilir; görev başına model, izin modu, etkinleştirme/devre dışı bırakma anahtarı, “Şimdi Çalıştır” ve özel sohbet dizisi geçmişiyle (`Luma/sessions.json` içinde saklanır) bir kez, aralık (her N dakikada bir), günlük ve haftalık zamanlamaları destekler. Sohbetler ve arşivler bu Mac’te saklanır. Yorum veya yanıt için mesaj metnini seçin, bir turdan yeni dal oluşturun ve görselleri ya da dosyaları yapıştırın veya ekleyin. Yeni sohbet kısayolu (varsayılan: ⌃⇧N) Dinamik Ada’yı genişletir ve Luma’da yeni bir sohbet açar. Modeli giriş alanının altından seçin. Dosya eklemek için soldaki + işaretini, dikte için Gönder düğmesinin yanındaki mikrofonu kullanın (⌘D). Alan 1 satırdan 5 satıra kadar genişler, ardından metni alan içinde kaydırabilirsiniz.
- **Orbit · Masaüstü asistanları (geçici ad)** (`dev.zisla.orbit`) Resmî eklenti, varsayılan olarak kapalıdır. Ayarlar → Eklentiler’den açıp Dynamic Island’da Orbit ile resmî (çevrimdışı official.json) veya üçüncü taraf (third-party.json) şablonlarla botlar oluşturabilirsiniz. Her bot tek bir uzun süreli sohbet, düzenlenebilir «Uzun süreli bellek» (`update_memory` ile güncellenebilir) ve yerleşik ya da özel görsel/GIF avatar (çalışırken hareketli, arşivde uykuda, Hareketi Azalt’a uyar), sesli sohbet, toplantı taslakları, ekler ve zamanlanmış görevler sunar. Luma’dan ayrı olarak yerel SQLite Orbit/bots.sqlite dosyasına kaydedilir. Her bot düşünme düzeyi, bağlam penceresi ve 3 izin modunu destekler; masaüstü gerektiğinde `operate_mac` aracını Glider açık ve yapılandırılmışsa Glider ile, kapalıysa yerleşik Computer Use ile otomatik çalıştırır. [Rehber](https://wzz6423.github.io/zisla/help.html?lang=tr#guide-orbit)

- Ada modüllerini, açma kapama seçeneklerini, ayarları ve araçları klavyeyle arayın. Komut Paleti varsayılan olarak açıktır. Ana anahtarı Ayarlar → Özellikler → Pencere bölümünden yönetin. Kestirmeyi ve Apple Kestirmeleri’ni Bilgi grubunun son sayfası olan Ayarlar → Bilgi → Diğer bölümünde yapılandırın. Kaydedilmiş seçimler ve kestirmeler korunur. Palet, adanın buzlu cam veya Liquid Glass ayarını izler. Üst kısmı siyah, alt kısmı yarı saydamdır. [Komut Paleti](https://wzz6423.github.io/zisla/help.html?lang=tr#guide-command-palette)

- Ayarlar → AI → CLI ve Skills bölümünde sürüm denetimini destekleyen kurulu CLI’lar için gerektiğinde otomatik güncellemeyi açın. Skills altında hedefleri ve “Sembolik bağlantı” veya “Dosya kopyalama” seçeneğini belirleyin; kopyaları yenilemek için “Skills'i Şimdi Senkronize Et” kullanın. Yeni yapılandırmalarda CLI otomatik güncellemeleri ve eşitleme hedefleri kapalıdır. Eşitleme hedeflerinin ve bulunan Skills öğelerinin anahtarları her satırın sonundadır.
- Skills eşitleme hedefleri, yönetilen her Agent’ın varsayılan kullanıcı dizinini kapsar ve varsayılan olarak kapalı kalır. GLM Coding, Claude Code (~/.claude/skills) dizinini paylaşır. Grok ~/.grok/skills, OpenCode ~/.config/opencode/skills, Pi ise ~/.pi/agent/skills kullanır.
- Ayarlar → Sistem Bilgileri bölümünde “Ayrı”, “Birleştirilmiş” (iki satır) veya ikisini birden açın. “Birleşik Durum Simgesi”, pil, Wi-Fi ve canlı bir ölçümü birleştirir; tıklayınca sistem izleme açılır. Özel konumlu adalar da bu simgeleri gösterebilir.
- Ayarlar → Ağ bölümünde AI CLI komutları ve güncelleme denetimleri, bağımlılık bileşenleri ve önerilen araçların yönetimi ile medya indirmeleri için http, https, socks5 veya socks5h vekil sunucusunu açın. Bağlantı durumu, vekil sunucunun ana makinesini ve bağlantı noktasını denetler. Etkinleştirildiğinde bu proxy GPT ve Codex kota sorgularında da kullanılır.
- Bir kabuk komutunu kopyaladıktan sonra Terminal veya iTerm için “Ön planda çalıştır”, sessiz çalıştırma için “Arka planda çalıştır” seçin. Yalnızca kopyalamak komutu çalıştırmaz. Ön planda çalıştırma, Otomasyon izni isteyebilir.

[Kullanıcı yardımı](https://wzz6423.github.io/zisla/help.html?lang=tr#help) — Kullanıcı yardımı giriş noktalarını, adımları, izinleri ve kayıt konumlarını açıklar. [macOS kılavuzu](mac/README.md) araçların kayıt klasörlerini ve bağımlılıklarını listeler.

## Başlangıç

### Uygulamayı kurun

En yeni DMG'yi [GitHub Releases](https://github.com/wzz6423/zisla/releases) veya [Gitee Releases](https://gitee.com/wzz6423/zisla/releases) üzerinden indirin, bağlayın ve `zisla.app` dosyasını `Applications` klasörüne sürükleyin.

Homebrew ile de kurabilirsiniz:

```bash
brew install --cask wzz6423/tap/zisla
```

Homebrew çipinize uygun yapıyı getirir; Apple Silicon ve Intel Mac'ler yalnızca kendi mimarilerini indirir. Cask, Homebrew'un kendi cask deposu yerine üçüncü taraf `wzz6423/tap` kaynağından gelir; kurmak bu tap'e güvenmek anlamına gelir.

Başlatınca işaretçiyi geçerli ekranın üst ortasına götürün veya menü çubuğu simgesinden **Adayı Göster** seçeneğini kullanın. Paketler noter onaylı değildir; kurulum yönteminden bağımsız olarak ilk açılışta **Sistem Ayarları > Gizlilik ve Güvenlik** altında **Yine de Aç** gerekir. Alternatif olarak karantina özniteliğini kendiniz kaldırın:

```bash
xattr -d com.apple.quarantine /Applications/zisla.app
```

### Uygulamayı güncelleyin

Ayarlar → Geri Bildirim ve Güncellemeler; geri bildirimi, GitHub ve Gitee bağlantılarını, güncelleme politikasını, sürüm bilgisini ve güncelleme işlemlerini bir araya getirir. Bu sayfadaki sürüm notları zaman çizelgesinde sayfa başına 3 sürüm gösterilir ve metin, 17 dil arasından seçilen dili izler. Güncelleme tamamlandığında yalnızca kısa bir bildirim görünür; notları okumak için bu sayfayı açın, başlangıçta not penceresi artık otomatik açılmaz. İndirmeyi iptal etmek için × simgesine tıklayın. Güncelleme hazır olduğunda “Güncellemeyi tamamlamak için yeniden başlat” seçeneğini seçin. Bu sayfadaki kompakt denetimde “Güncellemeleri Kontrol Et” seçeneğini, yeni sürüm bulunursa “Güncellemeyi indir” seçeneğini seçin; kontrol, indirme ilerlemesi ve yeniden başlatma ayrı güncelleme pencereleri açmadan bu sayfada kalır. zisla, kurulum yönteminden bağımsız olarak Sparkle ile güncellenir. Homebrew için bir ayrıntı vardır: Homebrew 5.1.6 ve sonrası uygulama paketindeki sürümü okuduğundan `brew upgrade`, yalnızca kurulu kopya gerçekten tap sürümünden eskiyse uygulamayı değiştirir. Böylece Sparkle'a engel olmaz ve eski kurulumu da bırakmaz. Cask adını açıkça belirtmek Homebrew kurulum kayıtlarını kullanır; bu nedenle Sparkle ile güncellenmiş uygulamayı tap sürümüne geri döndürebilir:  Uygulama ve CLI sürümlerinin otomatik denetimleri her gün çalışır; CLI tek bir ortak denetim takvimi kullanır. Elle denetim yapılabilir.

```bash
brew upgrade --cask zisla
```

Tap yalnızca kararlı sürümleri sunar; Preview yapıları Releases'ta kalır ve `brew upgrade` ön sürüme geçirmez. Preview kullanırken cask adını belirtmek uygulamayı güncel kararlı yapıyla değiştirir. Sparkle sürümü düşürmez; Release'e geri geçince kararlı bir sürüm Preview'ı geçene kadar Preview kurulu kalır. `brew uninstall --cask zisla` uygulamayı; `brew uninstall --zap --cask zisla` yerel verileri de kaldırır.

### Kaynak koddan çalıştırın

CI ile aynı ortamda derlemek ve test etmek için Apple çipli bir Mac’te Xcode 27.2 (Swift 6.4.2 ve macOS 27.2 SDK) ile Metal Toolchain kullanın.

```bash
cd mac
swift run zisla
```

İndirici `yt-dlp` gerektirir; `ffmpeg` isteğe bağlıdır. Office'ten PDF'ye dönüştürme LibreOffice veya OpenOffice gerektirir. Derleme, test ve paketleme yönergeleri [macOS geliştirme kılavuzundadır](mac/README.md).


Aksesuar pilleri, uygulama kataloğu ve takvimler farklı zamanlarda 180 saniyede bir yenilenir. Bakım hatırlatmaları seçilen aralığı, varsayılan 45 dakikayı, 30 saniyelik sorgulama yerine uyanma ve kilit olaylarıyla kullanır.

## İşinizi bölmemek için tasarlandı

- Ayarlar → Genel → Dynamic Island Stili bölümündeki “Dynamic Island Görünümü”, “Gerçekçi” veya “Düz” (varsayılan) seçeneklerini sunar; Gerçekçi, sürükleme veya kaydırmayla ayarlanan ölçekli metal tamburlu ve sabit göstergeli mekanik zamanlayıcının yanı sıra sade düğme biçimlerini koruyarak ince cam gölgeleme, üzerine gelindiğinde veya etkinken yumuşak ışık vurgusu ve basıldığında çökme efekti sunar; parlamalar ölçülü tutulur. Zamanlayıcı çalışırken veya duraklatılmışken tamburla süre değiştirilemez. “Ekranı Temizle” tıklama noktasından tüm ekrana siyah yayar (Hareketi Azalt açıkken anında); gerçekçi “Uyanık Tut” solda güneş ve metni, sağda yumuşak altın ışık akışını korur, yalnızca etkinken hafifçe akmayı sürdürür ve Hareketi Azalt açıkken sabit kalır. Skeuomorfik Araç Kutusu’nda ekran temizleme, klavye temizleme, dosya temizleme ve Çöp Sepeti simgeleri boşta saf beyaz görünür. Ekran, klavye ve Çöp Sepeti simgelerinin iç kısmı; üzerine gelinene, etkinleştirilene veya animasyon başlayana kadar saydam kalır.
- Kopyalamak için pano geçmişindeki öğenin içeriğine çift tıklayın; satırda kısa süreli bir onay işareti görünür. Force Touch izleme dörtgeni de hafif dokunsal geri bildirim verebilir. Favori eklemek veya kaldırmak, son favori kaybolsa bile üstte kısa bir onay gösterir. Hızlı Notlar, Ayarlar kenar çubuğuyla aynı hareketli cam seçimini kullanır. Düz işlem düğmeleri basıldığında arka plan gösterip küçülür; sessize alınmamış mikser yüzdeleri daha belirgin metinle gösterilir. Pano filtreleri başlık çubuğunun ortasındadır. Liquid Glass modunda sürükleme, Ayarlar ile aynı renkli kırılmayı gösterir. Ada genişlerken sayfa doğrudan görünür ve modül değişikliklerinde kayma ile solma efektleri korunur. Pil panelinde yumuşak bir renk dalgası enerji akışının yönünü gösterir. Hareketi Azalt açıkken akış sabit kalır, değerler güncellenir ve düğmeler boyut değiştirmeden basılı arka planını korur. Konum alındıktan sonra yer adı sorgusu başarısız olursa hava durumu koordinatları korur; iptal etmek isteği durdurmaya devam eder. Daha fazla geçmiş yüklendiğinde kaydırma çubuğu boş bir sütun ayırmadan listenin üzerinde görünür. Sayfa değiştirildiğinde liste en üste döner. Silinen tek bir kayıt solarak kaybolur; Hareketi Azalt açıkken hemen kaldırılır.
- Mevcut uygulamayı etkinleştirmeden veya odağını almadan birden çok ekranı, Spaces'ı ve normal tam ekran uygulamalarını destekler.
- Birden çok ekran bağlıyken Ayarlar → Genel → Ekran Modları bölümünde her ekran için Dynamic Island modu (kamera veya özel konum), çentik modu ya da gizleme seçilebilir. Tek ekranda bu ayar gizlenir ve genel görünüm kullanılır; yeniden bağlanınca her ekranın kayıtlı yapılandırması geri yüklenir. Genişletme, hızlı işlemler, kayıt ve geçici mesajlar yalnızca kendi ekranlarındaki adanın yerini alır. Etkinlik bildirimlerinin görüneceği ekranları ayrıca seçebilirsiniz. Adanın göründüğü her ekran için daraltılmış durumun malzemesini ayrı seçin: siyah, buzlu cam veya Liquid Glass. Ayrı malzeme seçilmeyen ekranlar genel malzemeyi kullanır.
- Ayarlar → Bildirimler ve Sağlık bölümünde “Boştayken adayı göster” seçeneğini açın. Etkinlik olmadığında çentik modunda veya kamera konumunda daraltılmış durum için seçilen malzemeyle bir ada görünür. Boştaki adayı gizlemek için seçeneği kapatın. Özel konumdaki adalar görünür kalır. Ekranlar farklı modlar kullanıyorsa ayar, hangi ekranlarda geçerli olduğunu gösterir.
- Gizli durumda kalıcı saydam tetikleme penceresi veya kare döngüsü yoktur; genel olay izleme ve geometrik denetimler genişlemeyi tetikler.
- Tek sistem malzemesi kullanır; Saydamlığı Azalt açıkken opak arka plana geçer.
- Genişletilmiş ada ve paylaşılan cam yüzeyler (Komut Paleti ve Hızlı Eylemler gibi), hem Liquid Glass hem de Buzlu Cam modlarında Ayarlar → Genel → Görünüm ayarını izler: Açık mod alt kısımda daha aydınlık kırık beyaz yarı saydam tona, Koyu mod ise dumanlı gri tona geçer (Saydamlığı Azalt açıkken eşdeğer opak geçişler korunur).
- Fiziksel çentiği sistemin güvenli alanından algılar; çentiksiz harici ekranlarda aynı hatlara sahip kaplama kullanır.

Uygulama tercihleri için [mimari ve performans tasarımına](mac/Docs/architecture.md) bakın.

## Gizlilik ve izinler

zisla, etkin bir özelliğin ilk kez ihtiyaç duyduğu anda izin ister. Modülleri Ayarlar'dan kapatabilir ve macOS Sistem Ayarları'nda yetkilendirmeyi istediğiniz zaman kaldırabilirsiniz. Ayarlar → İzinler bölümündeki halka, verilen izin sayısını toplam izin sayısına göre gösterir.

| Kapsam | Sınır |
| --- | --- |
| Yapay zekâ etkinliği | Yalnızca yapılandırılmış olayları ve yerel etkinlik meta verilerini okur. İstemleri ve yanıt içeriklerini okumaz. |
| Pano ve dosyalar | Pano geçmişi ve Hızlı Eylemler ayrı yerel anahtarlardır; Hızlı Eylemler panodaki yerel bağlantı algılamasını ve tamamlanan indirmeler ile AirDrop dosyalarını tarayıcı ilerleme anahtarından bağımsız işler. Tanıma tamamen cihazdadır; bağlantı açma ve işlem çalıştırma yalnızca açık tıklama veya tetikleyici basışıyla olur. Aktarım güvenlik kapsamlı yer imleri kullanır, özgün dosyayı kopyalamaz. |
| Notlar, posta ve ses | Notlar ve Posta, otomasyon izniyle AppleScript/JXA kullanır. Ses yalnızca etkin kullanımda kaydedilir; transkript düzenleme metni yalnızca seçilen yerel modele, uzak sağlayıcıya veya CLI profiline gönderir. |
| Tarayıcı indirmeleri ve medya | macOS'un genel dosya ilerlemesi, MediaRemote meta verileri ve Core Audio çıkış durumu kullanılır. Tarayıcı geçmişi veritabanları okunmaz. Eşzamanlı şarkı sözleri yoksa mevcut parça adı ve sanatçı LRCLIB'e gönderilir; eşleşen parça bulunamazsa şarkı sözleri ve tüm sanatçı bilgileri için NetEase Cloud Music, Kuwo Music, Kugou Music ve QQ Music de sorgulanır. Sistem dalga biçimleri ve uygulama karıştırma sesi yerel işler; kayıt yalnızca ilgili kaynak açıkken sesi saklar. |
| Ağ | Hava durumu, genel IP sorgusu, güncelleme aynası seçimi, indirmeler, açık hesap kota denetimleri ve bağımlılık/CLI kurulumu ilgili hizmetlere bağlanır. İsteğe bağlı çeviri, ses temizleme ve yapay zekâ kayıt düzenleme seçilen sağlayıcıyı veya CLI'yı kullanır. Apple konuşma tanıma, sistem ve dil desteğine göre ağı kullanabilir. |

### Özelliğe göre izinler

zisla gerekli yetkiyi ilk kullanımda ister. Önceden erişimi reddettiyseniz **Sistem Ayarları > Gizlilik ve Güvenlik** bölümündeki ilgili öğeden `zisla` uygulamasına izin verin; öğe adları macOS sürümlerine göre değişebilir.

| İzin veya sistem ayarı | Ne zaman gerekir | Yetkilendirilen kapsam |
| --- | --- | --- |
| Aygıt Denetimi ve Veri Erişimi (bazı sürümlerde Erişilebilirlik) | Ses transkriptini geçerli uygulamanın metin alanına otomatik ekleme | Parola olmayan alanları bulur ve Erişilebilirlik API'leri veya `Cmd+V` ile metni aktarır. İzin yoksa transkript yine panoya kopyalanır. |
| Mikrofon | Sesli giriş veya stüdyo mikrofonunu açma | Kayıt ya da etkin izleme için seçilen mikrofonu yakalar. |
| Konuşma Tanıma | Kaydedilen konuşmayı metne dönüştürme | Yalnızca aktif olarak kaydedilmiş konuşmayı işler. Sesli giriş hem Mikrofon hem Konuşma Tanıma izni gerektirir. |
| Tam Disk Erişimi | Mail.app çalışmıyorken posta görüntüleme | Hesapları, gönderenleri, konuları, özetleri, zamanları ve okunma durumunu göstermek için `~/Library/Mail` yerel dizinini okur. Bu Mail dizini erişimi izin gerektirir. |
| Otomasyon | Mail.app iletilerini okuma, oluşturma, yanıtlama, işaretleme veya silme; Apple Notlar okuma/yazma | İlgili sistem uygulamalarını denetlemeye izin verir. Mail ve Notlar izinleri ayrı kaldırılabilir. |
| Takvimler; Anımsatıcılar | Ajanda modülünü kullanma | Etkinlikleri ve anımsatıcıları ayrı izinlerle okur ve yönetir. |
| Konum Servisleri | Geçerli konumun havası | Sürekli izleme yapmadan konumu bir kez ister. Elle eklenen yerler konum erişimi gerektirmez. |
| Kamera | Ayna veya stüdyo kamera önizlemesi/kaydını açma | İlgili özellik etkinken seçilen kamerayı kullanır. |
| Giriş İzleme | Klavye sesleri, yazma istatistikleri, temizlik, yalnızca değiştirici tuş veya fare yan tuş kısayolları | Etkin özelliğin olaylarını izler; istatistikler yereldir. Normal genel kısayollar bu izni gerektirmez. |
| Bluetooth | Sistem → Pil altında aksesuar pillerini görme | Bağlı veya eşlenmiş aygıtların yalnızca genel pil bilgilerini okur. |
| Ekran ve Sistem Sesi Kaydı (eski macOS'ta Ekran Kaydı) | Ekran görüntüleri, pencere önizlemeleri, kayıt, sistem dalga biçimleri ve karıştırıcı | Ekran görüntüleri ve seçilen ses kaynaklarını okur. Kayıt açık kaynakları yerel saklar; karıştırıcı macOS 14.4+ gerektirir. |
| Bildirimler | Pomodoro uyarıları | Sayaç bitince bir sesli uyarı ve yerel bildirim verir. |
| Kullanıcı tarafından seçilen klasörler (elle izin gerektirmez) | Dosya aktarımı, içe/dışa aktarma veya indirme klasörü seçimi | Sistem seçicisi seçilen klasöre erişim verir. Bu özellikler Tam Disk Erişimi gerektirmez. |

İzin kaldırmak yalnızca ilgili özelliği devre dışı bırakır. Bir ayarı değiştirdikten sonra özellik çalışmıyorsa zisla'yı kapatıp yeniden açın ve tekrar deneyin.

[macOS kılavuzu](mac/README.md) tüm izin ve ağ davranışını açıklar.

## Belgeler

| Belge | Amaç |
| --- | --- |
| [macOS geliştirme kılavuzu](mac/README.md) | Modüller, yapay zekâ, derleme, test, hata ayıklama/resmî sürüm performansının JSONL kaydı, izinler ve sınırlar. |
| [Web sitesi kılavuzu (İngilizce)](../../../web/README.md) | Yerel geliştirme, üretim derlemeleri ve güncel indirme bağlantıları. |
| [Tanıtım filmi kılavuzu (İngilizce)](../../../promo/README.md) | Remotion önizleme, işleme, kompozisyonlar, müzik ve kaynak lisansları. |
| [Mimari ve performans tasarımı](mac/Docs/architecture.md) | Üst kenar tetikleme, pencereler, eşzamanlılık, medya ve indirme güvenliği. |
| [CLI entegrasyon başvurusu](mac/Docs/cli-reference.md) | `zislactl` sağlayıcıları, komutları, alanları ve çıkış kodları. |
| [İmzalama ve sürüm tasarımı](mac/Docs/releasing.md) | İmzalama, noter onayı, DMG'ler, kanallar ve sürüm kabul denetimleri. |
| [Katkı kılavuzu](CONTRIBUTING.md) | Geliştirme ortamı, dallar, commit'ler ve pull request gereksinimleri. |

## Katkıda bulunun

Issue ve pull request'ler kabul edilir. Önce [katkı kılavuzunu](CONTRIBUTING.md) okuyun. Güvenlik sorunlarını genel issue yerine [GitHub Security Advisories](https://github.com/wzz6423/zisla/security/advisories/new) üzerinden özel olarak bildirin.

## Lisans

[PolyForm Noncommercial License 1.0.0](../../../LICENSE.md). Ticari olmayan kullanım serbesttir; bu yazılımın satışı veya diğer ticari kullanımı yasaktır.
