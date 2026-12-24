fn main() {
    for license in two_face::acknowledgement::listing().for_syntaxes() {
        println!("{}\n{}\n", license.rel_path.display(), license.text);
    }
}
