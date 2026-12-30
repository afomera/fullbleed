"""Exercise an isolated copy with an offscreen window and a disposable document."""
import os
import json
import plistlib
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

def test_app(root):
    intel = os.getenv('FULLBLEED_INTEL_TEST') == '1'
    binary = '.build/fullbleed-test-intel' if intel else '.build/fullbleed-test'
    # smoke-intel builds its callback binary up front, in a separate tree.
    if not intel:
        subprocess.run(['make', '-s', binary], check=True)
    app=root/'FullBleed.app'
    # Never let Launch Services send real theme links or files to a disposable app.
    source=Path(os.getenv('APP','FullBleed.app'))
    shutil.copytree(source,app,symlinks=True,ignore=shutil.ignore_patterns('Info.plist'))
    info=plistlib.loads((source/'Contents/Info.plist').read_bytes())
    info['CFBundleIdentifier']='app.fullbleed.tests'
    # The smoke host needs windows. pkg/ui rejects LSBackgroundOnly bundles.
    # Keep it out of the Dock and let OffscreenApplication prevent activation.
    info['LSUIElement']=True
    for key in ('CFBundleURLTypes','CFBundleDocumentTypes','UTExportedTypeDeclarations','UTImportedTypeDeclarations'):
        info.pop(key,None)
    (app/'Contents/Info.plist').write_bytes(plistlib.dumps(info))
    shutil.copy(binary,app/'Contents/MacOS/FullBleed')
    if intel:
        assert subprocess.check_output(['lipo','-archs',app/'Contents/MacOS/FullBleed'],text=True).strip() == 'x86_64'
    subprocess.run(['codesign','--force','--sign','-',app], check=True)
    return app


def agent_frame(app,env,name,fixture,src):
    # Record the bundled client and MCP server against a disposable socket.
    program=app/'Contents/Resources/fullbleed'
    draft=json.loads(subprocess.check_output([program,'read'],env=env,timeout=8))
    additions=['- [ ] Publish the release notes\n','- [ ] Announce FullBleed\n']
    n=int(name[-1])
    assert draft['text'].replace('\r\n','\n')==src+''.join(additions[:n]),draft
    assert fixture.read_text()==src
    if n==len(additions): return
    if n==0:
        subprocess.run([program,'append','--revision',draft['revision'],'--text',additions[n]],
                       check=True,env=env,capture_output=True,timeout=8)
        return
    requests=[
        dict(jsonrpc='2.0',id=1,method='initialize',params=dict(protocolVersion='2025-06-18',capabilities={},clientInfo=dict(name='film',version='1'))),
        dict(jsonrpc='2.0',method='notifications/initialized'),
        dict(jsonrpc='2.0',id=2,method='tools/call',params=dict(name='fullbleed_append',arguments=dict(revision=draft['revision'],text=additions[n])))]
    data=''.join(json.dumps(req)+'\n' for req in requests)
    response=subprocess.check_output([program,'mcp','--edit'],env=env,input=data,text=True,timeout=8)
    assert not json.loads(response.splitlines()[-1])['result'].get('isError'),response


def run():
    with tempfile.TemporaryDirectory(dir='.build') as tmp:
        root=Path(tmp).resolve()
        app=test_app(root)
        fixture=root/'Editor.md'
        shutil.copy('site/assets/app.png',root/'local.png')
        src=Path('tests/Editor.md').read_text()+'\n![local](local.png)\n\n<script>alert(1)</script>\n'
        if os.getenv("FULLBLEED_LINK_TEST"):
            (root/'Notes').mkdir()
            (root/'Plans').mkdir()
            fixture=root/'Notes/Index.md'
            target=root/'Plans/Week #1.md'
            target.write_text('# Week\n\n'+'Paragraph\n\n'*80+'## Next steps\n\nBody\n')
            (root/'Folder.md').mkdir()
            (root/'Other.txt').write_text('Not Markdown')
            src=('[Read plan](<../Plans/Week %231.md#next-steps> "Weekly plan")\n\n'
                 f'[Return to plan]({target.as_uri()}#draft)\n\n'
                 '[Missing](../Missing.md) [Folder](../Folder.md) [Other](../Other.txt)\n')
        if os.getenv("FULLBLEED_SITE"):
            fixture=root/'Field Notes.md'
            src=Path('tests/Field Notes.md').read_text()
            if os.getenv("FULLBLEED_THEME_FILE"):
                (root/'TestThemes').mkdir()
                shutil.copyfile(os.environ['FULLBLEED_THEME_FILE'],root/'TestThemes'/'Capture.json')
        if os.getenv("FULLBLEED_FILM"):
            shutil.copyfile('tests/Field Notes.md',root/'Field notes.md')
            fixture=root/'Launch notes.md'
            src='# Launch notes\n\nThe **first release** of FullBleed is almost here.\n\n- [x] Design the icon\n- [ ] Review the draft\n- [ ] Publish the release\n\n## Rollout\n\n'
        if os.getenv("FULLBLEED_FILM_AGENTS"):
            src='# Launch notes\n\n## Release checklist\n\n- [x] Review the draft\n- [x] Test the build\n'
        if os.getenv("FULLBLEED_READING_TEST"):
            fixture=root/'Reading.md'
            src=Path('examples/Reading.md').read_text()+'\n![local](local.png)\n'
        if os.getenv("FULLBLEED_SYNTAX_TEST"):
            fixture=root/'Highlighting.md'
            src=Path("examples/Highlighting.md").read_text()
        if os.getenv("FULLBLEED_IMAGE_TEST"):
            fixture=root/'Formatting.md'
            base=os.environ['FULLBLEED_IMAGE_TEST']
            src=Path('examples/Formatting.md').read_text().replace('../site/assets/split.webp','<Local (split view).webp>')
            shutil.copy('site/assets/split.webp',root/'Local (split view).webp')
            images = [("image", "Server"), ("missing", "Missing"), ("large", "Oversized")]
            tags = ''.join(f'<img src="{base}/{name}.png" alt="{alt}">\n\n' for name, alt in images)
            src=src.replace('This **folded note**', tags + 'This **folded note**')
            shutil.copy('site/assets/app.png',root/'📷 screenshot.PNG')
            src=src.replace('../site/assets/app.png', '%F0%9F%93%B7%20screenshot.PNG')
        if os.getenv('FULLBLEED_RENDER_TEST'):
            fixture=root/'Figures.md'
            src=Path('examples/Figures.md').read_text()
        if os.getenv("FULLBLEED_GIF_TEST"):
            for name,height,first,last in [('first',1360,'red','blue'),('last',1520,'lime','yellow')]:
                subprocess.run(['magick','-delay','20','-size',f'2400x{height}',f'xc:{first}',f'xc:{last}',
                                '-loop','0',root/f'{name}.gif'],check=True)
            src=''
            for i in range(33):
                shutil.copy(root/('first.gif' if i<30 else 'last.gif'),root/f'{i}.gif')
                src+=f'![{i}]({i}.gif)\n\n'
        fixture.write_bytes(src.replace('\n','\r\n').encode())
        fixture.chmod(0o640)
        if os.getenv("FULLBLEED_SIDEBAR_TEST"):
            for name in ("Notes/Ideas.md", "Notes/Design.md", "Projects/Release.mkd", "Research/Sources.markdown", "Notes/Reference.txt"):
                file=root/'Writing'/name
                file.parent.mkdir(parents=True,exist_ok=True)
                file.write_text("# "+file.stem+"\n")
        log=root/'result'
        args=[app/'Contents/MacOS/FullBleed']
        env={**os.environ,'FULLBLEED_ACK':str(root),'FULLBLEED_TEST':'1','FULLBLEED_SMOKE':'1'}
        # WindowServer cannot reliably capture a window outside all displays.
        # Only explicit visual QA, website and film jobs need those pixels.
        if os.getenv('FULLBLEED_SITE') or os.getenv('FULLBLEED_FILM'):
            env['FULLBLEED_VISUAL_QA']='1'
        capture_windows=env.get('FULLBLEED_VISUAL_QA')=='1'
        if not capture_windows:
            env.pop('FULLBLEED_VISUAL_QA',None)
        if os.getenv("FULLBLEED_FILM_AGENTS"):
            env.update(FULLBLEED_TEST_ACCESS='2',FULLBLEED_SOCKET=str(root/'test.sock'))
        if os.getenv('FULLBLEED_DROP_TEST'):
            (root/'Folder.md').mkdir()
            for name,title in [('One.MD','One'),('Two 🩸.markdown','Two'),('Three.mkd','Three')]:
                (root/name).write_text(f'# {title}\n')
        elif os.getenv('FULLBLEED_START_TEST'):
            paths=[]
            for name in ('Writing/Field Notes.md','Projects/FullBleed Playground.md','Journal/December.md','Projects/Release checklist.md','Writing/Outline.md'):
                path=root/name
                path.parent.mkdir(exist_ok=True)
                path.write_text(src)
                paths.append(str(path))
            env['FULLBLEED_RECENTS']='\n'.join(paths)
        else:
            args.append(fixture)
        with log.open('w') as out:
            proc=subprocess.Popen(args,env=env,stderr=out)
            try:
                start=time.monotonic()
                done=set()
                while proc.poll() is None and time.monotonic()-start<95:
                    text=log.read_text()
                    if 'TEST FAIL' in text: break
                    for line in text.splitlines():
                        if line.startswith('WINDOW '): window=line.split()[1]
                        if line.startswith('SETTINGS '): settings=line.split()[1]
                        if line.startswith('PICKER '): picker=line.split()[1]
                        if line.startswith('PANE '): pane=line.split()[1]
                        if capture_windows and line.startswith('TEST CAPTURE ') and line not in done:
                            name=line.split()[2]
                            if name.startswith('site-') and os.getenv('FULLBLEED_MODES'):
                                if name[5:] not in os.environ['FULLBLEED_MODES'].split(','):
                                    (root/name).touch()
                                    done.add(line)
                                    continue
                            capture=picker if name in ("native-picker","color-picker","25-picker","26-filter") else settings if name.startswith('settings') or name in ['editor','panes','shortcuts','general','27-themes','28-palette'] else pane if name.endswith('Window') else window
                            time.sleep(.15)
                            shot=Path(os.getenv('FULLBLEED_CAPTURE_DIR','.build'))/(name+'.png')
                            subprocess.run(['screencapture','-x','-o','-l'+capture,shot],check=True)
                            if os.getenv('FULLBLEED_FILM_AGENTS'):
                                agent_frame(app,env,name,fixture,src)
                            if os.getenv('FULLBLEED_FILM'):
                                (root/name).touch()
                                done.add(line)
                                continue
                            subprocess.run(['magick',shot,'-resize','1260x>',shot.with_stem(name+'-small')],check=True)
                            if name.startswith('site-'):(root/name).touch()
                            if name=="native-search":
                                contrast=subprocess.check_output(["magick",shot,"-gravity","southwest","-crop","40%x75%+0+0","+repage",
                                    "-colorspace","gray","-format","%[fx:maxima-minima]","info:"])
                                assert float(contrast)>.3, "Find bar obscured editor"
                            if name.startswith("toolbar-"):
                                # After a resize with no other state changes, Export
                                # should still be visible at the far right of the bar.
                                width="2560" if name=="toolbar-wide" else "840"
                                contrast=subprocess.check_output(["magick",shot,"-resize",width+"x",
                                    "-gravity","northeast","-crop","42x34+15+10","+repage",
                                    "-colorspace","gray","-format","%[fx:maxima-minima]","info:"])
                                assert float(contrast)>.3, f"missing toolbar actions in {name}"
                            done.add(line)
                    if 'TEST PASS' in text:
                        if os.getenv('FULLBLEED_GIF_TEST'):
                            from memory import sample
                            footprint,rss,peak=sample(proc.pid)
                            print(f'GIFs after scrolling, RSS {rss/2**20:.1f} MiB, footprint {footprint/2**20:.1f} MiB, peak footprint {peak/2**20:.1f} MiB')
                            print('PASS — GIF playback in Preview, scroll to last of 33 GIFs, and Visual')
                            return
                        if os.getenv('FULLBLEED_PASTE_TEST'):
                            images=[p.read_bytes() for p in root.glob('pasted-*.png')]
                            assert len(images)==2 and (root/'local.png').read_bytes() in images
                            assert all(data.startswith(b'\x89PNG\r\n\x1a\n') for data in images)
                            print('PASS — Mac clipboard, rich HTML, literal text, tables, images and undo')
                            return
                        if os.getenv('FULLBLEED_DROP_TEST'):
                            assert (root/'Three.mkd').read_text()=='# Three\n'
                            print('PASS — file drops, tabs and unsaved edits')
                            return
                        if os.getenv('FULLBLEED_FILM'):
                            assert len(done)==(3 if os.getenv("FULLBLEED_FILM_AGENTS") else 6 if os.getenv("FULLBLEED_FILM_ACTIONS") else 30)
                            print('PASS — native launch film frames')
                            return
                        if os.getenv('FULLBLEED_UPDATE_TEST'):
                            print('PASS — update menu and channel preferences')
                            return
                        if os.getenv('FULLBLEED_SETTINGS_TEST'):
                            print('PASS — Settings, split controls, shortcuts, theme editing and appearance')
                            return
                        if os.getenv('FULLBLEED_GALLERY_TEST'):
                            print('PASS — theme and family links, cancellation, collisions, System switching, mixed pairs and fallback')
                            return
                        if os.getenv('FULLBLEED_START_TEST'):
                            print('PASS — startup',os.environ['FULLBLEED_START_TEST'])
                            return
                        if os.getenv('FULLBLEED_PROPERTIES_TEST'):
                            print('PASS — nested properties, disclosure, slash aliases, Visual editing and undo')
                            return
                        if os.getenv('FULLBLEED_LINK_TEST'):
                            assert fixture.read_text()==src and not (root/'Missing.md').exists()
                            assert 'Draft' not in target.read_text()
                            print('PASS — local Markdown links, heading jumps and unsaved tabs')
                            return
                        if os.getenv('FULLBLEED_RTL_TEST'):
                            print('PASS — mixed-direction paragraphs, Visual edit and undo')
                            return
                        if os.getenv('FULLBLEED_TABLE_TEST'):
                            print('PASS — native table breaks, manual and automatic formatting, selections and undo')
                            return
                        if os.getenv('FULLBLEED_RENDER_TEST'):
                            print('PASS — 23 diagram families and display equations in TextKit')
                            return
                        if os.getenv('FULLBLEED_IMAGE_TEST'):
                            print('PASS — HTML marks, span color, ragged table, disclosures and local and remote images')
                            return
                        if os.getenv('FULLBLEED_SYNTAX_TEST'):
                            print('PASS — comment styling, embedded HTML, syntax catalog and Settings gear')
                            return
                        if os.getenv('FULLBLEED_SITE'):
                            print('PASS — product screenshots')
                            return
                        if os.getenv('FULLBLEED_READING_TEST'):
                            print('PASS — diff, highlights, footnotes, math, image, search, links and Preview navigation')
                            return
                        if os.getenv('FULLBLEED_SIDEBAR_TEST'):
                            print('PASS — folder tree, outline and sizing')
                            return
                        if os.getenv('FULLBLEED_RESIZE_TEST'):
                            print('PASS — constrained launch, editor and preview pop-outs, live resize and docking')
                            return
                        if os.getenv('FULLBLEED_CALLOUT_TEST'):
                            print('PASS — native callouts')
                            return
                        if os.getenv('FULLBLEED_QUICK_TEST'):
                            print('PASS — slash commands and split drag')
                            return
                        expected=src.replace('```blood','```ruby').replace('[ ] Check','[x] Check')
                        assert fixture.read_bytes()==expected.replace('\n','\r\n').encode(), 'save round trip'
                        assert fixture.stat().st_mode & 0o777 == 0o640, 'save must preserve existing permissions'
                        print('PASS — Blood rendering, native Source and Visual edits, sizing, undo, shortcuts, diagrams, themes and CRLF save')
                        return
                    time.sleep(.05)
                raise RuntimeError(str(proc.poll())+log.read_text())
            finally:
                if proc.poll() is None: proc.terminate()
                proc.wait()
if __name__ == '__main__':
    run()
