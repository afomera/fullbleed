# FullBleed on Linux

## Install FullBleed

Run `uname -m`. Choose **x86_64** for Intel or AMD, or **arm64** for aarch64. Both packages target Debian 13 with X11 or Wayland and a Vulkan driver.

- For desktop integration on Debian, download the matching `.deb`. From your download folder, run `sudo apt install ./FullBleed-0.6.0-beta.3-linux-x86_64.deb` for Beta 3 on Intel or AMD. Substitute `arm64` for `x86_64` on ARM. Launch FullBleed from your app menu.
- On Fedora and other distributions, extract the matching `.tar.gz` and run `./install.sh` from the extracted directory without sudo. This installs the app in `~/.local/opt/fullbleed`, links the CLI in `~/.local/bin` if available, and adds the icon and desktop launchers to your user data directory. Run it again to upgrade. Open **Settings → General → Use FullBleed for Markdown** to make it your default editor. This requires `gio` (part of GLib).
- To try FullBleed without installing it, extract the matching `.tar.gz`, open the extracted directory and run `./bin/fullbleed`. Keep `bin` and `lib` together. This archive includes wgpu-native. It still needs the system libraries below.

On Debian 13, install the archive's dependencies with

```sh
sudo apt install curl ca-certificates openssl liblzma5 libcurl4t64 libgdk-pixbuf-2.0-0 libglib2.0-0t64 \
  libatk-bridge2.0-0t64 libatk1.0-0t64 libwayland-client0 libxkbcommon0 libxcb1 \
  libxcb-randr0 libharfbuzz0b libfribidi0 libfontconfig1 libfreetype6 libvulkan1 \
  librsvg2-common webp-pixbuf-loader fonts-inter zenity weasyprint libgtk-4-1
```

Install the Vulkan driver for your GPU. Mesa users can install `mesa-vulkan-drivers`.

Both packages include 64 px and 256 px desktop icons. The archive installer refreshes the desktop icon cache when either `gtk4-update-icon-cache` or `gtk-update-icon-cache` is available. If you see a generic icon after an upgrade, rerun `./install.sh` from the new archive.

Arabic and Hebrew paragraphs use the first strong character to choose direction. Source, Visual and Preview keep English names and numbers in reading order. Install a font with coverage for the scripts you use, such as `fonts-dejavu-core` on Debian.

Tables follow the direction of the preceding text. A standalone table uses its header. In a right-to-left table the first column stays on the right, even when a row is entirely in English. To set a column's alignment, use `:---` for left, `:---:` for center or `---:` for right.

## Updates

Open **Check for Updates…** in the command menu or go to **Settings → Updates**. Daily checks use GitHub Releases. Choose Stable or Beta at any time. Switching back to Stable waits for a newer stable release.

When you use `./install.sh`, FullBleed can download and install updates on quit. It verifies the archive checksum and signature before extracting it. Keep the installation folder `~/.local/opt/fullbleed` for the app alone. Store your documents elsewhere. The updater replaces that folder as a unit. For a Debian package or an unpacked archive, use the download button and follow the installation steps above.

## Build and run

Install Blood 0.0.26, Git, Cargo and Python 3 with lzma support on the build host. The build generates grammar tables and packs the language icons. The editor, CLI and MCP server run from the same Blood executable.

For a native Linux build, install the development packages listed in the [Dockerfile](Dockerfile), including pkg-config, FriBidi (`libfribidi-dev`), HarfBuzz, liblzma, GdkPixbuf, GLib/GIO, libcurl, ATK and its AT-SPI bridge. The build uses `wayland-scanner` and `wayland-protocols` to generate the text input, activation, viewporter and fractional scale bindings. The display backend needs wgpu-native 29.0.1.1 with its headers under `/usr/local/include/webgpu`, its shared library under `/usr/local/lib`, and a Vulkan driver.

On Debian, install `librsvg2-common` and `webp-pixbuf-loader` for diagrams, equations and WebP images, `libglib2.0-bin` for desktop links and file associations, and `fonts-noto-cjk` for Chinese, Japanese and Korean glyphs. PDF export and printing require WeasyPrint. The native print dialog also requires GTK 4.14 or newer. Run these commands from the repository root.

```sh
make linux
.build/linux/fullbleed linux/example.md
```

Pass a file path to open or create a document. Use `fullbleed open README.md notes.md` to open multiple files, or `fullbleed -- list` for a file named like a command. Without an argument, FullBleed offers New Document, Open File, Open Folder and recent documents. Press Return to start writing. Select **Don’t show again** to skip straight to a blank draft. Restore the start screen in **Settings → General**.

Run `make linux-install` on Linux to install the executable, launcher and icon under `~/.local`. Include `~/.local/bin` in your desktop session’s PATH. The launchers register Markdown support for **Open With** and theme links for `fullbleed://`. To associate Markdown files with FullBleed, choose **Settings → General → Make Default…** and confirm. Packagers can stage the files with `make linux-install LINUX_PREFIX=/usr DESTDIR=/path/to/staging`.

## Files and tabs

- Opening existing Markdown files from your file manager or `fullbleed open` routes them to the running window on the same display and settings profile. Unsaved drafts stay open even with tabs off. A separate window opens if the running app is busy with a dialog or the session has no usable `XDG_RUNTIME_DIR`. This handoff only accepts local Markdown paths and works with CLI and MCP access disabled.
- Click **…** in the toolbar or press **F10** to search commands. Type a few letters, choose a result with the arrow keys and press Return. Escape closes the menu. The shortcuts shown here follow your settings.
- Use **Ctrl+O** to open a file, **Ctrl+Shift+O** to add a folder to Locations and **Ctrl+Shift+S** for Save As. FullBleed calls KDialog on KDE or Zenity on other desktops and tries the other helper when unavailable. Without either helper you can enter paths directly. Set `FULLBLEED_FILE_DIALOG=path` to use this mode explicitly. The path field requires a new filename when saving a copy.
- Enable **Settings → General → Open documents in tabs** to keep your current file open when choosing another. **Ctrl+N** creates a document. **Ctrl+T** always adds a tab. Drag tabs to reorder them and use **Ctrl+Tab** or **Ctrl+Shift+Tab** to cycle.
- Drop Markdown files from your file manager into FullBleed to open them. Middle-click a tab to close it. Right-click a location to customize or remove it without deleting files. Right-click a file or folder and choose **Show in File Manager** to locate it. Clicking a media file does this directly. FullBleed selects the item on desktops supporting FileManager1 and otherwise opens its parent folder.
- **Ctrl+W** closes the current tab. **Ctrl+Shift+T** reopens up to 20 closed tabs during the current session, including discarded edits. Quitting checks every tab for unsaved changes.

## Editing

- Choose **Edit**, **Split** or **Preview** at the bottom left. In Edit, switch between Source and Visual with the adjacent toggle. Jump directly to Source, Split, Preview or Visual with **Ctrl+1**, **Ctrl+2**, **Ctrl+3** or **Ctrl+4** respectively. FullBleed remembers your last choice for newly opened documents. Empty drafts always open in your preferred editor.
- Start a line with `/` in Source or Visual. Try `/note`, `/code`, `/table` or `/frontmatter`. Choose table dimensions with the pointer or arrow keys and Return. **Settings → Editor** lets you turn slash commands off.
- Use **Ctrl+B** for bold, **Ctrl+I** for italics, **Ctrl+Shift+X** for strikethrough, **Ctrl+K** for links and **Ctrl+Shift+L** to wrap a selection in a code block with a searchable language picker.
- Edit formatted text in Visual. Lists and tasks continue on Return. Toggle a checkbox to change the source. Use **Aa** for common Markdown formatting. The download-shaped button saves the file.
- Double-click to select a word or triple-click to select a line across soft wraps. Use **Ctrl+Left/Right** to move by word, **Ctrl+Backspace/Delete** to delete by word, **Ctrl+Home/End** to jump to the document edges and **Page Up/Down** to move by a screen. Hold **Shift** to extend the selection.
- Select several lines and use **Tab** or **Shift+Tab** to indent or unindent them together. Visual table cells keep their own Tab navigation. YAML editing uses two spaces per level.
- On Wayland, **Settings → Editor** has separate **Mouse wheel** and **Trackpad speed** sliders for Source, Visual and Preview. The trackpad now travels farther by default. Set it to about 13% for the previous feel. On X11, **Scroll speed** adjusts both devices together. Reset returns each control to 100% without changing desktop preferences.
- Check the installed version in the Settings sidebar or run `fullbleed --version` (also `-v`) without opening a window.
- Turn off wrapping in **Settings → Editor** to scroll horizontally in Source with a trackpad, horizontal wheel or Shift and the mouse wheel.
- In Visual or Preview, click a code block's language button and type to filter the list. Selecting a language changes the opening fence. Highlighting uses the same Blood grammar engine and 206-language catalog as macOS. Blocks over 250,000 bytes skip highlighting.
- In Visual, click a table cell to edit it. Use Tab and Shift+Tab to move between cells and Return for a line break. Typing a pipe escapes it. Missing cells in short rows get their delimiters on the first edit. **Ctrl+Shift+M** aligns the pipes in the current table. Enable automatic alignment in **Settings → Editor** to do this when leaving an edited table.
- Use `/properties` to add or jump to YAML frontmatter. Expand **Properties** in Visual or Preview to inspect nested fields. Choose **Edit YAML** in Visual, then **Done** when you finish.
- Mermaid fences and inline and block math use FullBleed’s shared diagram and equation renderers. Click a diagram to zoom or choose **Edit** to change its source. Unsupported syntax can fall back to text.
- In Preview, open a link, hover a footnote, toggle a disclosure or double-click a paragraph to jump to its source. Use **Ctrl+click** for links in Visual. A link like `[Next steps](../plans/notes.md#next-steps)` opens the file relative to the saved document and jumps to the heading. It reuses an open tab or opens a new one, even when automatic tabs are off.
- Click a picture in Preview or a standalone picture in Visual to enlarge it. Click again or press Escape to dismiss. Markdown and HTML images support local paths and HTTP(S). Animated GIFs play while visible. Remote images load by default. Switch off **Settings → General → Load remote images automatically** to request them individually.
- Click a folder name to expand it. Click its icon to choose a symbol and color or remove a saved location. Removing a location leaves the files on disk. Drag either sidebar edge to resize it. Drag the divider to resize the panes or double-click it to balance them. Drag the dotted grip to an edge to move Preview. Click the grip for pane options.
- The outline jumps to headings. **Ctrl+F** searches Markdown source, ignoring case by default. Preview switches to Split so you can see the source. Toggle **Match Case** or **Regex**, navigate matches with Return and Shift+Return, and use `$1` for a captured group in the replacement. Undo reverses Replace All in one step. Escape closes Find.
- Use **Ctrl+S** to save, **Ctrl+Z** to undo, **Ctrl+Shift+Z** to redo and **Ctrl+Q** to quit. The editor supports mouse selection, Shift+arrow keys and Ctrl+A/C/X/V.
- FullBleed reads regular UTF-8 files up to 4 MiB and skips symlinks. It checks for external changes before replacing a file. If a save conflicts, copy your draft elsewhere before discarding it.

## Panes and export

- Select text in Preview and press **Ctrl+C**. **Ctrl+A** selects the rendered text. Apps that accept HTML can paste headings, emphasis, links, highlights, tables and code blocks. Plain-text apps get the visible text with tabs between table columns. Double-click a paragraph to edit its source.
- Visual offers HTML on **Ctrl+C** and **Ctrl+X** while keeping the exact Markdown available as plain text. Partial YAML and selections that cut through a transformed character like an emoji alias can fall back to Markdown alone. Source copies Markdown. Pasting text copied within FullBleed keeps its plain representation.
- **Ctrl+V** in Source or Visual converts external HTML to Markdown, including headings, inline formatting, links, lists, quotes, code and simple tables. HTML images contribute alt text only. Use **Ctrl+Shift+V** for plain text. Fenced code and YAML use plain text automatically.
- Paste a screenshot or copied raster image with **Ctrl+V**. FullBleed saves the original bytes beside the document and inserts a relative Markdown link. Untitled drafts use a file URI in `~/Pictures/FullBleed`. Undo removes the link but keeps the file for redo. The clipboard accepts up to 24 MiB per image and 1 MiB of UTF-8 HTML.
- To copy a loaded picture, click to enlarge it, then press **Ctrl+C**. FullBleed copies the rendered PNG without sharing the source path. This needs the image in the active document’s 12 MiB compressed image cache.
- Drag the scrollbar or click its track in Source, Visual or Preview. With wrapping off, Source also has a horizontal scrollbar. Hold a selection near an edge to keep scrolling. In Preview, **Page Up** and **Page Down** keep two lines of overlap. **Home** and **End** jump to either end of the document.
- The document, Settings and detached pane windows remember their sizes independently. FullBleed fits them to the available desktop, down to their minimum sizes. The window manager controls placement and focus.
- **Ctrl+Shift+R** swaps panes. **Ctrl+Shift+P** opens Preview in a separate window and **Ctrl+Shift+W** detaches the editor. Close the second window or use **Ctrl+Shift+D** to dock again. Synchronized scrolling follows the relative position in both panes.
- **Ctrl+=**, **Ctrl+-** and **Ctrl+0** enlarge, shrink and reset both windows’ content. Zoom ranges from 80% to 150% and persists across launches.
- **Ctrl+P** opens the GTK print dialog. **Ctrl+Shift+Y** saves a PDF directly and also works on older GTK installations. **Ctrl+Shift+E** exports HTML. All three use the current draft, including unsaved edits, and cached images. Unavailable images fall back to their descriptions or links.

## Settings

Press **Ctrl+,** or click **Settings** under Locations to open a separate, resizable window. You can keep editing and see changes in both panes while Settings is open. Use **Ctrl+1** through **Ctrl+5** in Settings to switch sections. Choose the initial view and editor, toggle statistics and line numbers, adjust wrapping and pane layout or rebind shortcuts. Use **Ctrl+F** in **Shortcuts** to filter commands. **Ctrl+W** in Settings closes just that window.

**Appearance** includes Light, Dark and 48 gallery themes. Choose **System** to pair any light and dark themes. FullBleed follows the desktop appearance through the settings portal with a GSettings fallback. Theme links from the gallery ask before applying a theme or family. To build your own, choose a theme and adjust the swatches or hex values. Check the live preview and **Check contrast** for the 34 solid-color pairs. Name and save a new copy to keep the original.

Preferences, saved locations, folder styles and Recents live in `$XDG_CONFIG_HOME/fullbleed` (normally `~/.config/fullbleed`). To add a theme, put a FullBleed theme JSON file in the `themes` subdirectory, then click **Reload** in Appearance.

## Input and accessibility

In Source and Visual, composing text is underlined and stays outside the draft until committed. Undo removes a committed phrase in one step. The active input method can use up to 4,000 UTF-8 bytes around the selection to reconvert nearby text. Visual limits this to contiguous editable text so the input method cannot delete hidden Markdown delimiters.

- Wayland uses the compositor’s `text-input-v3` support for composition, surrounding text and candidate placement.
- X11 uses Fcitx5 with `libFcitx5GClient.so.2` (Debian package `libfcitx5gclient2`) and `GTK_IM_MODULE=fcitx` or `XMODIFIERS=@im=fcitx`. Both settings also accept `fcitx5` in place of `fcitx`.
- X11 uses IBus with `libibus-1.0.so.5` and `GTK_IM_MODULE=ibus`, `XMODIFIERS=@im=ibus` or `IBUS_ADDRESS`. XKB dead keys and Compose remain available without either engine. Direct XIM is unsupported.

With desktop accessibility enabled, AT-SPI clients can read the active document as Markdown in any view, follow text and selection changes, move the caret in the editor and navigate commands. Settings exposes individual sections, switches, theme choices and pane controls with their checked or selected states. Separate window trees, control bounds and semantic navigation for rendered Markdown remain incomplete.

## CLI and MCP

**Settings → General → Local agents** defaults to **Off**. **Read** lets local clients list tabs and read the active draft, including unsaved text. **Read & Edit** also permits edits, tab changes and persistent theme changes. Document edits remain unsaved and can be undone. Use **Copy CLI Path** or **Copy MCP Config** to point clients at the installed binary.

```sh
fullbleed --help
fullbleed list
fullbleed read
fullbleed themes
```

Run `fullbleed mcp` for a read-only stdio server. Editing requires both `fullbleed mcp --edit` and **Read & Edit** in the app. The desktop and CLI use a local Unix socket under `$XDG_RUNTIME_DIR/fullbleed`, falling back to the user cache directory.

## Verify

```sh
make linux-test
make linux-smoke
make linux-desktop-smoke
```

The smoke test launches a disposable document on a private Xvfb display with isolated settings. It exercises the start screen, folder customization, Settings, Visual heading edits, source editing, Find, formatting shortcuts, task toggling, undo, saving, tab reopening, resizing, an external edit and CLI/MCP access to an unsaved draft. When Zenity is available it also tests cancelling Open and saving a copy through the GTK dialog. Screenshots land in `.build/linux/`.

The smoke suite also opens disposable copies of every Markdown file in `examples/` and a Unicode document with CRLF endings. It switches views, appends text via the CLI, saves using the keyboard, undoes and saves again. Both saves are compared byte for byte. Run `sh linux/roundtrip.sh` to repeat just this check against an existing build.

The desktop suite checks rendered selection and clipboard transfers with `xclip` and `wl-paste`, scrolling, window restoration and file launches with agent access disabled. It also checks command search and file-manager requests on a private bus, GTK print cancellation with only the file backend enabled, direct PDF export, a real AT-SPI client, X11 composition, Wayland maximize and restore, and a GTK file drag into FullBleed under Weston. Use the packages in the Dockerfile for these checks.

Run `sh linux/gif-smoke.sh` to check playback, zoom, PNG copy, export and scrolling through 33 large local GIFs. For a heavier test, run `sh linux/gif-benchmark.sh` after `make linux-package`. It creates 33 animated 2400×1440 GIFs, scrolls down and back three times under Weston at 2× scale, and reports the app’s resident memory, peak memory and frame submission intervals. Pass a different executable as the first argument for comparisons on the same host. Submissions measure how often the app sends buffers to the compositor. Actual display timing can differ.

Optional input tests run on disposable displays.

| Test | Additional dependencies |
| --- | --- |
| `sh linux/x11_ime-smoke.sh` | IBus and Anthy |
| `sh linux/x11-context-smoke.sh` | IBus, `gir1.2-ibus-1.0` and `python3-gi` |
| `sh linux/fcitx-smoke.sh` | Fcitx5, `libfcitx5gclient2`, `fcitx5-pinyin` and `dbus-monitor` |
| `INPUT_METHOD_XML=/path/to/wlroots/protocol/input-method-unstable-v2.xml sh linux/ime-smoke.sh` | Sway and wtype, run as a non-root user |

With Docker, run `make linux-docker` from macOS or Linux to build and run all three targets in Debian. It uses the Docker host architecture by default. Set `DOCKER_DEFAULT_PLATFORM=linux/amd64` to exercise the x86-64 target on an ARM host with emulation. The resulting executable needs the Linux shared libraries from the image.

## Scope

The Linux window uses Blood’s `pkg/ui` and `ui.doc` undo history. It shares the macOS tab strip, folder and outline views, settings widgets, pane geometry, Markdown parser, table formatter, syntax engine, diagram and math renderers, themes and agent protocol. Both versions support a subset of GFM, Mermaid and TeX. Try the [playground](../examples/Playground.md) and [figure examples](../examples/Figures.md).

Images use GdkPixbuf for animated GIFs and static PNG, JPEG, BMP and WebP images, subject to installed loaders. The native adapter runs downloads and preview decoding on workers. Clipboard images are validated before writing. Blood manages image state and rendering. The current limits are 24 MiB per input, 80 sources and 96 MiB of uploaded image textures per active document.

On X11 and Wayland desktops that supply window controls, FullBleed keeps the desktop frame. On Wayland compositors that leave decoration to the application, FullBleed draws a title bar with minimize, maximize, restore and close controls. Double-click the title bar to maximize or restore the window. Drag it to move the window or drag its edges to resize it. FullBleed follows the preferred fractional scale on Wayland desktops that support both fractional scaling and viewports. Physical printers, screen-reader workflows, hardware GPU drivers and large-document performance still need broader testing.

### Remaining differences from macOS

- **Clipboard.** Formatted text selections use HTML without embedded image bytes. Copy individual pictures separately. Text drawn inside images, math and diagrams has no independent selection handles.
- **Window management.** FullBleed restores sizes. The desktop decides where to place a window and whether to activate it after another process opens a file.
- **Input and accessibility.** See [Input and accessibility](#input-and-accessibility) for the supported input methods and screen-reader controls. Real-world Orca and multi-window testing remain priorities.

### Build workaround

`stage.sh` assembles a local workspace under `.build/linux/native` from packages verified against `blood/package.lock`. It applies the Linux input, zoom, window management and text selection patches only to this staged copy and omits upstream tests requiring the separate verify package. The original sources and the global package cache stay unchanged.
