# FullBleed on Linux

This is a development build. Use a copy of your notes while testing.

## Build and run

Install Blood 0.0.23, Cargo and Python 3 with lzma support on the build host. The grammar generator uses these tools at build time, including for Docker builds.

For a native Linux build, install the development packages listed in the [Dockerfile](Dockerfile), including pkg-config, liblzma, GdkPixbuf and libcurl. Install the WebP pixbuf loader for WebP images. The display backend needs wgpu-native 29.0.1.1 with its headers under `/usr/local/include/webgpu`, its shared library under `/usr/local/lib`, and a Vulkan driver. Run these commands from the repository root.

```sh
make linux
.build/linux/fullbleed linux/example.md
```

Pass a file path to open or create a document. Without an argument, FullBleed offers New Document, Open File, Open Folder and recent documents. Press Return to start writing. Select **Don’t show again** to skip straight to a blank draft. Restore the start screen in **Settings → General**.

Run `make linux-install` on Linux to install the executable, launcher and icon under `~/.local`. Include `~/.local/bin` in your desktop session’s PATH. The launcher advertises Markdown support for **Open With** and leaves the default editor unchanged. Packagers can stage the files with `make linux-install LINUX_PREFIX=/usr DESTDIR=/path/to/staging`.

## Files and tabs

- Use **Ctrl+O** to open a file, **Ctrl+Shift+O** to add a folder to Locations and **Ctrl+Shift+S** for Save As. FullBleed calls KDialog on KDE or Zenity on other desktops and tries the other helper when unavailable. Without either helper you can enter paths directly. Set `FULLBLEED_FILE_DIALOG=path` to use this mode explicitly. The path field requires a new filename when saving a copy.
- Enable **Settings → General → Open documents in tabs** to keep your current file open when choosing another. **Ctrl+N** creates a document. **Ctrl+T** always adds a tab. Drag tabs to reorder them and use **Ctrl+Tab** or **Ctrl+Shift+Tab** to cycle.
- **Ctrl+W** closes the current tab. **Ctrl+Shift+T** reopens up to 20 closed tabs during the current session, including discarded edits. Quitting checks every tab for unsaved changes.

## Editing

- Choose **Edit**, **Split** or **Preview** at the bottom left. In Edit, switch between Source and Visual with the adjacent toggle. Jump directly to Source, Split, Preview or Visual with **Ctrl+1**, **Ctrl+2**, **Ctrl+3** or **Ctrl+4** respectively. FullBleed remembers your last choice for newly opened documents. Empty drafts always open in your preferred editor.
- Start a line with `/` in Source or Visual. Try `/note`, `/code`, `/table` or `/frontmatter`. Choose table dimensions with the pointer or arrow keys and Return. **Settings → Editor** lets you turn slash commands off.
- Use **Ctrl+B** for bold, **Ctrl+I** for italics, **Ctrl+Shift+X** for strikethrough, **Ctrl+K** for links and **Ctrl+Shift+L** to wrap a selection in a code block with a searchable language picker.
- Edit formatted text in Visual. Lists and tasks continue on Return. Toggle a checkbox to change the source. Use **Aa** for common Markdown formatting. The download-shaped button saves the file.
- In Visual or Preview, click a code block's language button and type to filter the list. Selecting a language changes the opening fence. Highlighting uses the same Blood grammar engine and 206-language catalog as macOS. Blocks over 250,000 bytes skip highlighting.
- In Visual, click a table cell to edit it. Use Tab and Shift+Tab to move between cells and Return for a line break. Typing a pipe escapes it. Missing cells in short rows get their delimiters on the first edit.
- Click a picture in Preview or a standalone picture in Visual to enlarge it. Click again or press Escape to dismiss. Markdown and HTML images support local paths and HTTP(S). Remote images load by default. Switch off **Settings → General → Load remote images automatically** to request them individually.
- Click a folder name to expand it. Click its icon to choose a symbol and color or remove a saved location. Removing a location leaves the files on disk. Drag either sidebar edge to resize it. Drag the dotted grip between panes to resize them or double-click to balance them.
- The outline jumps to headings. **Ctrl+F** searches Markdown source, ignoring case by default. Preview switches to Split so you can see the source. Toggle **Match Case** or **Regex**, navigate matches with Return and Shift+Return, and use `$1` for a captured group in the replacement. Undo reverses Replace All in one step. Escape closes Find.
- Use **Ctrl+S** to save, **Ctrl+Z** to undo, **Ctrl+Shift+Z** to redo and **Ctrl+Q** to quit. The editor supports mouse selection, Shift+arrow keys and Ctrl+A/C/X/V.
- FullBleed reads regular UTF-8 files up to 4 MiB and skips symlinks. It checks for external changes before replacing a file. If a save conflicts, copy your draft elsewhere before discarding it.

## Settings

Press **Ctrl+,** or click **Settings** under Locations. Choose the initial view and editor, toggle statistics and line numbers, swap the panes, adjust the split or rebind 26 commands. Press Escape to return to the editor.

**Appearance** includes Light, Dark and 48 gallery themes. To build your own, choose a theme and adjust the swatches or hex values. Check the live preview and **Check contrast** for the 34 solid-color pairs. Name and save a new copy to keep the original.

Preferences, saved locations, folder styles and Recents live in `$XDG_CONFIG_HOME/fullbleed` (normally `~/.config/fullbleed`). To add a theme, put a FullBleed theme JSON file in the `themes` subdirectory, then click **Reload** in Appearance.

## Verify

```sh
make linux-test
make linux-smoke
```

The smoke test launches a disposable document on a private Xvfb display with isolated settings. It exercises the start screen, folder customization, Settings, Visual heading edits, source editing, Find, formatting shortcuts, task toggling, undo, saving, tab reopening, resizing and an external edit. When Zenity is available it also tests cancelling Open and saving a copy through the GTK dialog. Screenshots land in `.build/linux/`.

With Docker, run `make linux-docker` from macOS or Linux to build and run both checks in Debian. It uses the Docker host architecture by default. Set `DOCKER_DEFAULT_PLATFORM=linux/amd64` to exercise the x86-64 target on an ARM host with emulation. The resulting executable needs the Linux shared libraries from the image.

## Scope

The Linux window uses Blood's `pkg/ui` and `ui.doc` undo history. It shares the macOS tab strip, folder and outline views, settings widgets, layout switcher, Markdown parser, syntax engine and built-in light and dark themes. Preview handles headings, emphasis, highlights, lists, tasks, quotes, callouts, basic front matter and numbered code blocks with Copy. Simple left-to-right Mermaid chains render as diagrams when there is room. Other graphs and math show as text.

Images use GdkPixbuf for static PNG, JPEG, GIF, BMP and WebP frames, subject to installed loaders. The native adapter runs downloads and decoding on workers. Blood manages image state and rendering. The current limits are 24 MiB per input, 80 sources and 96 MiB of decoded image data per active document.

Visual editing keeps front matter and Mermaid editable as Markdown. Remaining macOS differences include the Properties card, system appearance pairing, file drops, separate pane windows, synchronized scrolling, HTML/PDF export and CLI/MCP integration. Many languages share a generic code icon. Use the folder icon for actions because the Linux UI backend only delivers left clicks. The desktop supplies window controls. The automated window check covers X11. Wayland, IME composition, font metrics across desktops and large-document performance need more testing.

Blood 0.0.23 rejects the Linux UI backend's ELF assembly when compiled as an external dependency. `stage.sh` assembles a local workspace under `.build/linux/native` from packages verified against `blood/package.lock`. It omits upstream tests requiring the separate verify package. The original sources and the global package cache stay unchanged.
