"""Exercise an isolated copy with an offscreen window and a disposable document."""
import os
import plistlib
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

def test_app(root, callbacks=True):
    if callbacks:
        subprocess.run(['make', '-s', '.build/fullbleed-test'], check=True)
    app=root/'FullBleed.app'
    # Never let Launch Services send real theme links or files to a disposable app.
    source=Path(os.getenv('APP','FullBleed.app'))
    shutil.copytree(source,app,symlinks=True,ignore=shutil.ignore_patterns('Info.plist'))
    info=plistlib.loads((source/'Contents/Info.plist').read_bytes())
    info['CFBundleIdentifier']='app.fullbleed.tests'
    for key in ('CFBundleURLTypes','CFBundleDocumentTypes','UTExportedTypeDeclarations','UTImportedTypeDeclarations'):
        info.pop(key,None)
    (app/'Contents/Info.plist').write_bytes(plistlib.dumps(info))
    if callbacks:
        shutil.copy('.build/fullbleed-test',app/'Contents/MacOS/FullBleed')
    subprocess.run(['codesign','--force','--sign','-',app], check=True)
    return app


def run():
    with tempfile.TemporaryDirectory(dir='.build') as tmp:
        root=Path(tmp).resolve()
        app=test_app(root)
        fixture=root/'Editor.md'
        shutil.copy('site/assets/app.png',root/'local.png')
        src=Path('tests/Editor.md').read_text()+'\n![local](local.png)\n\n<script>alert(1)</script>\n'
        if os.getenv("FULLBLEED_SITE"):
            fixture=root/'Field Notes.md'
            src=Path('tests/Field Notes.md').read_text()
            if os.getenv("FULLBLEED_THEME_FILE"):
                (root/'TestThemes').mkdir()
                shutil.copyfile(os.environ['FULLBLEED_THEME_FILE'],root/'TestThemes'/'Capture.json')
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
            src=src.replace('This **folded note**', f'<img src="{base}/image.png" alt="Server">\n\n<img src="{base}/missing.png" alt="Missing">\n\nThis **folded note**')
            src=src.replace('../site/assets/app.png', 'local.png')
        if os.getenv('FULLBLEED_RENDER_TEST'):
            fixture=root/'Figures.md'
            src=Path('examples/Figures.md').read_text()
        fixture.write_bytes(src.replace('\n','\r\n').encode())
        if os.getenv("FULLBLEED_SIDEBAR_TEST"):
            for name in ("Notes/Ideas.md", "Notes/Design.md", "Projects/Release.mkd", "Research/Sources.markdown", "Notes/Reference.txt"):
                file=root/'Writing'/name
                file.parent.mkdir(parents=True,exist_ok=True)
                file.write_text("# "+file.stem+"\n")
        log=root/'result'
        args=[app/'Contents/MacOS/FullBleed']
        env={**os.environ,'FULLBLEED_ACK':str(root),'FULLBLEED_TEST':'1','FULLBLEED_SMOKE':'1'}
        if os.getenv('FULLBLEED_START_TEST'):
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
                        if line.startswith('TEST CAPTURE ') and line not in done:
                            name=line.split()[2]
                            if name.startswith('site-') and os.getenv('FULLBLEED_MODES'):
                                if name[5:] not in os.environ['FULLBLEED_MODES'].split(','):
                                    (root/name).touch()
                                    done.add(line)
                                    continue
                            capture=picker if name=="native-picker" else settings if name.startswith('settings') or name in ['editor','panes','shortcuts','general'] else pane if name.endswith('Window') else window
                            time.sleep(.15)
                            shot=Path(os.getenv('FULLBLEED_CAPTURE_DIR','.build'))/(name+'.png')
                            subprocess.run(['screencapture','-x','-o','-l'+capture,shot],check=True)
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
                        if os.getenv('FULLBLEED_SETTINGS_TEST'):
                            print('PASS — Settings, split controls, shortcuts, theme editing and appearance')
                            return
                        if os.getenv('FULLBLEED_GALLERY_TEST'):
                            print('PASS — theme and family links, cancellation, collisions, System switching, mixed pairs and fallback')
                            return
                        if os.getenv('FULLBLEED_START_TEST'):
                            print('PASS — startup',os.environ['FULLBLEED_START_TEST'])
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
                            print('PASS — toolbar resize')
                            return
                        if os.getenv('FULLBLEED_CALLOUT_TEST'):
                            print('PASS — native callouts')
                            return
                        if os.getenv('FULLBLEED_QUICK_TEST'):
                            print('PASS — slash commands and split drag')
                            return
                        expected=src.replace('```blood','```ruby').replace('[ ] Check','[x] Check')
                        assert fixture.read_bytes()==expected.replace('\n','\r\n').encode(), 'save round trip'
                        print('PASS — Blood rendering, native Source and Visual edits, sizing, undo, shortcuts, diagrams, themes and CRLF save')
                        return
                    time.sleep(.05)
                raise RuntimeError(str(proc.poll())+log.read_text())
            finally:
                if proc.poll() is None: proc.terminate()
                proc.wait()
if __name__ == '__main__':
    run()
