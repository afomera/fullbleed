# FullBleed on Linux

This is a development build for single-file Markdown editing. Use a copy of your notes while testing.

## Build and run

Install Blood 0.0.23, Cargo and Python 3 with lzma support on the build host. The grammar generator uses these tools at build time, including for Docker builds.

For a native Linux build, install the development packages listed in the [Dockerfile](Dockerfile), including `liblzma-dev`. The display backend needs wgpu-native 29.0.1.1 with its headers under `/usr/local/include/webgpu`, its shared library under `/usr/local/lib`, and a Vulkan driver. Run these commands from the repository root.

```sh
make linux
.build/linux/fullbleed linux/example.md
```

Pass a file path to open or create a document. Without an argument, FullBleed uses `Untitled.md` in the working directory. Empty documents start in Edit. Existing text starts in Split.

- Choose **Edit**, **Split** or **Preview** at the bottom left. In Edit, switch between Source and Visual with the adjacent toggle. Jump directly to Source, Split, Preview or Visual with **Ctrl+1**, **Ctrl+2**, **Ctrl+3** or **Ctrl+4** respectively.
- Edit formatted text in Visual. Lists and tasks continue on Return. Toggle a checkbox to change the source. Use **Aa** for common Markdown formatting. The download-shaped button saves the file.
- In Visual or Preview, click a code block's language button and type to filter the list. Selecting a language changes the opening fence. Highlighting uses the same Blood grammar engine and 206-language catalog as macOS. Blocks over 250,000 bytes skip highlighting.
- Use **Ctrl+O** to open a file by path. Save changes before switching files. Use **Ctrl+Shift+O** to add a folder to Locations. Press Return to accept the current document's folder or enter another path.
- Click a folder name to expand it. Click its icon to choose a symbol and color or remove a saved location. Removing a location leaves the files on disk. Drag either sidebar edge to resize it. Drag the dotted grip between panes to resize them or double-click to balance them.
- The outline jumps to headings. **Ctrl+F** finds literal, case-sensitive text in the source. Press Return for the next match or Escape to close the bar.
- Use **Ctrl+S** to save, **Ctrl+Z** to undo, **Ctrl+Shift+Z** to redo and **Ctrl+Q** to quit. The editor supports mouse selection, Shift+arrow keys and Ctrl+A/C/X/V.
- FullBleed reads regular UTF-8 files up to 4 MiB and skips symlinks. It checks for external changes before replacing a file. If a save conflicts, copy your draft elsewhere before discarding it.

## Settings

Press **Ctrl+,** or click **Settings** under Locations. Choose the initial view and editor, toggle statistics and line numbers, swap the panes, adjust the split or rebind ten commands. Press Escape to return to the editor.

Preferences, saved locations, folder styles and Recents live in `$XDG_CONFIG_HOME/fullbleed` (normally `~/.config/fullbleed`). To add a theme, put a FullBleed theme JSON file in the `themes` subdirectory, then click **Reload** in Appearance.

## Verify

```sh
make linux-test
make linux-smoke
```

The smoke test launches a disposable document on a private Xvfb display with isolated settings. It exercises folder customization, Settings, Visual heading edits, source editing, task toggling, undo, saving, resizing and an external edit. Screenshots land in `.build/linux/`.

With Docker, run `make linux-docker` from macOS or Linux to build and run both checks in Debian. It uses the Docker host architecture by default. Set `DOCKER_DEFAULT_PLATFORM=linux/amd64` to exercise the x86-64 target on an ARM host with emulation. The resulting executable needs the Linux shared libraries from the image.

## Scope

The Linux window uses Blood's `pkg/ui` and `ui.doc` undo history. It shares the macOS folder and outline views, settings widgets, layout switcher, Markdown parser, syntax engine and built-in light and dark themes. Preview handles headings, emphasis, highlights, lists, tasks, quotes, callouts, basic front matter and numbered code blocks with Copy. Simple left-to-right Mermaid chains render as diagrams when there is room. Other graphs and math show as text.

Visual editing keeps complex blocks such as tables, images, front matter and Mermaid editable as Markdown. Image loading, rich tables, tabs, native file choosers, system appearance switching, the theme builder and agent integration are still pending. Many languages share a generic code icon. Use the folder icon for actions because the Linux UI backend only delivers left clicks. The automated window check covers X11. Wayland, IME composition, font metrics across desktops and large-document performance need more testing.

Blood 0.0.23 rejects the Linux UI backend's ELF assembly when compiled as an external dependency. `stage.sh` assembles a local workspace under `.build/linux/native` from packages verified against `blood/package.lock`. It omits upstream tests requiring the separate verify package. The original sources and the global package cache stay unchanged.
