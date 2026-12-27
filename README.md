# Smart Reader

Yapay zekâ destekli, kişisel kullanım için geliştirilmiş **EPUB / PDF okuyucu**. Aynı uygulamanın iki yerel sürümü bu depoda yer alır:

| Platform | Teknoloji | Klasör |
|---|---|---|
| iPad / iOS (17+) | Swift, SwiftUI, WidgetKit | [`ios/`](ios) |
| Mac (Mac Catalyst, iPad kodundan) | aynı SwiftUI kodu | [`ios/`](ios) |
| Android (minSdk 26) | Kotlin, Jetpack Compose, Material 3 | [`android/`](android) |
| Linux (masaüstü) | Flutter, gömülü Chromium (EPUB), PDFium (PDF) | [`linux/`](linux) |

Her iki sürüm de aynı Google Drive senkron biçimini kullanır ([`SYNC.md`](SYNC.md)); böylece kitaplık, vurgular, kelime defteri ve okuma ilerlemesi cihazlar arasında eşlenir.

## Özellikler

**Okuma**
- EPUB (WebView tabanlı) ve PDF okuyucu
- 8 tema: Açık, Krem, Sepya, E-ink, Kurşun, Orman, Koyu, Siyah + opsiyonel kağıt dokusu
- Yazı tipi (Bookerly / Literata ve sistem fontları), punto, yazı kalınlığı, satır aralığı, satır genişliği (`ch`), kenar boşluğu, paragraf aralığı, ilk satır girintisi, harf aralığı, sıcak ışık filtresi
- Tek dokunuşluk **okuma profilleri** (Roman/Keyif, Çalışma/Dil, Gece Yatmadan, E-ink/Odak + kendi profilini kaydetme)
- Sol kenardan dikey sürükleyerek parlaklık ayarı (iOS & Android), sakin ilerleme çubuğu ("İlerlemeyi gizle") ve hafif haptik geri bildirim
- Tek/çift kolon; sonsuz kaydırma veya sayfa sayfa mod
- İçindekiler, yer imleri, vurgular paneli

**Kitaplık**
- Linux'ta EPUB/PDF dosyalarını, klasörleri ya da web bağlantılarını pencereye **sürükleyip bırakarak** ekleme
- EPUB/PDF ekleme, kapak (Open Library'den arama), etiketler, arama
- Okunmadı / Okunuyor / Bitti filtreleri, sayfa tabanlı ilerleme (~250 kelime = 1 sanal sayfa)
- Günlük hedef halkası ve okuma serisi

**Yapay zekâ (Claude ve Gemini)**
- Seçili metni **açıkla**, **paragrafı çevir**, **cümleyi çöz**
- Ekrandaki paragrafları toplu çevirme (altına ya da yan yana)
- **Kitapla sohbet:** yalnızca okuduğun kısım bağlam olarak gönderilir (spoiler yok)
- **Bölümü pekiştir:** ana noktalar, önemli kavramlar, 8 soruluk quiz
- **Zor kelimeler:** bölümdeki kelimeleri anlam ve bağlamla çıkarıp deftere ekleme
- Gemini TTS ile sesli okuma
- Model listesi API'den canlı çekilebilir veya elle girilebilir

**Notlar ve öğrenme**
- 5 renkli vurgu, not ekleme, Markdown dışa aktarma
- **Kalem (Apple Pencil / stylus):** kalem modunda metnin üstünü/altını çizerek vurgula, altını çiz veya dalgalı çiz (5 renk); ardından sözlük, çevir, açıkla ya da not al. iPad'de Pencil 2 çift dokunuşu stili değiştirir; Android'de stylus (S Pen vb.) desteklenir. Parmakla kaydırma aynen çalışır. Mac'te kalem modu gizlidir.
- **Kitapta arama** (EPUB + PDF), **dipnot penceresi** (EPUB: dipnota dokununca bölüm değiştirmeden küçük pencerede), **hızlı sözlük** (iOS/Mac: sistem sözlüğü; Android: cihazdaki sözlük uygulaması; yoksa yapay zekâ açıklaması)
- **Sayfalar arası vurgu:** bir sayfada kelime/cümle seçip **"Buradan başla"** de (başlangıç turuncu işaretli kalır), sayfayı çevir, bitireceğin yeri seçip **"Burada bitir"** de; arası tek vurgu olur (EPUB'da aynı bölüm içinde, PDF'te en çok 20 sayfa)
- **Yapay zekâ içgörüleri:** vurgular listesinde bölümlerin yanında ✨ ile ayrı görünen içgörüler; "Bu bölümün içgörülerini çıkar" düğmesiyle ya da bölüm pekiştirmedeki ana nokta/kavramlara "Vurgulara ekle" diyerek eklenir. Senin vurgularından ayrıdır: günün vurgusu, kitap karnesi özeti ve vurgu sentezi onları saymaz, dışa aktarmada "yapay zekâ içgörüsü" diye etiketlenir
- **Çalışma → tekrar kartları:** bölüm pekiştirmedeki kavramlar, soru-cevap kartları ve quizde yanlış yaptığın sorular tek dokunuşla kelime defterindeki Leitner kutularına eklenir (aynı soru iki kez eklenmez)
- **Telaffuz 🔊:** kelime kartında, kelime detayında ve açıklama panelinde kelimeyi (ve bağlam cümlesini) sistem sesiyle, dili bağlamdan tahmin ederek okur
- **Yer imi simgesi** konumda yer imi varsa dolu görünür; **sohbet yanıtını nota kaydet**: yanıt, bulunduğun bölüm/sayfaya not olarak yer imlerine girer
- **Okuma takvimi:** istatistiklerde son 52 haftanın her günü için GitHub tarzı ısı haritası
- **Karakter ve ilişki haritası:** okuduğun yere kadar karakterler/kavramlar ve ilişkileri; yapay zekâ yalnızca düğüm-kenar listesi verir, yerleşim ve çizim uygulamada yapılır (kaydır, yakınlaştır, düğüme dokun)
- **Bugünkü kelimelerle hikâye:** kelime defterinde tekrarı gelen 15'e kadar kelimeyi içeren, kalın işaretli mini hikâye + çevirisi
- **Aradan sonra hatırlatma:** kitaba 3+ gün sonra dönünce "Kaldığın yeri 3 cümleyle hatırlat" önerisi (spoiler'sız)
- **Yıllık kitap hedefi:** İstatistiklerde "Bu yıl X / Y kitap" ve bitirilen kitaplar listesi
- **Kelime ipuçları:** ekrandaki paragraflarda zor kelimelerin üstüne küçük `<ruby>` karşılığı (yoğunluk: az/orta/çok); çeviriyi okumayı bölmeden yapar, gizlenebilir/silinebilir (EPUB)
- **Biyonik okuma**, **satır odaklayıcı**, **paragraf odaklama** (okunan paragraf dışını soldurur) ve **akıllı pacer** (okuma hızına uyarlanan otomatik akış): ayarlardan / okuyucudan açılır (EPUB)
- **Kitap ritimli odak oturumu:** "Bu bölümü bitir", "2 bölüm oku", "10/20 sayfa oku" veya dakika bazlı Pomodoro (iOS/Mac, Android, Linux)
- **Bölüm sonu nefes anı & okuma günlüğü:** bölüm sonunda duygu etiketi + kısa izlenim (`journal.json` ile Google Drive senkronlu); Kitap Karnesi'nde ve kapanış özetinde görünür
- **Sıkılmadan okuma** (EPUB; Ayarlar → Sıkılmadan okuma'dan tek tek kapatılabilir):
  - **Zorlanma önerisi:** okuma hızı ve konum hareketlerinden göz gezdirme (alışılmış hızın 2,5 katı), sık geri dönme (3 dk'da 3+ kez) ya da etkinken çok yavaş ilerleme fark edilince küçük bir bant: *Sadeleştir* (ekrandaki paragrafları sade anlatır), *Özetle*, *Dinle*. En fazla 8 dk'da bir, oturumda en çok 3 kez
  - **Bölüm başında yönlendirici sorular:** yeni bir bölüme başlarken "aklında tutman için 3 soru" önerisi; dokununca spoiler içermeyen sorular hazırlanır (dokunmadan yapay zekâ çağrılmaz)
  - **Okurken ara soru:** ~3 / 6 / 12 sayfada bir, az önce okunan kısımdan tek bir hatırlama sorusu; cevabı göster, istersen tek dokunuşla FSRS tekrar kartı yap
  - **İyi bırakma yeri:** süreli odak oturumunun son 2 dakikasında sonraki sahne arası (`***`, `⁂`, `<hr>`, başlık) ya da bölüm sonu ne kadar uzakta söylenir: süre içindeyse "orada bırak", biraz ötedeyse "N dk uzat", çok uzaksa "yer imi bırak"
- **Defterdeki kelimeler metinde** (EPUB; Ayarlar → Sıkılmadan okuma'dan kapatılabilir): kelime defterindeki kelimeler okuduğun kitapta geçince altı silik noktalı çizilir (*run → ran*, *hope → hoping*, *kitap → kitabını* gibi çekimler dahil). Dokununca önce "Hatırlıyor musun?" diye ilk gördüğün cümleyi gösterir, sonra anlamı açar; **Hatırladım / Unuttum** cevabı FSRS'e gerçek tekrar olarak işlenir. Kelime kartında "3 kitapta, 7 bölümde karşına çıktı" yazar. Yapay zekâ çağrısı yapmaz, çevrimdışı çalışır
- **"Vaktim var" seçicisi:** kitaplıkta ~10 / ~20 / ~45 dk seçerek sıradaki bölüm süresi vaktine uyan kitapları öne çıkarma
- **Kitap karnesi:** kitabı bitirince (ya da kitaplıkta uzun basınca) okuma süresi, gün/oturum, vurgu-not-kelime-kart sayıları ve vurgularından yapay zekâ kapanış özeti
- **Günün vurgusu:** kitaplıkta her gün eski bir vurgu; kitapta aç ya da **alıntı kartı** (kitap adı, yazar, okuma temasıyla görsel) olarak paylaş
- **PDF kenar kırpma:** sayfa kenarlarındaki boş beyaz boşluğu belgeden örnekleyip tek ayarla kırpar
- **Web adresinden ekle:** adresi yapıştır (Android'de tarayıcıdan Paylaş ile de olur). Bağlantı **PDF ya da EPUB** ise dosya olduğu gibi kitaplığa alınır (tür, uzantıya değil içeriğe bakılarak anlaşılır; arXiv gibi sitelerin doğrudan PDF bağlantıları dahil); web sayfasıysa metni ayıklanıp tek bölümlük kitap olarak eklenir, çeviri/vurgu/sohbet araçlarının hepsi çalışır
- **Vurgudan tekrar kartı:** vurgu ekranında "Bu vurgudan kart yap" yapay zekâ ile soru/cevap kartı üretir ve kelime defterindeki Leitner kutularında tekrar edilir
- **Kitaplık:** sıralama (son okunan, eklenme, başlık, yazar, ilerleme) ve bozuk başlık/yazarı düzenleme (diğer cihazlara senkronlanır)
- **Tipografi ve tema:** hizalama (kitaba göre/sola/iki yana), tireleme, sistem açık/koyu görünümüyle otomatik tema eşleme
- **Eleştirel okuma:** seçili pasaj için iddia, örtük varsayımlar ve karşı argümanlar
- **Konum uyarısı:** başka cihazda daha yeni/farklı bir konum varsa senkron sessizce üzerine yazmaz; okuyucuda "Diğer cihazda kaldığın yer · Oraya geç / Burada kal" sorulur
- **Görsel büyütme** (EPUB): görsele dokununca tam ekran, iki parmakla yakınlaştırma, çift dokunmayla büyütme
- **Yapay zekâ kısayolları:** "Şimdiye kadar ne oldu?", karakter/kavram rehberi ve seçili kelime için "Kim/Ne bu?" (hepsi yalnızca okuduğun kısma dayanır, spoiler yok); vurgular ekranında etikete göre süzüp yapay zekâ ile sentez
- **Sesli okuma uyku zamanlayıcısı:** 15/30/45/60 dk ya da bölüm sonunda durdur
- **Atlama çubuğu:** içindekiler/yer imi/vurgu/arama/dipnot ile bir yere atlayınca "Kalıcı olsun mu?" sorulur; "Geri dön" atlamadan önceki yere götürür (kitap kapansa da saklanır, çubuk sürüklenebilir)
- **Aralıklı tekrar (FSRS-4.5):** kelime/kart tekrarı gerçek bir zamanlayıcıyla; düğmelerin altında bir sonraki aralık görünür. Eski cihazlar için `box`/`dueAt` güncel tutulur; aralık ≥16 gün olan kelime dil öğrenme modunda "bilinen" sayılır
- **Seri ve koleksiyonlar:** EPUB'dan (Calibre / EPUB 3) seri otomatik okunur; kitaplıkta seri/koleksiyon süzgeci, bilgileri düzenlemede elle atama, "seride sıradaki"
- **Konum çakışması:** diğer cihazda farklı yerdeysen iki konum (bölüm/sayfa, yüzde, cihaz, zaman, kısa metin) yan yana gösterilir: Oraya geç / Oraya geç + buraya yer imi / Burada kal
- **Hız okuma (RSVP):** kelimeler tek tek odak harfi etrafında, ayarlanabilir WPM; noktalamada bekler, bölüm/sayfa sonunda devam eder, konumu kaydeder
- **Zengin alıntı kartları:** çoklu şablon, yazı tipi/arka plan seçenekleri ve kitap/yazar bilgisiyle paylaşılabilir görsel
- **Dil öğrenme modu:** CEFR seviyesine göre zor kelime ipuçları (otomatik), "biliyorum" ile bilinen kelimeleri eleme (`known-words.json` ile senkron), ipucuna dokunup deftere ekleme
- **Teknik kitap araçları (AI / OS / donanım):**
  - **Kod bloğu koruması, analizi ve dil dönüştürücü (EPUB):** `<pre><code>` blokları monospace font ve kutuyla korunur; tek dokunuşla **Kopyala**, **İzle** (adım adım trace + karmaşıklık/donanım maliyeti), **Dönüştür** (sözde kodu / C'yi çalıştırılabilir Python/PyTorch, Rust, C++20, Go veya TypeScript'e çevir) ve **📌 Sabitle**
  - **Şekil / tablo / kod sabitleme (Pin-to-Screen):** EPUB görsel büyütmeden, tablolardan, kod bloklarından veya PDF kırpmadan sürüklenebilir, katlanabilir sabit referans kartı
  - **PDF Vision kırpma:** PDF'te diyagram, devre şeması veya LaTeX formülünü dikdörtgenle kırpıp doğrudan Claude/Gemini Vision'a sorma (**Diyagramı anlat**, **Formülü örnekle çöz**, **Özel soru**) ya da ekrana sabitleme
  - **arXiv / 2 sütunlu akademik PDF modu:** 2 sütunlu makalelerde `Sol Üst → Sol Alt → Sağ Üst → Sağ Alt` (~%10 örtüşmeli) akıllı sütun adımlama
  - **Aynı kitapta bölünmüş referans bölmesi (EPUB & PDF):** ana metni okurken aynı kitabın eklerini, tablo/kaynakça veya başka bir bölümünü/sayfasını bağımsız yan/alt bölmede açık tutma
  - **Örnekle izle (Trace):** seçili algoritma/mekanizma için küçük somut verilerle adım adım yürütme kısayolu
  - **Feynman modu:** Bölüm Pekiştirme içinde kendi cümlelerinle açıklama, teknik doğruluk değerlendirmesi ve eksikleri tek dokunuşla FSRS tekrar kartına ekleme
  - **Teknik kavram kartları ve kitaplar arası bilgi ağı:** kısaltmalar, algoritmalar ve ön koşul bağlantıları + **"İlk tanıma git"** + diğer kitaplardaki ilgili kart/vurgu/günlük eşleşmeleri ve birden fazla kitapta ortak geçen kavramların **Kitaplar arası bilgi ağı**
  - **İçindekiler süre & teknik yoğunluk haritası (EPUB):** her bölümün yanında okuma hızına göre tahmini süre (`~X dk`) ve kod/tablo/şekil/formül yoğunluğu yüksek bölümlerde `⚡ Yoğun` etiketi
  - **Sesli okuma teknik filtresi:** sesli okumada kod bloklarını, URL'leri ve `[12]` / `(Vaswani et al., 2017)` akademik atıflarını otomatik atlama
  - **Obsidian / Logseq zengin Markdown dışa aktarma:** Kitap Karnesi'nden YAML frontmatter, okuma istatistikleri, `[[Kavram]]` wiki-linkli kavram kartları ve bölüm bazlı okuma günlüğü + vurguları `.md` olarak dışa aktarma
- **Kitap kartları:** karakter/yer/kavram/kurum kartları yapay zekâyla çıkarılır; spoiler korumalı (yalnızca okuduğun yere kadar), düzenlenebilir ve senkronlanır (`bookcards.json`)
- Çeviri düzeni: altında, yan yana veya **yerine** (orijinal gizlenir, ikona dokununca orijinal görünür; EPUB)
- Kelime defteri: Leitner (0–5 kutu) aralıklı tekrar, Anki uyumlu `.txt` dışa aktarma

**İstatistik ve hatırlatmalar**
- Aktif okuma süresi, okuma hızı, seri, süre/sayfa grafikleri, bitiş tahmini
- Günlük okuma ve kelime tekrarı bildirimleri
- Ana ekran widget'ı (son kitap, ilerleme, günlük hedef)

**Senkronizasyon**
- **Yüzdeli durum göstergesi:** önce veri dosyalarının, sonra yüklenen kitapların yüzdesi (kitaplıktaki bulut simgesinde ve Ayarlar'da); buluttaki bir kitap indirilirken de yüzde görünür
- Google Drive `appDataFolder` (yalnızca `drive.appdata` kapsamı), OAuth 2.0 + PKCE
- Kayıt bazlı `updatedAt` birleştirme ve silme için mezar taşı (tombstone) kuralları

## Proje Yapısı

```
smart-reader/
├── ios/                         # iOS uygulaması
│   ├── Reader.xcodeproj
│   ├── Reader/
│   │   ├── AI/                  # Claude/Gemini istemcileri, istemler, sohbet, çalışma modu
│   │   ├── EPUB/                # container.xml → OPF → spine ayrıştırma, ZIP okuma/yazma
│   │   ├── Models/              # Kitap, vurgu, yer imi, kelime, ilerleme, bildirim
│   │   ├── Speech/              # Gemini TTS ve konuşma denetimi
│   │   ├── Sync/                # Google OAuth ve Drive senkronu
│   │   └── Views/               # SwiftUI ekranları
│   ├── ReaderWidget/            # iOS widget
│   └── Config/                  # Info.plist ve entitlements
├── android/                     # Android uygulaması (ayrıntı: android/README.md)
├── linux/                       # Linux uygulaması, Flutter (ayrıntı: linux/README.md)
├── SYNC.md                      # Senkron biçimi (iOS ve Android için bağlayıcı sözleşme)
└── ANDROID_PROMPT.md            # Android portu için hazırlanan görev tanımı
```

## Derleme

### iOS
1. `ios/Reader.xcodeproj` dosyasını Xcode ile aç.
2. `ios/Config/` altındaki entitlements ve Info.plist değerlerini kendi geliştirici hesabına göre ayarla (bundle ID, App Group, Google istemci kimliği).
3. `Reader` şemasını seç ve iPad simülatöründe/cihazda çalıştır (iOS 17.0+).

### Linux
```bash
cd linux && flutter run -d linux
```
Ayrıntılar ve Google Drive kurulumu için [`linux/README.md`](linux/README.md).

### Android
Android Studio ile `android/` klasörünü aç veya komut satırından:

```bash
cd android
./gradlew assembleDebug testDebugUnitTest
```

Ayrıntılar, Google girişi kurulumu ve aşama notları için [`android/README.md`](android/README.md) dosyasına bak.

## Yapılandırma

- **API anahtarları:** Claude ve Gemini anahtarları koda gömülmez; uygulamada **Ayarlar** ekranından girilir. iOS'ta Keychain, Android'de `EncryptedSharedPreferences` içinde saklanır.
- **Google Drive senkronu:** Google Cloud Console'da `drive.appdata` kapsamlı bir OAuth projesi gerekir. iOS için *iOS* tipi, Android için paket adı + SHA-1 ile *Android* tipi istemci kimliği oluşturulur (bkz. [`SYNC.md`](SYNC.md)).
- **Senkronlanmayanlar:** API anahtarları, günlük hedef/hatırlatma ayarları, LLM ve çeviri önbellekleri ile ekrana özgü okuma ayarları (tema, yazı tipi vb.) cihazda kalır.

## Not

Bu proje kişisel kullanım içindir; mağazada yayımlanması planlanmamıştır. Birlikte gelen Bookerly yazı tipi dosyaları kendi lisanslarına tabidir.

## Mac

iPad uygulaması Mac Catalyst ile Mac'te de çalışır (aynı kod tabanı). Xcode'da hedef olarak **My Mac (Mac Catalyst)** seçilir; imza için Apple geliştirici hesabı gerekir. Klavye: **→ / Boşluk / Page Down** ileri, **← / Shift+Boşluk / Page Up** geri (okuyucuya tıklayınca). Kalem modu Mac'te gizlidir; fareyle metin seçip vurgulama aynen çalışır.
