# FullBleed on Linux

This is a development build for single-file Markdown editing. Use a copy of your notes while testing.

## Build and run

On Linux, install Blood 0.0.23 and the development packages listed in the [Dockerfile](Dockerfile). The display backend needs wgpu-native 29.0.1.1 with its headers under `/usr/local/include/webgpu`, its shared library under `/usr/local/lib`, and a Vulkan driver. Run these commands from the repository root.

```sh
make linux
.build/linux/fullbleed linux/example.md
```

Pass a file path to open or create a document. Without an argument, FullBleed uses `Untitled.md` in the working directory. Empty documents start in Edit. Existing text starts in Split.

- Choose **Edit**, **Split** or **Preview** at the bottom left. Drag the dotted grip to resize the panes or double-click to balance them.
- Toggle a checkbox in Preview to change the source. Use **Aa** for common Markdown formatting. The download-shaped button saves the file.
- Use the sidebar to browse Markdown files beside the current document, or **Ctrl+O** to open a path. Save changes before switching files.
- The outline jumps to headings. **Ctrl+F** finds literal, case-sensitive text in the source. Press Return for the next match or Escape to close the bar.
- Use **Ctrl+S** to save, **Ctrl+Z** to undo, **Ctrl+Shift+Z** to redo and **Ctrl+Q** to quit. The editor supports mouse selection, Shift+arrow keys and Ctrl+A/C/X/V.
- FullBleed reads regular UTF-8 files up to 4 MiB and skips symlinks. It checks for external changes before replacing a file. If a save conflicts, copy your draft elsewhere before discarding it.

## Verify

```sh
make linux-test
make linux-smoke
```

The smoke test launches a disposable document on a private Xvfb display, types into the app and verifies saved bytes, undo, layout changes, resize and an external edit. Screenshots land in `.build/linux/`.

With Docker, run `make linux-docker` from macOS or Linux to build and run both checks in Debian. It uses the Docker host architecture by default. Set `DOCKER_DEFAULT_PLATFORM=linux/amd64` to exercise the x86-64 target on an ARM host with emulation. The resulting executable needs the Linux shared libraries from the image.

## Scope

The Linux window uses Blood's `pkg/ui` and `ui.doc` undo history. It shares the macOS layout switcher, Markdown parser, presentation runs and dark palette. Preview handles headings, emphasis, highlights, lists, tasks, quotes, callouts, basic front matter and numbered code blocks with Copy. Simple left-to-right Mermaid chains render as diagrams when there is room. Other graphs and math show as text.

Image loading, rich tables, full syntax highlighting, Visual editing, settings, tabs, native file choosers and agent integration are still pending. The automated window check covers X11. Wayland, IME composition, font metrics across desktops and large-document performance need more testing.

Blood 0.0.23 rejects the Linux UI backend's ELF assembly when compiled as an external dependency. `stage.sh` assembles a local workspace under `.build/linux/native` from packages verified against `blood/package.lock`. It omits upstream tests requiring the separate verify package. The original sources and the global package cache stay unchanged.
