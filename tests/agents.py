"""End-to-end CLI and MCP checks with disposable drafts and an offscreen editor."""
import json
import os
from pathlib import Path
import plistlib
from smoke import test_app
import socket
import subprocess
import tempfile
import time
from contextlib import contextmanager


@contextmanager
def editor(access, blank=False):
    with tempfile.TemporaryDirectory(dir='.build') as tmp:
        root=Path(tmp).resolve()
        # Use the same isolated window policy as the UI suite. Without
        # FULLBLEED_SMOKE the host runs no scripted editor actions.
        app=test_app(root)
        fixture=root/'Notes.md'
        fixture.write_text('# Hello\n\nWord Word 🩸\n')
        env=dict(os.environ,FULLBLEED_TEST='1',FULLBLEED_TEST_ACCESS=str(access),FULLBLEED_SOCKET=str(root/'test.sock'))
        program=app/'Contents/Resources/fullbleed'
        def cli(*args,fail=False):
            p=subprocess.run([program,*args],capture_output=True,text=True,timeout=12,env=env)
            if fail:
                assert p.returncode, p.stdout
                return p.stderr
            assert p.returncode==0, p.stderr
            return json.loads(p.stdout)
        proc=subprocess.Popen([app/'Contents/MacOS/FullBleed'] + ([] if blank else [fixture]),env=env)
        try:
            for _ in range(50):
                assert proc.poll() is None
                time.sleep(.15)
                try:
                    if cli('read')['text']==('' if blank else fixture.read_text()): break
                except AssertionError as err:
                    last=err
            else: raise RuntimeError(str(last) if 'last' in locals() else 'No draft')
            yield cli,env,program
            assert fixture.read_text()=='# Hello\n\nWord Word 🩸\n'
        finally:
            if proc.poll() is None: proc.terminate()
            proc.wait()


@contextmanager
def mcp(env,program,edit):
    p=subprocess.Popen([program,'mcp']+(['--edit'] if edit else []),env=env,text=True,stdin=subprocess.PIPE,stdout=subprocess.PIPE)
    counter=0
    def rpc(method,params=None,notify=False):
        nonlocal counter
        counter+=1
        req={'jsonrpc':'2.0','method':method,'params':params or {}}
        if not notify: req['id']=counter
        print(json.dumps(req),file=p.stdin,flush=True)
        if not notify:
            reply=json.loads(p.stdout.readline())
            assert reply['id']==counter
            return reply
    try:
        hello=rpc('initialize',{'protocolVersion':'2025-06-18','capabilities':{},'clientInfo':{'name':'test','version':'1'}})
        assert hello['result']['protocolVersion']=='2025-06-18'
        info=plistlib.loads((program.parents[1]/'Info.plist').read_bytes())
        version=info['CFBundleShortVersionString']
        if 'FullBleedPrerelease' in info:
            version+='-'+info['FullBleedPrerelease']
        assert hello['result']['serverInfo']=={'name':'fullbleed','version':version}
        rpc('notifications/initialized',notify=True)
        tools=rpc('tools/list')['result']['tools']
        assert len(tools)==(11 if edit else 4)
        assert {t['name'] for t in tools if t['annotations']['readOnlyHint']} == {
            'fullbleed_list','fullbleed_read','fullbleed_themes','fullbleed_theme_preview'}
        assert rpc('ping')['result']=={}
        yield lambda op,**args:rpc('tools/call',{'name':'fullbleed_'+op,'arguments':args})
    finally:
        p.stdin.close()
        assert p.wait(timeout=5)==0


def result(response):
    assert not response.get('result',{}).get('isError'),response
    return json.loads(response['result']['content'][0]['text'])


def request(env, payload):
    # Exercise the editor's request boundary independently of client validation.
    with socket.socket(socket.AF_UNIX) as client:
        client.settimeout(10)
        client.connect(env['FULLBLEED_SOCKET'])
        client.sendall(payload)
        client.shutdown(socket.SHUT_WR)
        with client.makefile('rb') as stream:
            return json.load(stream)


with editor(1, blank=True) as (cli,env,program):
    tab=cli('list')['tabs'][0]
    assert tab['name']=='Untitled.md' and not tab['path'] and not tab['dirty'],tab
    assert 'Read only' in cli('new',fail=True)
    assert 'Read only' in cli('theme-create','--base','Dark','--name','Nope',fail=True)
    assert 'Read only' in request(env,b'{"op":"new"}')['error']
    assert 'Read only' in request(env,b'{"op":"append","text":"changed"}')['error']
    assert cli('read')['text']==''
    with mcp(env,program,True) as call:
        assert call('new')['result']['isError']
        assert call('theme_pair',light='Light',dark='Dark')['result']['isError']
        assert call('theme_use',name='Light')['result']['isError']
        assert len(result(call('list'))['tabs'])==1

with editor(2) as (cli,env,program):
    original=cli('read')
    for payload in (b'{',b'[]',b'{"op":"activate","id":true}',b'{"op":"activate","id":0}'):
        assert 'error' in request(env,payload)
    assert cli('read')==original
    with mcp(env,program,False) as call:
        assert 'error' in call('new')
        assert 'error' in call('theme_create',name='Nope',base='Light')
        assert result(call('themes'))==cli('themes')
        for theme in result(call('themes'))['themes']:
            name=theme['name']
            checks = result(call('theme_preview',base=name))['contrast']
            assert len(checks)==34 and all(c['aa'] for c in checks), (name,[c for c in checks if not c['aa']])
        preview=result(call('theme_preview',base='GitHub Light',colors={'ink':'#000000','paper':'#ffffff'}))
        assert len(preview['contrast'])==34
        assert any(pair['ratio']==21 and pair['aaa'] for pair in preview['contrast'])
        assert cli('theme-preview','--base','Dark')['palette']['dark']
        for color,passes in [('#777777',False),('#767676',True),('#ffffff',False)]:
            report=result(call('theme_preview',base='Light',colors={'ink':color,'paper':'#ffffff'}))
            check=next(c for c in report['contrast'] if c['foreground']=='ink' and c['background']=='paper')
            assert check['aa']==passes and not check['aaa']
        assert result(call('read'))==original
    with mcp(env,program,True) as call:
        for colors in ({'name':'Oops'}, {'code':'#xyz'}, {'dark':True}, {'ink':123}):
            assert call('theme_create',name='Nope',base='Light',colors=colors)['result']['isError']
        created=result(call('theme_create',name='Meadow',base='GitHub Light',colors={'accent':'#117744'}))
        assert created['palette']['accent']=='#117744'
        assert 'already in use' in cli('theme-create','--name','meadow','--base','Light',fail=True)
        assert cli('theme-create','--name','Dusk','--base','Nord','--colors','{"accent":"#88ccff"}')['palette']['dark']
        assert cli('themes')['active']=='Dark'
        assert call('theme_pair',light='Dusk',dark='Meadow')['result']['isError']
        result(call('theme_pair',light='Meadow',dark='Dusk'))
        state=cli('themes')
        assert (state['appearance'],state['light'],state['dark'])==('System','Meadow','Dusk'),state
        assert result(call('theme_use',name='Dracula'))['appearance']=='Dracula'
        assert cli('themes')['active']=='Dracula'
        folder=Path(env['FULLBLEED_SOCKET']).parent/'TestThemes'
        theme=next(f for f in folder.glob('*.json') if json.loads(f.read_text())['name']=='Dracula')
        theme_bytes=theme.read_bytes()
        theme.write_text('{')
        # Creating a theme reloads the library without explicitly changing the selection.
        cli('theme-create','--base','Light','--name','Temporary')
        fallback=cli('themes')
        assert fallback['appearance']=='Dracula' and fallback['active'] in ('Meadow','Dusk'), fallback
        theme.write_bytes(theme_bytes)
        cli('theme-create','--base','Light','--name','Recovered')
        assert cli('themes')['active']=='Dracula'
        assert cli('theme-pair','--light','GitHub Light','--dark','Nord')['light']=='GitHub Light'
        assert cli('theme-use','--name','Dark')['appearance']=='Dark'
        assert cli('read')==original
        revision=original['revision']
        assert call('replace',revision=revision,find='Word',text='One')['result']['isError']
        edit=result(call('replace',revision=revision,find='Hello',text='Good day'))
        assert 'Stale' in cli('append','--revision',revision,'--text','wrong',fail=True)
        assert cli('read')['text'].startswith('# Good day')
        new=cli('new')
        assert len(result(call('list'))['tabs'])==2
        assert call('append',revision=edit['revision'],text='wrong')['result']['isError']
        cli('append','--revision',new['revision'],'--text','# Draft 🩸')
        assert result(call('read'))['text']=='# Draft 🩸'
        result(call('activate',id=original['id']))
        read=cli('read')
        assert read['dirty'] and read['text'].startswith('# Good day')
        result(call('append',revision=read['revision'],text='\n## More\n'))
        assert cli('read')['text'].endswith('## More\n')
        assert 'not found' in cli('activate','123456',fail=True)
        assert cli('activate',str(new['id']))['dirty']
print('PASS — MCP discovery, read-only access, CLI, stale and ambiguous edits, tabs and unsaved changes')
