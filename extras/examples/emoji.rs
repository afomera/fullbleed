// Generate the offline Blood shortcode table from the pinned emoji data.
fn main() {
    let mut pairs = std::collections::BTreeMap::new();
    for emoji in emojis::iter() {
        for key in emoji.shortcodes() {
            pairs.insert(key, emoji.as_str());
        }
    }
    assert_eq!(pairs.len(), 1913);
    for (name, glyph) in pairs {
        println!("{name}:{glyph}");
    }
}
