"""Compile the linked two-face grammar data into an indexed table for Blood."""
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import lzma

root = Path(__file__).resolve().parents[1]
out = root / '.build/syntax'
out.mkdir(exist_ok=True, parents=True)
cargo = ['--locked','--offline','--manifest-path',str(root/'extras/Cargo.toml')]
packages = json.loads(subprocess.check_output(['cargo','metadata','--format-version','1',*cargo]))['packages']
dep = next(p for p in packages if p['name']=='two-face')
data = Path(dep['manifest_path']).parent / 'generated/syntaxes-onig-newlines.bin'
syntaxes = json.loads(subprocess.check_output(['cargo','run','--release',*cargo,'--target-dir',str(root/'.build/extras'),'--example','grammars','--',str(data)]))
# Translate once, then check every pattern with the same Blood package as the app.
converter = out.parent / 'convert'
converter.mkdir(exist_ok=True)
for source in (root/'syntax/convert').glob('*.blood'):
    shutil.copy2(source,converter)
shutil.copy2(root/'syntax/package.lock',converter)
inputs = {}
for syntax in syntaxes:
    for ctx in syntax['contexts'].values():
        for rule in ctx['patterns']:
            if 'Match' in rule:
                m = rule['Match']
                assert inputs.setdefault(m['regex'],m['has_captures']) == m['has_captures']
(converter/'rules.json').write_text(json.dumps([dict(pattern=p,dynamic=d) for p,d in inputs.items()]))
subprocess.run([os.environ.get('BLOOD','blood'),'build','--release','-o','convert'],cwd=converter,check=True)
converted = json.loads(subprocess.check_output(['./convert'],cwd=converter))
assert len(converted)==len(inputs) and all(v["rows"] for v in converted)
variants = dict(zip(inputs,converted))
for source in ['package.blood','package.lock','tables.c','main.blood']:
    shutil.copy2(root/'syntax'/source,out)
for source in ['grammar.blood','highlight.blood']:
    shutil.copy2(root/'blood'/source,out)

# IDs in the serialized linked references are in sorted context-name order.
contexts = [None]
starts = []
bases = []
for syntax in syntaxes:
    bases.append(len(contexts))
    for name,context in sorted(syntax['contexts'].items()):
        if name=='__start':
            starts.append(len(contexts))
        contexts.append(context)
assert len(starts)==len(syntaxes)

def target(ref):
    if not ref:
        return 0
    obj = ref.get('Direct',ref)
    i = obj['syntax_index']
    assert obj['context_index'] < len(syntaxes[i]['contexts'])
    return bases[i]+obj['context_index']

roles = dict(keyword=1,storage=1,entity=2,support=2,variable=2,constant=3,comment=4,string=5)
def colors(scopes):
    # Keep zeroes too. clear_scopes counts even the uncolored scopes.
    return [roles.get(k.split('.')[0],0) for k in scopes]

def color(scopes):
    return next(filter(bool,reversed(colors(scopes))),0)

words = [0] * len(contexts)
records = {}
def record(values):
    key = tuple(values)
    if key not in records:
        records[key] = len(words)
        words.extend(values)
    return records[key]

regexes = {}
patterns = {}
for i,ctx in enumerate(contexts[1:],1):
    patterns[i] = []
    for pattern in ctx['patterns']:
        if 'Include' in pattern:
            ref = pattern['Include']
            if 'Direct' in ref:
                patterns[i].append(-target(ref))
            continue
        m = pattern['Match']
        op = m['operation']
        targets = []
        if isinstance(op,dict):
            op,refs = next(iter(op.items()))
            targets = list(map(target,refs))
        groups = [(n,color(s)) for n,s in m['captures'] or [] if color(s)]
        translation = variants[m['regex']]
        if translation['aliases']:
            scopes = dict(groups)
            groups = [(n,scopes[key]) for n,key in enumerate(translation['aliases']) if key in scopes]
        for expression in translation['rows']:
            rx = regexes.setdefault(expression,len(regexes))
            rule = [rx,int(m['has_captures']),color(m['scope']),['None','Pop','Push','Set'].index(op),
                    target(m['with_prototype']),len(groups)]
            for group in groups:
                rule.extend(group)
            patterns[i].append(record([*rule,len(targets),*targets]))

def expand(i,seen):
    if i in seen:
        return
    seen.add(i)
    for entry in patterns[i]:
        if entry < 0:
            yield from expand(-entry,seen)
        else:
            yield entry

for i,ctx in enumerate(contexts[1:],1):
    clear = ctx['clear_scopes']
    clear = 255 if clear=='All' else (clear or {}).get('TopN',0)
    meta,body = colors(ctx['meta_scope']),colors(ctx['meta_content_scope'])
    rules = list(dict.fromkeys(expand(i,set())))
    words[i] = record([target(ctx['prototype']),int(ctx['uses_backrefs']),clear,
                       len(meta),len(body),*meta,*body,len(rules),*rules])

# Preserve the older extension precedence, in particular .js vs Babel.
names = {s['name'].lower():i for i,s in enumerate(syntaxes)}
tokens = names.copy()
for i,s in enumerate(syntaxes):
    for alias in s['file_extensions']:
        if s['name']=='JavaScript (Babel)' and alias=='js':
            continue
        tokens[alias.lower()] = i
extras = {
    'plain text':'text plaintext txt', 'javascript (babel)':'babel jsx', 'bash':'shell console',
    'typescriptreact':'tsx', 'json':'jsonc jsonl ndjson json5 geojson', 'yaml':'yml',
    'sql':'sqlite mysql pgsql postgresql postgres', 'c#':'csharp', 'f#':'fsharp',
    'objective-c':'objc obj-c','objective-c++':'objcpp','go':'golang',
    'python':'python3', 'php':'php8 php-template','rust':'rust','typescript':'typescript',
    'powershell':'pwsh','vue component':'vue','graphql':'gql','markdown':'mdown mkd mdx',
    'dockerfile':'docker','gdscript (godot engine)':'gdscript','lisp':'common-lisp',
    'fortran (modern)':'fortran','protocol buffer':'protobuf','asm':'assembly',
    'regular expression':'regex','makefile':'make','diff':'git-diff',
}
for name,aliases in extras.items():
    for alias in aliases.split():
        tokens.setdefault(alias,tokens[name])

# Supplement the imported rules with the standalone scanner's additional tags.
profiles = re.findall(r'Language \{title:"([^"]+)".*?aliases:"([^"]+)"',(out/'highlight.blood').read_text())
special = {'Blood','Mermaid','HLSL','Metal','V','Scheme'}
for title,aliases in profiles:
    if title in special:
        continue
    known = tokens.get(title.lower(),tokens.get(aliases.split()[0]))
    assert known is not None, f"{title} needs a fallback scanner"
    for token in aliases.split():
        tokens.setdefault(token,known)
catalog = []
for i,s in enumerate(syntaxes):
    if s['hidden']:
        continue
    title = s['name']
    slug = re.sub('[^a-z0-9+#]+','-',title.lower()).strip('-')
    tokens.setdefault(slug,i)
    labels = list(dict.fromkeys([k.lower() for k in s['file_extensions'] if tokens[k.lower()]==i] +
                                [k for k,v in tokens.items() if i==v and not re.search(r'\s',k)]))
    assert labels,(title,slug)
    catalog.append([title,labels])
for title,aliases in profiles:
    if title in special:
        labels = [a for a in aliases.split() if a not in tokens]
        assert labels,title
        catalog.append([title,labels])
catalog.sort(key=lambda x:x[0].lower())
(out/'catalog.json').write_text(json.dumps(catalog,indent=2))
# Index exact UTF-8 aliases by byte order. Store them with the grammar
# words so the Blood reader needs neither native strings nor pointer fixups.
alias_start = len(words)
words.extend([len(tokens)] + [0]*len(tokens))
for pos,(tag,i) in enumerate(sorted(tokens.items())):
    key = tag.encode()
    words[alias_start+1+pos] = len(words)
    words.extend([starts[i],len(key),*key])

raw = bytearray(struct.pack('<%dI'%len(words),*words))
raw.extend(json.dumps(catalog,separators=(',',':')).encode())
raw.append(0)
pattern_start = len(raw)
for pattern in regexes:
    assert '\0' not in pattern
    raw.extend(pattern.encode())
    raw.append(0)
assert len(raw) < 2**32
blob = lzma.compress(raw)
assert lzma.decompress(blob) == raw
with (out/'rules.h').open('w') as f:
    print('#define RAW_SIZE',len(raw),file=f)
    print('#define RX_COUNT',len(regexes),file=f)
    print('#define WORD_COUNT',len(words),file=f)
    print('#define ALIAS_START',alias_start,file=f)
    print('#define PATTERN_START',pattern_start,file=f)
    print('static const unsigned char packed[] = {',file=f)
    for i in range(0,len(blob),32):
        print(','.join(map(str,blob[i:i+32]))+',',file=f)
    print('};',file=f)
print(len(catalog),'visible languages,',len(contexts)-1,'contexts,',len(regexes),'patterns,',len(blob),'compressed bytes')
