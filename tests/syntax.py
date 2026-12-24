import ctypes as c, json, os
lib=c.CDLL('.build/libfullbleed_syntax.dylib')
ref=c.CDLL(os.getenv('FULLBLEED_REFERENCE','.build/extras/release/examples/libreference.dylib'))
lib.fb_syntax.argtypes=[c.c_char_p,c.c_size_t,c.c_char_p,c.c_size_t]
lib.fb_syntax.restype=c.c_void_p
ref.fb_extra.argtypes=[c.c_char_p,c.c_char_p,c.c_bool]
ref.fb_extra.restype=c.c_void_p
ref.fb_release.argtypes=[c.c_void_p]
free=c.CDLL(None).free
free.argtypes=[c.c_void_p]
def run(lang,s,r=False):
 k=lang.encode(); b=s.encode()
 p=ref.fb_extra(k,b,False) if r else lib.fb_syntax(k,len(k),b,len(b))
 if not p:return None
 data=c.string_at(p)
 (ref.fb_release if r else free)(p)
 return json.loads(data)

def colors(lang,s,reference=False):
    spans=run(lang,s,reference)
    assert spans is not None,lang
    result=[None]*(len(s.encode('utf-16-le'))//2)
    end=0
    for a,n,role in spans:
        assert a>=end and n>0 and a+n<=len(result),(lang,a,n)
        assert role in ('violet','blue','gold','muted','green','accent')
        result[a:a+n]=[role]*n
        end=a+n
    return result

if __name__=='__main__':
    baseline=run(':languages','',True)
    catalog=run(':languages','')
    assert set(dict(baseline))<=set(dict(catalog))
    tags={a.lower() for _,aliases in baseline+catalog for a in aliases}
    sample='let value = "🩸"; // Hello\n# note\n/* test */\nreturn 42\n'
    old_tags={a.lower() for _,aliases in baseline for a in aliases}
    for tag in sorted(tags):
        current=colors(tag,sample)
        if tag in old_tags and tag not in ('diff','patch'):
            assert current==colors(tag,sample,True),tag
    print(len(baseline),'old languages,',len(catalog),'current,',len(tags),'unique tags',flush=True)
    diff=[]
    for title,aliases in baseline:
        if title=='Diff':continue
        if colors(title,sample)!=colors(title,sample,True):diff.append(title)
    assert not diff,diff
    for title,aliases in catalog:
        assert aliases and run(aliases[0],sample)!=None
    cases={
        'python':'def greet(user):\n    return f"Hi {user}" # 👋\n',
        'ruby':'puts <<~EOF\ntext\nEOF\n# after\n',
        'js':'const x = `Hello ${user.name}`; // test\n',
        'ts':'type Example = { field: string };\nconst x: number = 2;',
        'css':'body { color: #abc; } /* comment */',
        'html':'<!-- note -->\n<script>const x = 42;</script>\n<style>a { color: red; }</style>',
        'php':'<?php function greet($user) { return "Hi $user"; }',
        'markdown':'# Header\n<!-- note -->\n```python\nprint(42)\n```\n',
        'rust':'pub fn main() { /* one /* two */ end */ let n = 42; }',
        'json':'{"key": "🩸", "foo": [true, false, null]}',
        'sql':"SELECT * FROM example WHERE key = 'hi'; -- note",
        'sh':'echo "$HOME" # user\n',
        'xml':'<doc id="2"><!-- hidden --></doc>',
        'toml':'[package]\nname = "FullBleed" # note',
        'yaml':'name: FullBleed\nexample: 123\n',
        'swift':'let s = "test \\(user)" // 🩸',
        'go':'package main\nfunc main() { println("hello") }',
        'c++':'#include <iostream>\nint main() { return 0; }',
    }
    for k,t in cases.items():
        a,b=colors(k,t),colors(k,t,True)
        assert a==b,(k,[(i,x,y) for i,(x,y) in enumerate(zip(a,b)) if x!=y][:6])
    # Nested sets and intersections can compile yet change token colors.
    dialect={
        'erl':'let x = true, case X of ok -> 123 end.\n',
        'lisp':'(let ((a 2)) (+ a #xFF))\n',
        'tcl':'proc foo {x} { return $x }\nif {1} { puts hi; }\n',
        'css':'.café { --α: #a2bBcC; color: var(--α); }\n.foo { width: 10%; }\n',
        'scss':'$brand: #fea; .café { color: $brand; }\n',
        'sass':'.café\n  color: #fff\n',
        'less':'@bg: #fff; .café { background-color: @bg; }\n',
        'jl':'function γ(x::Int)\n    α = x + 7\n    return α ≤ 3 ? true : false\nend\n',
        'scala':'object A { val α = x => x + 1; val y = a :: b }\n',
        'yaml':'α: [red, green, blue]\nfoo-bar: {ok: true, a: 42}\n',
        'fish':'function hello\n  echo "$argv" | cat; and echo ok\nend\n',
        'cmd-help':'\x1b[32mHello\x1b[0m --flag\n',
        'man':'\x1b[32mgrep(1)\x1b[0m\n',
        'php':'<?php echo CURLAUTH_ANY, \\XML_TEXT_NODE, PHP_VERSION;\n',
        'm':'NSRGBModeColorPanel; NSAboveBottom; NSWTEventType;\n',
        'html':'<script>const x = 32;</script><style>.a{color:#fee;}</style>\n',
    }
    for lang,source in dialect.items():
        assert colors(lang,source)==colors(lang,source,True),lang
    # Pinned from the original Oniguruma build. The Rust comparison library
    # uses different regex semantics for these or lacks the relevant syntax.
    for lang,source,expected in [
        ('jsx','const add = (x = f(g(1)), y) => x + y;\nclass A { get x() { return 2; } m(z = f(g(1))) { return z; } }\n', [6,3,'blue']),
        ('s','#define FOO(a,b) ((a)+(b))\nmov r0, r1\n',[12,3,'blue']),
        ('vimhelp','  vim: set ts=4:\nSection ~\n',[2,14,'muted']),
        ('ps1','Write-Host "tick `u{1F600}"\n',[17,9,'gold']),
        ('ex',r's = ~r/(?<foo>[a-z]+)\k<foo>[\x41-\x5A]/'+'\n',[24,3,'blue']),
    ]:
        assert expected in run(lang,source),lang
    print('PASS —',len(dialect)+5,'grammar conversion fixtures')
    print('PASS — shared grammar color comparisons and',len(cases),'focused examples')
    # The closing rule depends on the delimiter captured on an earlier line.
    # A later heredoc must see its own label, even after a multi-byte scalar.
    for language, body in [
        ('ruby', 'puts <<END\n🩸\nEND\nputs <<STOP\nfoo\nSTOP\n# after\n'),
        ('ruby', "x = <<'EOF'\nfoo\nEOF\nputs x\n"),
        ('sh', 'cat <<EOF\n$here\nEOF\necho ok\n'),
        ('php', '<?php\n$x = <<<LABEL\nhello\nLABEL;\necho 5;\n'),
    ]:
        assert colors(language, body) == colors(language, body, True), language
    print('PASS — heredoc captures in Ruby, shell and PHP')
    for key in ['blood','mermaid','ps1','hlsl','metal','vlang','scheme','jsx','tsx']:
        assert run(key,'let a = "Hello"; 42 // test\n'),key
    assert run('unknown-grammar','x') is None
    assert run('js','a'*250001) is None
