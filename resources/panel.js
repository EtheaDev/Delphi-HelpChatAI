/* HelpChat panel — Ethea S.r.l. — Apache 2.0.
   HTMX drives the structure (history load, send, clear as HTML fragment swaps);
   the reply polling uses fetch so a transient error never surfaces as a page
   error. window.HC is injected by the server: {token, apiBase, pollMs, maxPolls,
   lang, labels, docs, docBase}. Native hosts call window.hcAsk(text, send),
   window.hcFocus(), window.hcOpenDoc(page), window.hcSystem(text),
   window.hcSetAssistant(name, iconDataUri) and, where they can listen,
   window.hcVoiceEnable/hcVoiceState/hcVoiceText.
   Links never navigate the panel: a documentation page (relative link, or one
   starting with docBase, when the server has docs) opens in the documentation
   view; any other relative link does nothing; http(s)/mailto links are left to
   the host, which opens them outside.
   The question box empties as soon as a question leaves; Up/Down recall the
   previous questions (the user bubbles of the conversation plus what was sent
   in this page), like a shell.
   Attachments (HC.attach): the clip and dropping a file on the panel post the
   bytes to /api/attach, which answers with the chip to draw. They belong to
   the conversation, not to one question - they are sent again with every
   question until ↺ clears it, which is what makes a second question about the
   same document work.
   The file-type glyphs are Material Design Icons (Pictogrammers), Apache 2.0:
   generic glyphs, no brand logo - the Brand/Logos category of that set is
   excluded from its licence and none of it is used here. */
(function () {
  'use strict';
  var HC = window.HC || {};
  var TOKEN_HEADER = 'X-HelpChat-Token';
  // The layout may be the application's (PanelTemplateFile): only the four
  // elements below are required, and the server refuses a template without
  // them. Any other element it leaves out is replaced by a hidden one that
  // is not in the page, so the code that would drive it runs on nothing and
  // the feature is simply not there.
  function part(id, tag) {
    var el = id ? document.getElementById(id) : null;
    if (el) return el;
    el = document.createElement(tag || 'div');
    el.hidden = true;
    return el;
  }
  var body = document.getElementById('hc-body');
  var form = document.getElementById('hc-form');
  var input = document.getElementById('hc-input');
  var sendBtn = document.getElementById('hc-send');
  var stopBtn = part('hc-stop', 'button');
  var footer = document.querySelector('.hc-chat-footer') || part('', 'footer');
  // No documentation view in the layout: page links are not intercepted.
  if (!document.getElementById('hc-doc')) HC.docs = false;
  var docView = part('hc-doc', 'section');
  var docBody = part('hc-doc-body');
  var docTitle = part('hc-doc-title', 'span');
  var micBtn = part('hc-mic', 'button');
  var docPage = '';          // page shown in the documentation view
  var docHistory = [];       // pages to go back to, inside the view
  var MAX_QUESTIONS = 100;
  var questions = [];        // previous questions, oldest first
  var questionPos = -1;      // index being shown by Up/Down; -1 = the draft
  var questionDraft = '';    // what was typed before browsing the questions
  var polling = {};          // message id -> attempts
  var pollingCount = 0;
  var attachBar = part('hc-attachments');
  var fileInput = part('hc-file', 'input');
  var clipBtn = part('hc-clip', 'button');
  var attachments = [];      // {id, name, sizeText, ext} as the server took them
  var attachSeq = 0;         // local id of a chip while it is still uploading

  var NEWLINE = '\n';

  function api(path) { return (HC.apiBase || '') + path; }

  // ---- save as PDF -------------------------------------------------------------
  // The page asks, the engine builds the document and the host prints it and
  // puts it where the user says: a browser cannot write a file by itself, and
  // the panel has no business knowing how it is done.
  var pdfBtn = part('hc-pdf', 'button');
  var docPdfBtn = part('hc-doc-pdf', 'button');
  var copyBtn = part('hc-copy', 'button');
  var docCopyBtn = part('hc-doc-copy', 'button');
  var PDF_GLYPH = '<svg viewBox="0 0 24 24" aria-hidden="true">' +
    '<path d="M5,20H19V18H5M19,9H15V3H9V9H5L12,16L19,9Z"/></svg>';
  var COPY_GLYPH = '<svg viewBox="0 0 24 24" aria-hidden="true">' +
    '<path d="M19,21H8V7H19M19,5H8A2,2 0 0,0 6,7V21A2,2 0 0,0 8,23H19A2,2 0 0,0 ' +
    '21,21V7A2,2 0 0,0 19,5M16,1H4A2,2 0 0,0 2,3V17H4V3H16V1Z"/></svg>';
  var DONE_GLYPH = '<svg viewBox="0 0 24 24" aria-hidden="true">' +
    '<path d="M21,7L9,19L3.5,13.5L4.91,12.09L9,16.17L19.59,5.59L21,7Z"/></svg>';
  function pdfOn() { return HC.pdf !== false && HC.hostCommands !== false; }
  function requestPdf(kind, id) {
    var headers = {};
    headers[TOKEN_HEADER] = HC.token;
    headers['Content-Type'] = 'application/x-www-form-urlencoded; charset=UTF-8';
    fetch(api('/api/pdf'), {
      method: 'POST', headers: headers,
      body: 'kind=' + encodeURIComponent(kind) + '&id=' + encodeURIComponent(id || '')
    }).then(function (r) {
      // A remote server keeps the document for its client: the host channel
      // is told, and the transport takes it. A local server handed it over.
      if (r.ok) return tellRemoteHost('pdf');
      // 501: nobody on this side can write a file (a client with no channel).
      // 404: there is nothing to print yet.
      showSystem(r.status === 501 ? HC.labels.pdfUnavailable : HC.labels.pdfNothing);
    }).catch(function () { showSystem(HC.labels.sendError); });
  }
  function setGlyph(btn, label, glyph) {
    btn.innerHTML = glyph || PDF_GLYPH;
    btn.title = label;
    btn.setAttribute('aria-label', label);
    btn.hidden = false;
  }

  // ---- copy to the clipboard ---------------------------------------------
  // Both flavours at once: the HTML keeps the bold, the lists and the tables
  // for a word processor, the plain text is what an editor or a plain mail
  // gets. This one needs nobody - no engine, no host - so it is there even
  // when the engine is remote and the PDF button is not.
  function copyRich(html, text, btn) {
    var done = function () { flashDone(btn); };
    var fallback = function () {
      // No ClipboardItem, or it was refused: select a hidden node and let the
      // browser put both flavours there, which is what copying a selection
      // has always done.
      var holder = document.createElement('div');
      holder.setAttribute('aria-hidden', 'true');
      holder.style.cssText =
        'position:fixed;left:-9999px;top:0;white-space:pre-wrap;user-select:text';
      holder.innerHTML = html;
      document.body.appendChild(holder);
      var ok = false;
      var sel = window.getSelection();
      try {
        var range = document.createRange();
        range.selectNodeContents(holder);
        sel.removeAllRanges();
        sel.addRange(range);
        ok = document.execCommand('copy');
      } catch (e) { ok = false; }
      sel.removeAllRanges();
      document.body.removeChild(holder);
      if (ok) done(); else showSystem(HC.labels.copyFailed);
      focusInput();
    };
    if (window.ClipboardItem && navigator.clipboard && navigator.clipboard.write) {
      try {
        var item = new ClipboardItem({
          'text/html': new Blob([html], { type: 'text/html' }),
          'text/plain': new Blob([text], { type: 'text/plain' })
        });
        navigator.clipboard.write([item]).then(done, fallback);
        return;
      } catch (e) { /* down to the selection */ }
    }
    fallback();
  }
  // The button says it took, for a moment, then goes back to what it was.
  function flashDone(btn) {
    if (!btn) return;
    var title = btn.title;
    btn.innerHTML = DONE_GLYPH;
    btn.classList.add('hc-done');
    btn.title = HC.labels.copied;
    btn.setAttribute('aria-label', HC.labels.copied);
    setTimeout(function () {
      btn.innerHTML = COPY_GLYPH;
      btn.classList.remove('hc-done');
      btn.title = title;
      btn.setAttribute('aria-label', title);
    }, 1400);
  }
  // What a turn is made of, on both sides: the HTML the engine sent, and the
  // text the browser lays out from it - which is why a table copied as text
  // still reads as a table.
  function bubbleOf(node) { return node ? node.querySelector('.hc-chat-bubble') : null; }
  function copyAnswer(id, btn) {
    var bubble = bubbleOf(findMsg(id));
    if (!bubble) return;
    copyRich(bubble.innerHTML, bubble.innerText, btn);
  }
  function copyConversation(btn) {
    var nodes = body.querySelectorAll('.hc-chat-msg[data-msgid]');
    var html = '', text = '', i, node, bubble, who;
    for (i = 0; i < nodes.length; i++) {
      node = nodes[i];
      // A reply still being written, and the errors, are not the
      // conversation: the printed document leaves them out too.
      if (node.hasAttribute('data-pending') || node.hasAttribute('data-error')) continue;
      bubble = bubbleOf(node);
      if (!bubble) continue;
      who = node.classList.contains('hc-chat-user')
        ? HC.labels.roleUser : HC.labels.roleAssistant;
      html += '<p><strong>' + escapeHtml(who) + '</strong></p>' + bubble.innerHTML;
      text += who + ':' + NEWLINE + bubble.innerText + NEWLINE + NEWLINE;
    }
    if (!html) { showSystem(HC.labels.pdfNothing); return; }
    copyRich('<div>' + html + '</div>', text, btn);
  }
  // An answer gets its button after every swap and after every poll that
  // replaced the bubble: the node that had one is gone.
  function answerButton(node, attribute, label, glyph) {
    if (node.querySelector('[' + attribute + ']')) return;
    var btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'hc-chat-mbtn';
    btn.setAttribute(attribute, node.getAttribute('data-msgid'));
    setGlyph(btn, label, glyph);
    node.appendChild(btn);
  }
  function decorateAnswers() {
    var nodes = body.querySelectorAll(
      '.hc-chat-assistant[data-msgid]:not([data-pending]):not([data-error])');
    for (var i = 0; i < nodes.length; i++) {
      answerButton(nodes[i], 'data-copy-msg', HC.labels.copyAnswer, COPY_GLYPH);
      if (pdfOn())
        answerButton(nodes[i], 'data-pdf-msg', HC.labels.pdfAnswer, PDF_GLYPH);
    }
  }
  function scrollBottom() { body.scrollTop = body.scrollHeight; }
  function findMsg(id) {
    var nodes = body.querySelectorAll('[data-msgid]');
    for (var i = 0; i < nodes.length; i++) if (nodes[i].getAttribute('data-msgid') === id) return nodes[i];
    return null;
  }
  function escapeHtml(s) {
    return String(s).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }
  // A system bubble (the answer of a command, a notice) is never stored, so
  // the user may take it away: the X removes it from the page and nothing else.
  function systemBubble(html) {
    var div = document.createElement('div');
    div.className = 'hc-chat-msg hc-chat-system';
    div.innerHTML = '<div class="hc-chat-bubble"><button type="button" class="hc-chat-dismiss"' +
      ' title="' + escapeHtml(HC.labels.close || '') + '" aria-label="' + escapeHtml(HC.labels.close || '') +
      '">&times;</button>' + html + '</div>';
    div.querySelector('.hc-chat-dismiss').addEventListener('click', function () {
      if (div.parentNode) div.parentNode.removeChild(div);
      focusInput();
    });
    body.appendChild(div);
    return div;
  }
  function showSystem(text) {
    systemBubble(escapeHtml(text));
    scrollBottom();
  }
  function setBusy(on) {
    stopBtn.hidden = !on;
    sendBtn.hidden = on;
  }

  // ---- reply polling (recursive timeout: no interval to cancel) -------------
  function startPoll(id) {
    if (polling[id] !== undefined) return;
    polling[id] = 0;
    pollingCount++;
    setBusy(true);
    poll(id);
  }
  function stopPoll(id) {
    if (polling[id] === undefined) return;
    delete polling[id];
    pollingCount--;
    if (pollingCount <= 0) { pollingCount = 0; setBusy(false); focusInput(); }
    if (timing.start && !timing.done) { timing.done = Date.now(); touchState(); }
  }
  // The server refuses the session of this page (a remote one expired it, or
  // was restarted): the host is asked, once, to load the page again with a
  // new session. Only a host channel can hear it; with none the page says so.
  var reloadAsked = false;
  function sessionLost() {
    if (reloadAsked) return;
    reloadAsked = true;
    uiCommand('reload');
  }
  // A reply that will not arrive stops looking like one that is coming: the
  // dots would stay for ever.
  function failPending(id) {
    var el = findMsg(id);
    if (!el || !el.hasAttribute('data-pending')) return;
    el.removeAttribute('data-pending');
    el.setAttribute('data-error', '1');
    el.classList.add('hc-chat-msg-error');
    var bubble = el.querySelector('.hc-chat-bubble');
    if (bubble && bubble.querySelector('.hc-chat-typing')) bubble.textContent = HC.labels.sendError;
    else showSystem(HC.labels.sendError);
  }
  function poll(id) {
    if (polling[id] === undefined) return;
    if (++polling[id] > (HC.maxPolls || 900)) {
      // Waited long enough: the reply is cancelled, not left running unseen.
      var cancelHeaders = {}; cancelHeaders[TOKEN_HEADER] = HC.token;
      fetch(api('/api/cancel/' + encodeURIComponent(id)),
        { method: 'POST', headers: cancelHeaders }).catch(function () {});
      failPending(id);
      stopPoll(id);
      return;
    }
    var headers = {}; headers[TOKEN_HEADER] = HC.token;
    fetch(api('/api/poll/' + encodeURIComponent(id)), { headers: headers, cache: 'no-store' })
      .then(function (r) {
        if (r.status === 403) sessionLost();
        // The model called an action of the application, and the engine is
        // remote: the host is told, and takes the call from the server.
        if (r.headers.get('X-HelpChat-Actions')) uiCommand('actions');
        return r.ok ? r.text() : null;
      })
      .then(function (html) {
        var el = findMsg(id);
        if (html === null) { failPending(id); stopPoll(id); return; }
        if (!el || !html) { stopPoll(id); return; }
        el.outerHTML = html;               // the old node is gone: re-read it
        decorateAnswers();
        scrollBottom();
        var fresh = findMsg(id);
        if (timing.start && !timing.first && fresh && fresh.textContent.trim()) timing.first = Date.now();
        if (!fresh || !fresh.hasAttribute('data-pending')) { stopPoll(id); return; }
        setTimeout(function () { poll(id); }, HC.pollMs || 800);
      })
      .catch(function () {                 // transient error: just retry
        setTimeout(function () { poll(id); }, HC.pollMs || 800);
      });
  }
  function watchPending() {
    var nodes = body.querySelectorAll('[data-pending]');
    for (var i = 0; i < nodes.length; i++) startPoll(nodes[i].getAttribute('data-msgid'));
  }
  function cancelAll() {
    var headers = {}; headers[TOKEN_HEADER] = HC.token;
    Object.keys(polling).forEach(function (id) {
      fetch(api('/api/cancel/' + encodeURIComponent(id)), { method: 'POST', headers: headers }).catch(function () {});
    });
  }

  // ---- previous questions (Up/Down) -------------------------------------------
  function rememberQuestion(text) {
    text = String(text || '').trim();
    if (!text) return;
    if (questions[questions.length - 1] !== text) questions.push(text);
    if (questions.length > MAX_QUESTIONS) questions.shift();
  }
  // The conversation already holds the questions of earlier sessions: when the
  // history is (re)loaded they seed the list, if nothing was asked here yet.
  function seedQuestions() {
    if (questions.length) return;
    var nodes = body.querySelectorAll('.hc-chat-user .hc-chat-bubble');
    for (var i = 0; i < nodes.length; i++) rememberQuestion(nodes[i].innerText);
  }
  function showQuestion(pos) {
    questionPos = pos;
    input.value = pos < 0 ? questionDraft : questions[pos];
    autosize();
    input.setSelectionRange(input.value.length, input.value.length);
  }
  // Up only from the first line and Down only from the last one, so a
  // multi-line question can still be edited with the arrows.
  function onFirstLine() { return input.value.lastIndexOf('\n', input.selectionStart - 1) < 0; }
  function onLastLine() { return input.value.indexOf('\n', input.selectionEnd) < 0; }
  function browseQuestions(e) {
    if (e.shiftKey || e.altKey || e.ctrlKey || e.metaKey || !questions.length) return;
    if (e.key === 'ArrowUp' && onFirstLine()) {
      if (questionPos === 0) { e.preventDefault(); return; }
      if (questionPos < 0) questionDraft = input.value;
      e.preventDefault();
      showQuestion(questionPos < 0 ? questions.length - 1 : questionPos - 1);
    } else if (e.key === 'ArrowDown' && onLastLine() && questionPos >= 0) {
      e.preventDefault();
      showQuestion(questionPos + 1 < questions.length ? questionPos + 1 : -1);
    }
  }

  // ---- htmx wiring ---------------------------------------------------------
  // In htmx 2 detail.elt of a swap event is the target: who sent the request is
  // detail.requestConfig.elt.
  function fromForm(e) { return e.detail.requestConfig && e.detail.requestConfig.elt === form; }
  document.body.addEventListener('htmx:configRequest', function (e) {
    e.detail.headers[TOKEN_HEADER] = HC.token;
    if (e.detail.elt !== form) return;
    var text = (e.detail.parameters.message || '').trim();
    if (!text) { e.preventDefault(); return; }
    // A file is still going up: the question waits for it, in its box, and
    // leaves by itself when the upload is over - sent now, it would be
    // answered without the document.
    if (text.charAt(0) !== '/' && uploading()) {
      e.preventDefault();
      sendHeld = true;
      return;
    }
    // A slash command is not a question: it never reaches the model.
    if (text.charAt(0) === '/') {
      e.preventDefault();
      // A word that is no command - a path, a typo - is said to be unknown
      // and stays in its box: emptied, a question that began with a path
      // was lost.
      var word = /^\/(\S+)/.exec(text);
      if (!commands.length || (word && commandByName(word[1].toLowerCase()))) {
        input.value = '';
        autosize();
      }
      runCommand(text);
      return;
    }
    rememberQuestion(text);
  });
  // The parameters are already taken: the box empties while the reply comes.
  document.body.addEventListener('htmx:beforeRequest', function (e) {
    if (e.detail.elt !== form) return;
    if (voiceOn) uiCommand('mic-stop');   // the question is leaving: stop listening
    timing = { start: Date.now(), first: 0, done: 0 };
    input.value = '';
    questionPos = -1;
    questionDraft = '';
    autosize();
    touchState();
  });
  document.body.addEventListener('htmx:afterSwap', function (e) {
    if (e.detail.target !== body) return;
    // The conversation was cleared: the engine dropped its attachments with
    // it, so the bar has to go as well.
    if (e.detail.requestConfig &&
        String(e.detail.requestConfig.path || '').indexOf('/api/clear') >= 0) {
      attachments = [];
      renderAttachments();
    }
    // A question, a new chat, another chat: the title may have changed.
    refreshChats();
    scrollBottom();
    watchPending();
    decorateAnswers();
    if (!fromForm(e)) seedQuestions();
    focusInput();          // every command ends with the caret back in the box
  });
  document.body.addEventListener('htmx:responseError', function (e) {
    if (e.detail.xhr && e.detail.xhr.status === 403) sessionLost();
    showSystem(HC.labels.sendError);
  });
  document.body.addEventListener('htmx:sendError', function () { showSystem(HC.labels.sendError); });

  // ---- documentation view ------------------------------------------------------
  function hasScheme(href) { return /^[a-z][a-z0-9+.\-]*:/i.test(href) || href.indexOf('//') === 0; }
  function docIsOpen() { return !docView.hidden; }
  // {page, hash} of a documentation link, or null. A relative link is resolved
  // against the page it is in (inside the view) or against the root (a reply).
  function docTarget(href, fromDoc) {
    if (!HC.docs || !href) return null;
    var base = HC.docBase || '';
    if (base && href.toLowerCase().indexOf(base.toLowerCase()) === 0) href = href.substring(base.length);
    else if (hasScheme(href)) return null;
    if (href.charAt(0) === '#') return null;
    var u;
    try { u = new URL(href, 'http://doc/' + (fromDoc ? docPage : '')); } catch (ex) { return null; }
    var page = u.pathname.replace(/^\/+/, '');
    try { page = decodeURIComponent(page); } catch (ex) { /* keep it encoded */ }
    return page ? { page: page, hash: u.hash } : null;
  }
  function showDoc(on) {
    docView.hidden = !on;
    body.hidden = on;
    footer.hidden = on;
    if (!on) { docBody.innerHTML = ''; docPage = ''; docHistory = []; scrollBottom(); focusInput(); }
    touchState();
  }
  function scrollToHash(hash) {
    var target = null;
    if (hash && hash.length > 1) {
      var id = hash.substring(1);
      try { id = decodeURIComponent(id); } catch (ex) { /* as is */ }
      target = document.getElementById(id) || document.getElementsByName(id)[0] || null;
    }
    if (target && docBody.contains(target)) target.scrollIntoView(); else docBody.scrollTop = 0;
  }
  // mode: 'new' (from the chat or the host: a fresh history), 'link' (from a
  // page: the current one is remembered), 'back' (from the history).
  function openDoc(page, hash, mode) {
    // A layout with no documentation view: nothing to open the page in.
    if (!HC.docs) return;
    var headers = {}; headers[TOKEN_HEADER] = HC.token;
    fetch(api('/api/doc?page=' + encodeURIComponent(page)), { headers: headers, cache: 'no-store' })
      .then(function (r) { return r.ok ? r.text() : null; })
      .then(function (html) {
        if (mode === 'new') docHistory = [];
        else if (mode === 'link' && docPage) docHistory.push(docPage);
        if (html === null) {
          docBody.innerHTML = '<p class="hc-chat-doc-missing">' +
            escapeHtml(fmt(HC.labels.docNotFound, page)) + '</p>';
          docTitle.textContent = page;
          docPage = '';
        } else {
          docBody.innerHTML = html;
          var article = docBody.firstElementChild;
          docPage = (article && article.getAttribute('data-page')) || page;
          docTitle.textContent = (article && article.getAttribute('data-title')) || page;
        }
        showDoc(true);
        scrollToHash(hash);
      })
      .catch(function () { showSystem(HC.labels.sendError); });
  }
  function docBack() {
    if (docHistory.length) openDoc(docHistory.pop(), '', 'back'); else showDoc(false);
  }
  part('hc-doc-back', 'button').addEventListener('click', docBack);
  document.addEventListener('click', function (e) {
    var a = e.target && e.target.closest ? e.target.closest('a[href]') : null;
    if (!a) return;
    var href = a.getAttribute('href');
    var fromDoc = docBody.contains(a);
    if (href.charAt(0) === '#') { e.preventDefault(); if (fromDoc) scrollToHash(href); return; }
    var target = docTarget(href, fromDoc);
    if (target) { e.preventDefault(); openDoc(target.page, target.hash, fromDoc ? 'link' : 'new'); return; }
    // A relative link that is not a page would load a server path in the panel.
    if (!hasScheme(href)) e.preventDefault();
  });

  // ---- keyboard and buttons --------------------------------------------------
  // The box grows with the text, up to 120 px. Empty, it goes back to the
  // height of one line: Chromium counts the placeholder in scrollHeight, so a
  // placeholder that wraps (a narrow panel, the stop button beside the box)
  // kept an empty box two lines tall.
  function autosize() {
    if (!input.value) {
      input.style.height = '';
      return;
    }
    input.style.height = 'auto';
    input.style.height = Math.min(input.scrollHeight, 120) + 'px';
  }
  // The caret belongs in the question box: every command puts it back there,
  // unless the documentation view is open, which has a focus of its own.
  function focusInput() {
    if (docIsOpen()) return;
    try { input.focus({ preventScroll: true }); } catch (ex) { input.focus(); }
  }
  // Clicking a button must not take the focus away in the first place: it is
  // the default action of mousedown that moves it, and the click still happens.
  document.addEventListener('mousedown', function (e) {
    var el = e.target;
    while (el && el !== document.body) {
      if (el.tagName === 'BUTTON') { e.preventDefault(); return; }
      el = el.parentNode;
    }
  });
  function submit() {
    if (!input.value.trim()) return;
    htmx.trigger(form, 'submit');
  }
  // The page has no bridge to its host (FMX exposes none, a remote page has no
  // native side): what it asks of its host is an HTTP call the host listens to —
  // the same server when the engine is local, the loopback host channel when the
  // engine is remote. HC.hostCommands false means nobody is listening.
  function uiCommand(name) {
    if (HC.hostCommands === false) return Promise.resolve();
    var headers = {}; headers[TOKEN_HEADER] = HC.uiToken || HC.token;
    return fetch((HC.uiBase || HC.apiBase || '') + '/api/ui/' + name,
      { method: 'POST', headers: headers }).catch(function () {});
  }
  // A local server tells its host of a switch itself; a remote one cannot
  // reach the application, so the page does, through the host channel.
  function tellRemoteHost(name) {
    return HC.uiBase ? uiCommand(name) : Promise.resolve();
  }
  function closePanel() { uiCommand('close'); }

  // ---- voice input -----------------------------------------------------------
  // The page owns no microphone: the host listens (Windows speech recognition)
  // and pushes what it hears through hcVoiceText. A hypothesis replaces the
  // previous one, a recognized sentence stays, so the box fills while talking.
  var voiceOn = false;
  var voiceBase = '';      // the box before the dictation, plus every final piece
  function voiceJoin(a, b) {
    if (!a) return b;
    if (!b) return a;
    return /[\s([]$/.test(a) ? a + b : a + ' ' + b;
  }
  function voiceShow(hypothesis) {
    input.value = voiceJoin(voiceBase, hypothesis || '');
    autosize();
    input.setSelectionRange(input.value.length, input.value.length);
  }
  if (micBtn) {
    micBtn.addEventListener('click', function () {
      uiCommand(voiceOn ? 'mic-stop' : 'mic-start');
    });
  }
  // The microphone belongs to the host, not to the page: only a host that can
  // listen shows the button, and it brings its own label (already localized).
  window.hcVoiceEnable = function (on, label) {
    if (!micBtn) return;
    micBtn.hidden = !on;
    if (label) {
      micBtn.title = String(label);
      micBtn.setAttribute('aria-label', String(label));
    }
    if (!on) window.hcVoiceState(false);
  };
  // The host says when it starts and stops listening: two commands, never a
  // toggle, so the page and the host cannot disagree about the state.
  window.hcVoiceState = function (on) {
    voiceOn = !!on;
    if (micBtn) micBtn.setAttribute('aria-pressed', voiceOn ? 'true' : 'false');
    if (voiceOn) {
      voiceBase = input.value;
      focusInput();
    }
  };
  window.hcVoiceText = function (text, final) {
    if (!voiceOn) return;
    if (final) { voiceBase = voiceJoin(voiceBase, String(text || '')); voiceShow(''); }
    else voiceShow(String(text || ''));
    questionPos = -1;
  };
  input.addEventListener('input', function () { questionPos = -1; autosize(); touchState(); });
  input.addEventListener('keydown', function (e) {
    if (e.key === 'ArrowUp' || e.key === 'ArrowDown') browseQuestions(e);
    else if (e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); submit(); }
    // Escape is the document's (below): handled here too, the panel was
    // asked to close twice, and with the documentation view open it closed
    // instead of going back to the chat.
  });
  document.addEventListener('keydown', function (e) {
    if (e.key !== 'Escape') return;
    if (docIsOpen()) { e.preventDefault(); showDoc(false); } else closePanel();
  });
  stopBtn.addEventListener('click', cancelAll);

  // ---- attachments -----------------------------------------------------------
  // One glyph per family, drawn at 24x24. A document is red, a spreadsheet
  // green, a presentation orange, an image purple: the convention everyone
  // reads at a glance, and none of it is a logo.
  var ICONS = {
    pdf: ['#d93025', 'M19 3H5C3.9 3 3 3.9 3 5V19C3 20.1 3.9 21 5 21H19C20.1 21 21 20.1 21 19V5C21 3.9 20.1 3 19 3M9.5 11.5C9.5 12.3 8.8 13 8 13H7V15H5.5V9H8C8.8 9 9.5 9.7 9.5 10.5V11.5M14.5 13.5C14.5 14.3 13.8 15 13 15H10.5V9H13C13.8 9 14.5 9.7 14.5 10.5V13.5M18.5 10.5H17V11.5H18.5V13H17V15H15.5V9H18.5V10.5M12 10.5H13V13.5H12V10.5M7 10.5H8V11.5H7V10.5Z'],
    image: ['#8e24aa', 'M13,9H18.5L13,3.5V9M6,2H14L20,8V20A2,2 0 0,1 18,22H6C4.89,22 4,21.1 4,20V4C4,2.89 4.89,2 6,2M6,20H15L18,20V12L14,16L12,14L6,20M8,9A2,2 0 0,0 6,11A2,2 0 0,0 8,13A2,2 0 0,0 10,11A2,2 0 0,0 8,9Z'],
    word: ['#2b579a', 'M15.5,17H14L12,9.5L10,17H8.5L6.1,7H7.8L9.34,14.5L11.3,7H12.7L14.67,14.5L16.2,7H17.9M19,3H5C3.89,3 3,3.89 3,5V19A2,2 0 0,0 5,21H19A2,2 0 0,0 21,19V5C21,3.89 20.1,3 19,3Z'],
    excel: ['#217346', 'M16.2,17H14.2L12,13.2L9.8,17H7.8L11,12L7.8,7H9.8L12,10.8L14.2,7H16.2L13,12M19,3H5C3.89,3 3,3.89 3,5V19A2,2 0 0,0 5,21H19A2,2 0 0,0 21,19V5C21,3.89 20.1,3 19,3Z'],
    ppt: ['#d24726', 'M9.8,13.4H12.3C13.8,13.4 14.46,13.12 15.1,12.58C15.74,12.03 16,11.25 16,10.23C16,9.26 15.75,8.5 15.1,7.88C14.45,7.29 13.83,7 12.3,7H8V17H9.8V13.4M19,3A2,2 0 0,1 21,5V19A2,2 0 0,1 19,21H5A2,2 0 0,1 3,19V5C3,3.89 3.9,3 5,3H19M9.8,12V8.4H12.1C12.76,8.4 13.27,8.65 13.6,9C13.93,9.35 14.1,9.72 14.1,10.24C14.1,10.8 13.92,11.19 13.6,11.5C13.28,11.81 12.9,12 12.22,12H9.8Z'],
    csv: ['#217346', 'M14 2H6C4.9 2 4 2.9 4 4V20C4 21.1 4.9 22 6 22H18C19.1 22 20 21.1 20 20V8L14 2M15 16L13 20H10L12 16H9V11H15V16M13 9V3.5L18.5 9H13Z'],
    json: ['#b08000', 'M5,3H7V5H5V10A2,2 0 0,1 3,12A2,2 0 0,1 5,14V19H7V21H5C3.93,20.73 3,20.1 3,19V15A2,2 0 0,0 1,13H0V11H1A2,2 0 0,0 3,9V5A2,2 0 0,1 5,3M19,3A2,2 0 0,1 21,5V9A2,2 0 0,0 23,11H24V13H23A2,2 0 0,0 21,15V19A2,2 0 0,1 19,21H17V19H19V14A2,2 0 0,1 21,12A2,2 0 0,1 19,10V5H17V3H19M12,15A1,1 0 0,1 13,16A1,1 0 0,1 12,17A1,1 0 0,1 11,16A1,1 0 0,1 12,15M8,15A1,1 0 0,1 9,16A1,1 0 0,1 8,17A1,1 0 0,1 7,16A1,1 0 0,1 8,15M16,15A1,1 0 0,1 17,16A1,1 0 0,1 16,17A1,1 0 0,1 15,16A1,1 0 0,1 16,15Z'],
    text: ['', 'M6,2A2,2 0 0,0 4,4V20A2,2 0 0,0 6,22H18A2,2 0 0,0 20,20V8L14,2H6M6,4H13V9H18V20H6V4M8,12V14H16V12H8M8,16V18H13V16H8Z'],
    other: ['', 'M14,2H6A2,2 0 0,0 4,4V20A2,2 0 0,0 6,22H18A2,2 0 0,0 20,20V8L14,2M18,20H6V4H13V9H18V20Z']
  };
  var BY_EXT = {
    pdf: 'pdf',
    png: 'image', jpg: 'image', jpeg: 'image', gif: 'image', webp: 'image', bmp: 'image',
    doc: 'word', docx: 'word', odt: 'word', rtf: 'word',
    xls: 'excel', xlsx: 'excel', ods: 'excel',
    ppt: 'ppt', pptx: 'ppt', odp: 'ppt',
    csv: 'csv', tsv: 'csv',
    json: 'json',
    txt: 'text', md: 'text', log: 'text', ini: 'text', xml: 'text', yaml: 'text', yml: 'text'
  };
  function iconFor(ext) { return ICONS[BY_EXT[String(ext || '').toLowerCase()] || 'other']; }
  function iconSvg(ext) {
    var icon = iconFor(ext);
    return '<svg class="hc-chat-chip-icon" viewBox="0 0 24 24" aria-hidden="true">' +
      '<path fill="' + (icon[0] || 'currentColor') + '" d="' + icon[1] + '"/></svg>';
  }

  function renderAttachments() {
    if (!attachBar) return;
    var html = '';
    for (var i = 0; i < attachments.length; i++) {
      var a = attachments[i];
      html += '<span class="hc-chat-chip' + (a.busy ? ' hc-chat-chip-busy' : '') +
        '" data-att="' + escapeHtml(a.id) + '" title="' + escapeHtml(a.name) + '">' +
        (a.busy ? '<span class="hc-chat-spinner" role="progressbar"></span>' : iconSvg(a.ext)) +
        '<span class="hc-chat-chip-name">' + escapeHtml(a.name) + '</span>' +
        (a.sizeText ? '<span class="hc-chat-chip-size">' + escapeHtml(a.sizeText) + '</span>' : '') +
        (a.busy ? '' : '<button type="button" class="hc-chat-chip-x" data-att-x="' +
          escapeHtml(a.id) + '" title="' + escapeHtml(HC.labels.attachRemove || '') +
          '" aria-label="' + escapeHtml(HC.labels.attachRemove || '') + '">&#x2715;</button>') +
        '</span>';
    }
    attachBar.innerHTML = html;
    attachBar.hidden = attachments.length === 0;
  }
  function extOf(name) {
    var dot = String(name || '').lastIndexOf('.');
    return dot < 0 ? '' : name.substring(dot + 1);
  }
  function dropAttachment(id) {
    for (var i = 0; i < attachments.length; i++)
      if (attachments[i].id === id) { attachments.splice(i, 1); return; }
  }
  // The bytes go up as the whole body: no multipart to build here and none to
  // decode on the other side. The name rides in the query string.
  // The question that was sent while a file was going up (see configRequest).
  var sendHeld = false;
  function uploading() {
    for (var i = 0; i < attachments.length; i++) if (attachments[i].busy) return true;
    return false;
  }
  function uploadSettled() {
    if (!sendHeld || uploading()) return;
    sendHeld = false;
    submit();
  }
  function upload(file) {
    if (!HC.attach || !file) return;
    var maxKB = HC.attachMaxKB || 0;
    if (maxKB > 0 && file.size > maxKB * 1024) {
      showSystem(fmt(HC.attachTooLarge, file.name));
      return;
    }
    var local = 'up' + (++attachSeq);
    attachments.push({ id: local, name: file.name, ext: extOf(file.name), busy: true });
    renderAttachments();
    var headers = {}; headers[TOKEN_HEADER] = HC.token;
    headers['Content-Type'] = 'application/octet-stream';
    fetch(api('/api/attach?name=' + encodeURIComponent(file.name)),
      { method: 'POST', headers: headers, body: file })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (data) {
        dropAttachment(local);
        // A file that did not make it: the question that was waiting for it
        // stays in its box, for the user to decide.
        if (!data) { sendHeld = false; showSystem(HC.labels.attachFailed); renderAttachments(); return; }
        // The server refused it (a type no model reads, a limit): its sentence
        // is already localized and says what to do about it.
        if (data.error) { sendHeld = false; showSystem(data.error); renderAttachments(); return; }
        attachments.push({ id: data.id, name: data.name, ext: data.ext, sizeText: data.sizeText });
        renderAttachments();
        focusInput();
        uploadSettled();
      })
      .catch(function () {
        dropAttachment(local);
        sendHeld = false;
        renderAttachments();
        showSystem(HC.labels.attachFailed);
      });
  }
  function removeAttachment(id) {
    var headers = {}; headers[TOKEN_HEADER] = HC.token;
    headers['Content-Type'] = 'application/x-www-form-urlencoded';
    fetch(api('/api/attach/remove'),
      { method: 'POST', headers: headers, body: 'id=' + encodeURIComponent(id) })
      .catch(function () {});
    dropAttachment(id);
    renderAttachments();
    focusInput();
  }
  function uploadList(files) {
    for (var i = 0; i < files.length; i++) upload(files[i]);
  }
  // The attachments belong to the conversation, and the server is where they
  // live: the page asks for them when it loads, the way it asks for the
  // history. Without this a reload - and a VCL style change recreates the
  // window, which reloads the page - would leave the bar empty while the
  // documents kept going out with every question.
  function loadAttachments() {
    if (!HC.attach) return;
    var headers = {}; headers[TOKEN_HEADER] = HC.token;
    fetch(api('/api/attachments'), { headers: headers, cache: 'no-store' })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (data) {
        if (!data || !data.items) return;
        // Whatever was still uploading when this started keeps its chip.
        var busy = attachments.filter(function (a) { return a.busy; });
        attachments = data.items.concat(busy);
        renderAttachments();
      })
      .catch(function () {});
  }
  // ---- the lists that drop down from the header (models, languages) -------
  // Opened, a list is as tall as the room left down to the bottom of the
  // window, scrolling beyond it, and takes the keyboard: Up/Down/Home/End move
  // among its items, Enter picks one (a button clicks itself), Escape and Tab
  // close it. The caret goes back to the question box when it closes.
  // The items are the options: a row of the chat history carries two more
  // buttons (pin, bin), which the arrow keys skip.
  function listItems(list) { return Array.prototype.slice.call(list.querySelectorAll('button[role="option"]')); }
  function openList(list) {
    list.hidden = false;
    list.style.maxHeight = '';
    var top = list.getBoundingClientRect().top;
    list.style.maxHeight = Math.max(80, Math.floor(window.innerHeight - top - 8)) + 'px';
    var items = listItems(list), current = null, i;
    for (i = 0; i < items.length; i++)
      if (items[i].getAttribute('aria-selected') === 'true') current = items[i];
    current = current || items[0];
    if (current) { current.focus(); current.scrollIntoView({ block: 'nearest' }); }
  }
  function toggleList(list) {
    if (list.hidden) openList(list); else { list.hidden = true; focusInput(); }
  }
  function listKeys(list) {
    list.addEventListener('keydown', function (e) {
      var items = listItems(list);
      var at = items.indexOf(document.activeElement), next = -1;
      switch (e.key) {
        case 'ArrowDown': next = at < 0 ? 0 : (at + 1) % items.length; break;
        case 'ArrowUp': next = at <= 0 ? items.length - 1 : at - 1; break;
        case 'Home': next = 0; break;
        case 'End': next = items.length - 1; break;
        case 'Escape': case 'Tab':
          e.preventDefault(); e.stopPropagation();
          list.hidden = true; focusInput();
          return;
        default: return;
      }
      e.preventDefault();
      if (items[next]) { items[next].focus(); items[next].scrollIntoView({ block: 'nearest' }); }
    });
  }

  // The assistant in use and the others the configuration offers. The list
  // lives where the engine lives, so the page asks for it the way it asks
  // for the history, and a reload does not lose it. An assistant with no
  // icon of its own (a test provider, docsearch) gets a plain glyph in the
  // list and, when it is alone, no badge at all.
  var agentBtn = part('hc-agent', 'button');
  var agentList = part('hc-agents');
  var agents = { items: [], canSelect: false };
  var AGENT_GLYPH = '<svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">' +
    '<path d="M12 2l1.8 5.2L19 9l-5.2 1.8L12 16l-1.8-5.2L5 9l5.2-1.8z"/>' +
    '<path d="M19 14l.9 2.6 2.6.9-2.6.9L19 21l-.9-2.6-2.6-.9 2.6-.9z"/></svg>';
  function agentIcon(a) { return a.svg ? a.svg : AGENT_GLYPH; }
  function closeAgents() { if (agentList) agentList.hidden = true; }
  function renderAgents() {
    if (!agentBtn) return;
    var active = null, i;
    for (i = 0; i < agents.items.length; i++) if (agents.items[i].active) active = agents.items[i];
    var many = agents.items.length > 1;
    var selectable = many && !!agents.canSelect;
    if (!active || (!active.svg && !many)) { agentBtn.hidden = true; closeAgents(); return; }
    agentBtn.innerHTML = agentIcon(active);
    var tip = active.name + (active.model ? ' \u00B7 ' + active.model : '');
    if (selectable && HC.labels.changeAssistant) tip += '\n' + HC.labels.changeAssistant;
    agentBtn.title = tip;
    agentBtn.setAttribute('aria-label', tip);
    if (selectable) agentBtn.setAttribute('data-select', '1'); else agentBtn.removeAttribute('data-select');
    agentBtn.hidden = false;
    if (agentList) {
      var html = '';
      for (i = 0; i < agents.items.length; i++) {
        var a = agents.items[i];
        html += '<button type="button" class="hc-chat-agent-item" role="option" data-agent="' +
          escapeHtml(a.name) + '" aria-selected="' + (a.active ? 'true' : 'false') + '">' +
          agentIcon(a) + '<span class="hc-chat-agent-text"><span class="hc-chat-agent-name">' +
          escapeHtml(a.name) + '</span>' +
          (a.model ? '<span class="hc-chat-agent-model">' + escapeHtml(a.model) + '</span>' : '') +
          '</span></button>';
      }
      agentList.innerHTML = html;
    }
  }
  function loadAgents() {
    if (!agentBtn) return;
    var headers = {}; headers[TOKEN_HEADER] = HC.token;
    fetch(api('/api/assistants'), { headers: headers, cache: 'no-store' })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (data) { if (data && data.items) { agents = data; renderAgents(); } })
      .catch(function () {});
  }
  function selectAgent(name) {
    var headers = {}; headers[TOKEN_HEADER] = HC.token;
    headers['Content-Type'] = 'application/x-www-form-urlencoded';
    fetch(api('/api/assistant/select'), { method: 'POST', headers: headers,
      body: 'name=' + encodeURIComponent(name) })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (data) {
        if (data && data.items) {
          agents = data; renderAgents();
          tellRemoteHost('model?name=' + encodeURIComponent(name));
        }
        else showSystem(HC.labels.sendError);
      })
      .catch(function () { showSystem(HC.labels.sendError); })
      .then(function () { closeAgents(); focusInput(); });
  }
  if (agentBtn) {
    agentBtn.addEventListener('click', function (e) {
      e.stopPropagation();
      closeLangs();
      if (chatsList) chatsList.hidden = true;
      if (agentList && agentBtn.hasAttribute('data-select')) toggleList(agentList);
    });
    if (agentList) {
      listKeys(agentList);
      agentList.addEventListener('click', function (e) {
        var item = e.target && e.target.closest ? e.target.closest('[data-agent]') : null;
        if (item) selectAgent(item.getAttribute('data-agent'));
      });
      document.addEventListener('click', function (e) {
        if (!agentList.hidden && !agentList.contains(e.target)) closeAgents();
      });
      document.addEventListener('keydown', function (e) { if (e.key === 'Escape') closeAgents(); });
    }
    loadAgents();
    // Only the models that could answer are offered, so a key registered
    // while the page was open - the application asks for it in a window of
    // its own - changes the list: ask again when the user comes back.
    window.addEventListener('focus', loadAgents);
  }
  window.hcRefreshAssistants = loadAgents;

  // The language of the chat, as a flag next to the assistant. Its labels
  // are written into this page when it is rendered, so a switch reloads it:
  // the conversation lives on the server and comes back with the history.
  // One language, or a server that does not let a client choose, and the
  // flag is not shown at all.
  var langBtn = part('hc-lang', 'button');
  var langList = part('hc-langs');
  var langs = { items: [], canSelect: false };
  function closeLangs() { if (langList) langList.hidden = true; }
  function renderLangs() {
    if (!langBtn) return;
    var active = null, i;
    for (i = 0; i < langs.items.length; i++) if (langs.items[i].active) active = langs.items[i];
    if (!active || !active.svg || langs.items.length < 2 || !langs.canSelect) {
      langBtn.hidden = true; closeLangs(); return;
    }
    langBtn.innerHTML = active.svg;
    var tip = active.name + (HC.labels.changeLanguage ? '\n' + HC.labels.changeLanguage : '');
    langBtn.title = tip;
    langBtn.setAttribute('aria-label', tip);
    langBtn.setAttribute('data-select', '1');
    langBtn.hidden = false;
    if (langList) {
      var html = '';
      for (i = 0; i < langs.items.length; i++) {
        var l = langs.items[i];
        html += '<button type="button" class="hc-chat-agent-item" role="option" data-lang="' +
          escapeHtml(l.code) + '" lang="' + escapeHtml(l.code) + '" aria-selected="' +
          (l.active ? 'true' : 'false') + '">' + (l.svg || '') +
          '<span class="hc-chat-agent-text"><span class="hc-chat-agent-name">' +
          escapeHtml(l.name) + '</span></span></button>';
      }
      langList.innerHTML = html;
    }
  }
  function loadLangs() {
    if (!langBtn) return;
    var headers = {}; headers[TOKEN_HEADER] = HC.token;
    fetch(api('/api/languages'), { headers: headers, cache: 'no-store' })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (data) { if (data && data.items) { langs = data; renderLangs(); } })
      .catch(function () {});
  }
  function selectLang(code) {
    var current = null, i;
    for (i = 0; i < langs.items.length; i++) if (langs.items[i].active) current = langs.items[i].code;
    if (code === current) { closeLangs(); focusInput(); return; }
    var headers = {}; headers[TOKEN_HEADER] = HC.token;
    headers['Content-Type'] = 'application/x-www-form-urlencoded';
    fetch(api('/api/language/select'), { method: 'POST', headers: headers,
      body: 'code=' + encodeURIComponent(code) })
      .then(function (r) {
        if (r.ok) {
          // Told before the page goes: a reload would cancel the request.
          tellRemoteHost('language?code=' + encodeURIComponent(code))
            .then(function () { window.location.reload(); });
          return;
        }
        showSystem(HC.labels.sendError);
        closeLangs(); focusInput();
      })
      .catch(function () { showSystem(HC.labels.sendError); closeLangs(); focusInput(); });
  }
  if (langBtn) {
    langBtn.addEventListener('click', function (e) {
      e.stopPropagation();
      closeAgents();
      if (chatsList) chatsList.hidden = true;
      if (langList && langBtn.hasAttribute('data-select')) toggleList(langList);
    });
    if (langList) {
      listKeys(langList);
      langList.addEventListener('click', function (e) {
        var item = e.target && e.target.closest ? e.target.closest('[data-lang]') : null;
        if (item) selectLang(item.getAttribute('data-lang'));
      });
      document.addEventListener('click', function (e) {
        if (!langList.hidden && !langList.contains(e.target)) closeLangs();
      });
      document.addEventListener('keydown', function (e) { if (e.key === 'Escape') closeLangs(); });
    }
    loadLangs();
  }
  window.hcRefreshLanguages = loadLangs;

  // The chat history: the conversations kept, the most recent first, as the
  // server lists them. A row opens its chat; the pin keeps a chat whatever
  // the limit (and it is not counted), the bin deletes it. The open chat is
  // the selected row, and its title is the line of ShowChatTitle.
  var chatsBtn = part('hc-chats-btn', 'button');
  var chatsList = part('hc-chats');
  var chatName = part('hc-chat-name');
  var chats = { items: [], title: '' };
  var chatNameEditing = false;
  var hostTitle = null;   // the title the host was told last (null: none yet)
  var PIN_GLYPH = '<svg viewBox="0 0 24 24" aria-hidden="true">' +
    '<path d="M16,12V4H17V2H7V4H8V12L6,14V16H11.2V22H12.8V16H18V14L16,12Z"/></svg>';
  var PIN_OFF_GLYPH = '<svg viewBox="0 0 24 24" aria-hidden="true">' +
    '<path d="M16,12V4H17V2H7V4H8V12L6,14V16H11.2V22H12.8V16H18V14L16,12M8.8,14L10,12.8V4H14V12.8L15.2,14H8.8Z"/></svg>';
  var BIN_GLYPH = '<svg viewBox="0 0 24 24" aria-hidden="true">' +
    '<path d="M6,19A2,2 0 0,0 8,21H16A2,2 0 0,0 18,19V7H6V19M8,9H16V19H8V9M15.5,4L14.5,3H9.5L8.5,4H5V6H19V4H15.5Z"/></svg>';
  function closeChats() { if (chatsList) chatsList.hidden = true; }
  function chatDate(iso) {
    var d = new Date(iso);
    if (isNaN(d.getTime())) return '';
    try {
      return d.toLocaleString(HC.lang || undefined, { dateStyle: 'medium', timeStyle: 'short' });
    } catch (ex) { return d.toLocaleString(); }
  }
  // A line the host shows (the title of the chat, the screen context) goes
  // into the upper band, under the buttons, or into the footer, above the
  // question box. On top the title comes first, at the bottom last: next to
  // the buttons, and next to the box, the context sits between.
  function placeLine(line, where) {
    var top = where === 'top';
    var band = document.querySelector(top ? '.hc-chat-top' : '.hc-chat-footer');
    var frm = document.getElementById('hc-form');
    if (!band || (!top && !frm)) return;
    if (line.parentNode !== band) {
      if (top) band.appendChild(line); else band.insertBefore(line, frm);
    }
    var name = document.getElementById('hc-chat-name'), ctx = document.getElementById('hc-context');
    if (name && ctx && name.parentNode === band && ctx.parentNode === band) {
      if (top) band.insertBefore(name, ctx); else band.insertBefore(name, frm);
    }
    line.classList.toggle('hc-chat-context-top', top);
  }
  function renderChats() {
    // The host puts the title in the caption of its own window.
    if (hostTitle !== (chats.title || '')) {
      hostTitle = chats.title || '';
      uiCommand('chat?title=' + encodeURIComponent(hostTitle));
    }
    if (chatName && !chatNameEditing) {
      var where = HC.chatTitle || 'hide';
      if (where !== 'hide' && chats.title) {
        placeLine(chatName, where);
        chatName.textContent = chats.title;
        chatName.title = chats.title + (HC.chats && HC.labels.chatRename ? ' - ' + HC.labels.chatRename : '');
        chatName.classList.toggle('hc-chat-name-editable', !!HC.chats);
        chatName.hidden = false;
      } else chatName.hidden = true;
    }
    if (!chatsList) return;
    var html = '', i, c;
    for (i = 0; i < chats.items.length; i++) {
      c = chats.items[i];
      html += '<div class="hc-chat-chat-row">' +
        '<button type="button" class="hc-chat-agent-item" role="option" data-chat="' + escapeHtml(c.id) +
        '" aria-selected="' + (c.current ? 'true' : 'false') + '" title="' + escapeHtml(c.title) + '">' +
        '<span class="hc-chat-agent-text"><span class="hc-chat-agent-name">' + escapeHtml(c.title) +
        '</span><span class="hc-chat-agent-model">' + escapeHtml(chatDate(c.updated)) + '</span></span></button>' +
        '<button type="button" class="hc-chat-chat-act" data-chat-pin="' + escapeHtml(c.id) +
        '" aria-pressed="' + (c.pinned ? 'true' : 'false') + '" title="' +
        escapeHtml(c.pinned ? HC.labels.chatUnpin : HC.labels.chatPin) + '" aria-label="' +
        escapeHtml(c.pinned ? HC.labels.chatUnpin : HC.labels.chatPin) + '">' +
        (c.pinned ? PIN_GLYPH : PIN_OFF_GLYPH) + '</button>' +
        '<button type="button" class="hc-chat-chat-act" data-chat-del="' + escapeHtml(c.id) +
        '" title="' + escapeHtml(HC.labels.chatDelete) + '" aria-label="' + escapeHtml(HC.labels.chatDelete) + '">' +
        BIN_GLYPH + '</button></div>';
    }
    if (!html) html = '<div class="hc-chat-chats-empty">' + escapeHtml(HC.labels.chatsEmpty || '') + '</div>';
    chatsList.innerHTML = html;
  }
  function chatsHeaders(post) {
    var headers = {}; headers[TOKEN_HEADER] = HC.token;
    if (post) headers['Content-Type'] = 'application/x-www-form-urlencoded';
    return headers;
  }
  function takeChats(data) {
    if (!data || !data.items) return;
    chats = data;
    renderChats();
  }
  function refreshChats() {
    if (!HC.chats) return;
    fetch(api('/api/chats'), { headers: chatsHeaders(false), cache: 'no-store' })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(takeChats)
      .catch(function () {});
  }
  function openChat(id) {
    closeChats();
    fetch(api('/api/chats/open'), { method: 'POST', headers: chatsHeaders(true),
      body: 'id=' + encodeURIComponent(id) })
      .then(function (r) {
        if (r.status === 403) { sessionLost(); return null; }
        return r.ok ? r.text() : null;
      })
      .then(function (html) {
        if (html === null || html === undefined) { showSystem(HC.labels.sendError); return; }
        // The conversation of the other chat, as the history request would
        // bring it: through htmx, so the bubbles are processed the same way.
        cancelAll();
        attachments = []; renderAttachments();
        body.innerHTML = html;
        htmx.process(body);
        scrollBottom(); watchPending(); decorateAnswers(); seedQuestions();
        refreshChats();
        focusInput();
      })
      .catch(function () { showSystem(HC.labels.sendError); });
  }
  // A click on the title line renames the open chat, as /rename does: Enter
  // or leaving the box keeps the new name, Escape keeps the old one.
  function renameChat(name) {
    fetch(api('/api/chats/rename'), { method: 'POST', headers: chatsHeaders(true),
      body: 'name=' + encodeURIComponent(name) })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (data) {
        if (data) takeChats(data); else { renderChats(); showSystem(HC.labels.sendError); }
      })
      .catch(function () { renderChats(); showSystem(HC.labels.sendError); });
  }
  function editChatName() {
    if (!HC.chats || !chatName || chatNameEditing || !chats.title) return;
    chatNameEditing = true;
    var old = chats.title, done = false;
    var box = document.createElement('input');
    box.type = 'text'; box.className = 'hc-chat-name-edit'; box.value = old; box.maxLength = 120;
    box.setAttribute('aria-label', HC.labels.chatRename || '');
    chatName.textContent = '';
    chatName.appendChild(box);
    box.focus(); box.select();
    function finish(save) {
      if (done) return;
      done = true; chatNameEditing = false;
      var name = box.value.replace(/\s+/g, ' ').trim();
      if (save && name && name !== old) { chatName.textContent = name; renameChat(name); }
      else renderChats();
      focusInput();
    }
    box.addEventListener('keydown', function (e) {
      // Not the document's: Escape there closes the panel.
      e.stopPropagation();
      if (e.key === 'Enter') { e.preventDefault(); finish(true); }
      else if (e.key === 'Escape') { e.preventDefault(); finish(false); }
    });
    box.addEventListener('blur', function () { finish(true); });
  }
  if (chatName) chatName.addEventListener('click', function (e) {
    if (e.target === chatName) editChatName();
  });
  function pinChat(id, pinned) {
    fetch(api('/api/chats/pin'), { method: 'POST', headers: chatsHeaders(true),
      body: 'id=' + encodeURIComponent(id) + '&pinned=' + (pinned ? '1' : '0') })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (data) {
        takeChats(data);
        var b = chatsList && chatsList.querySelector('[data-chat-pin="' + CSS.escape(id) + '"]');
        if (b) b.focus();
      })
      .catch(function () { showSystem(HC.labels.sendError); });
  }
  function deleteChat(id) {
    fetch(api('/api/chats/delete'), { method: 'POST', headers: chatsHeaders(true),
      body: 'id=' + encodeURIComponent(id) })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (data) {
        if (!data) { showSystem(HC.labels.sendError); return; }
        takeChats(data);
        // The open chat is gone: the conversation starts again.
        if (data.cleared) { attachments = []; renderAttachments(); window.hcRefresh(); }
        if (chatsList && !chatsList.hidden) {
          var first = listItems(chatsList)[0];
          if (first) first.focus(); else focusInput();
        }
      })
      .catch(function () { showSystem(HC.labels.sendError); });
  }
  if (chatsBtn && HC.chats) {
    chatsBtn.hidden = false;
    chatsBtn.addEventListener('click', function (e) {
      e.stopPropagation();
      closeAgents(); closeLangs();
      if (chatsList.hidden) {
        // Asked again when it opens: another window of the same assistant
        // may have added a chat meanwhile.
        fetch(api('/api/chats'), { headers: chatsHeaders(false), cache: 'no-store' })
          .then(function (r) { return r.ok ? r.json() : null; })
          .then(function (data) { takeChats(data); openList(chatsList); })
          .catch(function () { openList(chatsList); });
      } else toggleList(chatsList);
    });
    listKeys(chatsList);
    chatsList.addEventListener('keydown', function (e) {
      // Delete on a row deletes that chat, as its bin does.
      if (e.key !== 'Delete') return;
      var item = document.activeElement && document.activeElement.closest ?
        document.activeElement.closest('[data-chat]') : null;
      if (item) { e.preventDefault(); deleteChat(item.getAttribute('data-chat')); }
    });
    chatsList.addEventListener('click', function (e) {
      e.stopPropagation();
      var t = e.target && e.target.closest ? e.target : null;
      if (!t) return;
      var pin = t.closest('[data-chat-pin]'), del = t.closest('[data-chat-del]'), row = t.closest('[data-chat]');
      if (pin) pinChat(pin.getAttribute('data-chat-pin'), pin.getAttribute('aria-pressed') !== 'true');
      else if (del) deleteChat(del.getAttribute('data-chat-del'));
      else if (row) {
        if (row.getAttribute('aria-selected') === 'true') { closeChats(); focusInput(); }
        else openChat(row.getAttribute('data-chat'));
      }
    });
    document.addEventListener('click', function (e) {
      if (!chatsList.hidden && !chatsList.contains(e.target)) closeChats();
    });
    document.addEventListener('keydown', function (e) { if (e.key === 'Escape') closeChats(); });
  }
  window.hcRefreshChats = refreshChats;
  // The host renames the open chat (ChatTitle written by code).
  window.hcRenameChat = function (name) {
    name = String(name || '').trim();
    if (HC.chats && name) renameChat(name);
  };
  window.hcRefreshAttachments = function () { loadAttachments(); };

  // ---- slash commands ------------------------------------------------------
  // What the session enables comes from the server, the way the assistants
  // do; the ones marked local are answered here, the others by the engine
  // through /api/command. The answer is a system bubble: shown, not stored.
  var commands = [];
  var timing = { start: 0, first: 0, done: 0 };
  function commandByName(name) {
    for (var i = 0; i < commands.length; i++) if (commands[i].name === name) return commands[i];
    return null;
  }
  // "Available actions (/actions):" - what the answer is an answer to.
  function headingHtml(name, args) {
    var cmd = commandByName(name);
    var title = cmd ? String(cmd.title || '').replace('%s', function () { return args || ''; }) : '';
    return '<p class="hc-chat-cmd-title"><b>' + escapeHtml(title + ' (/' + name + '):') + '</b></p>';
  }
  function showSystemHtml(html) {
    var div = systemBubble(html);
    // An answer taller than the panel is read from its heading, not from its end.
    if (div.offsetHeight > body.clientHeight) div.scrollIntoView({ block: 'start' }); else scrollBottom();
  }
  function fmtSecs(ms) { return (ms / 1000).toFixed(1) + ' s'; }
  // The value goes in as it is: given as a string, "$&" or "$'" in it - a
  // file called a$&b.pdf - would be read as a pattern of the replacement.
  function fmt(template, value) {
    return String(template || '%s').replace('%s', function () { return String(value); });
  }
  function findAgent(name) {
    var n = String(name || '').trim().toLowerCase(), i, a;
    if (!n) return null;
    for (i = 0; i < agents.items.length; i++) { a = agents.items[i]; if (a.name.toLowerCase() === n) return a; }
    for (i = 0; i < agents.items.length; i++) { a = agents.items[i]; if (a.name.toLowerCase().indexOf(n) === 0) return a; }
    return null;
  }
  function selectAgentNamed(name, then, report) {
    var a = findAgent(name);
    if (!a) { showSystem(fmt(HC.labels.cmdNoAssistant, name)); return; }
    var done = function () {
      if (report) showSystemHtml(headingHtml('use', '') + '<p><b>' + escapeHtml(a.name) + '</b>' +
        (a.model ? ' &middot; ' + escapeHtml(a.model) : '') + '</p>');
      if (then) then();
    };
    if (a.active) { done(); return; }
    var headers = {}; headers[TOKEN_HEADER] = HC.token;
    headers['Content-Type'] = 'application/x-www-form-urlencoded';
    fetch(api('/api/assistant/select'), { method: 'POST', headers: headers,
      body: 'name=' + encodeURIComponent(a.name) })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (data) {
        if (data && data.items) {
          agents = data; renderAgents();
          tellRemoteHost('model?name=' + encodeURIComponent(a.name));
          done();
        }
        else showSystem(HC.labels.sendError);
      })
      .catch(function () { showSystem(HC.labels.sendError); });
  }
  // A language by code, by its own name or by its English one: /lang es,
  // /lang Español, /lang spanish all work, and so does a prefix (/lang deu).
  function findLang(value) {
    var n = String(value || '').trim().toLowerCase(), i, l;
    if (!n) return null;
    if (n === 'nb') n = 'no';   // Bokmal: the code Windows gives Norwegian
    for (i = 0; i < langs.items.length; i++) {
      l = langs.items[i];
      if (l.code === n || l.name.toLowerCase() === n || l.english.toLowerCase() === n) return l;
    }
    for (i = 0; i < langs.items.length; i++) {
      l = langs.items[i];
      if (l.name.toLowerCase().indexOf(n) === 0 || l.english.toLowerCase().indexOf(n) === 0) return l;
    }
    return null;
  }
  function langListHtml() {
    var html = headingHtml('lang', '') + '<ul class="hc-chat-langlist">', i, l;
    for (i = 0; i < langs.items.length; i++) {
      l = langs.items[i];
      html += '<li>' + (l.svg || '') + (l.active ? '<b>' : '') + escapeHtml(l.name) +
        (l.active ? '</b>' : '') + ' <code>' + escapeHtml(l.code) + '</code></li>';
    }
    return html + '</ul>';
  }
  function runLocalCommand(name, args) {
    var i, html, last, btn;
    switch (name) {
      case 'help':
        html = headingHtml('help', '') + '<ul>';
        for (i = 0; i < commands.length; i++)
          if (commands[i].enabled)
            html += '<li><code>/' + escapeHtml(commands[i].name) + '</code> - ' +
              escapeHtml(commands[i].description) + '</li>';
        showSystemHtml(html + '</ul>');
        break;
      case 'use':
        if (!args) { showSystem(HC.labels.cmdUseUsage); break; }
        selectAgentNamed(args, null, true);
        break;
      case 'lang':
        // No argument, or the language already in use: the list, the active one in bold.
        last = args ? findLang(args) : null;
        if (args && (!last || (!last.active && !langs.canSelect))) {
          showSystem(fmt(HC.labels.cmdNoLanguage, args)); break;
        }
        if (!last || last.active) { showSystemHtml(langListHtml()); break; }
        selectLang(last.code);   // the page reloads in it
        break;
      case 'retry':
        last = questions.length ? questions[questions.length - 1] : '';
        if (!last) { showSystem(HC.labels.cmdNoQuestion); break; }
        if (args) selectAgentNamed(args, function () { window.hcAsk(last, true); }, false);
        else window.hcAsk(last, true);
        break;
      case 'doc':
        if (!args) { showSystem(HC.labels.cmdDocUsage); break; }
        openDoc(args, '', 'new');
        break;
      case 'stats':
        if (!timing.done) { showSystem(HC.labels.cmdNoStats); break; }
        showSystemHtml(headingHtml('stats', '') + '<p>' + escapeHtml(String(HC.labels.cmdStats || '%s / %s')
          .replace('%s', fmtSecs((timing.first || timing.done) - timing.start))
          .replace('%s', fmtSecs(timing.done - timing.start))) + '</p>');
        break;
      case 'clear':
        htmx.ajax('POST', api('/api/clear'), { target: '#hc-body', swap: 'innerHTML' });
        break;
      case 'pdf':
        if (pdfOn()) requestPdf('conversation', ''); else showSystem(HC.labels.pdfUnavailable);
        break;
      case 'copy':
        btn = null;
        last = body.querySelectorAll('[data-copy-msg]');
        if (last.length) btn = last[last.length - 1];
        if (btn) btn.click(); else showSystem(HC.labels.cmdNoAnswer);
        break;
      case 'attach':
        if (HC.attach && fileInput) fileInput.click();
        break;
    }
  }
  // A command the page answers by itself, or refuses, reaches the log of the
  // host this way; nothing waits for it and a failure is ignored.
  function logCommand(name, args, outcome, fromHost) {
    var headers = {}; headers[TOKEN_HEADER] = HC.token;
    headers['Content-Type'] = 'application/x-www-form-urlencoded';
    fetch(api('/api/command/log'), { method: 'POST', headers: headers,
      body: 'name=' + encodeURIComponent(name) + '&args=' + encodeURIComponent(args) +
        '&outcome=' + encodeURIComponent(outcome) + (fromHost ? '&host=1' : '') })
      .catch(function () {});
  }
  // fromHost: the application asked (window.hcCommand(line, true)), and may
  // run a command the user is not allowed to type.
  function runCommand(line, fromHost) {
    var m = /^\/?(\S+)\s*([\s\S]*)$/.exec(String(line || '').trim());
    var name = m ? m[1].toLowerCase() : '', args = m ? m[2].trim() : '';
    var cmd = commandByName(name);
    if (!cmd || (!cmd.enabled && !fromHost)) {
      logCommand(name, args, cmd ? 'refused: not enabled' : 'unknown command', fromHost);
      showSystem(fmt(HC.labels.cmdUnknown, '/' + name)); return;
    }
    if (cmd.local) { logCommand(name, args, 'run by the panel', fromHost); runLocalCommand(name, args); return; }
    var headers = {}; headers[TOKEN_HEADER] = HC.token;
    headers['Content-Type'] = 'application/x-www-form-urlencoded';
    fetch(api('/api/command'), { method: 'POST', headers: headers,
      body: 'name=' + encodeURIComponent(name) + '&args=' + encodeURIComponent(args) +
        (fromHost ? '&host=1' : '') })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (data) {
        if (data && data.html !== undefined) showSystemHtml(data.html);
        else showSystem(HC.labels.sendError);
        if (name === 'rename') refreshChats();   // the line of the title
      })
      .catch(function () { showSystem(HC.labels.sendError); });
  }
  window.hcRefreshCommands = function () { loadCommandsNow(); };
  // The commands arrive with the first fetch: one the host asked for before
  // that waits for them instead of being called unknown.
  var commandsReady = null;
  window.hcCommand = function (line, fromHost) {
    if (commands.length) runCommand(line, !!fromHost);
    else (commandsReady = commandsReady || loadCommandsNow()).then(function () { runCommand(line, !!fromHost); });
  };
  function loadCommandsNow() {
    var headers = {}; headers[TOKEN_HEADER] = HC.token;
    return fetch(api('/api/commands'), { headers: headers, cache: 'no-store' })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (data) { if (data && data.length !== undefined) commands = data; })
      .catch(function () {});
  }
  commandsReady = loadCommandsNow();
  if (copyBtn) {
    setGlyph(copyBtn, HC.labels.copyConversation, COPY_GLYPH);
    copyBtn.addEventListener('click', function () { copyConversation(copyBtn); });
  }
  if (docCopyBtn) {
    setGlyph(docCopyBtn, HC.labels.copyPage, COPY_GLYPH);
    docCopyBtn.addEventListener('click', function () {
      var page = document.getElementById('hc-doc-body');
      if (page) copyRich(page.innerHTML, page.innerText, docCopyBtn);
    });
  }
  body.addEventListener('click', function (e) {
    var btn = e.target && e.target.closest ? e.target.closest('[data-copy-msg]') : null;
    if (btn) copyAnswer(btn.getAttribute('data-copy-msg'), btn);
  });
  if (pdfOn()) {
    if (pdfBtn) {
      setGlyph(pdfBtn, HC.labels.pdfConversation);
      pdfBtn.addEventListener('click', function () { requestPdf('conversation', ''); });
    }
    if (docPdfBtn) {
      setGlyph(docPdfBtn, HC.labels.pdfPage);
      docPdfBtn.addEventListener('click', function () {
        if (docPage) requestPdf('page', docPage);
      });
    }
    body.addEventListener('click', function (e) {
      var btn = e.target && e.target.closest ? e.target.closest('[data-pdf-msg]') : null;
      if (btn) requestPdf('answer', btn.getAttribute('data-pdf-msg'));
    });
  }
  if (clipBtn && fileInput) {
    if (HC.attach) {
      clipBtn.hidden = false;
      loadAttachments();
      if (HC.attachAccept) fileInput.setAttribute('accept', HC.attachAccept);
    }
    clipBtn.addEventListener('click', function () { fileInput.click(); });
    fileInput.addEventListener('change', function () {
      uploadList(fileInput.files);
      fileInput.value = '';     // the same file twice in a row still fires change
    });
  }
  if (attachBar) {
    attachBar.addEventListener('click', function (e) {
      var btn = e.target && e.target.closest ? e.target.closest('[data-att-x]') : null;
      if (btn) removeAttachment(btn.getAttribute('data-att-x'));
    });
  }
  // Dropping a file anywhere on the panel attaches it: the clip is for those
  // who look for a button, this is for everybody else.
  document.addEventListener('dragover', function (e) {
    if (!HC.attach) return;
    e.preventDefault();
    e.dataTransfer.dropEffect = 'copy';
  });
  document.addEventListener('drop', function (e) {
    if (!HC.attach) return;
    e.preventDefault();
    if (e.dataTransfer && e.dataTransfer.files && e.dataTransfer.files.length)
      uploadList(e.dataTransfer.files);
  });

  // ---- native entry points ---------------------------------------------------
  window.hcAsk = function (text, send) {
    input.value = text || '';
    autosize();
    touchState();
    if (send) submit(); else focusInput();
  };
  // A line of system text in the conversation (the host reports a failure).
  window.hcSystem = function (text) { if (text) showSystem(String(text)); };
  window.hcFocus = function () { if (docIsOpen()) docBody.focus(); else focusInput(); };
  // The screen context the host is about to send with the next question, as
  // one line (ShowContext): under the header ('top') or above the question
  // box ('bottom'); an empty text hides it. The hint says which part is which.
  window.hcShowContext = function (text, hint, where) {
    var line = document.getElementById('hc-context');
    if (!line) return;
    placeLine(line, where);
    line.textContent = text ? String(text) : '';
    line.title = hint ? String(hint) : '';
    line.hidden = !text;
  };
  window.hcOpenDoc = function (page) { if (page) openDoc(String(page), '', 'new'); };
  // {"--hc-bg":"#...", ..., "color-scheme":"dark"}: the host pushes its colours
  // when its style changes; an empty object restores the stylesheet defaults.
  /* The name and the icon of the header, changed without reloading the page:
     the page it loads with already carries them, this is for a host that
     changes them while the panel is open. An icon is taken only as a data:
     URI, which is all the CSP of the page would fetch anyway. */
  window.hcSetAssistant = function (name, icon) {
    var brand = document.querySelector('.hc-chat-brand');
    var title = document.querySelector('.hc-chat-title');
    if (title && name) {
      title.textContent = String(name);
      document.title = String(name);
    }
    if (!brand) return;
    var img = brand.querySelector('.hc-chat-icon');
    var uri = icon ? String(icon) : '';
    if (uri.slice(0, 11).toLowerCase() !== 'data:image/') uri = '';
    if (!uri) {
      if (img) brand.removeChild(img);
      return;
    }
    if (!img) {
      img = document.createElement('img');
      img.className = 'hc-chat-icon';
      img.alt = '';
      img.setAttribute('aria-hidden', 'true');
      brand.insertBefore(img, brand.firstChild);
    }
    img.src = uri;
  };

  window.hcApplyTheme = function (vars) {
    var root = document.documentElement;
    var style = document.getElementById('hc-theme');
    // What stays in the element is the stylesheet of the application; the
    // colours go on the root, where they win over a variable it sets.
    if (style) style.textContent = (vars && vars.css) || '';
    var names = ['--hc-bg', '--hc-surface', '--hc-text', '--hc-muted', '--hc-border', '--hc-accent',
      '--hc-accent-text', '--hc-user-bg', '--hc-user-text', '--hc-assistant-bg', '--hc-assistant-text',
      '--hc-system-bg', '--hc-system-text', '--hc-error-bg', '--hc-error-text', '--hc-code-bg',
      '--hc-link', '--hc-shadow', '--hc-font'];
    names.forEach(function (n) { root.style.removeProperty(n); });
    root.style.removeProperty('color-scheme');
    if (!vars) return;
    Object.keys(vars).forEach(function (k) {
      if (k === 'color-scheme') root.style.colorScheme = vars[k];
      else if (k.indexOf('--hc-') === 0) root.style.setProperty(k, vars[k]);
    });
  };
  window.hcRefresh = function () { htmx.ajax('GET', api('/api/history'), { target: '#hc-body', swap: 'innerHTML' }); };

  // ---- what a reload must not lose ---------------------------------------------
  // The page is loaded again when the language changes, and when a VCL style
  // change recreates the window of the chat: the conversation, the questions
  // and the attachments come back from the server, and what only the page
  // knew - the question being written, the documentation page that was open
  // and the way back from it, the timing of the last answer - from here. It
  // is kept under the secret of the session, so a page of another run of the
  // application finds nothing of the one before.
  var STATE_KEY = 'hc-state';
  var stateTimer = 0;
  function stateStore() { try { return window.localStorage; } catch (ex) { return null; } }
  function saveState() {
    var store = stateStore();
    if (!store) return;
    try {
      store.setItem(STATE_KEY, JSON.stringify({ token: HC.token, draft: input.value,
        doc: docPage, docHistory: docHistory, timing: timing }));
    } catch (ex) { /* no room, or not allowed: nothing is remembered */ }
  }
  function touchState() {
    if (stateTimer) clearTimeout(stateTimer);
    stateTimer = setTimeout(function () { stateTimer = 0; saveState(); }, 300);
  }
  function restoreState() {
    var store = stateStore(), state = null;
    if (!store) return;
    try { state = JSON.parse(store.getItem(STATE_KEY) || 'null'); } catch (ex) { state = null; }
    if (!state || state.token !== HC.token) {
      try { store.removeItem(STATE_KEY); } catch (ex) { /* as above */ }
      return;
    }
    if (state.draft && !input.value) input.value = String(state.draft);
    if (state.timing && state.timing.done) timing = state.timing;
    if (state.doc && HC.docs) {
      docHistory = Array.isArray(state.docHistory) ? state.docHistory : [];
      openDoc(String(state.doc), '', 'back');
    }
  }
  window.addEventListener('pagehide', saveState);
  restoreState();

  autosize();
  focusInput();
})();
