# FullBleed Playground

Try **Visual** (⌘4) to edit this paragraph, then switch to **Source** (⌘1) to see the Markdown. Use **Split** (⌘2) to compare both sides, or **Preview** (⌘3) for reading.

## Try the controls

- [ ] Open this playground
- [ ] Check a box and undo it with ⌘Z
- [ ] Change the code language below and copy the example
- [ ] Hide just the code line numbers in Settings → Editor (⌘,)
- [ ] Drag the dotted grip in Split to move Preview below Source
- [ ] Drag the divider to resize it, then double-click the line to balance

Slash commands are on by default. Start a blank line with `/` in Source or Visual, type `table` or `note`, then press Return. Escape dismisses the menu. Try saving a copy with `⇧ ⌘ S`.

## Release checklist

| Feature | Owner | State | Cases |
| :--- | :--- | :---: | ---: |
| **Visual editing** | Ada | Ready | 12 |
| Code blocks | Jun | In review | 7 |
| Mermaid | Inés | Ready | 104 |
| Tables with long labels that wrap in a narrow pane | Sam | Testing | 32 |

## Code in color

```blood
namespace hello

pub fn greet(name: str) -> str {
    "Hello, $name!"
}
```

```mermaid
flowchart LR
    A(Idea) --> B(Draft)
    B --> C{Ready?}
    C -->|Yes| D(Publish)
    C -->|No| B
```

## A writing sample

Try *italics*, **bold**, ~~a correction~~ and `inline code`. Select a few words and press ⌘B. Here are a [local heading](#code-in-color), a [link to GitHub Markdown](https://github.github.com/gfm/) and a plain URL https://blood-lang.org.

Café · naïve · 東京 · مرحبا · 🩸 · :sparkles: · 👩🏽‍💻

> A quote can hold **emphasis** and `code`.
> Try changing this second line.

> This is a separate quote.

### Tight and loose lists

1. Outline the idea.
2. Write a rough draft.
3. Check the examples.

- A short bullet
- A longer bullet to exercise wrapping when the divider moves toward the preview and the document becomes much narrower
- Another short bullet

## GitHub callouts

> [!NOTE]
> This document is a scratchpad. Use Save As to keep another copy.

> [!TIP]
> Try changing the theme while this page is open.

> [!IMPORTANT]
> Compare the same document in Visual, Split and Preview.

> [!WARNING]
> This is a sample warning with **bold text**.

> [!CAUTION]
> A final callout with `inline code`.

## More diagrams

Click a figure for a closer look. Choose Edit to change its Markdown.

```mermaid
sequenceDiagram
    participant Writer
    participant Editor
    participant Reader
    Writer->>Editor: Send draft
    Editor-->>Writer: Suggest edits
    Writer->>Reader: Publish
```

```mermaid
flowchart TD
    A[Open document] --> B{Choose a view}
    B --> C[Source]
    B --> D[Visual]
    C --> E[Save Markdown]
    D --> E
```

## More syntax and line wrapping

```typescript
type Note = { id: number; title: string; pinned?: boolean }

const pinned = (notes: Note[]) =>
  notes.filter(note => note.pinned).map(note => note.title)

console.log(pinned([{ id: 1, title: "A long title to check wrapped lines and the position of the next line number", pinned: true }]))
```

```python
from pathlib import Path

def words(path: Path) -> int:
    return len(path.read_text().split())

print(words(Path("Playground.md")))
```

```ruby
notes = %w[ideas draft published]
notes.each_with_index do |name, index|
  puts "#{index + 1}. #{name.capitalize}"
end
```

```sql
SELECT author, count(*) AS drafts
FROM notes
WHERE published_at IS NULL
GROUP BY author
ORDER BY drafts DESC;
```

```json
{
  "name": "FullBleed",
  "views": ["Source", "Visual", "Split", "Preview"],
  "offline": true
}
```

```text
Plain text, no syntax colors.
The next line is intentionally empty.

The numbering should resume at 4.
```

## Math and inline formatting

The area of a circle is $A = \pi r^2$. Here is a display equation.

$$
\sum_{k=1}^{n} k = \frac{n(n+1)}{2}
$$

## Edge cases

A very long paragraph helps test line numbers. Narrow the source pane until this paragraph spans several visual lines. It should still have one number, and the next paragraph should start on the correct baseline. Resize again while zoomed in, then press ⌘0 to restore the original size.

Escaped characters include \*stars\* and \[brackets\]. A footnote goes here.[^1]

| Left | Middle | Right |
| :--- | :---: | ---: |
| A | **B** | 123 |
| C | `D` | 4 |
| E | | 50 |

[^1]: End of the reading sample.

---

## Your turn

Type below this line. Try a new heading, a code block, and a task list.
