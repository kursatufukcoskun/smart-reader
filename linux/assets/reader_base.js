            (function () {
              if (window.__llmInstalled) return;
              window.__llmInstalled = true;
              var counter = 0;
              var BLOCKS = 'p,li,blockquote,h1,h2,h3,h4,h5,h6,dd,dt,figcaption';

              (function ensureViewport() {
                var head = document.head || document.documentElement;
                if (!head) return;
                var vp = head.querySelector('meta[name="viewport"]');
                if (!vp) {
                  vp = document.createElement('meta');
                  vp.name = 'viewport';
                  head.appendChild(vp);
                }
                vp.content = 'width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no';
              })();

      // Metin okuma yardımcıları: kelime ipuçları (<rt>) okunan/çevrilen metne karışmasın
      function plain(el) {
        if (!el.querySelector || !el.querySelector('rt')) return el.innerText || el.textContent || '';
        var c = el.cloneNode(true);
        c.querySelectorAll('rt').forEach(function (r) { r.remove(); });
        c.querySelectorAll('br').forEach(function (b) { b.replaceWith('\n'); });
        return c.textContent || '';
      }
      function selText(sel) {
        var s = sel.toString();
        if (!document.querySelector('rt.llm-rt') || sel.rangeCount === 0) return s;
        var d = document.createElement('div');
        d.appendChild(sel.getRangeAt(0).cloneContents());
        d.querySelectorAll('rt').forEach(function (r) { r.remove(); });
        return d.textContent || '';
      }

              window.__llmSetStyle = function (css) {
                var s = document.getElementById('llm-style');
                if (!s) {
                  s = document.createElement('style');
                  s.id = 'llm-style';
                  (document.head || document.documentElement).appendChild(s);
                }
                var changed = s.textContent !== css;
                s.textContent = css;
                if (typeof window.__llmDecorateTech === 'function') window.__llmDecorateTech();
                if (changed && typeof modeInitialized !== 'undefined' && modeInitialized && mode === 'paged') {
                  var f = fraction();
                  applyPagedStyle();
                  requestAnimationFrame(function () { restoreFraction(f); });
                }
              };

              window.__llmSelection = function () {
                var sel = window.getSelection();
                if (!sel || sel.rangeCount === 0) return null;
                var text = selText(sel).replace(/\s+/g, ' ').trim();
                text = text.replace(/^[\s"'“”‘’(\[]+|[\s.,;:!?"'“”‘’)\]]+$/g, '');
                if (!text) return null;
                var node = sel.anchorNode;
                var el = node && (node.nodeType === 1 ? node : node.parentElement);
                var block = el ? (el.closest(BLOCKS + ',td') || el.closest('div')) : null;
                var para = block ? plain(block).replace(/\s+/g, ' ').trim() : text;
                if (para.length > 3500) {
                  var i = para.indexOf(text);
                  var from = Math.max(0, (i < 0 ? 0 : i) - 1500);
                  para = para.substring(from, from + 3500);
                }
                return JSON.stringify({ text: text, paragraph: para });
              };

              window.__llmVisibleParagraphs = function (forGloss) {
                var vh = window.innerHeight, out = [];
                document.querySelectorAll(BLOCKS).forEach(function (el) {
                  if (el.closest('.llm-tr')) return;
                  if (el.querySelector(BLOCKS)) return;
                  if (forGloss && el.hasAttribute('data-glossed')) return;
                  if (el.nextElementSibling && el.nextElementSibling.classList.contains('llm-tr')) return;
                  var r = el.getBoundingClientRect();
                  if (r.bottom < 0 || r.top > vh || r.height === 0) return;
                  var t = plain(el).replace(/\s+/g, ' ').trim();
                  if (t.length < 2 || !/\p{L}/u.test(t)) return;
                  var id = el.getAttribute('data-llm-id');
                  if (!id) { id = String(++counter); el.setAttribute('data-llm-id', id); }
                  out.push({ id: parseInt(id, 10), text: t });
                });
                return JSON.stringify(out);
              };

              var layoutMode = 'below';
              var TR_ICON = '<svg viewBox="0 0 24 24"><path d="M12.87 15.07l-2.54-2.51.03-.03A17.52 17.52 0 0014.07 6H17V4h-7V2H8v2H1v1.99h11.17C11.5 7.92 10.44 9.75 9 11.35 8.07 10.32 7.3 9.19 6.69 8h-2c.73 1.63 1.73 3.17 2.98 4.56l-5.09 5.02L4 19l5-5 3.11 3.11.76-2.04zM18.5 10h-2L12 22h2l1.12-3h4.75L21 22h2l-4.5-12zm-2.62 7l1.62-4.33L19.12 17h-3.24z"/></svg>';
              function canSide(el) {
                if (layoutMode !== 'side') return false;
                if (!/^(P|BLOCKQUOTE|H1|H2|H3|H4|H5|H6)$/.test(el.tagName)) return false;
                if (window.innerWidth < 700) return false;
                if (typeof mode !== 'undefined' && mode === 'paged' && columnCount === 2) return false;
                return true;
              }
              function unwrapRow(row) {
                var p = row.parentNode;
                Array.prototype.slice.call(row.children).forEach(function (c) { if (!c.classList.contains('llm-tr')) p.insertBefore(c, row); });
                row.remove();
              }
              function removeTr(el) {
                el.classList.remove('llm-rep', 'llm-showorig');
                var row = el.parentNode;
                if (row && row.classList && row.classList.contains('llm-row')) {
                  var tr = row.querySelector('.llm-tr'); if (tr) tr.remove();
                  unwrapRow(row);
                  return;
                }
                var next = el.nextElementSibling;
                if (next && next.classList.contains('llm-tr')) next.remove();
              }
              window.__llmInsert = function (id, text) {
                var el = document.querySelector('[data-llm-id="' + id + '"]');
                if (!el) return;
                removeTr(el);
                var d = document.createElement('div');
                d.className = 'llm-tr';
                d.setAttribute('data-for', id);
                d.setAttribute('data-text', text);
                if (layoutMode === 'replace') {
                  d.className = 'llm-tr llm-r';
                  var ic = document.createElement('span');
                  ic.className = 'llm-ic';
                  ic.innerHTML = TR_ICON;
                  var tx = document.createElement('span');
                  tx.className = 'llm-tx';
                  tx.textContent = text;
                  d.appendChild(ic);
                  d.appendChild(tx);
                  el.classList.add('llm-rep');
                  el.parentNode.insertBefore(d, el.nextSibling);
                  return;
                }
                d.textContent = text;
                if (canSide(el)) {
                  var row = document.createElement('div');
                  row.className = 'llm-row';
                  el.parentNode.insertBefore(row, el);
                  row.appendChild(el);
                  row.appendChild(d);
                } else {
                  el.parentNode.insertBefore(d, el.nextSibling);
                }
              };
              // Çevirinin ikonuna dokununca orijinal ile çeviri arasında geçiş
              function toggleOrig(tr) {
                var el = tr.previousElementSibling;
                if (!el || !el.classList.contains('llm-rep')) return;
                var showOrig = !el.classList.contains('llm-showorig');
                el.classList.toggle('llm-showorig', showOrig);
                tr.classList.toggle('llm-collapsed', showOrig);
              }
              window.__llmSetLayout = function (layout) {
                layout = (layout === true) ? 'side' : (layout || 'below');
                var changed = (layout !== layoutMode);
                layoutMode = layout;
                if (!changed) return;
                var items = [];
                document.querySelectorAll('.llm-tr').forEach(function (t) { items.push([t.getAttribute('data-for'), t.getAttribute('data-text') || t.textContent]); });
                items.forEach(function (it) { window.__llmInsert(it[0], it[1]); });
              };
              window.__llmSnippet = function () {
                var vw = window.innerWidth, vh = window.innerHeight;
                var els = document.querySelectorAll(BLOCKS);
                for (var i = 0; i < els.length; i++) {
                  var el = els[i];
                  if (el.closest('.llm-tr') || el.querySelector(BLOCKS)) continue;
                  var r = el.getBoundingClientRect();
                  if (r.height === 0) continue;
                  if (r.bottom > 0 && r.top < vh && r.right > 0 && r.left < vw) {
                    var t = plain(el).replace(/\s+/g, ' ').trim();
                    if (t.length > 3) return t;
                  }
                }
                return '';
              };

              window.__llmClear = function () {
                document.querySelectorAll('.llm-tr').forEach(function (e) { e.remove(); });
                document.querySelectorAll('.llm-row').forEach(unwrapRow);
                document.querySelectorAll('.llm-rep').forEach(function (e) { e.classList.remove('llm-rep', 'llm-showorig'); });
                document.querySelectorAll('[data-llm-id]').forEach(function (e) { e.removeAttribute('data-llm-id'); });
              };
              window.__llmSetHidden = function (h) { document.documentElement.classList.toggle('llm-hide', !!h); };
              window.__llmShow = function () { document.documentElement.classList.remove('llm-hide'); };

              window.__llmTextUpToViewport = function () {
                var parts = [];
                var paged = (typeof mode !== 'undefined' && mode === 'paged');
                var lim = paged ? window.innerWidth : window.innerHeight;
                document.querySelectorAll(BLOCKS).forEach(function (el) {
                  if (el.closest('.llm-tr') || el.querySelector(BLOCKS)) return;
                  var r = el.getBoundingClientRect();
                  if ((paged ? r.left : r.top) >= lim) return;
                  var t = plain(el).replace(/\s+/g, ' ').trim();
                  if (t) parts.push(t);
                });
                return parts.join('\n\n');
              };

              // İyi bırakma yeri: görünür alanın ortasından sonraki ilk sahne arası/başlığa kadar kelime sayısı.
              function isSceneBreak(el) {
                if (el.tagName === 'HR') return true;
                if (/^H[1-6]$/.test(el.tagName)) return true;
                var cls = (el.className && typeof el.className === 'string') ? el.className : '';
                if (/(scene|space-?break|section-?break|ornament|asterism|separator|dinkus)/i.test(cls)) return true;
                var t = (el.textContent || '').replace(/\s+/g, '');
                return t.length > 0 && t.length <= 12 && /^[*•·⁂§#~◆◇❧☙✦✧—–\-_=.oO0]+$/.test(t) && /[*•·⁂§#~◆◇❧☙✦✧]/.test(t);
              }
              window.__llmNextBreak = function () {
                var paged = (typeof mode !== 'undefined' && mode === 'paged');
                var mid = (paged ? window.innerWidth : window.innerHeight) * 0.5;
                var words = 0, seen = false;
                var els = document.querySelectorAll(BLOCKS + ',hr,div');
                for (var i = 0; i < els.length; i++) {
                  var el = els[i];
                  if (el.closest('.llm-tr')) continue;
                  var brk = isSceneBreak(el);
                  if (el.tagName === 'DIV' && !brk) continue;
                  if (!brk && el.querySelector(BLOCKS)) continue;
                  var r = el.getBoundingClientRect();
                  if (r.height === 0 && el.tagName !== 'HR') continue;
                  if ((paged ? r.right : r.bottom) <= mid) continue;
                  if (brk) {
                    if (seen) return JSON.stringify({ words: words });
                    continue;
                  }
                  seen = true;
                  var t = plain(el).trim();
                  if (t) words += t.split(/\s+/).length;
                  if (words > 8000) return 'null';
                }
                return 'null';
              };

              function cleanNodes() {
                var out = [], n;
                var w = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT, null);
                while ((n = w.nextNode())) {
                  var p = n.parentElement;
                  if (!p || p.closest('.llm-tr, script, style, #llm-end, rt, .llm-code-bar, .llm-tbl-pin, #llm-pin-dock, #llm-lb')) continue;
                  out.push(n);
                }
                return out;
              }
              function cleanOffset(container, offset) {
                var r = document.createRange();
                r.setStart(container, offset);
                r.collapse(true);
                var total = 0, nodes = cleanNodes();
                for (var i = 0; i < nodes.length; i++) {
                  var n = nodes[i];
                  if (n === container) return total + offset;
                  if (r.comparePoint(n, n.nodeValue.length) <= 0) total += n.nodeValue.length; else break;
                }
                return total;
              }
              window.__llmSelectionRange = function () {
                var sel = window.getSelection();
                if (!sel || sel.rangeCount === 0 || !selText(sel).trim()) return null;
                var r = sel.getRangeAt(0);
                var s = cleanOffset(r.startContainer, r.startOffset), e = cleanOffset(r.endContainer, r.endOffset);
                if (e <= s) return null;
                return JSON.stringify({ start: s, end: e, text: selText(sel).replace(/\s+/g, ' ').trim() });
              };

              // ---- Apple Pencil: çizilen çizgiyi metin aralığına çevirir ----
              function penWordChar(ch) { return /[\p{L}\p{N}'’]/u.test(ch); }
              function penCaret(x, y, offs) {
                for (var i = 0; i < offs.length; i++) {
                  var r = document.caretRangeFromPoint(x, y + offs[i]);
                  if (!r || r.startContainer.nodeType !== 3) continue;
                  var p = r.startContainer.parentElement;
                  if (!p || p.closest('.llm-tr, script, style, #llm-end, rt, .llm-code-bar, .llm-tbl-pin, #llm-pin-dock, #llm-lb')) continue;
                  return { n: r.startContainer, o: r.startOffset };
                }
                return null;
              }
              window.__llmPenRange = function (pts, underline) {
                // Altı çizgi metnin biraz altına çizilir: noktayı yukarı kaydırarak satırı bul
                var offs = underline ? [-4, -9, -15, 3] : [0, 4, -4];
                var lo = null, hi = null;
                pts.forEach(function (p) {
                  var c = penCaret(p[0], p[1], offs);
                  if (!c) return;
                  if (!lo) { lo = c; hi = c; return; }
                  var t = document.createRange();
                  t.setStart(lo.n, lo.o);
                  if (t.comparePoint(c.n, c.o) < 0) lo = c;
                  t.setStart(hi.n, hi.o);
                  if (t.comparePoint(c.n, c.o) > 0) hi = c;
                });
                if (!lo) return null;
                var lv = lo.n.nodeValue, ls = lo.o;
                while (ls > 0 && penWordChar(lv[ls - 1])) ls--;
                var hv = hi.n.nodeValue, he = hi.o;
                while (he < hv.length && penWordChar(hv[he])) he++;
                var r = document.createRange();
                r.setStart(lo.n, ls);
                r.setEnd(hi.n, he);
                var s = cleanOffset(lo.n, ls), e = cleanOffset(hi.n, he);
                var text = r.toString().replace(/\s+/g, ' ').trim();
                if (e <= s || !text) return null;
                var el = lo.n.parentElement;
                var block = el ? (el.closest(BLOCKS + ',td') || el.closest('div')) : null;
                var para = block ? plain(block).replace(/\s+/g, ' ').trim() : text;
                if (para.length > 3500) {
                  var i = para.indexOf(text);
                  var from = Math.max(0, (i < 0 ? 0 : i) - 1500);
                  para = para.substring(from, from + 3500);
                }
                return JSON.stringify({ start: s, end: e, text: text, paragraph: para });
              };
              // ---- Sayfalar arası işaretleme: başlangıç geçici olarak turuncu işaretlenir; aralığın metni konumdan okunur ----
              window.__llmOffsetsText = function (s, e) {
                var off = 0, out = '', lastBlock = null;
                cleanNodes().forEach(function (n) {
                  var len = n.nodeValue.length, ns = off, ne = off + len;
                  off = ne;
                  var lo = Math.max(s, ns), hi = Math.min(e, ne);
                  if (hi > lo) {
                    // Paragraf değişince aralara boşluk koy ("…burada.İkinci" birleşmesin)
                    var blk = n.parentElement ? n.parentElement.closest(BLOCKS) : null;
                    if (out && blk !== lastBlock) out += ' ';
                    lastBlock = blk;
                    out += n.nodeValue.slice(lo - ns, hi - ns);
                  }
                });
                return out.replace(/\s+/g, ' ').trim();
              };
              window.__llmClearAnchor = function () {
                document.querySelectorAll('span.llm-anchor').forEach(function (sp) {
                  var p = sp.parentNode;
                  while (sp.firstChild) p.insertBefore(sp.firstChild, sp);
                  p.removeChild(sp);
                  p.normalize();
                });
              };
              window.__llmMarkAnchor = function (start, end) {
                window.__llmClearAnchor();
                var off = 0;
                cleanNodes().forEach(function (n) {
                  var len = n.nodeValue.length, ns = off, ne = off + len;
                  off = ne;
                  var lo = Math.max(start, ns), hi = Math.min(end, ne);
                  if (hi <= lo) return;
                  var r = document.createRange();
                  r.setStart(n, lo - ns);
                  r.setEnd(n, hi - ns);
                  var span = document.createElement('span');
                  span.className = 'llm-anchor';
                  try { r.surroundContents(span); } catch (e) {}
                });
              };
              window.__llmApplyHighlight = function (id, start, end, color, hasNote, style) {
                var off = 0;
                cleanNodes().forEach(function (n) {
                  var len = n.nodeValue.length, ns = off, ne = off + len;
                  off = ne;
                  var lo = Math.max(start, ns), hi = Math.min(end, ne);
                  if (hi <= lo) return;
                  var r = document.createRange();
                  r.setStart(n, lo - ns);
                  r.setEnd(n, hi - ns);
                  var span = document.createElement('span');
                  span.className = 'llm-hl';
                  span.setAttribute('data-hl', id);
                  span.setAttribute('data-color', color);
                  if (hasNote) span.setAttribute('data-note', '1');
                  if (style && style !== 'highlight') span.setAttribute('data-style', style);
                  try { r.surroundContents(span); } catch (e) {}
                });
              };
              window.__llmApplyAll = function (list) {
                list.forEach(function (h) { window.__llmApplyHighlight(h.id, h.start, h.end, h.color, h.note, h.style); });
              };
              window.__llmStyleHighlight = function (id, color, hasNote, style) {
                document.querySelectorAll('[data-hl="' + id + '"]').forEach(function (s) {
                  s.setAttribute('data-color', color);
                  if (style && style !== 'highlight') s.setAttribute('data-style', style); else s.removeAttribute('data-style');
                  if (hasNote) s.setAttribute('data-note', '1'); else s.removeAttribute('data-note');
                });
              };
              window.__llmRemoveHighlight = function (id) {
                document.querySelectorAll('[data-hl="' + id + '"]').forEach(function (s) {
                  var p = s.parentNode;
                  while (s.firstChild) p.insertBefore(s.firstChild, s);
                  p.removeChild(s);
                  p.normalize();
                });
              };
              window.__llmScrollToHighlight = function (id) {
                var el = document.querySelector('[data-hl="' + id + '"]');
                if (!el) return;
                el.scrollIntoView({ block: 'center', inline: 'nearest' });
                if (window.__llmSync) window.__llmSync();
              };


              // ---- Dipnotlar: dipnot bağlantısına dokununca sayfa değiştirmek yerine metni Swift'e gönder ----
              window.__llmNoteText = function (id) {
                var el = document.getElementById(id) || document.getElementsByName(id)[0];
                if (!el) return null;
                var blk = el;
                if (!/^(P|LI|DIV|ASIDE|DD|BLOCKQUOTE|SECTION|FIGCAPTION|TD)$/.test(blk.tagName) || !plain(blk).trim()) {
                  blk = el.closest('p,li,aside,dd,div,blockquote') || el;
                }
                if (/^H[1-6]$/.test(blk.tagName)) return null;
                var t = plain(blk).replace(/\s+/g, ' ').trim();
                return JSON.stringify({ text: t });
              };
              window.__llmScrollToId = function (id) {
                var e = document.getElementById(id) || document.getElementsByName(id)[0];
                if (e) e.scrollIntoView({ block: 'center', inline: 'nearest' });
                if (window.__llmSync) window.__llmSync();
              };
              function isNoteLink(a) {
                var href = a.getAttribute('href') || '';
                if (href.indexOf('#') < 0 || /^[a-z][a-z0-9+.-]*:/i.test(href)) return false;
                if (a.closest('.llm-tr')) return false;
                var type = (a.getAttribute('epub:type') || '') + ' ' + (a.getAttribute('role') || '');
                if (/noteref|doc-noteref/.test(type)) return true;
                var t = (a.textContent || '').trim();
                if (/^[\[\(]?\s*[\d*†‡§#]{1,4}\s*[\]\)]?$/.test(t)) return true;
                if (!!a.closest('sup') && t.length <= 6) return true;
                return /\b(section|sec|figure|fig|table|equation|eq|chapter|ch|appendix|listing|bölüm|şekil|tablo|denklem)\b\.?\s*\d/i.test(t) ||
                  (href.charAt(0) === '#' && t.length > 0 && t.length <= 40);
              }
              document.addEventListener('click', function (e) {
                var a = e.target && e.target.closest && e.target.closest('a[href]');
                if (!a || !isNoteLink(a)) return;
                e.preventDefault();
                e.stopPropagation();
                post({ type: 'note', href: a.getAttribute('href') });
              }, true);

              // ---- Kitapta arama: bölümde eşleşmeyi bulup geçici olarak işaretler ----
              function foldChar(ch) { return ch.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase(); }
              window.__llmFindClear = function () {
                document.querySelectorAll('.llm-find').forEach(function (s) {
                  var p = s.parentNode;
                  while (s.firstChild) p.insertBefore(s.firstChild, s);
                  p.removeChild(s);
                  p.normalize();
                });
              };
              var findTimer = null;
              window.__llmFindShow = function (q, n, before) {
                window.__llmFindClear();
                if (findTimer) { clearTimeout(findTimer); findTimer = null; }
                var s = '', map = [], lastSpace = true;
                cleanNodes().forEach(function (nd) {
                  var v = nd.nodeValue;
                  for (var i = 0; i < v.length; i++) {
                    var ch = v[i];
                    if (/\s/.test(ch)) {
                      if (lastSpace) continue;
                      s += ' '; map.push([nd, i]); lastSpace = true;
                    } else {
                      var f = foldChar(ch);
                      for (var k = 0; k < f.length; k++) { s += f[k]; map.push([nd, i]); }
                      lastSpace = false;
                    }
                  }
                });
                var qf = '';
                q.split('').forEach(function (c) { qf += (/\s/.test(c) ? ' ' : foldChar(c)); });
                qf = qf.replace(/\s+/g, ' ').trim();
                if (!qf) return;
                var bf = '';
                (before || '').split('').forEach(function (c) { bf += (/\s/.test(c) ? ' ' : foldChar(c)); });
                var starts = [], from = 0, idx;
                while ((idx = s.indexOf(qf, from)) >= 0) { starts.push(idx); from = idx + qf.length; }
                if (!starts.length) return;
                var pick = -1;
                if (bf) {
                  for (var j = 0; j < starts.length; j++) {
                    if (s.slice(Math.max(0, starts[j] - bf.length), starts[j]) === bf) { pick = j; break; }
                  }
                }
                if (pick < 0) pick = (n >= 0 && n < starts.length) ? n : 0;
                var st = starts[pick], en = st + qf.length;
                var per = [];
                for (var m = st; m < en; m++) {
                  var e2 = map[m]; if (!e2) continue;
                  var last = per[per.length - 1];
                  if (last && last.node === e2[0]) { last.end = e2[1] + 1; }
                  else per.push({ node: e2[0], start: e2[1], end: e2[1] + 1 });
                }
                var first = null;
                per.forEach(function (p) {
                  var r = document.createRange();
                  r.setStart(p.node, p.start); r.setEnd(p.node, p.end);
                  var span = document.createElement('span');
                  span.className = 'llm-find';
                  try { r.surroundContents(span); if (!first) first = span; } catch (e) {}
                });
                if (first) {
                  first.scrollIntoView({ block: 'center', inline: 'nearest' });
                  if (window.__llmSync) window.__llmSync();
                }
                findTimer = setTimeout(window.__llmFindClear, 8000);
              };


              // ---- Görsel büyütme: görsele dokununca tam ekran, iki parmakla yakınlaştır, çift dokunmayla yakınlaş ----
              var lb = null;
              function closeLightbox() { if (lb) { lb.remove(); lb = null; } }
              function openLightbox(img) {
                var src = img.currentSrc || img.src;
                if (!src) return;
                closeLightbox();
                var vw = window.innerWidth, vh = window.innerHeight;
                lb = document.createElement('div');
                lb.id = 'llm-lb';
                lb.style.cssText = 'position:fixed;left:0;top:0;right:0;bottom:0;background:rgba(0,0,0,0.94);z-index:2147483647;overflow:hidden;touch-action:none;';
                var im = document.createElement('img');
                im.style.cssText = 'position:absolute;left:0;top:0;transform-origin:0 0;max-width:none;max-height:none;width:auto;height:auto;user-select:none;-webkit-user-select:none;-webkit-user-drag:none;';
                var x = 0, y = 0, s = 1, fit = 1, nw = 1, nh = 1;
                function apply() { im.style.transform = 'translate(' + x + 'px,' + y + 'px) scale(' + s + ')'; }
                function clampPos() {
                  var w = nw * s, h = nh * s;
                  x = w <= vw ? (vw - w) / 2 : Math.min(0, Math.max(vw - w, x));
                  y = h <= vh ? (vh - h) / 2 : Math.min(0, Math.max(vh - h, y));
                }
                function zoomAt(px, py, ns) {
                  ns = Math.max(fit, Math.min(fit * 8, ns));
                  x = px - (px - x) * (ns / s);
                  y = py - (py - y) * (ns / s);
                  s = ns; clampPos(); apply();
                }
                function layout() {
                  nw = im.naturalWidth || 1; nh = im.naturalHeight || 1;
                  fit = Math.min(vw / nw, vh / nh);
                  s = fit; x = (vw - nw * s) / 2; y = (vh - nh * s) / 2; apply();
                }
                im.onload = layout;
                im.src = src;
                var close = document.createElement('div');
                close.textContent = '✕';
                close.style.cssText = 'position:absolute;top:14px;right:14px;width:40px;height:40px;line-height:40px;text-align:center;font:22px sans-serif;color:#fff;background:rgba(255,255,255,0.18);border-radius:20px;';
                lb.appendChild(im); lb.appendChild(close);
                var mode = 0, sx = 0, sy = 0, ox = 0, oy = 0, moved = false, d0 = 0, s0 = 1, cx0 = 0, cy0 = 0, lastTap = 0, tapX = 0, tapY = 0;
                function dist(t) { var a = t[0], b = t[1]; return Math.hypot(a.clientX - b.clientX, a.clientY - b.clientY); }
                lb.addEventListener('touchstart', function (e) {
                  e.stopPropagation(); e.preventDefault();
                  if (e.touches.length === 2) {
                    mode = 2; d0 = dist(e.touches); s0 = s; moved = true;
                    cx0 = (e.touches[0].clientX + e.touches[1].clientX) / 2; cy0 = (e.touches[0].clientY + e.touches[1].clientY) / 2;
                  } else if (e.touches.length === 1) {
                    mode = 1; sx = e.touches[0].clientX; sy = e.touches[0].clientY; ox = x; oy = y; moved = false;
                  }
                }, { passive: false });
                lb.addEventListener('touchmove', function (e) {
                  e.stopPropagation(); e.preventDefault();
                  if (mode === 2 && e.touches.length === 2) {
                    var cx = (e.touches[0].clientX + e.touches[1].clientX) / 2, cy = (e.touches[0].clientY + e.touches[1].clientY) / 2;
                    var ns = Math.max(fit, Math.min(fit * 8, s0 * dist(e.touches) / (d0 || 1)));
                    x = cx - (cx0 - ox) * (ns / s0) ; y = cy - (cy0 - oy) * (ns / s0);
                    s = ns; clampPos(); apply();
                  } else if (mode === 1 && e.touches.length === 1) {
                    var dx = e.touches[0].clientX - sx, dy = e.touches[0].clientY - sy;
                    if (Math.abs(dx) > 6 || Math.abs(dy) > 6) moved = true;
                    if (s > fit * 1.01) { x = ox + dx; y = oy + dy; clampPos(); apply(); }
                  }
                }, { passive: false });
                lb.addEventListener('touchend', function (e) {
                  e.stopPropagation(); e.preventDefault();
                  if (e.touches.length === 1 && mode === 2) { mode = 1; sx = e.touches[0].clientX; sy = e.touches[0].clientY; ox = x; oy = y; moved = true; return; }
                  if (e.touches.length > 0) return;
                  if (mode === 2) { mode = 0; ox = x; oy = y; return; }
                  mode = 0;
                  if (moved) return;
                  var t = e.changedTouches[0], now = Date.now();
                  if (now - lastTap < 320 && Math.abs(t.clientX - tapX) < 30 && Math.abs(t.clientY - tapY) < 30) {
                    lastTap = 0;
                    zoomAt(t.clientX, t.clientY, s > fit * 1.05 ? fit : fit * 2.5);
                  } else {
                    lastTap = now; tapX = t.clientX; tapY = t.clientY;
                    var tp = lastTap;
                    setTimeout(function () { if (lastTap === tp && lb) closeLightbox(); }, 330);
                  }
                }, { passive: false });
                var pinBtn = document.createElement('button');
                pinBtn.textContent = '📌 Sabitle';
                pinBtn.style.cssText = 'position:absolute;top:16px;right:16px;z-index:10;border:none;border-radius:99px;padding:8px 14px;background:rgba(255,255,255,0.18);color:#fff;font:600 13px/1 system-ui,-apple-system,sans-serif;cursor:pointer;backdrop-filter:blur(8px);';
                function pinTap(e) {
                  e.stopPropagation(); e.preventDefault();
                  var alt = img.getAttribute('alt') || 'Sabit şekil';
                  closeLightbox();
                  window.__llmPin('img', src, alt);
                }
                pinBtn.addEventListener('click', pinTap);
                pinBtn.addEventListener('touchend', pinTap, { passive: false });
                pinBtn.addEventListener('touchstart', function (e) { e.stopPropagation(); }, { passive: true });
                lb.appendChild(pinBtn);
                (document.body || document.documentElement).appendChild(lb);
              }
              window.__llmCloseLightbox = closeLightbox;

              // ---- Şekil / Tablo / Kod sabitleme (Pin-to-Screen) ----
              var pinDock = null, pinCollapsed = false;
              window.__llmUnpin = function () { if (pinDock) { pinDock.remove(); pinDock = null; pinCollapsed = false; } };
              window.__llmPin = function (kind, payload, title) {
                window.__llmUnpin();
                pinCollapsed = false;
                var d = document.createElement('div');
                d.id = 'llm-pin-dock';
                var maxW = Math.min(420, Math.round(window.innerWidth * 0.88));
                var maxH = Math.round(window.innerHeight * 0.42);
                d.style.cssText = 'position:fixed;top:14px;right:14px;width:' + maxW + 'px;max-height:' + maxH + 'px;z-index:2147483000;border-radius:12px;background:rgba(24,24,28,0.94);color:#f2f2f7;box-shadow:0 8px 28px rgba(0,0,0,0.38);display:flex;flex-direction:column;overflow:hidden;border:1px solid rgba(255,255,255,0.16);font-family:system-ui,-apple-system,sans-serif;';
                var hdr = document.createElement('div');
                hdr.style.cssText = 'display:flex;align-items:center;gap:6px;padding:7px 10px;background:rgba(255,255,255,0.08);cursor:move;touch-action:none;user-select:none;';
                var ttl = document.createElement('span');
                ttl.textContent = '📌 ' + (title || 'Sabit referans');
                ttl.style.cssText = 'flex:1;font-size:12px;font-weight:600;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;';
                var btnStyle = 'border:none;background:rgba(255,255,255,0.14);color:#fff;border-radius:99px;padding:3px 8px;font-size:12px;cursor:pointer;';
                var colBtn = document.createElement('button');
                colBtn.textContent = '−';
                colBtn.style.cssText = btnStyle;
                var clsBtn = document.createElement('button');
                clsBtn.textContent = '✕';
                clsBtn.style.cssText = btnStyle;
                hdr.appendChild(ttl); hdr.appendChild(colBtn); hdr.appendChild(clsBtn);
                var body = document.createElement('div');
                body.style.cssText = 'overflow:auto;padding:8px;max-height:' + (maxH - 36) + 'px;background:#16161a;';
                if (kind === 'img') {
                  var im = document.createElement('img');
                  im.src = payload;
                  im.style.cssText = 'display:block;width:100%;height:auto;border-radius:6px;background:#fff;';
                  body.appendChild(im);
                } else if (kind === 'code') {
                  var pr = document.createElement('pre');
                  pr.textContent = payload;
                  pr.style.cssText = 'margin:0!important;padding:8px!important;background:transparent!important;border:none!important;color:#e8e8ed!important;font:12px/1.4 ui-monospace,SFMono-Regular,Menlo,Consolas,monospace!important;white-space:pre!important;';
                  body.appendChild(pr);
                } else {
                  var wrap = document.createElement('div');
                  wrap.innerHTML = payload;
                  wrap.style.cssText = 'font-size:12px;color:#f2f2f7;';
                  body.appendChild(wrap);
                }
                d.appendChild(hdr); d.appendChild(body);
                function stopEv(e) { e.stopPropagation(); }
                d.addEventListener('touchstart', stopEv, { passive: true });
                d.addEventListener('touchend', stopEv, { passive: true });
                d.addEventListener('click', stopEv);
                colBtn.addEventListener('click', function (e) {
                  e.stopPropagation();
                  pinCollapsed = !pinCollapsed;
                  body.style.display = pinCollapsed ? 'none' : 'block';
                  d.style.width = pinCollapsed ? '180px' : (maxW + 'px');
                  colBtn.textContent = pinCollapsed ? '+' : '−';
                });
                clsBtn.addEventListener('click', function (e) { e.stopPropagation(); window.__llmUnpin(); });
                // Sürükle-bırak (dokunmatik + fare)
                var drag = null;
                function startDrag(cx, cy) {
                  var r = d.getBoundingClientRect();
                  d.style.left = r.left + 'px'; d.style.top = r.top + 'px'; d.style.right = 'auto';
                  drag = { x: cx, y: cy, l: r.left, t: r.top };
                }
                function moveDrag(cx, cy) {
                  if (!drag) return;
                  var nl = Math.max(4, Math.min(window.innerWidth - 80, drag.l + cx - drag.x));
                  var nt = Math.max(4, Math.min(window.innerHeight - 40, drag.t + cy - drag.y));
                  d.style.left = nl + 'px'; d.style.top = nt + 'px';
                }
                hdr.addEventListener('mousedown', function (e) { if (e.target.tagName === 'BUTTON') return; e.preventDefault(); startDrag(e.clientX, e.clientY); });
                window.addEventListener('mousemove', function (e) { if (drag) moveDrag(e.clientX, e.clientY); });
                window.addEventListener('mouseup', function () { drag = null; });
                hdr.addEventListener('touchstart', function (e) { if (e.target.tagName === 'BUTTON' || e.touches.length !== 1) return; e.stopPropagation(); startDrag(e.touches[0].clientX, e.touches[0].clientY); }, { passive: true });
                hdr.addEventListener('touchmove', function (e) { if (!drag || e.touches.length !== 1) return; e.stopPropagation(); e.preventDefault(); moveDrag(e.touches[0].clientX, e.touches[0].clientY); }, { passive: false });
                hdr.addEventListener('touchend', function () { drag = null; }, { passive: true });
                document.documentElement.appendChild(d);
                pinDock = d;
              };

              // ---- Hafif çevrimdışı syntax highlighter ----
              var LLM_KW = /^(?:def|class|return|import|from|as|if|elif|else|for|while|in|not|and|or|is|None|True|False|try|except|finally|with|lambda|yield|pass|break|continue|raise|assert|global|nonlocal|async|await|function|const|let|var|new|this|super|extends|implements|interface|type|enum|export|default|switch|case|do|throw|catch|typeof|instanceof|void|null|undefined|true|false|final|static|abstract|override|late|required|fn|pub|mod|use|struct|impl|trait|match|mut|ref|unsafe|where|loop|move|self|Self|int|float|double|bool|char|string|String|auto|package|SELECT|FROM|WHERE|JOIN|INSERT|UPDATE|DELETE|GROUP|ORDER|BY|AS|ON)$/;
              var LLM_TOK_RE = /("""[\s\S]*?"""|'''[\s\S]*?'''|\/\*[\s\S]*?\*\/|\/\/[^\n]*|#[^\n]*|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|\b\d+(?:\.\d+)?(?:e[+-]?\d+)?\b|\b[A-Za-z_][A-Za-z0-9_]*\b(?=\s*\()|\b[A-Z][A-Za-z0-9_]{1,}\b|\b[A-Za-z_][A-Za-z0-9_]*\b)/g;
              function escHtml(s) { return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;'); }
              function highlightCodeEl(pre) {
                var target = pre.querySelector('code') || pre;
                if (target.children.length > 0) return;
                var txt = target.textContent || '';
                if (txt.length < 16 || txt.length > 20000) return;
                var out = '', last = 0, m;
                LLM_TOK_RE.lastIndex = 0;
                while ((m = LLM_TOK_RE.exec(txt)) !== null) {
                  if (m.index > last) out += escHtml(txt.slice(last, m.index));
                  var tok = m[0], cls = '';
                  var c0 = tok.charAt(0);
                  if (c0 === '#' || tok.slice(0, 2) === '//' || tok.slice(0, 2) === '/*') cls = 'llm-tok-cmt';
                  else if (c0 === '"' || c0 === "'") cls = 'llm-tok-str';
                  else if (c0 >= '0' && c0 <= '9') cls = 'llm-tok-num';
                  else if (LLM_KW.test(tok)) cls = 'llm-tok-kw';
                  else if (c0 >= 'A' && c0 <= 'Z') cls = 'llm-tok-cls';
                  else {
                    var nextCh = txt.slice(LLM_TOK_RE.lastIndex).match(/^\s*\(/);
                    if (nextCh) cls = 'llm-tok-fn';
                  }
                  out += cls ? '<span class="' + cls + '">' + escHtml(tok) + '</span>' : escHtml(tok);
                  last = LLM_TOK_RE.lastIndex;
                }
                if (last < txt.length) out += escHtml(txt.slice(last));
                target.innerHTML = out;
              }

              // ---- Teknik kitap yardımcıları: <pre> kod araç çubuğu ve <table> sabitleme ----
              window.__llmDecorateTech = function () {
                if (!document.body) return;
                document.querySelectorAll('pre').forEach(function (pre) {
                  if (pre.getAttribute('data-llm-tech') || pre.closest('#llm-pin-dock, .llm-tr')) return;
                  var raw = (pre.innerText || pre.textContent || '').trim();
                  if (raw.length < 16) return;
                  pre.setAttribute('data-llm-tech', '1');
                  highlightCodeEl(pre);
                  var bar = document.createElement('div');
                  bar.className = 'llm-code-bar';
                  function mk(label, fn) {
                    var b = document.createElement('button');
                    b.type = 'button';
                    b.textContent = label;
                    b.addEventListener('touchstart', function (e) { e.stopPropagation(); }, { passive: true });
                    b.addEventListener('touchend', function (e) { e.stopPropagation(); e.preventDefault(); fn(b); }, { passive: false });
                    b.addEventListener('click', function (e) { e.stopPropagation(); e.preventDefault(); fn(b); });
                    return b;
                  }
                  bar.appendChild(mk('Kopyala', function (b) {
                    if (navigator.clipboard && navigator.clipboard.writeText) { try { navigator.clipboard.writeText(raw); } catch (e) {} }
                    post({ type: 'copy', text: raw });
                    b.textContent = '✓';
                    setTimeout(function () { b.textContent = 'Kopyala'; }, 1200);
                  }));
                  bar.appendChild(mk('İzle', function () {
                    var prev = pre.previousElementSibling ? plain(pre.previousElementSibling).slice(0, 600) : '';
                    post({ type: 'codeAnalyze', code: raw.slice(0, 6000), context: prev });
                  }));
                  bar.appendChild(mk('Dönüştür', function () {
                    var prev = pre.previousElementSibling ? plain(pre.previousElementSibling).slice(0, 600) : '';
                    post({ type: 'codeConvert', code: raw.slice(0, 6000), context: prev });
                  }));
                  bar.appendChild(mk('📌', function () {
                    window.__llmPin('code', raw.slice(0, 6000), 'Kod bloğu');
                  }));
                  pre.appendChild(bar);
                });
                document.querySelectorAll('table').forEach(function (tbl) {
                  if (tbl.getAttribute('data-llm-tech') || tbl.closest('#llm-pin-dock, .llm-tr')) return;
                  if (tbl.querySelectorAll('tr').length < 2) return;
                  tbl.setAttribute('data-llm-tech', '1');
                  var wrap = document.createElement('div');
                  wrap.className = 'llm-tbl-wrap';
                  tbl.parentNode.insertBefore(wrap, tbl);
                  wrap.appendChild(tbl);
                  var b = document.createElement('button');
                  b.type = 'button';
                  b.className = 'llm-tbl-pin';
                  b.textContent = '📌 Sabitle';
                  function doPin(e) {
                    e.stopPropagation(); e.preventDefault();
                    window.__llmPin('table', tbl.outerHTML, 'Tablo');
                  }
                  b.addEventListener('touchstart', function (e) { e.stopPropagation(); }, { passive: true });
                  b.addEventListener('touchend', doPin, { passive: false });
                  b.addEventListener('click', doPin);
                  wrap.appendChild(b);
                });
              };


              // ---- Biyonik okuma: kelimelerin ilk harflerini kalın yapar (metin düğümlerinin birleşik metni değişmez) ----
              var bionicOn = false;
              window.__llmSetBionic = function (on) {
                on = !!on;
                if (!on) {
                  document.querySelectorAll('b.llm-bio').forEach(function (b) {
                    var p = b.parentNode;
                    while (b.firstChild) p.insertBefore(b.firstChild, b);
                    p.removeChild(b);
                  });
                  if (document.body) document.body.normalize();
                  bionicOn = false;
                  if (window.__llmSync) window.__llmSync();
                  return;
                }
                if (bionicOn || !document.body) return;
                bionicOn = true;
                var nodes = [], n;
                var w = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT, null);
                while ((n = w.nextNode())) {
                  var p = n.parentElement;
                  if (!p || p.closest('.llm-tr, script, style, #llm-end, rt, code, pre, #llm-lb, #llm-ruler, .llm-code-bar, .llm-tbl-pin, #llm-pin-dock')) continue;
                  if (!/[\p{L}\p{N}]/u.test(n.nodeValue)) continue;
                  nodes.push(n);
                }
                nodes.forEach(function (node) {
                  var text = node.nodeValue, re = /[\p{L}\p{N}]+/gu, m, last = 0, any = false;
                  var frag = document.createDocumentFragment();
                  while ((m = re.exec(text))) {
                    var word = m[0], len = word.length;
                    var k = len <= 3 ? 1 : (len === 4 ? 2 : Math.ceil(len * 0.45));
                    if (m.index > last) frag.appendChild(document.createTextNode(text.slice(last, m.index)));
                    var b = document.createElement('b');
                    b.className = 'llm-bio';
                    b.textContent = word.slice(0, k);
                    frag.appendChild(b);
                    frag.appendChild(document.createTextNode(word.slice(k)));
                    last = m.index + len;
                    any = true;
                  }
                  if (!any) return;
                  if (last < text.length) frag.appendChild(document.createTextNode(text.slice(last)));
                  node.parentNode.replaceChild(frag, node);
                });
                if (window.__llmSync) window.__llmSync();
              };

              // ---- Satır odaklayıcı: ekranda yalnızca okunan şerit parlak kalır; sağdaki tutamaçla yukarı/aşağı sürüklenir ----
              var rulerF = 0.42, rulerPlace = null;
              window.__llmSetRuler = function (on, f) {
                var old = document.getElementById('llm-ruler');
                if (old) old.remove();
                if (rulerPlace) { window.removeEventListener('resize', rulerPlace); rulerPlace = null; }
                if (!on || !document.documentElement) return;
                if (typeof f === 'number' && f > 0.05 && f < 0.95) rulerF = f;
                var cs = getComputedStyle(document.body);
                var lh = parseFloat(cs.lineHeight) || (parseFloat(cs.fontSize) * 1.6);
                var bandH = Math.round(lh * 3);
                var root = document.createElement('div');
                root.id = 'llm-ruler';
                root.style.cssText = 'position:fixed;left:0;top:0;right:0;bottom:0;pointer-events:none;z-index:2147483000;';
                var top = document.createElement('div'), bot = document.createElement('div'), grip = document.createElement('div');
                var dim = 'position:absolute;left:0;right:0;background:rgba(0,0,0,0.55);';
                top.style.cssText = dim + 'top:0;';
                bot.style.cssText = dim + 'bottom:0;';
                grip.style.cssText = 'position:absolute;right:0;width:34px;height:' + bandH + 'px;pointer-events:auto;touch-action:none;background:rgba(128,128,128,0.35);border-radius:10px 0 0 10px;';
                var bars = document.createElement('div');
                bars.style.cssText = 'position:absolute;left:12px;top:50%;margin-top:-14px;width:8px;height:28px;border-left:2px solid rgba(255,255,255,0.85);border-right:2px solid rgba(255,255,255,0.85);';
                grip.appendChild(bars);
                function place() {
                  var vh = window.innerHeight;
                  var y = Math.round(Math.min(vh - bandH, Math.max(0, rulerF * vh - bandH / 2)));
                  top.style.height = y + 'px';
                  bot.style.height = Math.max(0, vh - y - bandH) + 'px';
                  grip.style.top = y + 'px';
                }
                grip.addEventListener('touchstart', function (e) { e.stopPropagation(); e.preventDefault(); }, { passive: false });
                grip.addEventListener('touchmove', function (e) {
                  e.stopPropagation(); e.preventDefault();
                  rulerF = Math.min(0.95, Math.max(0.05, e.touches[0].clientY / window.innerHeight));
                  place();
                }, { passive: false });
                grip.addEventListener('touchend', function (e) {
                  e.stopPropagation(); e.preventDefault();
                  post({ type: 'ruler', f: rulerF });
                }, { passive: false });
                root.appendChild(top); root.appendChild(bot); root.appendChild(grip);
                document.documentElement.appendChild(root);
                rulerPlace = place;
                window.addEventListener('resize', place);
                place();
              };

              // ---- Paragraf odaklama (dimming / typewriter) ----
              var pfOn = false, pfActive = null, pfRaf = 0;
              function pfBlocks() {
                var out = [];
                document.querySelectorAll(BLOCKS).forEach(function (el) {
                  if (el.closest('.llm-tr') || el.querySelector(BLOCKS)) return;
                  if (el.getBoundingClientRect().height < 4) return;
                  out.push(el);
                });
                return out;
              }
              function pfHighlight(el) {
                if (pfActive === el) return;
                if (pfActive) pfActive.classList.remove('llm-pf-active');
                pfActive = el;
                if (pfActive) pfActive.classList.add('llm-pf-active');
              }
              function pfSync() {
                pfRaf = 0;
                if (!pfOn) return;
                var list = pfBlocks();
                if (!list.length) return;
                var targetY = window.innerHeight * 0.38;
                var best = list[0], bestDist = 1e9;
                for (var i = 0; i < list.length; i++) {
                  var r = list[i].getBoundingClientRect();
                  if (mode === 'paged' && (r.right < 0 || r.left > window.innerWidth)) continue;
                  var mid = r.top + r.height * 0.4;
                  var d = Math.abs(mid - targetY);
                  if (d < bestDist) { bestDist = d; best = list[i]; }
                }
                pfHighlight(best);
              }
              function pfOnScroll() {
                if (!pfOn || pfRaf) return;
                pfRaf = requestAnimationFrame(pfSync);
              }
              function pfOnTap(e) {
                if (!pfOn) return;
                var sel = window.getSelection();
                if (sel && sel.toString().trim().length > 0) return;
                var b = e.target && e.target.closest && e.target.closest(BLOCKS);
                if (!b || b.closest('.llm-tr')) return;
                pfHighlight(b);
              }
              window.__llmParaStep = function (dir) {
                if (!pfOn) return;
                var list = pfBlocks();
                if (!list.length) return;
                var idx = pfActive ? list.indexOf(pfActive) : -1;
                var next = list[Math.max(0, Math.min(list.length - 1, idx + (dir > 0 ? 1 : -1)))];
                if (!next) return;
                pfHighlight(next);
                var r = next.getBoundingClientRect();
                if (mode === 'paged') {
                  measure();
                  var p = Math.floor((r.left + window.scrollX + 2) / pageW());
                  if (p !== curPage) goPage(p, true);
                } else {
                  window.scrollTo({ top: Math.max(0, window.scrollY + r.top - window.innerHeight * 0.32), behavior: smooth ? 'smooth' : 'auto' });
                }
              };
              window.__llmSetParaFocus = function (on) {
                pfOn = !!on;
                if (!document.body) return;
                var st = document.getElementById('llm-pfocus-style');
                if (!pfOn) {
                  document.body.classList.remove('llm-pfocus');
                  pfHighlight(null);
                  if (st) st.remove();
                  window.removeEventListener('scroll', pfOnScroll);
                  document.removeEventListener('click', pfOnTap);
                  return;
                }
                if (!st) {
                  st = document.createElement('style');
                  st.id = 'llm-pfocus-style';
                  st.textContent =
                    'body.llm-pfocus p, body.llm-pfocus li, body.llm-pfocus blockquote, body.llm-pfocus h1, body.llm-pfocus h2, body.llm-pfocus h3, body.llm-pfocus h4 { opacity: 0.34 !important; transition: opacity 0.22s ease; }' +
                    'body.llm-pfocus .llm-pf-active, body.llm-pfocus .llm-pf-active * { opacity: 1 !important; }' +
                    'body.llm-pfocus .llm-tr { opacity: 0.92 !important; }';
                  (document.head || document.documentElement).appendChild(st);
                }
                document.body.classList.add('llm-pfocus');
                window.addEventListener('scroll', pfOnScroll, { passive: true });
                document.addEventListener('click', pfOnTap, { passive: true });
                pfSync();
              };

              // ---- Akıllı Pacer (WPM tabanlı otomatik akış) ----
              var pacerOn = false, pacerWpm = 220, pacerRaf = 0, pacerLast = 0, pacerAccum = 0, pacerHoldUntil = 0, pacerPageElapsed = 0;
              function pacerHold() { if (pacerOn) pacerHoldUntil = performance.now() + 1800; }
              function pacerChapterWords() {
                var t = (document.body ? (document.body.innerText || '') : '').trim();
                return t ? t.split(/\s+/).length : 0;
              }
              function pacerTick(now) {
                pacerRaf = 0;
                if (!pacerOn) return;
                var dt = pacerLast ? Math.min(0.12, (now - pacerLast) / 1000) : 0;
                pacerLast = now;
                var sel = window.getSelection();
                var selecting = sel && sel.toString().trim().length > 0;
                if (!selecting && now >= pacerHoldUntil && dt > 0) {
                  if (mode === 'paged') {
                    measure();
                    var wordsPerPage = Math.max(40, pacerChapterWords() / Math.max(1, total));
                    var secPerPage = Math.max(3, (wordsPerPage / Math.max(60, pacerWpm)) * 60);
                    pacerPageElapsed += dt;
                    if (pacerPageElapsed >= secPerPage) {
                      pacerPageElapsed = 0;
                      if (curPage >= total - 1) {
                        post({ type: 'pacerEnd' });
                        pacerOn = false;
                        return;
                      }
                      goPage(curPage + 1, true);
                    }
                  } else {
                    var maxY = document.documentElement.scrollHeight - window.innerHeight;
                    if (maxY <= 2 || window.scrollY >= maxY - 1) {
                      post({ type: 'pacerEnd' });
                      pacerOn = false;
                      return;
                    }
                    var words = Math.max(60, pacerChapterWords());
                    var pxPerWord = document.documentElement.scrollHeight / words;
                    var pxPerSec = Math.max(8, (Math.max(60, pacerWpm) / 60) * pxPerWord);
                    pacerAccum += pxPerSec * dt;
                    var step = Math.floor(pacerAccum);
                    if (step >= 1) {
                      pacerAccum -= step;
                      window.scrollBy(0, step);
                    }
                  }
                }
                pacerRaf = requestAnimationFrame(pacerTick);
              }
              window.__llmSetPacer = function (on, wpm) {
                if (wpm && wpm > 0) pacerWpm = wpm;
                var want = !!on;
                if (!want) {
                  pacerOn = false;
                  if (pacerRaf) { cancelAnimationFrame(pacerRaf); pacerRaf = 0; }
                  window.removeEventListener('wheel', pacerHold);
                  window.removeEventListener('touchstart', pacerHold);
                  return;
                }
                if (!pacerOn) {
                  pacerOn = true;
                  pacerLast = 0;
                  pacerAccum = 0;
                  pacerPageElapsed = 0;
                  pacerHoldUntil = 0;
                  window.addEventListener('wheel', pacerHold, { passive: true });
                  window.addEventListener('touchstart', pacerHold, { passive: true });
                  pacerRaf = requestAnimationFrame(pacerTick);
                }
              };

              // ---- Kelime ipuçları: zor kelimenin üstüne <ruby> ile kısa karşılık ----
              function glossFind(text, word) {
                var lt = text.toLowerCase(), lw = word.toLowerCase(), from = 0, i;
                while ((i = lt.indexOf(lw, from)) >= 0) {
                  var b = i > 0 ? text[i - 1] : '', a = i + lw.length < text.length ? text[i + lw.length] : '';
                  if (!/[\p{L}\p{N}]/u.test(b) && !/[\p{L}\p{N}]/u.test(a)) return i;
                  from = i + 1;
                }
                return -1;
              }
              function glossOne(el, word, gloss) {
                var w = document.createTreeWalker(el, NodeFilter.SHOW_TEXT, null), n;
                while ((n = w.nextNode())) {
                  var p = n.parentElement;
                  if (!p || p.closest('rt, ruby, .llm-tr, script, style')) continue;
                  var i = glossFind(n.nodeValue, word);
                  if (i < 0) continue;
                  var text = n.nodeValue;
                  var ruby = document.createElement('ruby');
                  ruby.className = 'llm-ruby';
                  ruby.appendChild(document.createTextNode(text.slice(i, i + word.length)));
                  var rt = document.createElement('rt');
                  rt.className = 'llm-rt';
                  rt.textContent = gloss;
                  ruby.appendChild(rt);
                  var frag = document.createDocumentFragment();
                  if (i > 0) frag.appendChild(document.createTextNode(text.slice(0, i)));
                  frag.appendChild(ruby);
                  if (i + word.length < text.length) frag.appendChild(document.createTextNode(text.slice(i + word.length)));
                  n.parentNode.replaceChild(frag, n);
                  return true;
                }
                return false;
              }
              // list: [[paragrafId, [[kelime, karşılık], …]], …]
              window.__llmApplyGlossBatch = function (list) {
                var wasBionic = bionicOn;
                if (wasBionic) window.__llmSetBionic(false);
                var count = 0;
                list.forEach(function (it) {
                  var el = document.querySelector('[data-llm-id="' + it[0] + '"]');
                  if (!el) return;
                  (it[1] || []).forEach(function (pr) {
                    if (pr && pr[0] && pr[1] && glossOne(el, String(pr[0]), String(pr[1]))) count++;
                  });
                  el.setAttribute('data-glossed', '1');
                });
                if (wasBionic) window.__llmSetBionic(true);
                if (window.__llmSync) window.__llmSync();
                return count;
              };
              window.__llmClearGlosses = function () {
                var wasBionic = bionicOn;
                if (wasBionic) window.__llmSetBionic(false);
                document.querySelectorAll('ruby.llm-ruby').forEach(function (r) {
                  var t = document.createTextNode(r.firstChild ? r.firstChild.textContent : '');
                  r.parentNode.replaceChild(t, r);
                });
                document.querySelectorAll('[data-glossed]').forEach(function (e) { e.removeAttribute('data-glossed'); });
                if (document.body) document.body.normalize();
                if (wasBionic) window.__llmSetBionic(true);
              };
              window.__llmSetGlossHidden = function (h) { document.documentElement.classList.toggle('llm-gl-hide', !!h); };

              window.__llmChapterText = function () {
                var parts = [];
                document.querySelectorAll(BLOCKS).forEach(function (el) {
                  if (el.closest('.llm-tr') || el.querySelector(BLOCKS)) return;
                  var t = plain(el).replace(/\s+/g, ' ').trim();
                  if (t) parts.push(t);
                });
                if (parts.length === 0) return (document.body && document.body.innerText) || '';
                return parts.join('\n\n');
              };

              var mode = 'scroll', edgeTap = false, smooth = false, margin = 8, columnCount = 1;
              var modeInitialized = false;
              var curPage = 0, total = 1, t0 = null, animId = null;
              function post(m) {
                if (typeof window.LlmBridge === 'function') {
                  window.LlmBridge(JSON.stringify(m));
                }
              }
              function pageW() { return window.innerWidth; }
              function padPx() { return Math.round(pageW() * margin / 100); }
              function spacer() {
                var sp = document.getElementById('llm-end');
                if (mode !== 'paged') { if (sp) sp.remove(); return null; }
                if (!sp && document.documentElement) {
                  sp = document.createElement('div');
                  sp.id = 'llm-end';
                  sp.style.cssText = 'position:absolute;top:0;width:1px;height:1px;visibility:hidden;pointer-events:none;';
                  document.documentElement.appendChild(sp);
                }
                return sp;
              }
              function measure() {
                if (mode !== 'paged' || !document.body) return;
                var sp = spacer();
                var w = pageW();
                if (w <= 0) return;
                var r = document.createRange();
                r.selectNodeContents(document.body);
                var rect = r.getBoundingClientRect();
                var sx = window.scrollX || window.pageXOffset || 0;
                var contentWidth = Math.max(0, rect.right + sx);
                total = Math.max(1, Math.ceil((contentWidth + padPx()) / w - 0.02));
                if (sp) sp.style.left = Math.max(0, total * w - 1) + 'px';
              }
              function fraction() { return total > 1 ? curPage / (total - 1) : 0; }
              function scrollFraction() {
                var h = document.documentElement.scrollHeight - window.innerHeight;
                return h > 0 ? Math.min(1, Math.max(0, window.scrollY / h)) : 0;
              }
              function report() { post({ type: 'page', cur: curPage + 1, total: total, f: fraction() }); }
              function stopAnim() {
                if (animId !== null) {
                  cancelAnimationFrame(animId);
                  animId = null;
                }
              }
              function goPage(p, animate) {
                measure();
                p = Math.max(0, Math.min(total - 1, p));
                curPage = p;
                var targetX = p * pageW();
                stopAnim();
                if (animate && smooth) {
                  var startX = window.scrollX || window.pageXOffset || 0;
                  var dist = targetX - startX;
                  if (Math.abs(dist) < 2) {
                    window.scrollTo(targetX, 0);
                  } else {
                    var startTime = performance.now();
                    var dur = 150;
                    function step(now) {
                      var t = Math.min(1, (now - startTime) / dur);
                      var ease = 1 - Math.pow(1 - t, 3);
                      window.scrollTo(Math.round(startX + dist * ease), 0);
                      if (t < 1) {
                        animId = requestAnimationFrame(step);
                      } else {
                        window.scrollTo(targetX, 0);
                        animId = null;
                      }
                    }
                    animId = requestAnimationFrame(step);
                  }
                } else {
                  window.scrollTo(targetX, 0);
                }
                report();
              }
              function turn(dir) {
                measure();
                if (dir > 0) {
                  if (curPage >= total - 1) post({ type: 'edge', dir: 'next' }); else goPage(curPage + 1, true);
                } else {
                  if (curPage <= 0) post({ type: 'edge', dir: 'prev' }); else goPage(curPage - 1, true);
                }
              }
              function applyPagedStyle() {
                var s = document.getElementById('llm-paged');
                if (mode !== 'paged') { if (s) s.remove(); spacer(); return; }
                if (!s) {
                  s = document.createElement('style');
                  s.id = 'llm-paged';
                  (document.head || document.documentElement).appendChild(s);
                }
                var w = pageW(), h = window.innerHeight, pad = padPx(), colW = w - 2 * pad, gap = 2 * pad, cols = 1;
                if (columnCount === 2 && w >= 600) {
                  cols = 2;
                  pad = Math.max(pad, 20);
                  gap = 2 * pad;
                  colW = (w - 4 * pad) / 2;
                  if (colW < 220) { cols = 1; pad = padPx(); colW = w - 2 * pad; gap = 2 * pad; }
                }
                s.textContent =
                  'html{position:relative!important;overflow:hidden!important;height:100%!important;width:100%!important;}' +
                  'html body{position:relative!important;box-sizing:border-box!important;width:' + w + 'px!important;height:' + h + 'px!important;margin:0!important;' +
                  'padding:28px ' + pad + 'px 28px ' + pad + 'px!important;column-count:' + cols + '!important;column-width:' + colW + 'px!important;' +
                  'column-gap:' + gap + 'px!important;column-fill:auto!important;overflow:visible!important;' +
                  'max-width:none!important;}' +
                  'img,svg{max-height:' + (h - 70) + 'px!important;object-fit:contain!important;}' +
                  'h1,h2,h3{break-after:avoid!important;}';
              }
              function restoreFraction(f) {
                if (mode === 'paged') { measure(); goPage(Math.round(f * (total - 1)), false); }
                else { var h = document.documentElement.scrollHeight - window.innerHeight; window.scrollTo(0, Math.max(0, h) * f); }
              }
              window.__llmSetMode = function (paged, edge, sm, marginPct, cols) {
                var nextMode = paged ? 'paged' : 'scroll';
                var nextMargin = marginPct || 8;
                var nextCols = cols || 1;
                var layoutChanged = !modeInitialized || mode !== nextMode || margin !== nextMargin || columnCount !== nextCols;
                var frac = null;
                if (modeInitialized && layoutChanged && document.body) {
                  frac = (mode === 'paged') ? fraction() : scrollFraction();
                }
                mode = nextMode;
                edgeTap = !!edge; smooth = !!sm; margin = nextMargin; columnCount = nextCols;
                modeInitialized = true;
                if (layoutChanged) {
                  applyPagedStyle();
                  if (frac !== null) requestAnimationFrame(function () { restoreFraction(frac); });
                }
              };
              window.__llmGoFraction = function (f) { restoreFraction(f); };
      window.__llmMode = function () { return mode; };
      window.__llmToggleOrig = function (el) { var tr = el && el.closest && el.closest('.llm-tr'); if (tr) toggleOrig(tr); };
      window.__llmOpenLightbox = function (img) { openLightbox(img); };
      window.__llmTapSide = function (x) {
        var w = window.innerWidth;
        if (mode === 'paged') { if (x > w * 0.7) { turn(1); return true; } if (x < w * 0.3) { turn(-1); return true; } }
        return false;
      };
      // Klavye: sayfa modunda sayfa çevir, kaydırma modunda bir ekran kaydır
      window.__llmTurn = function (dir) {
        if (mode === 'paged') { turn(dir); return; }
        var step = window.innerHeight - 48;
        var max = document.documentElement.scrollHeight - window.innerHeight;
        if (dir > 0) {
          if (window.scrollY >= max - 2) post({ type: 'edge', dir: 'next' });
          else window.scrollTo({ top: Math.min(max, window.scrollY + step), behavior: smooth ? 'smooth' : 'auto' });
        } else {
          if (window.scrollY <= 2) post({ type: 'edge', dir: 'prev' });
          else window.scrollTo({ top: Math.max(0, window.scrollY - step), behavior: smooth ? 'smooth' : 'auto' });
        }
      };

              // ---- Seslendirme: bölümün paragrafları ve okunan paragrafın işaretlenmesi ----
              window.__llmSpeechParagraphs = function () {
                var vh = window.innerHeight, vw = window.innerWidth, out = [], start = -1;
                var paged = (mode === 'paged');
                document.querySelectorAll(BLOCKS).forEach(function (el) {
                  if (el.closest('.llm-tr') || el.querySelector(BLOCKS)) return;
                  var t = plain(el).replace(/\s+/g, ' ').trim();
                  if (t.length < 2 || !/\p{L}/u.test(t)) return;
                  var id = el.getAttribute('data-llm-id');
                  if (!id) { id = String(++counter); el.setAttribute('data-llm-id', id); }
                  if (start < 0) {
                    var r = el.getBoundingClientRect();
                    if (paged ? (r.right > 24 && r.left < vw) : (r.bottom > 24 && r.top < vh)) start = out.length;
                  }
                  out.push({ id: parseInt(id, 10), text: t });
                });
                return JSON.stringify({ paras: out, start: Math.max(0, start) });
              };
              window.__llmSpeakMark = function (id) {
                document.querySelectorAll('.llm-speak').forEach(function (e) { e.classList.remove('llm-speak'); });
                if (id === null || id === undefined) return;
                var el = document.querySelector('[data-llm-id="' + id + '"]');
                if (!el) return;
                if (el.classList.contains('llm-rep') && !el.classList.contains('llm-showorig') && el.nextElementSibling) el = el.nextElementSibling;
                el.classList.add('llm-speak');
                var rects = el.getClientRects();
                var r = rects.length ? rects[0] : el.getBoundingClientRect();
                if (mode === 'paged') {
                  measure();
                  var p = Math.floor((r.left + window.scrollX + 2) / pageW());
                  if (p !== curPage) goPage(p, true);
                } else if (r.top < 40 || r.bottom > window.innerHeight - 40) {
                  window.scrollTo({ top: Math.max(0, window.scrollY + r.top - window.innerHeight * 0.25), behavior: smooth ? 'smooth' : 'auto' });
                }
              };
              window.__llmSync = function () {
                if (mode !== 'paged') return;
                measure();
                curPage = Math.max(0, Math.min(total - 1, Math.round(window.scrollX / pageW())));
                report();
              };
              window.addEventListener('resize', function () {
                if (mode !== 'paged') return;
                var f = fraction();
                applyPagedStyle();
                requestAnimationFrame(function () { restoreFraction(f); });
              });
              window.addEventListener('load', function () { if (mode === 'paged') { measure(); report(); } });

              document.addEventListener('touchstart', function (e) {
                var t = e.touches[0];
                t0 = e.touches.length === 1 ? { x: t.clientX, y: t.clientY, lastX: t.clientX, lastY: t.clientY, time: Date.now() } : null;
              }, { passive: true });
              document.addEventListener('touchmove', function (e) {
                if (t0 && e.touches.length === 1) {
                  t0.lastX = e.touches[0].clientX;
                  t0.lastY = e.touches[0].clientY;
                }
                if (mode !== 'paged') return;
                var sel = window.getSelection();
                if (sel && sel.toString().trim().length > 0) return;
                if (e.cancelable) e.preventDefault();
              }, { passive: false });
              document.addEventListener('touchend', function (e) {
                if (!t0) return;
                var t = e.changedTouches[0], s = t0; t0 = null;
                var endX = t ? t.clientX : s.lastX;
                var endY = t ? t.clientY : s.lastY;
                var dx = endX - s.x, dy = endY - s.y;
                var sel = window.getSelection();
                if (sel && sel.toString().trim().length > 0) return;
                if (mode === 'paged' && Math.abs(dx) > 45 && Math.abs(dx) > Math.abs(dy) * 1.3) { turn(dx < 0 ? 1 : -1); return; }
                if (Math.abs(dx) > 12 || Math.abs(dy) > 12 || Date.now() - s.time > 350) return;
                if (e.target && e.target.closest && e.target.closest('a, .llm-code-bar, .llm-tbl-pin, #llm-pin-dock')) return;
                if (window.__llmVocTap && window.__llmVocTap(e.target)) return;
                var icn = e.target && e.target.closest && e.target.closest('.llm-ic');
                if (icn) { toggleOrig(icn.closest('.llm-tr')); return; }
                var pic = e.target && e.target.tagName === 'IMG' ? e.target : null;
                if (pic && !pic.closest('.llm-tr') && (pic.naturalWidth >= 200 || pic.getBoundingClientRect().width >= 80)) { openLightbox(pic); return; }
                var hl = e.target && e.target.closest && e.target.closest('.llm-hl');
                if (hl) { post({ type: 'hlTap', id: hl.getAttribute('data-hl') }); return; }
                var w = window.innerWidth;
                var side = endX > w * 0.7 || endX < w * 0.3;
                if (mode === 'paged') {
                  if (endX > w * 0.7) turn(1); else if (endX < w * 0.3) turn(-1);
                  else post({ type: 'center' });
                } else if (!edgeTap || !side) {
                  post({ type: 'center' });
                } else if (edgeTap) {
                  var step = window.innerHeight - 48;
                  var max = document.documentElement.scrollHeight - window.innerHeight;
                  if (endX > w * 0.7) {
                    if (window.scrollY >= max - 2) post({ type: 'edge', dir: 'next' });
                    else window.scrollTo(0, Math.min(max, window.scrollY + step));
                  } else if (endX < w * 0.3) {
                    if (window.scrollY <= 2) post({ type: 'edge', dir: 'prev' });
                    else window.scrollTo(0, Math.max(0, window.scrollY - step));
                  }
                }
              }, { passive: true });

              var timer = null;
              window.addEventListener('scroll', function () {
                if (mode === 'paged' || timer) return;
                timer = setTimeout(function () {
                  timer = null;
                  var h = document.documentElement.scrollHeight - window.innerHeight;
                  post({ type: 'scroll', f: h > 0 ? Math.min(1, Math.max(0, window.scrollY / h)) : 0 });
                }, 400);
              }, { passive: true });

              document.addEventListener('selectionchange', function () {
                var s = window.getSelection();
                post({ type: 'selection', has: !!s && s.toString().trim().length > 0 });
              });
            })();
