//! The app's own icon: the best PNG inside its .icns file.
use std::fs;
use std::path::{Path, PathBuf};

/// Big enough for a sharp tile at 2x, and a size every app menu knows.
const WANTED: u32 = 256;

/// None when the bundle has no .icns, or one without PNG pictures (icons kept only in Assets.car, or in pre-2009 formats).
pub fn from_bundle(bundle: &Path) -> Option<Vec<u8>> {
    let res = bundle.join("Contents/Resources");
    let info = plist::Value::from_file(bundle.join("Contents/Info.plist")).ok()?;
    let names = ["CFBundleIconFile", "CFBundleIconName"].iter()
        .filter_map(|k| info.as_dictionary()?.get(k)?.as_string()).chain(["AppIcon"]);
    let png = names.filter_map(|n| icns(&res, n)).filter_map(|f| {
        if fs::metadata(&f).ok()?.len() > 64 << 20 { return None }
        best_png(&fs::read(f).ok()?).map(<[u8]>::to_vec)
    }).next();
    png
}

/// The name comes from the app, so only its last part counts: it cannot point outside the bundle.
fn icns(res: &Path, name: &str) -> Option<PathBuf> {
    let name = Path::new(name).file_name()?.to_str()?;
    [name.to_owned(), format!("{name}.icns")].iter().map(|n| res.join(n)).find(|p| p.is_file())
}

/// The smallest square PNG of at least WANTED pixels, else the largest there is.
fn best_png(icns: &[u8]) -> Option<&[u8]> {
    if icns.get(..4)? != b"icns" { return None }
    let (mut at, mut found) = (8usize, vec![]);
    while let Some(head) = icns.get(at..at + 8) {
        let len = u32::from_be_bytes(head[4..8].try_into().unwrap()) as usize;
        if len < 8 { break }
        let Some(body) = icns.get(at + 8..at.saturating_add(len)) else { break };
        if let Some(w) = png_width(body) { found.push((w, body)) }
        at += len;
    }
    found.sort_by_key(|(w, _)| if *w >= WANTED { (0, *w) } else { (1, u32::MAX - w) });
    found.first().map(|(_, b)| *b)
}

pub fn png_width(b: &[u8]) -> Option<u32> {
    if b.get(..8)? != b"\x89PNG\r\n\x1a\n" || b.get(12..16)? != b"IHDR" { return None }
    let n = |o: usize| b.get(o..o + 4).map(|x| u32::from_be_bytes(x.try_into().unwrap()));
    let (w, h) = (n(16)?, n(20)?);
    (w == h && w > 0 && w <= 2048).then_some(w)
}

#[cfg(test)]
pub mod tests {
    use super::*;
    pub fn png(size: u32) -> Vec<u8> {
        let mut p = b"\x89PNG\r\n\x1a\n\0\0\0\x0dIHDR".to_vec();
        p.extend(size.to_be_bytes()); p.extend(size.to_be_bytes()); p.extend([8, 6, 0, 0, 0]);
        p
    }
    pub fn icns_of(entries: &[(&[u8; 4], Vec<u8>)]) -> Vec<u8> {
        let mut b = b"icns\0\0\0\0".to_vec();
        for (t, d) in entries { b.extend(*t); b.extend((d.len() as u32 + 8).to_be_bytes()); b.extend(d) }
        b
    }
    #[test]
    fn picks_the_size_nearest_to_what_is_shown() {
        let old = (b"ic04", b"ARGB....".to_vec());
        let f = icns_of(&[old.clone(), (b"ic10", png(1024)), (b"ic07", png(128)), (b"ic08", png(256)), (b"ic09", png(512))]);
        assert_eq!(png_width(best_png(&f).unwrap()), Some(256));
        assert_eq!(png_width(best_png(&icns_of(&[(b"ic11", png(32)), (b"ic07", png(128))])).unwrap()), Some(128));
        assert_eq!(png_width(best_png(&icns_of(&[(b"ic10", png(1024)), (b"ic09", png(512))])).unwrap()), Some(512));
        assert!(best_png(&icns_of(&[old])).is_none());
    }
    #[test]
    fn survives_damaged_files() {
        let whole = icns_of(&[(b"ic07", png(128)), (b"ic08", png(256))]);
        for n in 0..whole.len() { let _ = best_png(&whole[..n]); }
        let mut huge = whole.clone(); huge[12..16].copy_from_slice(&u32::MAX.to_be_bytes());
        assert!(best_png(&huge).is_none());
        let mut zero = whole; zero[12..16].fill(0);
        assert!(best_png(&zero).is_none());
    }
}
