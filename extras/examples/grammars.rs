// Export linked Sublime grammars at build time. Read the Oniguruma variant
// shipped alongside the Rust highlighter's fancy-regex variant.
fn main() {
    let path = std::env::args().nth(1).unwrap();
    let data = std::fs::read(path).unwrap();
    let set: syntect::parsing::SyntaxSet = syntect::dumps::from_uncompressed_data(&data).unwrap();
    serde_json::to_writer(std::io::stdout().lock(), set.into_builder().syntaxes()).unwrap();
}
