# FullBleed lexical highlighter

The app builds this Blood 0.0.22 scanner alongside the grammar interpreter. This directory also provides a standalone CLI for testing lexical profiles.

## Try it

From the repository root, run

```sh
make syntax-test
cd .build/lexical
blood check
blood test
blood lint
blood build --release -o .blood/highlight
printf '%s' 'const page = "🩸"; // hello' | .blood/highlight js
.blood/highlight :languages </dev/null
```

The first example prints `[[0,5,"violet"],[13,4,"green"],[19,8,"muted"]]`. The emoji occupies two UTF-16 code units, so TextKit can apply the comment span directly.

## Integration

- `blood_extras.highlight(lang:str,code:str) -> Option<str>` returns JSON triples of start, length and theme role. Runs are ordered and non-overlapping. Unknown languages and input over 250,000 UTF-8 bytes return `.None` so a caller can fall back. The CLI prints `null` in that case.
- `blood_extras.languages() -> str` returns the picker catalog as JSON pairs of display name and aliases. The 50 profiles (143 aliases) include Blood and Mermaid, which are merged with the grammar catalog for the editor.
- Only `blood/highlight.blood` is needed by a caller. `main.blood` provides the CLI. `tests.blood` checks ranges and alias handling.

This is a lexical scanner. It colors common keywords, identifiers, comments, quoted strings, numeric literals and diff lines. It handles language-specific behavior such as nested Rust, Julia, D, OCaml and Haskell comments, triple-quoted strings, Lua long brackets, PowerShell variables, Lisp identifiers, annotations and GraphQL variables. The profiles share tokenization rules. Nested grammar contexts, interpolations, arbitrary regular expression literals, heredocs, language-specific number syntax and JSX markup need further work. FullBleed’s existing grammar engine covers many more languages. The CLI size includes the Blood runtime and excludes diagram, math and emoji rendering.

## Covered profiles

- Systems and graphics: Blood, C, C++, D, GLSL, Go, HLSL, Metal, Objective-C, Rust, Swift, V, Zig.
- Applications and services: C#, Dart, Elixir, Erlang, F#, Groovy, Java, JavaScript, Kotlin, PHP, Scala, Solidity, TypeScript.
- Functional programming: Clojure, Common Lisp, Elm, Haskell, OCaml, Scheme.
- Scripting and analysis: Julia, Lua, Perl, PowerShell, Python, R, Ruby, Shell.
- Data, configuration and tooling: CMake, Diff, Dockerfile, GraphQL, JSON, Mermaid, Nix, Protocol Buffers, SQL, YAML.

Aliases share lexical profiles. For example, JSX uses the JavaScript scanner. These profiles do not imply full language parsing or nested grammar support. Unsupported language tags return `.None` and are suitable for fallback to another renderer.
