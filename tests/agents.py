"""End-to-end CLI and MCP checks with disposable drafts and an offscreen editor."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
from contextlib import contextmanager


@contextmanager
def editor(access):
    with tempfile.TemporaryDirectory(dir='.build') as tmp:
        root=Path(tmp).resolve()
        app=root/'FullBleed.app'
        shutil.copytree(os.getenv('APP','FullBleed.app'),app)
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
        proc=subprocess.Popen([app/'Contents/MacOS/FullBleed',fixture],env=env)
        try:
            for _ in range(50):
                assert proc.poll() is None
                time.sleep(.15)
                try:
                    if cli('read')['text']==fixture.read_text(): break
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
        rpc('notifications/initialized',notify=True)
        tools=rpc('tools/list')['result']['tools']
        assert len(tools)==(6 if edit else 2)
        assert rpc('ping')['result']=={}
        yield lambda op,**args:rpc('tools/call',{'name':'fullbleed_'+op,'arguments':args})
    finally:
        p.stdin.close()
        assert p.wait(timeout=5)==0


def result(response):
    assert not response.get('result',{}).get('isError'),response
    return json.loads(response['result']['content'][0]['text'])


with editor(1) as (cli,env,program):
    assert 'Read only' in cli('new',fail=True)
    with mcp(env,program,True) as call:
        assert call('new')['result']['isError']
        assert len(result(call('list'))['tabs'])==1

with editor(2) as (cli,env,program):
    original=cli('read')
    with mcp(env,program,False) as call:
        assert 'error' in call('new')
        assert result(call('read'))==original
    with mcp(env,program,True) as call:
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
