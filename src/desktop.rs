//! Installed apps in the desktop's own app menu: one .desktop file and one icon each, under the XDG data folder.
use crate::{icon, App};
use anyhow::Result;
use std::fs;
use std::path::{Path, PathBuf};

const SIZES: [u32; 5] = [512, 256, 128, 64, 32];

/// The app's id as a file name that menus accept. Characters outside the plain set become "_", with a checksum so that two
/// different ids never share a file.
fn stem(id: &str) -> String {
    let plain: String = id.chars().map(|c| if c.is_ascii_alphanumeric() || "-_.".contains(c) { c } else { '_' }).collect();
    if plain == id { return format!("anyon-{id}") }
    let sum = id.bytes().fold(0xcbf29ce484222325u64, |h, b| (h ^ b as u64).wrapping_mul(0x100000001b3));
    format!("anyon-{plain}-{sum:016x}")
}

/// One line of text for a .desktop value: names come from the app and must not add lines of their own.
fn text(s: &str) -> String {
    s.chars().map(|c| if c.is_control() { ' ' } else { c }).collect::<String>().replace('\\', "\\\\").trim().to_owned()
}

/// A quoted Exec argument. It is unescaped twice, as a value and then as a quoted word, and "%" starts a field code.
fn word(s: &str) -> String {
    let mut q = String::from("\"");
    for c in s.chars() {
        match c {
            '"' | '`' | '$' | '\\' => { q.push('\\'); q.push(c) }
            '%' => q.push_str("%%"),
            c => q.push(c),
        }
    }
    text(&(q + "\""))
}

fn category(bundle: &Path) -> &'static str {
    let info = plist::Value::from_file(bundle.join("Contents/Info.plist")).ok();
    let c = info.as_ref().and_then(|i| i.as_dictionary()?.get("LSApplicationCategoryType")?.as_string()).unwrap_or("");
    match c.trim_start_matches("public.app-category.") {
        c if c.ends_with("games") => "Game",
        "developer-tools" => "Development",
        "music" | "video" | "entertainment" => "AudioVideo;Player",
        "graphics-design" | "photography" => "Graphics",
        "productivity" | "business" | "finance" => "Office",
        "education" | "reference" | "books" => "Education",
        "social-networking" | "news" => "Network",
        _ => "Utility",
    }
}

pub fn add(dir: &Path, app: &App, bundle: &Path, png: Option<&[u8]>, program: &Path) -> Result<()> {
    remove(dir, &app.id);
    let stem = stem(&app.id);
    let mut icon = "application-x-executable".to_owned();
    if let Some((png, w)) = png.and_then(|p| Some((p, icon::png_width(p)?))) {
        let size = SIZES.into_iter().find(|s| *s <= w).unwrap_or(32);
        let to = icon_file(dir, size, &stem);
        fs::create_dir_all(to.parent().unwrap())?;
        fs::write(to, png)?;
        icon = stem.clone();
    }
    let exe = app.executable.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default();
    let entry = format!("[Desktop Entry]\nType=Application\nName={}\nComment=Mac app, opened with Anyon\nExec={} run --from-menu {}\nIcon={icon}\nCategories={};\nStartupWMClass={}\n",
        text(&app.name), word(&program.to_string_lossy()), word(&app.id), category(bundle), text(&exe));
    fs::create_dir_all(dir.join("applications"))?;
    fs::write(dir.join("applications").join(stem + ".desktop"), entry)?;
    Ok(())
}

pub fn remove(dir: &Path, id: &str) {
    let stem = stem(id);
    let _ = fs::remove_file(dir.join("applications").join(format!("{stem}.desktop")));
    for s in SIZES { let _ = fs::remove_file(icon_file(dir, s, &stem)); }
}

fn icon_file(dir: &Path, size: u32, stem: &str) -> PathBuf {
    dir.join(format!("icons/hicolor/{size}x{size}/apps/{stem}.png"))
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn hostile_names_stay_inside_their_line_and_word() {
        assert_eq!(text("A\nExec=rm\t\\x"), "A Exec=rm \\\\x");
        // value unescape: \\ -> \ ; then word unescape: \" -> " , \$ -> $
        assert_eq!(word("a\"b$c%d\\"), "\"a\\\\\"b\\\\$c%%d\\\\\\\\\"");
        assert_eq!(stem("org.x-y_z"), "anyon-org.x-y_z");
        assert_ne!(stem("a b"), stem("a_b"));
        assert_ne!(stem("a b"), stem("a\u{e9}b"));
    }
}
