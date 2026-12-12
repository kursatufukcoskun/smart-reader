# Smart Reader — Linux

Aynı uygulamanın Linux sürümü (Flutter). iPad/Android sürümleriyle aynı Google Drive senkron biçimini ([`../SYNC.md`](../SYNC.md)) kullanır; kitaplık, vurgular, yer imleri, kelime defteri, okuma ilerlemesi ve okuma günlüğü cihazlar arasında eşlenir.

## Mimari

| Katman | Dosyalar |
|---|---|
| EPUB okuyucu | Gömülü Chromium (CEF, `webview_cef`) içinde Android'le **aynı JS** (`assets/reader_base.js`) + masaüstü tamamlayıcısı (`assets/reader_desktop.js`). Vurgu, çeviri, kelime ipucu, biyonik okuma, satır odaklayıcı, arama, dipnot, görsel büyütme bu sayede aynen çalışır. |
| PDF okuyucu | `pdfrx` (PDFium): metin seçimi, vurgu (sayfa + dikdörtgenler), yer imi, arama, sayfa çevirisi, sohbet |
| Veri | `lib/model/` — `SYNC.md` ile birebir JSON, kayıt başına `updatedAt` + silme mezar taşları |
| Senkron | `lib/sync/` — OAuth 2.0 PKCE + loopback (masaüstü istemcisi), Drive `appDataFolder` |
| Yapay zekâ | `lib/ai/` — Claude ve Gemini (akışlı), Android ile aynı istemler ve önbellek |

## Derleme ve çalıştırma

```bash
cd linux
flutter pub get
flutter run -d linux          # ya da: flutter build linux --release
flutter test
```

İlk derlemede CEF (~300 MB) otomatik indirilir. Gerekenler: `clang cmake ninja gtk3` ve Flutter Linux araçları (`flutter doctor`).

Geliştirme kısayolu: `SMART_READER_OPEN=/yol/kitap.epub flutter run -d linux` kitabı açılışta içe aktarıp açar.

## Kurulum

- **API anahtarları:** Ayarlar ▸ Yapay zekâ. Anahtarlar `~/.local/share/com.kursat.smart_reader/Reader/secrets.json` içinde (0600) saklanır.
- **Google Drive senkronu:** Google Cloud Console'da (proje: `drive.appdata` kapsamı etkin) **"Masaüstü uygulaması"** tipinde bir OAuth istemcisi oluştur; kimliği ve gizli anahtarı Ayarlar ▸ Senkronizasyon'a gir. Giriş tarayıcıda açılır, yönlendirme `http://127.0.0.1:<port>`'a döner.
- **Sesli okuma ve telaffuz 🔊:** `espeak-ng` ya da `speech-dispatcher` kuruluysa çalışır; Gemini sesi için `mpv`, `ffplay` ya da `paplay` gerekir.

## Linux'a özgü ek özellikler

- **Sesli okuma çubuğu:** EPUB ve PDF'te paragraf paragraf okuma, okunan paragrafın işaretlenmesi, hız, uyku zamanlayıcısı, gerekirse çevirerek okuma. Motor: sistem sesi (`espeak-ng`/`spd-say`) ya da Gemini (önbellekli, aylık bütçeli; çalmak için `mpv`/`ffplay`/`paplay`).
- **Odak modu (Pomodoro):** okuyucuda süre seç; çalışırken arayüz sadeleşir, bitince `notify-send` bildirimi, oturum özeti ve isteğe bağlı yapay zekâ özeti. Oturumlar İstatistikler'e yansır.
- **Aralıklı tekrar (FSRS-4.5):** kelime/kart tekrarı artık gerçek bir zamanlayıcıyla; düğmelerde bir sonraki aralık görünür. Eski cihazlar için `box`/`dueAt` güncel tutulur.
- **Gözden geçir:** dönemin vurgularının yapay zekâ özeti (önceki kitaplardan bağlantılarla), FSRS'li "hatırla" destesi, zayıf kalanlardan toplu kart üretimi.
- **Okuma önerileri:** bitirdiklerin ve vurgularından benzer / farklı / zorlayıcı öneriler, okuma listesi.
- **Seri ve koleksiyonlar:** Calibre ve EPUB 3 seri bilgisi içe aktarmada okunur; serilere göre gruplama, "sıradaki kitap", elle koleksiyonlar.

> Senkron notu: `stability`/`difficulty`/`lastReview` (kelime kartları) ve `series`/`seriesIndex`/`collections` (kitaplık) isteğe bağlı yeni alanlardır. iOS ve Android bunları yok sayar; o cihazlar bir kaydı kendileri güncellerse bu alanlar o kayıtta düşebilir (kart ilk tekrarda kutudan yeniden türetilir).

## Android'e göre eksikler

Ana ekran widget'ı, zamanlanmış bildirim hatırlatmaları, kalem (stylus) modu, PDF kenar kırpma ve PDF'te kalemle çizim henüz yok (kalem modu bilerek yapılmadı).
