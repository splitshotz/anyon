//! File locks that end with the process holding them, so a crash never leaves anything "running" or "installing".
use anyhow::{Context, Result};
use std::fs::{File, OpenOptions};
use std::os::fd::AsRawFd;
use std::path::Path;

/// Held until dropped. Child processes do not inherit it (Rust opens files close-on-exec).
pub struct Lock(#[allow(dead_code)] File);

fn call(f: &File, op: i32) -> std::io::Result<libc::flock> {
    let mut l: libc::flock = unsafe { std::mem::zeroed() };
    l.l_type = libc::F_WRLCK as _;
    l.l_whence = libc::SEEK_SET as _;
    if unsafe { libc::fcntl(f.as_raw_fd(), op, &mut l) } == 0 { Ok(l) } else { Err(std::io::Error::last_os_error()) }
}

fn open(path: &Path) -> Result<File> {
    OpenOptions::new().read(true).write(true).create(true).truncate(false).open(path).with_context(|| format!("cannot open {}", path.display()))
}

impl Lock {
    pub fn try_new(path: &Path) -> Result<Option<Lock>> {
        let f = open(path)?;
        match call(&f, libc::F_OFD_SETLK) {
            Ok(_) => Ok(Some(Lock(f))),
            Err(e) if matches!(e.raw_os_error(), Some(libc::EAGAIN | libc::EACCES)) => Ok(None),
            Err(e) => Err(e).context("cannot lock"),
        }
    }
    pub fn wait(path: &Path) -> Result<Lock> {
        let f = open(path)?;
        loop {
            match call(&f, libc::F_OFD_SETLKW) {
                Ok(_) => return Ok(Lock(f)),
                Err(e) if e.kind() == std::io::ErrorKind::Interrupted => {}
                Err(e) => return Err(e).context("cannot lock"),
            }
        }
    }
    /// Asks without taking the lock, so that looking never gets in the way of an app that is starting.
    pub fn is_held(path: &Path) -> bool {
        File::options().read(true).write(true).open(path).ok().and_then(|f| call(&f, libc::F_OFD_GETLK).ok())
            .is_some_and(|l| l.l_type != libc::F_UNLCK as libc::c_short)
    }
}
