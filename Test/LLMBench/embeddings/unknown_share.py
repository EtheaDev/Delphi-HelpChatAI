"""How many words of a question the index of the manual does not know.

The measure behind the search translation when the chat is in the language of
the manual (THelpChatDocIndex.UnknownShare): a question written in another
language has words no page contains. Tokens, stop words and stems as
HelpChatAI.DocIndex makes them; a word is known when some page has it at the
start of a word, in title, keywords, summary or text.

    python unknown_share.py [questions.json] [help-index.json]
"""
import json, re, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
QUESTIONS = Path(sys.argv[1]) if len(sys.argv) > 1 else HERE / 'questions.json'
INDEX = Path(sys.argv[2]) if len(sys.argv) > 2 else HERE.parents[2] / 'CRM Demo' / 'Help' / 'help-index.json'

STOP = set('''the and for with that this from how can you are what when where which your not
use does have into about there their will would should want need please could come che per
con non una uno gli dei del della delle degli nel nella nelle negli sul sulla sullo alla allo
alle agli dalla dallo dal tra fra cosa quando dove quale quali questo questa questi queste
posso puoi devo deve vorrei voglio viene essere sono fare anche oppure tutti tutte mio mia'''.split())


def tokens(text):
    out = []
    for w in re.findall(r'\w+', text.lower()):
        w = w.replace('_', '')
        if len(w) >= 3 and w not in STOP:
            out.append(w[:6] if len(w) >= 8 else w[:5] if len(w) >= 6 else w)
    return out


def main():
    idx = json.loads(INDEX.read_text(encoding='utf-8-sig'))
    pages = idx['pages'] if isinstance(idx, dict) else idx
    hay = ' '.join(' '.join([p.get('title', ''), ' '.join(p.get('keywords', []) if isinstance(p.get('keywords'), list) else [p.get('keywords', '')]),
                             p.get('summary', ''), p.get('text', '')]) for p in pages).lower()

    def known(stem):
        return re.search(r'(?<![^\W_])' + re.escape(stem), hay) is not None

    qs = json.loads(QUESTIONS.read_text(encoding='utf-8'))['questions']
    rows = []
    for q in qs:
        t = list(dict.fromkeys(tokens(q['text'])))
        unk = [s for s in t if not known(s)]
        share = len(unk) / len(t) if t else 0.0
        rows.append((q['lang'], q['variant'], q['id'], share, len(t), unk, q['text']))
    rows.sort(key=lambda r: (r[0], r[3]))
    for lang, var, qid, share, n, unk, text in rows:
        print(f'{lang} {var:5} {qid:9} {share:4.2f} {len(unk)}/{n}  {" ".join(unk)}')
    print()
    for th in (0.2, 0.25, 0.3, 0.34, 0.4, 0.5):
        it = [r for r in rows if r[0] == 'it']
        en = [r for r in rows if r[0] == 'en']
        print(f'threshold {th:.2f}: Italian translated {sum(r[3] >= th for r in it)}/{len(it)}, '
              f'English translated {sum(r[3] >= th for r in en)}/{len(en)}')


main()
