//! Which files and links an app says it opens, as the desktop's MIME types. An app is only listed for a type where that cannot
//! make it the default program in place of another one: desktops without a choice of the user's take the first program they find.
use std::collections::{BTreeMap, BTreeSet};
use std::fs;
use std::path::{Path, PathBuf};

/// Apple's names for common kinds of files, for apps that give no file extensions.
const KINDS: [(&str, &[&str]); 17] = [
    ("public.plain-text", &["text/plain"]), ("public.text", &["text/plain"]), ("public.utf8-plain-text", &["text/plain"]),
    ("public.folder", &["inode/directory"]), ("public.html", &["text/html"]), ("public.json", &["application/json"]),
    ("public.xml", &["application/xml"]), ("public.png", &["image/png"]), ("public.jpeg", &["image/jpeg"]), ("public.tiff", &["image/tiff"]),
    ("public.svg-image", &["image/svg+xml"]), ("com.adobe.pdf", &["application/pdf"]), ("public.mp3", &["audio/mpeg"]),
    ("public.mpeg-4", &["video/mp4"]), ("com.apple.quicktime-movie", &["video/quicktime"]), ("public.zip-archive", &["application/zip"]),
    ("net.daringfireball.markdown", &["text/markdown"]),
];

/// The "MimeType=" line of the app's menu entry, or nothing.
pub fn line(bundle: &Path) -> String {
    let Some(info) = plist::Value::from_file(bundle.join("Contents/Info.plist")).ok().and_then(|v| v.into_dictionary()) else { return String::new() };
    let var = |k: &str| std::env::var(k).ok().filter(|v| !v.is_empty());
    let home = PathBuf::from(var("HOME").unwrap_or_default());
    let mut data = vec![var("XDG_DATA_HOME").map_or(home.join(".local/share"), PathBuf::from)];
    data.extend(var("XDG_DATA_DIRS").unwrap_or("/usr/local/share:/usr/share".into()).split(':').map(PathBuf::from));
    let config = var("XDG_CONFIG_HOME").map_or(home.join(".config"), PathBuf::from);
    let globs: String = data.iter().rev().filter_map(|d| fs::read_to_string(d.join("mime/globs2")).ok()).collect();
    let mut taken = Taken::read(&data, &config);
    for d in &data { taken.kinds(&fs::read_to_string(d.join("mime/subclasses")).unwrap_or_default()) }
    let types: Vec<String> = declared(&info, &extensions(&globs)).into_iter().filter(|t| taken.allows(t)).collect();
    if types.is_empty() { String::new() } else { format!("MimeType={};\n", types.join(";")) }
}

fn extensions(globs: &str) -> BTreeMap<String, String> {
    let mut best = BTreeMap::<String, (u32, String)>::new();
    for l in globs.lines() {
        let mut p = l.splitn(4, ':');
        let (Some(Ok(weight)), Some(kind), Some(Some(ext))) = (p.next().map(str::parse), p.next(), p.next().map(|g| g.strip_prefix("*."))) else { continue };
        let old = best.entry(ext.to_lowercase()).or_default();
        if weight >= old.0 { *old = (weight, kind.to_owned()) }
    }
    best.into_iter().map(|(e, (_, k))| (e, k)).collect()
}

fn declared(info: &plist::Dictionary, extensions: &BTreeMap<String, String>) -> BTreeSet<String> {
    type D = plist::Dictionary;
    let dicts = |d: &D, k: &str| -> Vec<D> { d.get(k).and_then(|v| v.as_array()).into_iter().flatten().filter_map(|v| v.as_dictionary().cloned()).collect() };
    // one text or a list of them
    let texts = |d: &D, k: &str| -> Vec<String> {
        d.get(k).map(|v| v.as_array().map_or(vec![v], |a| a.iter().collect())).into_iter().flatten().filter_map(|v| v.as_string().map(str::to_lowercase)).collect()
    };
    // the app's own names for kinds of files, and the extensions they stand for
    let mut own = BTreeMap::<String, Vec<String>>::new();
    for t in ["UTExportedTypeDeclarations", "UTImportedTypeDeclarations"].iter().flat_map(|k| dicts(info, k)) {
        let tags = t.get("UTTypeTagSpecification").and_then(|v| v.as_dictionary()).map(|d| texts(d, "public.filename-extension")).unwrap_or_default();
        for name in texts(&t, "UTTypeIdentifier") { own.entry(name).or_default().extend(tags.clone()) }
    }
    let mut found = BTreeSet::new();
    for d in dicts(info, "CFBundleDocumentTypes") {
        if texts(&d, "CFBundleTypeRole").iter().any(|r| r == "none") { continue }
        let kinds = texts(&d, "LSItemContentTypes");
        let mut exts = texts(&d, "CFBundleTypeExtensions");
        for k in &kinds {
            exts.extend(own.get(k).cloned().unwrap_or_default());
            if let Some((_, m)) = KINDS.iter().find(|(name, _)| name == k) { found.extend(m.iter().map(|m| m.to_string())) }
        }
        found.extend(exts.iter().filter_map(|e| extensions.get(e.trim_start_matches('.')).cloned()));
    }
    for scheme in dicts(info, "CFBundleURLTypes").iter().flat_map(|d| texts(d, "CFBundleURLSchemes")) {
        let plain = scheme.starts_with(|c: char| c.is_ascii_alphabetic()) && scheme.chars().all(|c| c.is_ascii_alphanumeric() || "+-.".contains(c));
        if plain && scheme != "file" { found.insert(format!("x-scheme-handler/{scheme}")); }
    }
    found.retain(|t| t != "application/octet-stream" && !t.contains(';'));
    found
}

/// What the desktop opens already.
#[derive(Default)]
struct Taken {
    /// Types with a default that the user or the system has set, which stays whatever is added.
    set: BTreeSet<String>,
    /// Types that some program is listed for.
    listed: BTreeSet<String>,
    /// The more general types of a type: what opens those opens it too, as a text editor does a Perl script.
    general: BTreeMap<String, Vec<String>>,
}

impl Taken {
    fn read(data: &[PathBuf], config: &Path) -> Self {
        let mut t = Self::default();
        let system = std::env::var("XDG_CONFIG_DIRS").ok().filter(|v| !v.is_empty()).unwrap_or("/etc/xdg".into());
        for dir in std::iter::once(config.to_path_buf()).chain(system.split(':').map(PathBuf::from)).chain(data.iter().map(|d| d.join("applications"))) {
            t.defaults(&fs::read_to_string(dir.join("mimeapps.list")).unwrap_or_default());
        }
        for dir in data { t.cache(&fs::read_to_string(dir.join("applications/mimeinfo.cache")).unwrap_or_default()) }
        t
    }
    fn defaults(&mut self, text: &str) {
        let mut inside = false;
        for l in text.lines() {
            if l.starts_with('[') { inside = l.trim() == "[Default Applications]" }
            // a default of ours would go with the app, so it does not count
            else if let (true, Some((t, p))) = (inside, l.split_once('=')) { if others(p) { self.set.insert(t.trim().into()); } }
        }
    }
    fn cache(&mut self, text: &str) {
        self.listed.extend(text.lines().filter_map(|l| l.split_once('=')).filter(|(_, p)| others(p)).map(|(t, _)| t.trim().to_owned()));
    }
    fn kinds(&mut self, text: &str) {
        for (t, g) in text.lines().filter_map(|l| l.split_once(' ')) { self.general.entry(t.into()).or_default().push(g.trim().into()) }
    }
    fn allows(&self, t: &str) -> bool { self.set.contains(t) || !self.opened(t, 8) }
    fn opened(&self, t: &str, depth: u32) -> bool {
        self.listed.contains(t) || self.set.contains(t) || (t.starts_with("text/") && t != "text/plain" && self.opened("text/plain", 0))
            || depth > 0 && self.general.get(t).into_iter().flatten().any(|g| g != "application/octet-stream" && self.opened(g, depth - 1))
    }
}

fn others(programs: &str) -> bool { programs.split(';').any(|p| !p.trim().is_empty() && !p.trim().starts_with("anyon-")) }

#[cfg(test)]
mod tests {
    use super::*;
    const INFO: &str = r#"<?xml version="1.0"?><plist version="1.0"><dict>
      <key>CFBundleDocumentTypes</key><array>
        <dict><key>CFBundleTypeExtensions</key><array><string>MKV</string><string>*</string><string>nosuch</string></array></dict>
        <dict><key>LSItemContentTypes</key><array><string>org.demo.project</string><string>public.plain-text</string><string>public.data</string></array></dict>
        <dict><key>CFBundleTypeRole</key><string>None</string><key>CFBundleTypeExtensions</key><array><string>png</string></array></dict></array>
      <key>UTExportedTypeDeclarations</key><array><dict><key>UTTypeIdentifier</key><string>org.demo.project</string>
        <key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key><string>blend</string></dict></dict></array>
      <key>CFBundleURLTypes</key><array><dict><key>CFBundleURLSchemes</key><array><string>demo</string><string>file</string><string>bad;x</string></array></dict></array>
    </dict></plist>"#;
    #[test]
    fn finds_what_an_app_opens() {
        let info = plist::Value::from_reader(std::io::Cursor::new(INFO)).unwrap().into_dictionary().unwrap();
        let globs = "# comment\n50:video/x-matroska:*.mkv\n40:video/other:*.mkv\n50:application/x-blender:*.blend\n50:image/png:*.png\n";
        let found: Vec<_> = declared(&info, &extensions(globs)).into_iter().collect();
        assert_eq!(found, ["application/x-blender", "text/plain", "video/x-matroska", "x-scheme-handler/demo"]);
    }
    #[test]
    fn never_becomes_the_default_in_place_of_another_program() {
        let mut t = Taken::default();
        t.cache("[MIME Cache]\nvideo/mp4=vlc.desktop;\nx-scheme-handler/http=firefox.desktop;\nx-scheme-handler/demo=anyon-org.demo.desktop;\n");
        t.defaults("[Added Associations]\nvideo/mp4=mpv.desktop\n[Default Applications]\nx-scheme-handler/http=firefox.desktop\n");
        assert!(!t.allows("video/mp4")); // no default set: the first one listed is it
        assert!(t.allows("x-scheme-handler/http")); // the user's choice stays
        assert!(t.allows("x-scheme-handler/demo") && t.allows("application/x-new")); // nobody else
        t.cache("text/plain=kate.desktop;\n");
        t.kinds("application/x-perl application/x-executable\napplication/x-perl text/plain\napplication/x-new application/octet-stream\n");
        assert!(!t.allows("application/x-perl") && !t.allows("text/x-go")); // the text editor opens them
        assert!(t.allows("application/x-new"));
    }
}
