use super::{check_guard, regular_file};
use anyhow::Result;
use std::{
    ffi::{OsStr, OsString},
    fs::{self, File},
    path::Path,
    time::SystemTime,
};

pub(super) struct RemoteDir<'a> {
    path: &'a Path,
    #[cfg(target_os = "macos")]
    anchored: Option<File>,
}

#[cfg(unix)]
type Identity = (u64, u64, i64, i64);
#[cfg(not(unix))]
type Identity = ();
type InventoryEntry = (u64, Option<SystemTime>, bool, Identity);

impl<'a> RemoteDir<'a> {
    pub(super) fn open(path: &'a Path) -> Result<Self> {
        check_guard()?;
        Ok(Self {
            path,
            #[cfg(target_os = "macos")]
            anchored: super::SYNC_GUARD
                .with(|slot| slot.borrow().is_some())
                .then(|| super::guard_dir(path))
                .transpose()?,
        })
    }

    pub(super) fn names(&self) -> Result<Vec<OsString>> {
        #[cfg(target_os = "macos")]
        if let Some(dir) = &self.anchored {
            return mac::names(dir);
        }
        fs::read_dir(self.path)?
            .map(|entry| Ok(entry?.file_name()))
            .collect()
    }

    pub(super) fn file(&self, name: &OsStr) -> Result<File> {
        anyhow::ensure!(
            !name.is_empty() && Path::new(name).file_name() == Some(name),
            "invalid replica entry name"
        );
        #[cfg(target_os = "macos")]
        if let Some(dir) = &self.anchored {
            return mac::file(dir, name);
        }
        regular_file(&self.path.join(name))
    }

    pub(super) fn inventory_entry(&self, name: &OsStr) -> Result<InventoryEntry> {
        #[cfg(target_os = "macos")]
        if let Some(dir) = &self.anchored {
            return mac::inventory_entry(dir, name);
        }
        let metadata = fs::symlink_metadata(self.path.join(name))?;
        #[cfg(unix)]
        let identity = {
            use std::os::unix::fs::MetadataExt;
            (
                metadata.dev(),
                metadata.ino(),
                metadata.ctime(),
                metadata.ctime_nsec(),
            )
        };
        #[cfg(not(unix))]
        let identity = ();
        Ok((
            metadata.len(),
            metadata.modified().ok(),
            metadata.is_file(),
            identity,
        ))
    }
}

#[cfg(target_os = "macos")]
mod mac {
    use super::*;
    use anyhow::ensure;
    use std::{
        ffi::{CStr, CString},
        io,
        mem::MaybeUninit,
        os::{
            fd::{AsRawFd, FromRawFd, IntoRawFd},
            unix::ffi::OsStrExt,
        },
        ptr::NonNull,
        time::{Duration, UNIX_EPOCH},
    };

    struct DirectoryStream(NonNull<libc::DIR>);

    impl Drop for DirectoryStream {
        fn drop(&mut self) {
            unsafe { libc::closedir(self.0.as_ptr()) };
        }
    }

    pub(super) fn names(dir: &File) -> Result<Vec<OsString>> {
        // Open a fresh description so the directory cursor stays local to this scan.
        let scan = open_at(dir, c".", libc::O_DIRECTORY)?;
        let ptr = unsafe { libc::fdopendir(scan.as_raw_fd()) };
        let stream = DirectoryStream(NonNull::new(ptr).ok_or_else(io::Error::last_os_error)?);
        let _ = scan.into_raw_fd(); // closedir owns the descriptor after a successful fdopendir.
        let mut names = Vec::new();
        loop {
            let entry = unsafe {
                *libc::__error() = 0;
                libc::readdir(stream.0.as_ptr())
            };
            if entry.is_null() {
                let error = io::Error::last_os_error();
                if error.raw_os_error() == Some(0) {
                    return Ok(names);
                }
                return Err(error.into());
            }
            let name = unsafe { CStr::from_ptr((*entry).d_name.as_ptr()) }.to_bytes();
            if !matches!(name, b"." | b"..") {
                names.push(OsStr::from_bytes(name).to_owned());
            }
        }
    }

    fn open_at(dir: &File, name: &CStr, flags: libc::c_int) -> io::Result<File> {
        let fd = unsafe {
            libc::openat(
                dir.as_raw_fd(),
                name.as_ptr(),
                libc::O_RDONLY | libc::O_NOFOLLOW | libc::O_CLOEXEC | flags,
            )
        };
        if fd < 0 {
            return Err(io::Error::last_os_error());
        }
        Ok(unsafe { File::from_raw_fd(fd) })
    }

    pub(super) fn file(dir: &File, name: &OsStr) -> Result<File> {
        let name = CString::new(name.as_bytes())?;
        let file = open_at(dir, &name, libc::O_NONBLOCK)?;
        ensure!(
            file.metadata()?.is_file(),
            "expected a regular replica file"
        );
        Ok(file)
    }

    pub(super) fn inventory_entry(dir: &File, name: &OsStr) -> Result<InventoryEntry> {
        let name = CString::new(name.as_bytes())?;
        let mut stat = MaybeUninit::<libc::stat>::uninit();
        if unsafe {
            libc::fstatat(
                dir.as_raw_fd(),
                name.as_ptr(),
                stat.as_mut_ptr(),
                libc::AT_SYMLINK_NOFOLLOW,
            )
        } != 0
        {
            return Err(io::Error::last_os_error().into());
        }
        let stat = unsafe { stat.assume_init() };
        let duration = Duration::new(stat.st_mtime.unsigned_abs(), 0);
        let seconds = if stat.st_mtime < 0 {
            UNIX_EPOCH.checked_sub(duration)
        } else {
            UNIX_EPOCH.checked_add(duration)
        };
        let modified = seconds
            .and_then(|time| time.checked_add(Duration::from_nanos(stat.st_mtime_nsec as u64)));
        Ok((
            stat.st_size as u64,
            modified,
            stat.st_mode & libc::S_IFMT == libc::S_IFREG,
            (
                stat.st_dev as u64,
                stat.st_ino,
                stat.st_ctime,
                stat.st_ctime_nsec,
            ),
        ))
    }
}
