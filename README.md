# FullBleed

A Markdown editor and viewer for macOS and Linux. On Mac, open **FullBleed.app** or use `make run`. The start screen lets you create a document, open a file or folder, or pick a recent document. Check **Don’t show again** to start with a blank draft on future launches. Opening a file from Finder skips this screen.

The [Linux version](linux/README.md) shares the Mac app’s Markdown, Mermaid, math, syntax highlighting and CLI/MCP engines. It includes Source and Visual editing, collapsible properties, tables, images, detachable panes, tabs, folder browsing, slash commands, regex find and replace, theme pairing, a separate Settings window, native printing and HTML/PDF export. The Linux guide covers Wayland input and AT-SPI support. The guide below uses macOS shortcuts.

## Working with documents

Drag Markdown files from Finder onto the start screen, editor or preview. A single file follows your tab preference. Drop several Markdown files together to open them in separate tabs.

Click a link such as `[Next steps](../plans/notes.md#next-steps)` in Preview or Visual to open the linked Markdown file in a tab. Relative paths start in the saved document’s folder. FullBleed reuses an open tab, keeps its unsaved edits and jumps to the matching heading. Local links open regular UTF-8 Markdown files up to 4 MiB. Other file types and symbolic links are ignored.

In Finder, choose **Open With → FullBleed** for `.md`, `.markdown`, `.mdown` and `.mkd` files. To request FullBleed as your default for the Markdown type used by `.md` and `.markdown`, choose **Settings → General → Make Default**. macOS may ask for confirmation.

| Default keys | Action |
| --- | --- |
| ⌘, | Settings |
| ⌘N / ⌘O | New / Open |
| ⌘S / ⇧⌘S | Save / Save As |
| ⌘T / ⌘W / ⇧⌘T | New tab / Close / Reopen closed tab |
| ⇧⌘[ / ⇧⌘] | Previous / Next tab |
| ⌘1 / ⌘2 / ⌘3 | Source / Split / Preview |
| ⌘4 | Visual editing |
| ⇧⌘R / ⇧⌘P | Swap panes / Pop out preview |
| ⇧⌘B / ⇧⌘F | Sidebar / Formatting toolbar |
| ⌘/ | Show word count, reading time and cursor position |
| ⌘F | Find and replace |
| ⌘B / ⌘I / ⇧⌘X | Bold / Italic / Strikethrough |
| ⌘K / ⌘E | Link / Inline code |
| ⇧⌘L | Insert a code block or change the current one |
| ⇧⌘A | Insert a Note callout |
| ⇧⌘E / ⌘P | Export HTML / Print or save PDF |

Choose **Edit**, **Split** or **Preview** in the bottom bar. In Edit, use the adjacent control to flip between Source and Visual. Open Settings at the bottom of the left sidebar or press **⌘,**. FullBleed remembers the view and editor you choose across launches. Change them under **Settings → Editor**. New blank drafts open in Source or Visual and keep the saved view for files. Source and Visual edit the same Markdown. Use **Aa** to show formatting controls. Visual hides syntax and lets you type into the rendered document. Switch to Source to edit markup directly. In Visual, type three backticks at the beginning of a line to create a paired code fence. Type a language tag such as `php` if desired, then press Return to enter the first code line. Use the rounded task checkboxes, click a code block’s language to filter by name or alias, or click the return arrow to leave a code block. The Blood highlighter includes over 200 languages, including Git diffs. Use ⌘F for find and replace with case-sensitive and regular expression options.

In Source, Split and Visual, press **Return** to continue a list at the same indentation. Bullets keep their marker, numbered items count up and new tasks start unchecked. Press **Return** on an empty item to leave the list. Inside fenced code blocks, Return inserts a plain newline.

Type a slash at the beginning of a line to open a searchable insertion menu. Slash commands are on by default and can be disabled under **Settings → Editor**. For example, type `/table` and press Return to choose dimensions in the menu. Click a cell or use arrows and Return. The size excludes the header. Escape backs out. Try `/note`, `/mermaid`, `/code` or `/task` too.

Start a document with YAML between `---` lines to show a collapsible **Properties** section in Preview and Visual. Type `/properties` or `/frontmatter` in Source or Visual, or choose **Format → Document Properties**, to create a block or jump to an existing one. In Visual, click **Edit YAML** to change the metadata inline, then **Done** to see the nested properties again. Source keeps your YAML, including comments and quotes.

In a table cell, press **⌥Return** to insert `<br>` and keep writing in the same cell. **Format → Format Table** lines up the pipes in the current table, including when you’re editing in Visual. Turn on **Settings → Editor → Automatically align Markdown tables** to do this when you leave a table you’ve edited. It’s off by default.

GitHub-style Markdown includes task lists, tables with column alignment, strikethrough, links, emoji and Note, Tip, Important, Warning and Caution callouts. Choose Format → Callout to wrap selected text. Click a Mermaid figure to zoom, or use Edit to change its source. Math uses dollar delimiters. Use `==highlight==` or `<mark>` to highlight text. The theme supplies the highlight color, even with a data-color attribute. Preview hides HTML comments and recognizes selected HTML such as colored spans, nested details and summary sections, and img tags.

The native parser covers a subset of GFM. FullBleed implements its own diagram and equation layout. Complex Mermaid directives, custom TeX macros and arbitrary HTML/CSS have limited support. Try the [playground](examples/Playground.md), [formatting](examples/Formatting.md), [figures](examples/Figures.md), [highlighting](examples/Highlighting.md) and [reading](examples/Reading.md) examples.

Add folders to Locations in the left sidebar. Customize a folder’s icon and color or right-click to remove a location from the sidebar while keeping the files. The outline on the right jumps to headings. Drag the inner edges to resize either sidebar.

Open and save UTF-8 files. Save checks for changes on disk and uses atomic writes. The preview works offline. Use absolute image paths or paths relative to the saved document. Remote images load automatically. Turn off **Settings → General → Load remote images automatically** to load each image only when you click its placeholder. Click a loaded image to zoom. Animated GIFs play in Preview and Visual. FullBleed reads the dimensions of local GIFs first and starts playback as they come into view.

### Pasting text and images

In Source or Visual, **⌘V** converts copied HTML into editable Markdown, including headings, emphasis, links, lists, quotes, code, and simple tables. HTML images contribute their alt text only. Use **⇧⌘V** to paste plain text. FullBleed automatically uses plain text in fenced code and YAML frontmatter.

Paste a screenshot or copied image with **⌘V**. FullBleed saves it next to the Markdown file and inserts a relative link. Untitled drafts use a file link in `~/Pictures/FullBleed` so the image still works when you save the document elsewhere. Undo removes the link and keeps the file for redo. To copy an image as PNG, click to enlarge it and press **⌘C**.

The clipboard accepts up to 1 MiB of UTF-8 HTML and 24 MiB per image, up to 32 megapixels. On macOS, TIFF screenshots are converted to PNG.

## Settings

Press ⌘, to open Settings. Choose a category in the sidebar or use the toolbar arrows to go back and forward. In Shortcuts, press ⌘F to filter commands. The selected page scrolls independently when the window is short.

Click any swatch in **Appearance → Theme builder** to drag the hue and color markers or type a six-digit hex value. The preview and contrast report update live. Press Escape to restore the original color.

Browse [Themes](https://fullbleed.app/themes/) or use **Settings → Appearance → Browse Themes**. Choose **Open in FullBleed** and confirm **Use Theme**. Choose **Install family** for two variants and confirm **Use Family**. Links use built-in IDs such as `fullbleed://theme/tokyo-night` or `fullbleed://family/github`. The app resolves it offline and keeps local edits if a theme name is already taken. To install manually, download the JSON file, move it into the themes folder, and click Reload.

The gallery and release share [palettes](site/themes/palettes.json), [family mappings](site/themes/families.json) and [contrast checks](site/themes/contrast.json). After editing the catalog, run `make test` to check palette fields and text contrast, then `make build` to package it with the app.

- **General** lets you turn **Show start screen on launch** back on, set the default application, control remote images and manage local agent access. The CLI path and MCP configuration can be copied here.
- **Appearance** lets you select a fixed theme or follow macOS with **System**. Choose light and dark themes independently from the bundled gallery and installed palettes. FullBleed remembers both when you switch to a fixed theme. A missing variant falls back to the built-in color scheme for that side.
- **Theme builder** starts from any installed or bundled base. Pick a color or enter its six-digit hex value to update the sample. Reset restores the base colors. Name your copy and select **Save Theme**. Check **Use for light mode** or **Use for dark mode** to replace just that side of your System pair. The base determines the variant. Custom JSON files live in `~/Library/Application Support/FullBleed/Themes`.
- **Check Contrast** measures solid palette combinations. [WCAG 2.2](https://www.w3.org/TR/WCAG22/#contrast-minimum) thresholds are 4.5 to 1 for normal text at AA, 7 to 1 at AAA, and 3 to 1 for meaningful icons at AA. Grades use the unrounded ratio. Blended colors, images, text sizing and other accessibility criteria require separate review.
- **Editor** controls text size, wrapping, independent source and code-block line numbers, slash commands, current line highlighting, startup view and opening documents in tabs. With tabs off, New and Open replace the active document. Explicit New Tab still opens a tab. Drag a tab to reorder it or middle-click to close it. The last 20 closed tabs are held in memory until quit. Save important drafts to disk.
- **Panes** controls orientation, order and scroll sync. Drag the dotted grip to an edge to put Preview there or outside the window to pop it out. Click the grip for more options. Drag the divider line to resize and double-click it to balance. Pop either side into a resizable window. Close the extra window to dock it again. The orientation, order and split ratio persist. Pop-outs are session-only.
- **Updates** checks GitHub Releases daily. Choose Stable or Beta. Both channels accept newer stable versions. Stable can show an optional beta invitation and never installs a beta without a channel change. Click the small update indicator to see release notes, snooze for a day or skip. You can turn off daily checks and use **FullBleed → Check for Updates…** on Mac or the **⋯** command menu on Linux. Automatic installation is opt-in for writable Mac apps and per-user Linux installations. It waits for a normal quit. Other installations offer a matching download.
- **Shortcuts** lets you search FullBleed commands and click a binding to record a new one. Use ⌘ or ⌃ with a key, optionally adding ⇧ or ⌥, or use F1–F19. Press Delete to clear or Escape to cancel. Changes save immediately. Use the reset arrow for one command or Restore Defaults for all commands. If a combination is in use, clear or change its existing assignment first. Standard macOS commands like Copy and Quit stay reserved.

## Working with agents

The Blood CLI and MCP server share FullBleed’s executable. The lowercase `fullbleed` symlink starts the command-line entry point. Run `bin/fullbleed` after building this checkout or copy the bundled command path from Settings. The examples below assume the command is on your PATH.

**Settings → General → CLI and MCP access** starts at **Off**. **Read Only** lets local programs running under your macOS account list open tabs and read the active document, including unsaved text and the current selection. **Read & Edit** also lets them create or switch tabs, replace a unique passage, append Markdown, save new themes, and change the active theme or System pair. This permission applies to all processes running as you. Turn it off when finished. The app uses a local Unix socket and checks the connecting user.

```sh
fullbleed open README.md
fullbleed list
fullbleed read
fullbleed new
```

`open` is a CLI-only Finder action that works even when agent access is off. The other commands require a running app. Use `fullbleed activate 2` with an ID from `list`. IDs stay with tabs as they move. These examples use the revision returned by the latest read.

```sh
revision=$(fullbleed read | python3 -c 'import json,sys; print(json.load(sys.stdin)["revision"])')
printf '\n## Notes\n' | fullbleed append --revision "$revision" --stdin
revision=$(fullbleed read | python3 -c 'import json,sys; print(json.load(sys.stdin)["revision"])')
fullbleed replace --revision "$revision" --find '## Notes' --text '## Meeting notes'
```

Each edit is one undo step. Edits stay in the draft until you save. Typing, undo, or switching tabs invalidates outstanding revisions. Read again and review any changes before retrying. Requests are limited to 4 MiB. Selection offsets use UTF-16 code units.

### Themes from the terminal

```sh
fullbleed themes
fullbleed theme-preview --base 'GitHub Light'
fullbleed theme-create --name Meadow --base 'GitHub Light' --colors '{"accent":"#117744"}'
fullbleed theme-pair --light Meadow --dark Dracula
fullbleed theme-use --name Nord
fullbleed theme-use --name System
```

Use `theme-preview` with the same optional `--colors` object to inspect the full palette and contrast report before saving. Run `fullbleed theme-preview --help` for the color keys. Creating a theme writes a new file and leaves the active theme alone. Applying or pairing themes persists your selection and installs any missing gallery palettes.

### MCP

Choose **Copy Config** next to **MCP server** for clients that accept an `mcpServers` JSON object. The copied configuration includes `--edit` only when Read & Edit is selected. For Codex, register the server with the following command.

```sh
codex mcp add fullbleed -- "$(command -v fullbleed)" mcp
```

The stdio server exposes `fullbleed_list`, `fullbleed_read`, `fullbleed_themes` and `fullbleed_theme_preview` by default. Add `--edit` after `mcp` for `fullbleed_new`, `fullbleed_activate`, `fullbleed_replace`, `fullbleed_append`, `fullbleed_theme_create`, `fullbleed_theme_use` and `fullbleed_theme_pair`. The app also checks the access setting on every request. Theme writes persist. The server cannot save or close documents or run shell commands.

## Build and test

Use Apple silicon macOS with Blood 0.0.27, Xcode 26 or newer with `actool`, Rust and Cargo for build tools, Python 3.9+, and ImageMagick 7 (`brew install imagemagick`). Run `make` to build the size-optimized release (`blood build --release --opt z --lto full`), compress the supplied artwork into a native macOS icon catalog, package and ad hoc sign the app. On a fresh build or after grammar inputs change, Cargo runs [the grammar exporter](extras/examples/grammars.rs) with locked dependencies. The app interprets the compressed grammar tables in Blood. The icon map is prebuilt from Material Icon Theme 5.41.0. To regenerate it, pass an extracted package directory to `python3 icons/languages.py`. Its license is in [icons](icons/LICENSE-Material.txt).

The Mac targets stage the locked Blood packages in a separate workspace per build under `.build`. [The frame hook](mac/frame.patch) applies only to that copy of `pkg/ui`. It lets [FullBleed](blood/chrome.blood) draw the start screen and simple window controls with Core Graphics. In the editor, the toolbar, footer and divider use small layers around TextKit. The first unsupported frame switches the main window to Metal for the rest of the session. Detached panes skip drawing behind TextKit. Popovers in those panes and separate Settings windows still use the standard renderer. Building directly inside `blood/` skips the hook.

- `make test` runs Blood checks, unit tests and lint. The compiler also emits advisory lint messages.
- After `make`, run `python3 tests/boot.py` to time the signed release in a graphical macOS session. It measures process launch through first frame submission, window display and keyboard focus for the start screen, a blank draft and the Playground. It runs offscreen and excludes Finder and display refresh time.
- After `make build-dist`, run `APP=.build/distribution/FullBleed.app python3 tests/memory.py` to measure the macOS physical footprint, resident size and peak footprint in decimal MB. Each case uses three fresh offscreen processes. The test samples memory 2–3 seconds after the window opens and includes a longer document made from twelve copies of the Playground. Add `--edits` to measure Split before, during and after 30 unsaved CLI edits in a disposable Playground copy. The peak column includes launch and all activity up to the last sample in each phase.
- `APP=.build/distribution/FullBleed.app python3 tests/memory.py --typing` uses a disposable UI test executable to insert 60 characters into the visible source in Split at 100 ms intervals. It samples after each insertion, checks that the preview changed, and reports the median across three fresh processes. The highest sample during typing is separate from the kernel's lifetime peak, which includes launch.
- `make smoke` and `make smoke-intel` run disposable signed test hosts with temporary documents and themes, including CLI and MCP checks. They require a graphical macOS session. Ordinary runs park windows outside the display area, ignore mouse input and skip screen capture.
- For screenshot and pixel checks, use `FULLBLEED_VISUAL_QA=1 make smoke` in a dedicated Mac session. This mode, website screenshots and film capture can show windows. They capture only the test windows by ID.
- `APP=.build/distribution/FullBleed.app python3 tests/memory.py --paragraphs` opens the 18,000-paragraph Linux test document in Source, Split, Preview and Visual on macOS. Add `--typing` to run the native typing test on this document instead. Compare resident size (RSS) with Linux RSS. macOS physical footprint includes graphics memory and is reported separately.
- `python3 tests/scroll.py` steps through one and twelve copies of the playground in a separate offscreen app. It checks scroll offsets and reports full viewport redraw times with synchronized scrolling off and on. It also checks jumps, tab restoration and Visual editing in the 18,000-paragraph document.
- `make finder-test` registers the local app with Launch Services and opens four temporary Markdown files in a separate test instance. It leaves default app preferences alone.

### Intel Mac build

Cross-compile on the same Apple silicon build host with Blood 0.0.27. The Intel app targets macOS 15 or later and uses the same resources as the Apple silicon app.

- `make build-intel` creates `.build/intel/FullBleed.app` with diagnostics.
- `make build-dist-intel` creates `.build/distribution-intel/FullBleed.app` with the distribution size optimizations. Both local apps are ad hoc signed.
- `make smoke-intel` runs the editor, CLI and MCP tests under Rosetta. It checks the architecture of each disposable executable so an Apple silicon test binary can’t mask an Intel regression.

For a hardware check, run the Intel app on an Intel Mac with macOS 15 or later. Check Metal rendering, open and save a file, verify table alignment, and test CLI access. See the [release instructions](release/README.md) for both installers.

### Native app architecture

[Blood](blood) owns document and tab state, the main UI, the [Markdown display list](blood/markdown.blood), [emoji](blood/emoji.blood), [math](blood/math.blood) and [diagrams](blood/diagrams.blood). Blood UI lays out the window and builds the [menu tree and default shortcuts](blood/menus.blood). The [slash menu](blood/commands.blood) uses `ui.kit.MenuState` for keyboard navigation.

[Desktop startup](blood/desktop.blood) reads preferences and launch arguments. The [application lifecycle](blood/lifecycle.blood) handles Finder requests and polls native events. Blood calls AppKit through typed selectors in [Cocoa](blood/cocoa.blood) and the feature modules. Treat handles as borrowed for one synchronous call. Use optional results for selectors that can return nil, and pass native geometry by value with `move`. The [host](blood/host.m) retains native objects and forwards delegate callbacks to Blood.

The [editor session](blood/editor_session.blood) routes commands and keeps the selection and both scroll positions with each tab. Blood plans [Visual edits and code fence transitions](blood/editing.blood) and [Markdown presentation](blood/presentation.blood), including disclosures, footnotes, table alignment and source colors. [Text positions](blood/positions.blood) use UTF-16 offsets for line numbers, undo ranges and selection mapping between Source and Visual. Blood [builds attributed runs](blood/textkit.blood), [draws gutters and cards](blood/canvas.blood) and [coordinates edits and undo](blood/editor_bridge.blood). TextKit lays out the text and reports the actual display ranges. AppKit supplies input, focus, accessibility and the undo manager.

Blood [configures the text views](blood/editor_views.blood) and keeps the active document’s typed `Page` in [application state](blood/model.blood). Edits rebuild the page. A resize or image load requests a new layout of the same page after queued events drain. The [render loop](blood/main.blood) passes the page and theme directly to TextKit integration code in Blood. That code checks the tab ID, UTF-16 length and marked text before updating either view. The [TextKit adapter](blood/textkit.m) supplies attribute keys, a drawing block for keycaps and storage for the source-to-preview mapping.

[Image handling](blood/images.blood) resolves document-relative paths, checks formats and transfer limits, manages cache entries and retries, and sizes the zoom view. Blood reads bounded local files and uses ImageIO for thumbnails. The [macOS adapter](blood/images.m) forwards URLSession callbacks to Blood and delivers results on the main queue. Only that queue accesses the artwork cache in the shared session. Run `python3 tests/images.py` after building to exercise automatic loading and click-to-load against a local HTTP server.

Blood’s `pkg/ui` renders the [Find bar](blood/findbar.blood), [language picker](blood/picker.blood), [slash commands, table grid and folder controls](blood/popovers.blood), and [Settings](blood/settingsview.blood). [Split and sidebar handles](blood/handles.blood) use the same [pane geometry](blood/panes.blood) as the native text views. Blood reattaches the live text views when a pane moves or docks, synchronizes scrolling and anchors the language picker to a text position or code block. The [native pane adapter](blood/panes.m) retains the detached window and stores the geometry needed by synchronous AppKit callbacks.

Blood defines the [pane, folder and theme menus](blood/menus.blood) and [shortcut recording rules](blood/shortcuts.blood). AppKit presents system menus, captures key equivalents and stores preferences. Blood also handles [document reads and save conflicts](blood/documents.blood), [folder expansion](blood/locations.blood), [theme discovery and rollback](blood/theme_storage.blood) and [block layout plans](blood/blocks.blood). The macOS adapter supplies file dialogs, Finder metadata and sorting, atomic document writes, image decoding, printing and PDF export.

[Find](blood/find.blood) handles literal matches, navigation and replacement in Blood. Foundation handles regular expressions, case-insensitive matching on non-ASCII text and searches over 4 million UTF-8 bytes. The [agent server](blood/agent.blood) checks command permissions and plans edits in Blood. The [Blood transport](blood/transport.blood) owns the nonblocking local socket, verifies peer identity and enforces timeouts. Changing access invalidates pending requests. Agent edits use the same [live text views](blood/editor_views.blood) and revision checks as the editor.

The [Blood grammar converter](syntax/convert/main.blood) translates the linked grammar patterns and verifies every expression against Blood’s `pkg/regex` at build time. The [Blood grammar interpreter](blood/grammar.blood) handles contexts, captured delimiters, balanced JavaScript lookaheads and bounded regex matching. The [C bridge](syntax/tables.c) decompresses the shared table with Apple’s Compression library and passes bytes across the native boundary. Only the comparison tests build a separate syntax library. Cargo supplies license notices and a reference highlighter for tests. The app runs without Rust, a web view or JavaScript. Third-party notices are in `Contents/Resources/Licenses.zip`.

The bundle ID is `app.fullbleed`. The first launch imports previous FullBleed preferences, including agent access, while retaining settings already saved under the new ID.

## Landing page

See the [launch film guide](launch/README.md) to refresh the native editor footage, render the movie and generate both animated banner editions.

- Run `make dmg` for a local installer preview. For distribution, see [Signing and notarizing FullBleed](release/README.md). Use `make release` to create the signed, stapled DMG and stage the website download. Neither command publishes anything to GitHub.
- Run `make site-deploy` to [deploy the site and verified DMG](release/README.md#deploy-the-website) to Cloudflare. Use `make site` to stage the files locally.
- Run `make screenshots` from a graphical session to capture all four modes in dark and light. Each capture waits for the correct view and resets both scroll positions. Supply `SHOT_ARGS="--themes dark --modes split preview"` for a subset. Use `python3 tests/screenshots.py --themes /path/to/Theme.json --output .build/shots` to try a custom palette with an existing build.
- Run `python3 -m http.server 4182 --bind 127.0.0.1 --directory site` to preview [the site](http://127.0.0.1:4182/). Click the pages to riffle them, or pull and release the dot in the nib. Space launches it while the illustration has keyboard focus.
