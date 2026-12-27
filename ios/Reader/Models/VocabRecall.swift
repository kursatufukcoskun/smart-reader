import Foundation
import SwiftUI

/// Defterdeki bir kelimenin bir kitapta hangi bölümlerde karşılaşıldığı (senkronlanır: encounters.json).
/// Kelime kaydından ayrı tutulur: yalnızca "göründü" bilgisi, başka cihazda yapılmış bir tekrarın üzerine yazmasın.
struct VocabEncounter: Identifiable, Codable, Hashable {
    /// "<kelimeId>|<kitapId>" (büyük harf)
    var id: String
    var vocabID: String
    var bookID: String
    var chapters: [Int]
    var updatedAt: Date
    var stamp: Date { updatedAt }
}

@MainActor
final class EncounterStore: ObservableObject {
    @Published private(set) var items: [VocabEncounter] = []
    private(set) var deleted: [String: Date] = [:]
    private var saveTask: Task<Void, Never>?
    private var url: URL { Paths.base.appendingPathComponent("encounters.json") }
    private var deletedURL: URL { Paths.base.appendingPathComponent("encounters-deleted.json") }

    init() { load() }

    /// Aynı bölüm yeniden okununca sayı artmaz.
    func record(_ vocabID: UUID, bookID: UUID, chapter: Int) {
        let id = "\(vocabID.uuidString)|\(bookID.uuidString)"
        if let i = items.firstIndex(where: { $0.id == id }) {
            guard !items[i].chapters.contains(chapter) else { return }
            var e = items[i]
            e.chapters = (e.chapters + [chapter]).sorted()
            e.updatedAt = Date()
            items[i] = e
        } else {
            items.append(VocabEncounter(id: id, vocabID: vocabID.uuidString, bookID: bookID.uuidString, chapters: [chapter], updatedAt: Date()))
        }
        scheduleSave()
    }

    /// "3 kitapta, 7 bölümde karşına çıktı"; henüz yalnızca bir yerde görüldüyse nil.
    func summary(_ vocabID: UUID) -> String? {
        let mine = items.filter { $0.vocabID == vocabID.uuidString && !$0.chapters.isEmpty }
        let chapters = mine.reduce(0) { $0 + $1.chapters.count }
        guard chapters >= 2 else { return nil }
        return mine.count > 1 ? "\(mine.count) kitapta, \(chapters) bölümde karşına çıktı" : "\(chapters) bölümde karşına çıktı"
    }

    func replaceFromSync(items: [VocabEncounter], deleted: [String: Date]) {
        self.items = items
        self.deleted = deleted
        save()
    }

    private func load() {
        if let data = try? Data(contentsOf: url), let decoded = try? JSONDecoder().decode([VocabEncounter].self, from: data) {
            items = decoded
        }
        if let d = try? Data(contentsOf: deletedURL), let m = try? JSONDecoder().decode([String: Date].self, from: d) {
            deleted = m
        }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            if Task.isCancelled { return }
            self?.save()
        }
    }

    func save() {
        if let data = try? JSONEncoder().encode(items) { try? data.write(to: url, options: .atomic) }
        if let data = try? JSONEncoder().encode(deleted) { try? data.write(to: deletedURL, options: .atomic) }
    }
}

/// Okurken altı çizilecek defter kelimeleri.
@MainActor
final class VocabRecall {
    private var langs: [String: String?] = [:]

    private func lang(of e: VocabEntry) -> String? {
        let key = "\(e.id)|\(e.paragraph.count)"
        if let cached = langs[key] { return cached }
        let l = LanguageDetect.detect(String((e.paragraph + " " + e.word).prefix(600)))?.rawValue
        langs.updateValue(l, forKey: key)
        return l
    }

    /// [[id, kelime], …]. Soru/cevap kartları ve iyice pekişmiş (kutu 5, vadesi gelmemiş) kelimeler gösterilmez;
    /// başka dilden kelimeler (ör. Almanca kitapta İngilizce "die") elenir.
    func words(for entries: [VocabEntry], bookID: UUID, bookLang: String?) -> [[String]] {
        entries.compactMap { e -> [String]? in
            let w = e.word.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !e.isCard, !w.isEmpty, e.box < 5 || e.isDue else { return nil }
            if let bookLang, e.bookID != bookID, let l = lang(of: e), l != bookLang { return nil }
            return [e.id.uuidString, w]
        }
    }

    /// linux/assets/reader_vocab.js ile birebir aynı (linux/test/vocab_recall_test.dart karşılaştırır).
    static let script = #"""
// Defterdeki kelimeler metinde: kelime defterindeki kelimelerin (çekimli hâlleriyle) altını silik noktalı çizer.
// Bu betik üç platformda birebir aynıdır (linux/test/vocab_recall_test.dart karşılaştırır):
// linux/assets/reader_vocab.js, android VocabRecall.kt, ios VocabRecall.swift.
(function () {
  if (window.__llmVoc) return;
  window.__llmVoc = true;
  function post(m) {
    if (typeof window.LlmBridge === 'function') window.LlmBridge(JSON.stringify(m));
    else if (window.AndroidBridge && window.AndroidBridge.postMessage) window.AndroidBridge.postMessage(JSON.stringify(m));
    else if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.llm) window.webkit.messageHandlers.llm.postMessage(m);
  }
  var SKIP = '.llm-tr, script, style, #llm-end, rt, ruby, a, code, pre, #llm-lb, #llm-ruler, .llm-code-bar, .llm-tbl-pin, #llm-pin-dock, .llm-voc, .llm-anchor';
  var BLOCK = 'p,li,blockquote,h1,h2,h3,h4,h5,h6,dd,dt,figcaption,td,div';
  var IRREGULAR = ('go went gone|run ran running|see saw seen|take took taken|give gave given|come came coming|get got gotten getting|' +
    'know knew known|think thought|find found|tell told|become became|leave left|feel felt|bring brought|begin began begun beginning|' +
    'keep kept|hold held|write wrote written|stand stood|hear heard|mean meant|meet met meeting|lead led|understand understood|' +
    'speak spoke spoken|spend spent|grow grew grown|win won winning|teach taught|catch caught|buy bought|build built|send sent|fall fell fallen|' +
    'sell sold|fight fought|seek sought|throw threw thrown|draw drew drawn|break broke broken|drive drove driven|rise rose risen|arise arose arisen|' +
    'choose chose chosen|wear wore worn|bear bore borne|tear tore torn|swear swore sworn|eat ate eaten|sing sang sung|ring rang rung|sink sank sunk|' +
    'drink drank drunk|shrink shrank shrunk|swim swam swum swimming|spring sprang sprung|fly flew flown|blow blew blown|lie lay lain lying|' +
    'hide hid hidden|bite bit bitten|shake shook shaken|forsake forsook forsaken|steal stole stolen|freeze froze frozen|weave wove woven|' +
    'forget forgot forgotten forgetting|forgive forgave forgiven|forbid forbade forbidden forbidding|strive strove striven|thrive throve thriven|' +
    'sleep slept|sweep swept|weep wept|creep crept|leap leapt|deal dealt|dwell dwelt|kneel knelt|bend bent|lend lent|bind bound|wind wound|grind ground|' +
    'cling clung|fling flung|sling slung|sting stung|swing swung|wring wrung|string strung|hang hung|dig dug digging|stick stuck|strike struck stricken|' +
    'shoot shot|slide slid|flee fled|bleed bled|breed bred|feed fed|shine shone|lose lost|sit sat sitting|spit spat spitting|slay slew slain|tread trod trodden|' +
    'withdraw withdrew withdrawn|withhold withheld|withstand withstood|overcome overcame|undergo underwent undergone|undertake undertook undertaken|' +
    'quit quitting|man men|woman women|child children|foot feet|tooth teeth|goose geese|mouse mice|leaf leaves|life lives|knife knives|wife wives|' +
    'half halves|shelf shelves|thief thieves|wolf wolves|calf calves|loaf loaves').split('|').map(function (r) { return r.split(' '); });
  var NOT_INFLECTED = ' news means goods species series evening morning outing during ';

  // İngilizce: kökten düzenli çekimleri üretir (kökü tahmin etmek yerine; "caring" yüzünden "car" eşleşmesin)
  function inflectEn(w) {
    if (!/^[a-z]{3,}$/.test(w)) return [w];
    var out = [w], cut = w.slice(0, -1);
    if (/[^aeiou]y$/.test(w)) out.push(cut + 'ies', cut + 'ied', w + 'ing');
    else if (/ie$/.test(w)) out.push(w + 's', w + 'd', w.slice(0, -2) + 'ying');
    else if (/e$/.test(w)) out.push(w + 's', w + 'd', /(ee|ye|oe)$/.test(w) ? w + 'ing' : cut + 'ing');
    else {
      out.push(/(s|x|z|ch|sh)$/.test(w) ? w + 'es' : w + 's');
      if (/o$/.test(w)) out.push(w + 'es');
      var cvc = /[^aeiou][aeiou][^aeiouwxy]$/.test(w), last = w[w.length - 1];
      if (cvc) out.push(w + last + 'ed', w + last + 'ing');
      if (!cvc || (w.match(/[aeiouy]+/g) || []).length > 1) out.push(w + 'ed', w + 'ing');
    }
    return out;
  }
  // Deftere çekimli eklenmiş kelimenin ("hoping") olası kökleri ("hope"); kök, kelimeyi gerçekten üretiyorsa sayılır
  function basesEn(w) {
    if (NOT_INFLECTED.indexOf(' ' + w + ' ') >= 0) return [];
    var c = [], m;
    if ((m = /^(.+)(?:ies|ied)$/.exec(w))) c.push(m[1] + 'y');
    if ((m = /^(.+)ying$/.exec(w))) c.push(m[1] + 'ie');
    if ((m = /^(.+)(?:ing|ed|es)$/.exec(w))) {
      c.push(m[1], m[1] + 'e');
      if (/([a-z])\1$/.test(m[1])) c.push(m[1].slice(0, -1));
    }
    if ((m = /^(.+)s$/.exec(w))) c.push(m[1]);
    return c.filter(function (b) {
      return b.length >= 3 && /[aeiouy]/.test(b.replace(/e$/, '')) && inflectEn(b).indexOf(w) >= 0;
    });
  }
  function formsEn(w) {
    var set = {};
    [w].concat(basesEn(w)).forEach(function (b) {
      inflectEn(b).forEach(function (f) { set[f] = 1; });
      IRREGULAR.forEach(function (row) {
        if (row.indexOf(b) < 0) return;
        row.forEach(function (f) { set[f] = 1; });
        inflectEn(row[0]).forEach(function (f) { if (!/ed$/.test(f)) set[f] = 1; });
      });
    });
    return Object.keys(set);
  }
  function forms(w, lang) {
    if (lang === 'en') return formsEn(w);
    var ends = lang === 'de' ? ['s', 'es', 'e', 'n', 'en', 'er', 'em'] : (/^(fr|es|it|pt|nl)$/.test(lang) ? ['s', 'es'] : []);
    return w.length < 4 ? [w] : [w].concat(ends.map(function (s) { return w + s; }));
  }

  // Türkçe: kök + ek dizisi (ad: çoğul/iyelik/hâl/ek fiil; eylem: çatı/olumsuzluk/kip/kişi)
  var TR_NOUN = /^(?:l[ıiuü]|s[ıiuü]z|l[ıiuü][kğ])?(?:l[ae]r)?(?:[ıiuü]?m|[ıiuü]?n|s?[ıiuü]|[ıiuü]?m[ıiuü]z|[ıiuü]?n[ıiuü]z)?(?:[yn]?[ıiuü]|[yn]?[ae]|n?[dt][ae]n?|n?[ıiuü]n|y?l[ae]|n?c[ae])?(?:ki)?(?:y?[dt][ıiuü]|y?m[ıiuü]ş|[dt][ıiuü]r|y?s[ae])?$/;
  var TR_VERB = /^(?:[ıiuü]?[lnş]|[dt][ıiuü]r|t)?(?:y?[ae]bil|y?[ae]m[ae])?(?:m[ae]?)?(?:[ıiuü]?yor|[dt][ıiuü]|m[ıiuü]ş|y?[ae]c[ae][kğ]|[aeıiuü]?r|z|s[ae]|m[ae]l[ıiuü]|y?[ıiuü]p|y?[ae]r[ae]k|y?[ae]n|[dt][ıiuü][kğ]|m[ae][kğ]?|y?[ae])(?:y?[dt][ıiuü]|y?m[ıiuü]ş|y?s[ae]|l[ae]r|[ıiuü]?m|n|k|s[ıiuü]n|s?[ıiuü]n[ıiuü]z|[ıiuü]z|[dt][ıiuü]r|[yns]?[ıiuü]|[yn]?[ae]|n?[dt][ae]n?|n?[ıiuü]n)*$/;
  var SOFT = { 'p': 'b', 'ç': 'c', 't': 'd', 'k': 'ğ' };
  function addTr(map, w, val) {
    var m = /^(.{2,})m[ae]k$/.exec(w), stem = m ? m[1] : w, verb = !!m;
    function put(k, soft) { (map[k] = map[k] || []).push({ verb: verb, soft: soft, val: val }); }
    if (stem.length < (verb ? 2 : 3)) return;
    put(stem, false);
    var s = SOFT[stem[stem.length - 1]];
    if (s) put(stem.slice(0, -1) + s, true);
  }
  function findTr(map, t) {
    for (var n = t.length; n >= 2; n--) {
      var c = map[t.slice(0, n)];
      if (!c) continue;
      var rest = t.slice(n);
      for (var i = 0; i < c.length; i++) {
        if (c[i].soft && !/^[aeıiuüoö]/.test(rest)) continue;
        if (rest === '' || (c[i].verb ? TR_VERB : TR_NOUN).test(rest)) return c[i].val;
      }
    }
    return null;
  }

  var WORD = /[\p{L}\p{N}]+(?:['’\-][\p{L}\p{N}]+)*/gu;
  function lower(s, lang) { return (lang === 'tr' ? s.toLocaleLowerCase('tr') : s.toLowerCase()).replace(/’/g, "'"); }

  // list: [[id, kelime], …] → metindeki sözcüğe bakıp eşleşen kaydı bulan yapı
  function buildIndex(list, lang) {
    var one = Object.create(null), tr = Object.create(null), multi = Object.create(null);
    list.forEach(function (it) {
      var parts = lower(String(it[1]), lang).match(WORD);
      if (!parts) return;
      if (parts.length === 1) {
        if (parts[0].length < 2) return;
        if (lang === 'tr') addTr(tr, parts[0], it[0]);
        forms(parts[0], lang).forEach(function (f) { if (!one[f]) one[f] = it[0]; });
      } else {
        forms(parts[0], lang).forEach(function (f) { (multi[f] = multi[f] || []).push({ id: it[0], rest: parts.slice(1) }); });
      }
    });
    return function (toks, i, text) {
      var t = toks[i].key, ph = multi[t];
      if (ph) {
        for (var p = 0; p < ph.length; p++) {
          var rest = ph[p].rest, ok = i + rest.length < toks.length;
          for (var k = 0; ok && k < rest.length; k++) {
            ok = toks[i + k + 1].key === rest[k] && /^\s+$/.test(text.slice(toks[i + k].end, toks[i + k + 1].start));
          }
          if (ok) return { id: ph[p].id, count: rest.length + 1 };
        }
      }
      var id = one[t], q = t.indexOf("'");
      if (!id && q > 1 && (lang === 'tr' || t.slice(q) === "'s")) { t = t.slice(0, q); id = one[t]; }
      if (!id && lang === 'tr') id = findTr(tr, t);
      return id ? { id: id, count: 1 } : null;
    };
  }

  var current = null, observer = null, timers = null, seen = {}, retry = null;
  function clear() {
    if (observer) { observer.disconnect(); observer = null; }
    if (timers) { timers.forEach(function (t) { clearTimeout(t); }); timers = null; }
    var any = false;
    document.querySelectorAll('span.llm-voc').forEach(function (s) {
      var p = s.parentNode;
      while (s.firstChild) p.insertBefore(s.firstChild, s);
      p.removeChild(s);
      any = true;
    });
    if (any && document.body) document.body.normalize();
  }
  function mark(find, lang) {
    var nodes = [], n, blocks = new Map(), spans = [];
    var w = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT, null);
    while ((n = w.nextNode())) {
      if (n.parentElement && !n.parentElement.closest(SKIP) && /\p{L}/u.test(n.nodeValue)) nodes.push(n);
    }
    nodes.forEach(function (node) {
      var text = node.nodeValue, toks = [], m, hits = [];
      WORD.lastIndex = 0;
      while ((m = WORD.exec(text))) toks.push({ start: m.index, end: m.index + m[0].length, key: lower(m[0], lang) });
      var blk = node.parentElement.closest(BLOCK) || document.body, done = blocks.get(blk);
      if (!done) { done = {}; blocks.set(blk, done); }
      for (var i = 0; i < toks.length; i++) {
        var h = find(toks, i, text);
        if (!h) continue;
        // Aynı paragrafta kelime başına tek işaret yeter
        if (!done[h.id]) { done[h.id] = 1; hits.push([toks[i].start, toks[i + h.count - 1].end, h.id]); }
        i += h.count - 1;
      }
      if (!hits.length) return;
      var frag = document.createDocumentFragment(), last = 0;
      hits.forEach(function (x) {
        if (x[0] > last) frag.appendChild(document.createTextNode(text.slice(last, x[0])));
        var s = document.createElement('span');
        s.className = 'llm-voc';
        s.setAttribute('data-voc', x[2]);
        s.textContent = text.slice(x[0], x[1]);
        frag.appendChild(s);
        spans.push(s);
        last = x[1];
      });
      if (last < text.length) frag.appendChild(document.createTextNode(text.slice(last)));
      node.parentNode.replaceChild(frag, node);
    });
    return spans;
  }
  // Ekranda 1,5 sn duran kelime "karşılaşıldı" sayılır (sayfa çevirirken görünüp geçen sayılmaz)
  function watch(spans) {
    if (!spans.length || typeof IntersectionObserver !== 'function') return;
    timers = new Map();
    observer = new IntersectionObserver(function (list) {
      list.forEach(function (e) {
        var id = e.target.getAttribute('data-voc');
        clearTimeout(timers.get(e.target));
        timers.delete(e.target);
        if (!e.isIntersecting || seen[id]) return;
        timers.set(e.target, setTimeout(function () {
          if (seen[id]) return;
          seen[id] = 1;
          post({ type: 'vocabSeen', id: id });
        }, 1500));
      });
    }, { threshold: 0.9 });
    spans.forEach(function (s) { observer.observe(s); });
  }
  function hasSelection() { var s = window.getSelection(); return !!s && s.toString().trim().length > 0; }

  window.__llmVocSet = function (lang, list) {
    var key = JSON.stringify([lang, list]);
    if (key === current || !document.body) return 0;
    clearTimeout(retry);
    // Metin seçiliyken metin düğümlerini bölmek seçimi bozar: seçim bitince uygula
    if (hasSelection()) { retry = setTimeout(function () { window.__llmVocSet(lang, list); }, 1000); return 0; }
    current = key;
    var bionic = !!document.querySelector('b.llm-bio') && typeof window.__llmSetBionic === 'function';
    if (bionic) window.__llmSetBionic(false);
    clear();
    var spans = list.length ? mark(buildIndex(list, lang), lang) : [];
    if (bionic) window.__llmSetBionic(true);
    watch(spans);
    return spans.length;
  };
  // Dokunma: işlediyse true. Kelime ipucu ve yalnızca o kelimeyi kapsayan vurgu önceliklidir (vurgu düzenlenebilsin).
  window.__llmVocTap = function (el) {
    var s = el && el.closest && el.closest('span.llm-voc');
    if (!s || el.closest('ruby.llm-ruby')) return false;
    var hl = el.closest('.llm-hl');
    if (hl && hl.textContent.trim().length <= s.textContent.length + 2) return false;
    post({ type: 'vocabTap', id: s.getAttribute('data-voc'), text: s.textContent });
    return true;
  };
})();
"""#
}
