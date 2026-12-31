"""Checks a running HelpChatAI server end to end, over HTTP, the way the panel page and the
remote transport talk to it.

Usage:
  python check_remote_server.py --url http://host:8080 --key <application key>
         [--user-prefix test-] [--skip-models] [--only <section,...>]

The application key may also come from the HELPCHAT_APP_KEY environment variable.
Questions to real models cost a few requests per model the server offers (--skip-models
leaves them out). Users are created as <prefix>anna, <prefix>bruno: with disk storage the
server keeps a conversation and a .state file for each of them.

Python 3 standard library only.
"""

import argparse
import json
import os
import re
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request

TOKEN_HEADER = 'X-HelpChat-Token'
KEY_HEADER = 'X-HelpChat-Key'
ACTIONS_HEADER = 'X-HelpChat-Actions'

RESULTS = []


# ---------------------------------------------------------------------------------- HTTP

class Response:
    def __init__(self, status, body, headers):
        self.status = status
        self.body = body
        self.headers = headers

    @property
    def text(self):
        return self.body.decode('utf-8', 'replace')

    def json(self):
        return json.loads(self.text)


def http(method, url, data=None, headers=None, timeout=60, raw=None):
    if raw is not None:
        body = raw
    elif data is not None:
        body = urllib.parse.urlencode(data).encode('utf-8')
    else:
        body = b'' if method == 'POST' else None
    req = urllib.request.Request(url, data=body, method=method, headers=dict(headers or {}))
    if body is not None and raw is None:
        req.add_header('Content-Type', 'application/x-www-form-urlencoded')
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return Response(r.status, r.read(), r.headers)
    except urllib.error.HTTPError as e:
        return Response(e.code, e.read() or b'', e.headers)


class Session:
    """One session of the server, as the remote transport opens it."""

    def __init__(self, base, key, user='', profile='', extra=None):
        self.base = base
        self.key = key
        data = {}
        if user:
            data['user'] = user
        if profile:
            data['profile'] = profile
        data.update(extra or {})
        r = http('POST', base + '/session', data, {KEY_HEADER: key})
        if r.status != 200:
            raise RuntimeError('POST /session answered %d: %s' % (r.status, r.text[:200]))
        j = r.json()
        self.id = j['session']
        self.token = j['token']
        self.lang = j.get('lang', '')
        self.profile = j.get('profile', '')
        self.answer = j
        self.user = user

    def h(self, extra=None):
        d = {TOKEN_HEADER: self.token}
        d.update(extra or {})
        return d

    def get(self, path, timeout=60):
        return http('GET', self.base + path, headers=self.h(), timeout=timeout)

    def post(self, path, data=None, timeout=60, raw=None, headers=None):
        return http('POST', self.base + path, data, self.h(headers), timeout=timeout, raw=raw)

    def end(self):
        return http('POST', self.base + '/session/end', {}, self.h())

    # -- convenience
    def models(self):
        return self.get('/api/assistants').json()

    def active_model(self):
        for i in self.models().get('items', []):
            if i.get('active'):
                return i['name']
        return ''

    def languages(self):
        return self.get('/api/languages').json()

    def page(self):
        return http('GET', self.base + '/?t=' + urllib.parse.quote(self.token)).text

    def ask(self, text, timeout=180, extra=None, on_poll=None):
        """Sends a question and polls the reply until it is no longer pending.
        Returns (final html of the reply, seconds, polls)."""
        data = {'message': text}
        data.update(extra or {})
        start = time.time()
        r = self.post('/api/send', data)
        if r.status != 200:
            raise RuntimeError('/api/send answered %d' % r.status)
        ids = re.findall(r'data-msgid="([^"]+)"', r.text)
        if len(ids) < 2:
            raise RuntimeError('/api/send gave no pending reply: ' + r.text[:300])
        reply_id = ids[-1]
        polls = 0
        html = r.text
        while time.time() - start < timeout:
            p = self.get('/api/poll/' + urllib.parse.quote(reply_id))
            polls += 1
            if on_poll:
                on_poll(p, reply_id)
            html = p.text
            if p.status != 200:
                raise RuntimeError('poll answered %d' % p.status)
            if 'data-pending="1"' not in html:
                return html, time.time() - start, polls, reply_id
            time.sleep(0.8)
        raise RuntimeError('the reply was still pending after %d s' % timeout)

    def command(self, name, args=''):
        return self.post('/api/command', {'name': name, 'args': args})


def strip_tags(html):
    t = re.sub(r'<[^>]+>', ' ', html)
    t = (t.replace('&nbsp;', ' ').replace('&amp;', '&').replace('&lt;', '<')
          .replace('&gt;', '>').replace('&quot;', '"').replace('&#39;', "'"))
    return re.sub(r'\s+', ' ', t).strip()


# ------------------------------------------------------------------------------- results

def check(section, name, ok, detail=''):
    RESULTS.append((section, name, bool(ok), detail))
    mark = 'PASS' if ok else 'FAIL'
    print('  [%s] %s%s' % (mark, name, (' - ' + detail) if detail else ''))
    sys.stdout.flush()
    return ok


def note(text):
    print('         ' + text)
    sys.stdout.flush()


ENGLISH = {'the', 'and', 'you', 'to', 'click', 'lead', 'new', 'is', 'of', 'in', 'a', 'screen'}
ITALIAN = {'il', 'la', 'e', 'per', 'di', 'un', 'una', 'clic', 'nuovo', 'che', 'del', 'schermata'}
GERMAN = {'der', 'die', 'das', 'und', 'sie', 'klicken', 'neuen', 'auf', 'ist', 'mit', 'den'}


def guess_language(text):
    words = re.findall(r"[a-zà-ü]+", text.lower())
    score = {
        'en': sum(w in ENGLISH for w in words),
        'it': sum(w in ITALIAN for w in words),
        'de': sum(w in GERMAN for w in words),
    }
    best = max(score, key=score.get)
    return best if score[best] > 0 else '?', score


# ------------------------------------------------------------------------------ sections

def s_health(a):
    print('\n== Health and access')
    r = http('GET', a.url + '/health')
    check('access', 'GET /health answers 200', r.status == 200, r.text[:160])
    j = r.json() if r.status == 200 else {}
    a.health = j
    check('access', 'the index is loaded', j.get('index', 0) > 0, 'pages: %s' % j.get('index'))
    r = http('POST', a.url + '/session', {'user': a.prefix + 'nobody'})
    check('access', 'a session without application key is refused', r.status in (401, 403),
          'status %d' % r.status)
    r = http('POST', a.url + '/session', {'user': a.prefix + 'nobody'}, {KEY_HEADER: 'wrong-key'})
    check('access', 'a session with a wrong key is refused', r.status in (401, 403),
          'status %d' % r.status)
    r = http('GET', a.url + '/api/assistants', headers={TOKEN_HEADER: 'not-a-token'})
    check('access', 'an unknown token is refused (403)', r.status == 403, 'status %d' % r.status)


def s_session(a):
    print('\n== Session and page')
    s = Session(a.url, a.key, a.prefix + 'page')
    check('session', 'POST /session gives session, token, pollMs, lang',
          s.id and s.token and 'pollMs' in s.answer and s.lang,
          json.dumps({k: v for k, v in s.answer.items() if k != 'token'}))
    page = s.page()
    check('session', 'the page loads with the token in the URL', 'id="hc-body"' in page)
    check('session', 'the page has its content security policy', 'Content-Security-Policy' in page
          or 'connect-src' in page)
    r = http('GET', a.url + '/?t=wrong')
    check('session', 'the page is not found with a wrong token (404)', r.status == 404,
          'status %d' % r.status)
    r = s.get('/api/history')
    check('session', 'GET /api/history answers', r.status == 200)
    r = s.end()
    check('session', 'POST /session/end answers', r.status in (200, 204), 'status %d' % r.status)
    r = s.get('/api/assistants')
    check('session', 'an ended session is refused (403)', r.status == 403, 'status %d' % r.status)
    r = s.post('/api/send', {'message': 'ciao'})
    check('session', 'a question on an ended session is refused (403)', r.status == 403,
          'status %d' % r.status)


def s_choice(a):
    print('\n== Model and language per session')
    anna = Session(a.url, a.key, a.prefix + 'anna')
    bruno = Session(a.url, a.key, a.prefix + 'bruno')
    a.models = [i['name'] for i in anna.models().get('items', [])]
    note('models offered: %s' % a.models)
    langs = anna.languages()
    a.langs = [i['code'] for i in langs.get('items', [])]
    note('languages offered: %s, canSelect %s' % (a.langs, langs.get('canSelect')))
    a.default_model = bruno.active_model()
    a.default_lang = bruno.lang
    check('choice', 'the server offers more than one model', len(a.models) > 1, str(a.models))
    check('choice', 'the server offers more than one language', len(a.langs) > 1, str(a.langs))
    if len(a.models) < 2 or len(a.langs) < 2:
        return

    # Start from the defaults, whatever an earlier run left for these users.
    anna.post('/api/assistant/select', {'name': a.default_model})
    anna.post('/api/language/select', {'code': a.default_lang})
    bruno.post('/api/assistant/select', {'name': a.default_model})
    bruno.post('/api/language/select', {'code': a.default_lang})

    other = [m for m in a.models if m != a.default_model][0]
    r = anna.post('/api/assistant/select', {'name': other})
    check('choice', 'anna switches model (200)', r.status == 200, 'to %s, status %d' % (other, r.status))
    check('choice', 'anna sees her model as active', anna.active_model() == other, anna.active_model())
    check('choice', 'bruno keeps the default model', bruno.active_model() == a.default_model,
          bruno.active_model())
    r = anna.post('/api/assistant/select', {'name': 'NoSuchModel'})
    check('choice', 'an unknown model is 404', r.status == 404, 'status %d' % r.status)
    check('choice', 'and anna keeps hers', anna.active_model() == other)

    other_lang = [l for l in a.langs if l != a.default_lang][0]
    r = anna.post('/api/language/select', {'code': other_lang})
    check('choice', 'anna switches language (200)', r.status == 200, 'to %s' % other_lang)
    check('choice', 'anna sees it as active', anna.languages().get('active') == other_lang)
    check('choice', 'bruno keeps the default language', bruno.languages().get('active') == a.default_lang)
    check('choice', 'anna\'s page is rendered in it', '"lang":"%s"' % other_lang in anna.page())
    check('choice', 'bruno\'s page is not', '"lang":"%s"' % a.default_lang in bruno.page())
    missing = [c for c in ('fr', 'es', 'pt', 'en', 'it', 'de') if c not in a.langs]
    if missing:
        r = anna.post('/api/language/select', {'code': missing[0]})
        check('choice', 'a language the server does not offer is 404', r.status == 404,
              '%s: %d' % (missing[0], r.status))
    r = anna.post('/api/language/select', {'code': 'xx'})
    check('choice', 'an unknown code is 404', r.status == 404, 'status %d' % r.status)

    # Commands follow the session language
    cmds_anna = anna.get('/api/commands').text
    cmds_bruno = bruno.get('/api/commands').text
    check('choice', '/api/commands differs with the language', cmds_anna != cmds_bruno)

    # Remembered for the user
    anna.end()
    anna2 = Session(a.url, a.key, a.prefix + 'anna')
    check('choice', 'a new session of anna starts in her language (POST /session lang)',
          anna2.lang == other_lang, 'lang %s' % anna2.lang)
    check('choice', 'and with her model', anna2.active_model() == other, anna2.active_model())

    # Anonymous: not remembered
    anon = Session(a.url, a.key)
    anon.post('/api/assistant/select', {'name': other})
    anon.post('/api/language/select', {'code': other_lang})
    check('choice', 'an anonymous session can switch', anon.active_model() == other)
    anon.end()
    anon2 = Session(a.url, a.key)
    check('choice', 'the next anonymous session starts from the defaults',
          anon2.active_model() == a.default_model and anon2.lang == a.default_lang,
          '%s / %s' % (anon2.active_model(), anon2.lang))
    anon2.end()

    # Put anna back to the defaults for the next sections
    anna2.post('/api/assistant/select', {'name': a.default_model})
    anna2.post('/api/language/select', {'code': a.default_lang})
    anna2.end()
    bruno.end()


def s_models(a):
    print('\n== Questions to every model')
    if not getattr(a, 'models', None):
        a.models = [i['name'] for i in Session(a.url, a.key).models().get('items', [])]
    s = Session(a.url, a.key, a.prefix + 'anna')
    question = 'Come creo un nuovo lead?'
    a.answers = {}
    for m in a.models:
        r = s.post('/api/assistant/select', {'name': m})
        if r.status != 200:
            check('models', 'select %s' % m, False, 'status %d' % r.status)
            continue
        try:
            html, secs, polls, _ = s.ask(question)
        except Exception as e:
            check('models', '%s answers' % m, False, str(e))
            continue
        text = strip_tags(html)
        error = 'data-error="1"' in html
        a.answers[m] = text
        check('models', '%s answers' % m, not error and len(text) > 40,
              '%.1f s, %d polls, %d chars' % (secs, polls, len(text)))
        note(text[:220] + ('...' if len(text) > 220 else ''))
        r = s.command('who')
        who = strip_tags(r.json().get('html', '')) if r.status == 200 else ''
        check('models', '/who names %s' % m, m.lower() in who.lower(), who[:160])
    # A language other than the question's: the reply follows the session
    if not getattr(a, 'langs', None):
        a.langs = [i['code'] for i in s.languages().get('items', [])]
        a.default_lang = s.lang
    if 'en' in a.langs and len(a.models) > 1:
        real = [m for m in a.models if m.lower() not in ('manuale', 'manual', 'docsearch')]
        if real:
            s.post('/api/assistant/select', {'name': real[0]})
            s.post('/api/language/select', {'code': 'en'})
            # A new chat: a long Italian conversation pulls the reply towards Italian.
            s.post('/api/clear')
            try:
                html, secs, _, _ = s.ask('Come creo un nuovo lead?')
                lang, score = guess_language(strip_tags(html))
                check('models', '%s answers an Italian question in English (session en)' % real[0],
                      lang == 'en', 'guessed %s %s' % (lang, score))
                note(strip_tags(html)[:200])
            except Exception as e:
                check('models', 'English reply', False, str(e))
            s.post('/api/language/select', {'code': getattr(a, 'default_lang', 'it') or 'it'})
    s.post('/api/assistant/select', {'name': getattr(a, 'default_model', a.models[0])})
    s.end()


def s_parallel(a):
    print('\n== Two users at once, each with their model')
    real = [m for m in getattr(a, 'models', []) if m.lower() not in ('manuale', 'manual')]
    if len(real) < 2:
        note('needs two models with a service behind them: skipped')
        return
    u1 = Session(a.url, a.key, a.prefix + 'anna')
    u2 = Session(a.url, a.key, a.prefix + 'bruno')
    u1.post('/api/assistant/select', {'name': real[0]})
    u2.post('/api/assistant/select', {'name': real[1]})
    out = {}

    def run(name, s):
        try:
            out[name] = s.ask('Che cosa mostra la Dashboard?')
        except Exception as e:
            out[name] = e

    t0 = time.time()
    threads = [threading.Thread(target=run, args=('a', u1)), threading.Thread(target=run, args=('b', u2))]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    total = time.time() - t0
    ok = all(not isinstance(v, Exception) for v in out.values())
    check('parallel', 'both replies arrive', ok, '; '.join(str(v) for v in out.values() if isinstance(v, Exception)))
    if ok:
        check('parallel', 'they ran at the same time (total < sum)',
              total < out['a'][1] + out['b'][1] - 0.5,
              'total %.1f s, %s %.1f s, %s %.1f s' % (total, real[0], out['a'][1], real[1], out['b'][1]))
        w1 = strip_tags(u1.command('who').json().get('html', ''))
        w2 = strip_tags(u2.command('who').json().get('html', ''))
        check('parallel', 'each session kept its model', real[0].lower() in w1.lower()
              and real[1].lower() in w2.lower(), '%s | %s' % (w1[:80], w2[:80]))
    for s in (u1, u2):
        s.post('/api/assistant/select', {'name': getattr(a, 'default_model', real[0])})
        s.end()


def s_cancel(a):
    print('\n== Stopping a reply')
    real = [m for m in getattr(a, 'models', []) if m.lower() not in ('manuale', 'manual')]
    if not real:
        note('needs a model with a service behind it: skipped')
        return
    s = Session(a.url, a.key, a.prefix + 'anna')
    s.post('/api/assistant/select', {'name': real[0]})
    r = s.post('/api/send', {'message': 'Descrivi in dettaglio, schermata per schermata, '
                                        'tutte le funzioni dell\'applicazione.'})
    ids = re.findall(r'data-msgid="([^"]+)"', r.text)
    rid = ids[-1] if ids else ''
    time.sleep(1.5)
    c = s.post('/api/cancel/' + urllib.parse.quote(rid))
    check('cancel', 'POST /api/cancel answers', c.status == 200, 'status %d' % c.status)
    done = False
    for _ in range(30):
        p = s.get('/api/poll/' + urllib.parse.quote(rid))
        if 'data-pending="1"' not in p.text:
            done = True
            break
        time.sleep(0.5)
    check('cancel', 'the reply stops being pending', done)
    # a reply of another session cannot be stopped
    other = Session(a.url, a.key, a.prefix + 'bruno')
    r = other.post('/api/cancel/' + urllib.parse.quote(rid))
    check('cancel', 'another session gets nothing for that id', r.status == 200 and r.text.strip() == '',
          'status %d, %d bytes' % (r.status, len(r.text)))
    other.end()
    s.post('/api/assistant/select', {'name': getattr(a, 'default_model', real[0])})
    s.end()


def s_commands(a):
    print('\n== Commands')
    s = Session(a.url, a.key, a.prefix + 'anna')
    r = s.get('/api/commands')
    items = r.json() if r.status == 200 else []
    names = [c.get('name') for c in items if c.get('enabled')]
    note('enabled: %s' % names)
    check('commands', 'the list answers', r.status == 200 and names)
    for refused in ('prompt', 'run', 'check'):
        check('commands', '/%s is not enabled on a remote session' % refused, refused not in names)
        rr = s.command(refused)
        check('commands', '/%s is refused (403)' % refused, rr.status == 403, 'status %d' % rr.status)
    rr = s.post('/api/command', {'name': 'check', 'host': '1'})
    check('commands', 'host=1 does not widen them on a remote server', rr.status == 403,
          'status %d' % rr.status)
    for name, args in (('help', ''), ('who', ''), ('pages', ''), ('search', 'lead'),
                       ('context', ''), ('actions', ''), ('skills', ''), ('lang', '')):
        if name not in names:
            note('/%s not enabled: skipped' % name)
            continue
        rr = s.command(name, args)
        html = rr.json().get('html', '') if rr.status == 200 else ''
        check('commands', '/%s %s answers' % (name, args), rr.status == 200 and len(html) > 10,
              strip_tags(html)[:120])
    rr = s.command('nosuchcommand')
    check('commands', 'an unknown command is refused', rr.status in (403, 404), 'status %d' % rr.status)
    rr = s.post('/api/command/log', {'name': 'copy', 'args': '', 'outcome': 'done'})
    check('commands', 'POST /api/command/log answers 204', rr.status == 204, 'status %d' % rr.status)
    s.end()


def s_context(a):
    print('\n== Screen context, theme, name, template')
    s = Session(a.url, a.key, a.prefix + 'anna')
    r = s.post('/api/context', {'screenName': 'LeadsPage', 'screenLabel': 'Leads',
                                'screenType': 'TLeadsFrame', 'helpKeyword': 'Leads'})
    check('context', 'POST /api/context answers', r.status in (200, 204), 'status %d' % r.status)
    rr = s.command('context')
    if rr.status == 200:
        txt = strip_tags(rr.json().get('html', ''))
        check('context', '/context shows the screen sent', 'Leads' in txt, txt[:160])
    css = ':root{--hc-accent:#c0ffee;}'
    r = s.post('/api/theme', {'themeCss': css})
    check('context', 'POST /api/theme answers', r.status in (200, 204), 'status %d' % r.status)
    check('context', 'the page loads with that theme', '#c0ffee' in s.page())
    r = s.post('/api/assistant', {'name': 'Giulio di prova'})
    check('context', 'POST /api/assistant answers', r.status in (200, 204), 'status %d' % r.status)
    check('context', 'the page shows the name', 'Giulio di prova' in s.page())
    r = s.post('/api/assistant', {'name': 'X', 'icon': 'http://evil.example/x.png'})
    check('context', 'an icon that is not a data: PNG is not put in the page',
          'evil.example' not in s.page())
    r = s.post('/api/template', {'template': '<html><body>no ids</body></html>'})
    check('context', 'an invalid panel template is 400', r.status == 400, 'status %d' % r.status)
    r = s.post('/api/template', {'template': ''})
    check('context', 'an empty template (built-in) is accepted', r.status in (200, 204))
    s.end()


def s_docs(a):
    print('\n== Documentation pages')
    s = Session(a.url, a.key, a.prefix + 'anna')
    found = None
    for page in ('Leads.md', 'Index.md', 'Accounts.md', 'Dashboard.md'):
        r = s.get('/api/doc?page=' + urllib.parse.quote(page))
        if r.status == 200 and len(r.text) > 100:
            found = page
            break
    check('docs', 'GET /api/doc renders a page of the manual', found, found or 'none of the guessed pages')
    r = s.get('/api/doc?page=' + urllib.parse.quote('../../Windows/win.ini'))
    check('docs', 'a path outside the folder is refused', r.status in (400, 403, 404),
          'status %d' % r.status)
    r = s.get('/api/doc?page=' + urllib.parse.quote('helpchatai-server.json'))
    check('docs', 'a file that is not .md is refused', r.status in (400, 403, 404), 'status %d' % r.status)
    s.end()


def s_chats(a):
    print('\n== Chat history')
    s = Session(a.url, a.key, a.prefix + 'chats')
    r = s.get('/api/chats')
    if r.status == 405:
        check('chats', 'the server keeps no history (405): disk storage expected', False,
              'Sessions.Storage is memory?')
        s.end()
        return
    check('chats', 'GET /api/chats answers', r.status == 200, r.text[:160])
    first = getattr(a, 'default_model', '')
    try:
        s.ask('Come cerco un account?')
    except Exception as e:
        check('chats', 'a question for the first chat', False, str(e))
    j = s.get('/api/chats').json()
    note('chats: %s' % json.dumps(j)[:300])
    items = j.get('items', [])
    check('chats', 'the question made a chat titled by it', any('account' in (c.get('title', '') or '').lower()
                                                               for c in items), str([c.get('title') for c in items]))
    r = s.post('/api/chats/rename', {'name': 'Ricerca account'})
    check('chats', 'rename answers', r.status == 200, 'status %d' % r.status)
    r = s.post('/api/clear')
    check('chats', 'clear starts a new chat', r.status == 200)
    try:
        s.ask('Come creo un lead?')
    except Exception as e:
        check('chats', 'a question for the second chat', False, str(e))
    j = s.get('/api/chats').json()
    items = j.get('items', [])
    titles = [c.get('title') for c in items]
    check('chats', 'two chats, the renamed one kept', 'Ricerca account' in titles and len(items) >= 2, str(titles))
    renamed = [c for c in items if c.get('title') == 'Ricerca account']
    if renamed:
        cid = renamed[0].get('id')
        r = s.post('/api/chats/pin', {'id': cid, 'pinned': '1'})
        check('chats', 'pin answers', r.status == 200, 'status %d' % r.status)
        r = s.post('/api/chats/open', {'id': cid})
        check('chats', 'open answers with that conversation', r.status == 200 and 'account' in r.text.lower(),
              'status %d' % r.status)
        hist = s.get('/api/history').text
        check('chats', 'the history is that chat', 'account' in hist.lower())
        others = [c for c in s.get('/api/chats').json().get('items', []) if c.get('id') != cid]
        if others:
            r = s.post('/api/chats/delete', {'id': others[0].get('id')})
            check('chats', 'delete answers', r.status == 200, 'status %d' % r.status)
    # The history survives a new session of the same user
    s.end()
    s2 = Session(a.url, a.key, a.prefix + 'chats')
    j = s2.get('/api/chats').json()
    check('chats', 'a new session of the user finds the chats', any(c.get('title') == 'Ricerca account'
                                                                    for c in j.get('items', [])))
    for c in j.get('items', []):
        s2.post('/api/chats/delete', {'id': c.get('id')})
    s2.end()
    anon = Session(a.url, a.key)
    r = anon.get('/api/chats')
    check('chats', 'an anonymous session has no history (405)', r.status == 405, 'status %d' % r.status)
    anon.end()


def s_attach(a):
    print('\n== Attachments')
    s = Session(a.url, a.key, a.prefix + 'anna')
    r = s.get('/api/attachments')
    check('attach', 'GET /api/attachments answers', r.status == 200, r.text[:160])
    content = 'Codice cliente: ZX-4471\nScadenza contratto: 31/03/2027\n'.encode('utf-8')
    r = s.post('/api/attach?name=' + urllib.parse.quote('contratto.txt'), raw=content,
               headers={'Content-Type': 'application/octet-stream'})
    j = r.json() if r.status == 200 and r.text.strip().startswith('{') else {}
    if 'error' in j:
        check('attach', 'attachments are enabled on the server', False,
              'the server says: %s (set "Attachments": {"Enabled": true})' % j['error'])
        s.end()
        return
    check('attach', 'a text file is attached', r.status == 200 and j.get('id'), r.text[:200])
    lst = s.get('/api/attachments').json()
    check('attach', 'the list carries it', 'contratto.txt' in json.dumps(lst))
    if not getattr(a, 'models', None):
        a.models = [i['name'] for i in s.models().get('items', [])]
    real = [m for m in a.models if m.lower() not in ('manuale', 'manual')]
    for m in (real if j.get('id') else []):
        # A new chat per model, so that one does not read the other's answer;
        # a new chat takes the documents away too, so the file goes again.
        s.post('/api/clear')
        check('attach', 'a new chat takes the documents away', 'contratto.txt' not in
              s.get('/api/attachments').text)
        j = s.post('/api/attach?name=' + urllib.parse.quote('contratto.txt'), raw=content,
                   headers={'Content-Type': 'application/octet-stream'}).json()
        s.post('/api/assistant/select', {'name': m})
        try:
            html, _, _, _ = s.ask('Qual è il codice cliente scritto nel documento allegato?')
            check('attach', '%s reads the attachment' % m, 'ZX-4471' in strip_tags(html),
                  strip_tags(html)[:160])
            html, _, _, _ = s.ask('E la scadenza del contratto?')
            check('attach', '%s: a second question still has it' % m, '2027' in strip_tags(html),
                  strip_tags(html)[:160])
        except Exception as e:
            check('attach', '%s: question about the attachment' % m, False, str(e))
    if real:
        s.post('/api/assistant/select', {'name': getattr(a, 'default_model', a.models[0])})
    r = s.post('/api/attach?name=' + urllib.parse.quote('foglio.xlsx'), raw=b'PK\x03\x04fake',
               headers={'Content-Type': 'application/octet-stream'})
    check('attach', 'an .xlsx is refused by name', 'error' in r.text, r.text[:160])
    if j.get('id'):
        r = s.post('/api/attach/remove', {'id': j['id']})
        check('attach', 'remove answers', r.status == 200)
        check('attach', 'the list is empty again', 'contratto.txt' not in s.get('/api/attachments').text)
    s.end()


def s_pdf(a):
    print('\n== PDF')
    # A client that does not say it prints (before 2.7, or with no host channel).
    s = Session(a.url, a.key, a.prefix + 'anna')
    r = s.post('/api/pdf', {'kind': 'conversation', 'id': ''})
    check('pdf', 'a client that does not print gets 501 (or 403 when off)', r.status in (501, 403),
          'status %d' % r.status)
    s.end()
    if r.status == 403:
        note('PDF is off in the configuration of the server: nothing more to check')
        return
    # A client that prints: the server keeps the document, the client takes it once.
    # The host channel is not called here; the page would tell it.
    s = Session(a.url, a.key, a.prefix + 'anna',
                extra={'uiBase': 'http://127.0.0.1:1', 'uiToken': 'x', 'pdf': '1'})
    s.post('/api/clear')
    r = s.post('/api/pdf', {'kind': 'conversation', 'id': ''})
    check('pdf', 'an empty conversation is 404', r.status == 404, 'status %d' % r.status)
    check('pdf', 'nothing is kept', s.get('/api/pdf/pending').status == 404)
    try:
        _, _, _, reply_id = s.ask('Come creo un nuovo lead?')
        for kind, ident in (('answer', reply_id), ('conversation', ''), ('page', 'Leads.md')):
            r = s.post('/api/pdf', {'kind': kind, 'id': ident})
            check('pdf', 'POST /api/pdf %s answers 200' % kind, r.status == 200,
                  'status %d' % r.status)
            p = s.get('/api/pdf/pending')
            j = p.json() if p.status == 200 else {}
            check('pdf', 'the client takes the %s' % kind,
                  p.status == 200 and len(j.get('html', '')) > 50,
                  'status %d, title "%s", lang %s, %d characters' % (
                      p.status, j.get('title', ''), j.get('lang', ''), len(j.get('html', ''))))
            check('pdf', 'handed out once (%s)' % kind, s.get('/api/pdf/pending').status == 404)
    except Exception as e:
        check('pdf', 'the documents of a conversation', False, str(e))
    s.end()


def s_actions(a):
    print('\n== Actions of the client')
    real = [m for m in getattr(a, 'models', []) if m.lower() not in ('manuale', 'manual')]
    s = Session(a.url, a.key, a.prefix + 'anna')
    tools = [{
        'name': 'open_screen',
        'description': 'Opens a screen of the application. Use it when the user asks to go to a screen.',
        'input_schema': {'type': 'object', 'properties': {
            'screen': {'type': 'string', 'description': 'The screen: Dashboard, Accounts, Leads, '
                                                        'Opportunities, Calendar, Proposals, Invoices'}},
            'required': ['screen']},
    }]
    r = s.post('/api/actions', {'tools': json.dumps(tools)})
    if r.status == 405:
        check('actions', 'the server accepts client actions', False, '405: ClientActions is off')
        s.end()
        return
    check('actions', 'POST /api/actions answers', r.status == 200, 'status %d %s' % (r.status, r.text[:120]))
    r = s.post('/api/actions', {'tools': '{"not": "an array"}'})
    check('actions', 'a declaration that is not an array is 400', r.status == 400, r.text[:120])
    s.post('/api/actions', {'tools': json.dumps(tools)})
    rr = s.command('actions')
    if rr.status == 200:
        check('actions', '/actions lists it', 'open_screen' in rr.json().get('html', ''))
    if not real:
        note('no model with a service behind it: the call is not tried')
        s.end()
        return
    s.post('/api/assistant/select', {'name': real[0]})
    seen = {'header': False, 'calls': []}

    def on_poll(p, rid):
        if p.headers.get(ACTIONS_HEADER):
            seen['header'] = True
            calls = s.get('/api/actions/pending').json().get('calls', [])
            for c in calls:
                seen['calls'].append(c)
                res = s.post('/api/actions/result', {'id': c['id'], 'outcome': 'done',
                                                     'result': 'The Leads screen is now open.'})
                seen['result_status'] = res.status

    try:
        html, secs, _, _ = s.ask('Portami alla schermata dei lead.', on_poll=on_poll)
        check('actions', 'the poll says a call is waiting (%s header)' % ACTIONS_HEADER, seen['header'])
        check('actions', 'the model called open_screen', any(c.get('name') == 'open_screen'
                                                             for c in seen['calls']),
              json.dumps(seen['calls'])[:200])
        check('actions', 'the result is taken (200)', seen.get('result_status') == 200,
              'status %s' % seen.get('result_status'))
        check('actions', 'the reply ends after the action', 'data-error="1"' not in html,
              strip_tags(html)[:160])
        r = s.post('/api/actions/result', {'id': 'no-such-call', 'outcome': 'done', 'result': 'x'})
        check('actions', 'a result nobody waits for is 410', r.status == 410, 'status %d' % r.status)
        r = s.post('/api/actions/result', {'id': 'x', 'outcome': 'maybe'})
        check('actions', 'an unknown outcome is 400', r.status == 400, 'status %d' % r.status)
    except Exception as e:
        check('actions', 'question that calls an action', False, str(e))
    s.post('/api/assistant/select', {'name': getattr(a, 'default_model', real[0])})
    s.end()


def s_limits(a):
    print('\n== Limits')
    s = Session(a.url, a.key, a.prefix + 'anna')
    big = b'message=' + b'x' * (2 * 1024 * 1024)
    try:
        r = s.post('/api/send', raw=big, headers={'Content-Type': 'application/x-www-form-urlencoded'})
        status = r.status
    except Exception as e:
        status = 'connection closed (%s)' % e.__class__.__name__
    check('limits', 'a 2 MB body is refused (413)', status == 413 or 'closed' in str(status),
          'status %s' % status)
    r = s.get('/api/assistants')
    check('limits', 'the session still works afterwards', r.status == 200)
    s.end()


def s_restart_note(a):
    print('\n== Not checked here')
    note('restart of the server with sessions open, a model removed from the configuration,')
    note('the host channel and the component (captions, OnModelChanged): see Manual-Tests-2.7.md')


SECTIONS = [
    ('health', s_health), ('session', s_session), ('choice', s_choice), ('models', s_models),
    ('parallel', s_parallel), ('cancel', s_cancel), ('commands', s_commands),
    ('context', s_context), ('docs', s_docs), ('chats', s_chats), ('attach', s_attach),
    ('pdf', s_pdf), ('actions', s_actions), ('limits', s_limits), ('notes', s_restart_note),
]


def main():
    p = argparse.ArgumentParser()
    p.add_argument('--url', required=True)
    p.add_argument('--key', default=os.environ.get('HELPCHAT_APP_KEY', ''))
    p.add_argument('--user-prefix', default='test-', dest='prefix')
    p.add_argument('--skip-models', action='store_true')
    p.add_argument('--only', default='')
    a = p.parse_args()
    a.url = a.url.rstrip('/')
    if not a.key:
        sys.exit('no application key: --key or HELPCHAT_APP_KEY')
    only = [x.strip() for x in a.only.split(',') if x.strip()]
    print('HelpChatAI server check - %s' % a.url)
    for name, fn in SECTIONS:
        if only and name not in only and name not in ('health',):
            continue
        if a.skip_models and name in ('models', 'parallel', 'cancel'):
            continue
        try:
            fn(a)
        except Exception as e:
            check(name, 'section %s ran to the end' % name, False, '%s: %s' % (e.__class__.__name__, e))
    passed = sum(1 for r in RESULTS if r[2])
    failed = [r for r in RESULTS if not r[2]]
    print('\n%d checks, %d passed, %d failed' % (len(RESULTS), passed, len(failed)))
    for sec, name, _, detail in failed:
        print('  FAIL [%s] %s - %s' % (sec, name, detail))
    sys.exit(1 if failed else 0)


if __name__ == '__main__':
    main()
