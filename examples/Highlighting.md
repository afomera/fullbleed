# Syntax playground

Try **Split** with `⌘2`. The gear at the bottom of the sidebar opens Settings.

<!-- A private note, visible only in Source.
This second line contains **Markdown** and 🩸. -->

Keep this <!-- inline comment -->sentence. Inline code stays visible, like `<!-- literal -->`.

## HTML with embedded languages

```html
<section data-id="draft">
  <!-- This is part of the HTML example. -->
  <style>strong { color: #d81f3c; }</style>
  <script>
    const answer = 42;
    console.log(`Answer: ${answer}`);
  </script>
</section>
```

## Blood

```blood
namespace welcome

pub fn greet(name: str) -> str {
    "Hello, $name!"
}
```

## Ruby

```ruby
message = <<~NOTE
  Hello, #{reader.name}
NOTE
puts message
```

## PowerShell

```powershell
$files = Get-ChildItem -Filter *.md
foreach ($file in $files) { Write-Host $file.Name }
```

## Git diff

```diff
@@ -1 +1 @@
-Status: Draft
+Status: Ready for review
```
