# Senkron biçimi (v1)

iOS ve ileride Android aynı biçimi kullanır. Veri, kullanıcının Google Drive hesabındaki
**uygulamaya özel gizli klasörde** (`appDataFolder`) saklanır. İzin kapsamı yalnızca
`https://www.googleapis.com/auth/drive.appdata`.

## Kimlik doğrulama
OAuth 2.0 + PKCE (S256), gizli anahtarsız genel istemci. iOS: iOS tipi istemci kimliği,
geri dönüş `com.googleusercontent.apps.<kimlik>:/oauth2redirect`. Android için Google Cloud'da
ayrıca "Android" tipi bir istemci (paket adı + SHA-1) oluşturulur. `access_type=offline`,
yenileme anahtarı cihazda güvenli depoda tutulur.

## Kitap kimliği
Aynı kitabı iki cihazda eşlemek için kimlik içerikten türetilir:

* **EPUB:** OPF dosyasının (container.xml'in gösterdiği paket dosyası) ham baytlarının SHA-256'sı.
* **PDF:** dosyanın ilk 2 MiB'ı + dosya boyutunun ondalık metni (ör. `"1234567"`) art arda eklenip SHA-256.
* Özetin ilk 16 baytı alınır; bayt 6'nın üst yarısı `0x5`, bayt 8'in üst iki biti `10` yapılır
  (UUID sürüm 5 / RFC 4122 varyantı). Metin hâli **büyük harfli** UUID'dir
  (`XXXXXXXX-XXXX-5XXX-[89AB]XXX-XXXXXXXXXXXX`).

## Dosyalar
Hepsi UTF-8 JSON, tarihler ISO-8601 (`2026-11-06T01:30:00Z`), anahtarlar sıralı.

| Dosya | İçerik | Birleştirme |
|---|---|---|
| `highlights.json` | `{version, items:[Highlight], deleted:{id: tarih}}` | Kayıt başına `updatedAt` (yoksa `createdAt`) yeni olan kazanır. `deleted` damgası kayıttan yeniyse kayıt silinir. |
| `vocab.json` | `{version, items:[VocabEntry], deleted:{id: tarih}}` | Aynı kural (`updatedAt`, yoksa `addedAt`). |
| `bookmarks.json` | `{version, items:[Bookmark], deleted:{id: tarih}}` | Aynı kural (`updatedAt`, yoksa `createdAt`). |
| `progress.json` | `{version, books:{kitapId:{position, scrollFraction, progress, updatedAt, device?, snippet?}}}` | `updatedAt` yeni olan kazanır. İstemci, yerelde okunmuş bir kitapta uzak konum anlamlı farklıysa (bölüm/sayfa değişmiş ya da %5'ten fazla kaymış) konumu **sessizce uygulamaz**, kullanıcıya sorar; "Burada kal" yerel konuma yeni `updatedAt` verir. `position`: EPUB'da bölüm (spine) indeksi, PDF'te sayfa indeksi (0'dan). `scrollFraction`: EPUB bölümü içinde 0..1. |
| `reading-log.json` | `{version, entries:[{day, bookID, device, seconds, words, sessions}]}` | Anahtar `day\|bookID\|device`. Aynı anahtarda büyük `seconds` kazanır (sayaç yalnızca artar). Toplamlarda tüm cihazlar toplanır. |
| `library.json` | `{version, items:[LibraryEntry], deleted:{kitapId: tarih}}` | Kayıt başına `updatedAt` yeni olan kazanır (`updatedAt` = etiketlerin ya da başlık/yazarın son değişimi, yoksa `addedAt`; yeni olan kayıttaki başlık, yazar ve etiketler uygulanır). `deleted` damgası kayıttan yeniyse kitap her cihazdan kaldırılır. |
| `book-<KİTAPID>.epub` / `.pdf` | Kitabın kendisi (kimlik büyük harfli UUID) | Yoksa yükle; başka cihazda kitaba dokununca indir. EPUB, açılmış klasörden yeniden paketlenebilir (`mimetype` ilk girdi, sıkıştırmasız). |
| `cover-<KİTAPID>.jpg` | Kapak | Yoksa yükle; kapağı olmayan cihaz indirir. |
| `known-words.json` | `{version, items:[KnownWord], deleted:{id: tarih}}` | Kayıt başına `updatedAt` kuralı (dil öğrenme modunda "bildiğim kelimeler"). |
| `bookcards.json` | `{version, items:[BookCard], deleted:{id: tarih}}` | Kayıt başına `updatedAt` kuralı (kitap içi bilgi kartları: kişi, yer, kavram). |
| `journal.json` | `{version, items:[JournalEntry], deleted:{id: tarih}}` | Kayıt başına `updatedAt` kuralı (bölüm sonu okuma günlüğü notları ve hisleri). |
| `encounters.json` | `{version, items:[VocabEncounter], deleted:{id: tarih}}` | Kayıt başına `updatedAt` kuralı (defterdeki kelimelerin hangi kitapta, hangi bölümlerde karşılaşıldığı). |
| `settings.json` | `updatedAt` + ayarlar | `updatedAt` yeni olan kazanır. **Yalnızca `highlightColor` uygulanır**; tema, yazı tipi/boyutu, satır aralığı, kenar boşluğu, kolon ve okuma modu cihaza özeldir (ekranlar farklı), dosyada yer alsa da diğer cihaza uygulanmaz. |

Her senkronda sıra: uzak dosyayı indir → yerelle birleştir → yereli güncelle → birleşik sonucu,
uzaktakinden farklıysa yükle. Yerelde bulunmayan kitaplara ait uzak kayıtlar silinmez, korunur.

### LibraryEntry
`id, title, author, kind(epub|pdf), addedAt, updatedAt, tags?, chapterWords?, pagesTotal?`.
Yerelde olmayan kayıt kitaplıkta "bulutta" (indirilmemiş) olarak görünür; dokununca `book-<id>.<kind>` indirilir.
Kitabı yalnızca bir cihazdan kaldırmak `library.json`'a dokunmaz (kitap "bulutta" kalır). "Her yerden sil"
`deleted[id]` damgası koyar ve Drive'daki `book-*`/`cover-*` dosyalarını siler. Kitap sonradan yeniden eklenirse `deleted` kaydı düşer.
Büyük dosyalar Drive'a *resumable* yükleme (`uploadType=resumable`) ile gönderilir. Dosya adları sorgu için sayfalanarak (`nextPageToken`) listelenir.

### Opsiyonel alanlar (v1 ile geriye uyumlu)
Eski istemciler bilmedikleri alanları yok sayar; yeni istemciler alan yoksa varsayılan davranır.

* **VocabEntry:** `stability` (gün, FSRS kararlılığı), `difficulty` (1–10), `lastReview` (ISO tarih). FSRS-4.5 kullanan istemciler bunları yazar; `box` ve `dueAt` her zaman güncel tutulur (eski istemciler yalnızca onları kullanır). Alan yoksa kararlılık `box`'tan türetilir: `[0.4, 1, 3, 7, 16, 35][box]` gün.
* **LibraryEntry:** `series` (metin), `seriesIndex` (sayı), `collections` (metin listesi). Değişiklikte `updatedAt` yenilenir.
* **progress.json kaydı:** `device` (insan okunur cihaz adı, ör. "iPad", "Pixel", "Linux") ve `snippet` (o konumdaki ≤120 karakterlik metin). Okuma konumu çakışmasında ("Diğer cihazda kaldığın yer") iki konumu karşılaştırmak için gösterilir.

### KnownWord
`id` (`<dil>:<kelime küçük harf>`), `lang` (`en`, `de`…), `word`, `updatedAt`. Silme: `deleted[id]`.

### BookCard
`id` (UUID), `bookID`, `name`, `kind` (`person|place|concept|org|other`), `aliases?` (metin listesi), `summary` (okunan yere kadar), `firstChapter?` (EPUB bölüm indeksi) / `firstPage?` (PDF sayfa indeksi, 0'dan), `asOfChapter?` / `asOfPage?` (özetin yazıldığı konum), `createdAt`, `updatedAt`. Okuyucu, yalnızca `firstChapter`/`firstPage`'i okunan konumdan ileride olmayan kartları gösterir (spoiler koruması).

### JournalEntry
`id` (UUID), `bookID`, `chapter` (0'dan bölüm/sayfa indeksi), `chapterTitle`, `mood?` (isteğe bağlı kısa duygu etiketi/emoji), `note` (okurun bölüm sonu 1-2 cümlelik izlenimi), `createdAt`, `updatedAt`. Silme: `deleted[id]`. Eski istemciler `journal.json` dosyasını yok sayar.

### VocabEncounter
`id` (`<kelimeId>|<kitapId>`, büyük harf), `vocabID`, `bookID`, `chapters` (0'dan bölüm indeksleri, sıralı, tekrarsız), `updatedAt`. Bir kelime ekranda 1,5 sn görünür kalınca o bölüm eklenir; aynı bölüm yeniden okununca kayıt değişmez. `VocabEntry` içinde değil ayrı dosyada tutulur: "göründü" bilgisi, başka cihazda yapılmış daha eski damgalı bir tekrarın üzerine yazmasın. Eski istemciler dosyayı yok sayar.

### Highlight
`id, bookID, bookTitle, text, note, color(yellow|green|blue|pink|orange), style?(highlight|underline|wavy; yoksa highlight), kind?(boşsa kullanıcı vurgusu; "insight" ise yapay zekâ içgörüsü: yalnızca bölüm/sayfa konumu taşır, metinde işaretlenmez), createdAt, updatedAt, location`
ve konum: EPUB için `chapter` + `start`/`end` (bölümün **temiz metni** içindeki karakter aralığı;
`script/style` ve çeviri blokları hariç, tüm metin düğümleri sırayla birleştirilir),
PDF için `page` + `rects` (`[x, y, genişlik, yükseklik]`, sayfa koordinatı, sol-alt orijin).

### Bookmark
`id, bookID, bookTitle, snippet, location, createdAt, updatedAt` ve konum: EPUB için `chapter` + `fraction` (0..1), PDF için `page` (0'dan).

### VocabEntry
`id, word, gloss, explanation, paragraph, bookID, bookTitle, addedAt, box(0-5), dueAt, reviews, updatedAt, kind?`.
`kind` boşsa kelime kartı; `"card"` ise vurgudan üretilmiş soru/cevap kartıdır (`word` = soru, `explanation` = cevap + kaynak alıntı, `paragraph` boş).

## Senkronlanmayanlar
Günlük hedef ve hatırlatma ayarları, API anahtarları (Claude/Gemini), LLM önbelleği, çeviri önbelleği.
