// Masaüstü tamamlayıcısı: fare/klavye ile sayfa çevirme, vurguya/görsele tıklama, dipnot bağlantıları.
(function () {
  if (window.__llmDesktop) return;
  window.__llmDesktop = true;
  function post(m) { if (typeof window.LlmBridge === 'function') window.LlmBridge(JSON.stringify(m)); }
  function hasSel() { var s = window.getSelection(); return !!s && s.toString().trim().length > 0; }

  document.addEventListener('keydown', function (e) {
    if (e.ctrlKey || e.metaKey || e.altKey) return;
    var k = e.key;
    if (k === 'ArrowRight' || k === 'PageDown' || (k === ' ' && !e.shiftKey)) { e.preventDefault(); window.__llmTurn(1); }
    else if (k === 'ArrowLeft' || k === 'PageUp' || (k === ' ' && e.shiftKey)) { e.preventDefault(); window.__llmTurn(-1); }
    else if (k === 'ArrowDown' || k === 'ArrowUp') { post({ type: 'key', key: k }); }
  });

  // Dil öğrenme: kelime ipucunu (ruby) kaldır / ipucuna dokunma
  window.__llmUnGloss = function (words) {
    var set = {};
    words.forEach(function (w) { set[String(w).toLowerCase()] = 1; });
    document.querySelectorAll('ruby.llm-ruby').forEach(function (r) {
      var t = r.firstChild ? r.firstChild.textContent : '';
      if (set[t.toLowerCase().replace(/^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$/gu, '')]) r.parentNode.replaceChild(document.createTextNode(t), r);
    });
    if (document.body) document.body.normalize();
  };

  document.addEventListener('mouseup', function (e) {
    if (e.button !== 0 || hasSel()) return;
    var t = e.target;
    if (!t || !t.closest) return;
    var rb = t.closest('ruby.llm-ruby');
    if (rb) {
      var blk = rb.closest('p,li,blockquote,dd,div');
      var para = blk ? (blk.innerText || '').replace(/\s+/g, ' ').trim().slice(0, 600) : '';
      post({ type: 'glossTap', word: rb.firstChild ? rb.firstChild.textContent : '', gloss: (rb.querySelector('rt') || {}).textContent || '', paragraph: para });
      return;
    }
    if (t.closest('a, button, .llm-code-bar, .llm-tbl-pin, #llm-pin-dock, #llm-lb')) return;
    if (window.__llmVocTap && window.__llmVocTap(t)) return;
    var icn = t.closest('.llm-ic');
    if (icn) { window.__llmToggleOrig(icn); return; }
    if (t.tagName === 'IMG' && !t.closest('.llm-tr') && (t.naturalWidth >= 200 || t.getBoundingClientRect().width >= 80)) { window.__llmOpenLightbox(t); return; }
    var hl = t.closest('.llm-hl');
    if (hl) { post({ type: 'hlTap', id: hl.getAttribute('data-hl') }); return; }
    if (window.__llmTapSide(e.clientX)) return;
    post({ type: 'center' });
  });

  window.addEventListener('wheel', function (e) {
    if (window.__llmMode && window.__llmMode() === 'paged') {
      e.preventDefault();
      if (Math.abs(e.deltaY) > 4 || Math.abs(e.deltaX) > 4) window.__llmTurn((e.deltaY || e.deltaX) > 0 ? 1 : -1);
    }
  }, { passive: false });
})();
