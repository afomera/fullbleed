# Reading and editing

A ==highlighted phrase== can include **bold text**. Hover over this footnote.[^1]

- [ ] Toggle this checkbox
- [x] Try double-clicking ordinary text in Preview to jump to Source

## Reviewing a change

```diff
diff --git a/notes.md b/notes.md
--- a/notes.md
+++ b/notes.md
@@ -1,2 +1,2 @@
 # Release notes
-Ship on Friday
+Ship on Monday
```

## Math

Inline math like $x^2 + y^2 = z^2$ sits beside the text.

$$
\int_0^1 x^2\,dx = \frac{1}{3}
$$

## Try Find

Use ⌘F with Regex enabled and search for `[R]elease-[0-9]+`. Toggle Match Case.

Release-12, release-18, Release-23

[^1]: A small detail you can read without leaving the paragraph.
