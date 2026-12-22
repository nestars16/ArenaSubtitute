#[cxx_qt::bridge]
pub mod ffi {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qproperty(QString, entries)]
        #[qproperty(QString, folders)]
        #[qproperty(QString, browser)]
        #[qproperty(QString, error)]
        #[qproperty(QString, smoke_source)]
        #[qproperty(QString, smoke_other)]
        #[qproperty(bool, smoke_enabled)]
        #[qproperty(QString, startup_folder)]
        type MediaBin = super::MediaBinRust;

        #[qinvokable]
        fn browse(self: Pin<&mut Self>, path: &QString);
        #[qinvokable]
        fn save_folder(self: Pin<&mut Self>, path: &QString);
        #[qinvokable]
        fn forget_folder(self: Pin<&mut Self>, url: &QString);
        #[qinvokable]
        fn import_clip(self: Pin<&mut Self>, url: &QString);
        #[qinvokable]
        fn remove_clip(self: Pin<&mut Self>, url: &QString);
        #[qinvokable]
        fn import_folder(self: Pin<&mut Self>, url: &QString);
    }
    impl cxx_qt::Threading for MediaBin {}
}

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;
use std::pin::Pin;

pub struct MediaBinRust {
    entries: QString,
    folders: QString,
    browser: QString,
    storage: std::path::PathBuf,
    error: QString,
    clips: Vec<crate::library::Clip>,
    smoke_source: QString,
    smoke_other: QString,
    smoke_enabled: bool,
    startup_folder: QString,
}

impl Default for MediaBinRust {
    fn default() -> Self {
        let args: Vec<_> = std::env::args().collect();
        let smoke_index = args.iter().position(|arg| arg == "--smoke-test");
        let source = smoke_index
            .and_then(|i| args.get(i + 1))
            .and_then(|path| url::Url::from_file_path(path).ok())
            .map(|url| url.to_string())
            .unwrap_or_default();
        let storage = crate::presets::storage_dir(&args);
        let saved = crate::presets::load(&storage);
        let load_error = saved.as_ref().err().cloned().unwrap_or_default();
        Self {
            folders: QString::from(&serde_json::to_string(&saved.unwrap_or_default()).unwrap()),
            browser: QString::from("{}"),
            storage,
            entries: QString::from("[]"),
            error: QString::from(&load_error),
            clips: Vec::new(),
            smoke_source: QString::from(&source),
            smoke_other: QString::from(
                &args
                    .iter()
                    .position(|a| a == "--smoke-other")
                    .and_then(|i| args.get(i + 1))
                    .and_then(|p| url::Url::from_file_path(p).ok())
                    .map(|u| u.to_string())
                    .unwrap_or_default(),
            ),
            smoke_enabled: smoke_index.is_some(),
            startup_folder: QString::from(
                &args
                    .iter()
                    .position(|arg| arg == "--media-dir")
                    .and_then(|i| args.get(i + 1))
                    .and_then(|path| url::Url::from_file_path(path).ok())
                    .map(|url| url.to_string())
                    .unwrap_or_default(),
            ),
        }
    }
}

impl ffi::MediaBin {
    pub fn browse(mut self: Pin<&mut Self>, path: &QString) {
        match crate::presets::browse(&path.to_string()) {
            Ok(json) => {
                self.as_mut().set_browser(QString::from(&json));
                self.set_error(QString::default());
            }
            Err(error) => self.set_error(QString::from(&error)),
        }
    }
    pub fn save_folder(mut self: Pin<&mut Self>, path: &QString) {
        let result = (|| {
            let folder = crate::presets::folder(&path.to_string())?;
            let mut folders: Vec<crate::presets::Folder> =
                serde_json::from_str(&self.folders().to_string()).map_err(|e| e.to_string())?;
            if !folders.iter().any(|f| f.url == folder.url) {
                folders.push(folder);
            }
            crate::presets::save(&self.rust().storage, &folders)?;
            Ok::<_, String>(serde_json::to_string(&folders).unwrap())
        })();
        match result {
            Ok(json) => {
                self.as_mut().set_folders(QString::from(&json));
                self.set_error(QString::default());
            }
            Err(e) => self.set_error(QString::from(&e)),
        }
    }
    pub fn forget_folder(self: Pin<&mut Self>, url: &QString) {
        let mut folders: Vec<crate::presets::Folder> =
            serde_json::from_str(&self.folders().to_string()).unwrap_or_default();
        folders.retain(|f| f.url != url.to_string());
        match crate::presets::save(&self.rust().storage, &folders) {
            Ok(()) => self.set_folders(QString::from(&serde_json::to_string(&folders).unwrap())),
            Err(e) => self.set_error(QString::from(&e)),
        }
    }

    pub fn import_folder(mut self: Pin<&mut Self>, value: &QString) {
        match crate::library::folder_clips(&value.to_string()) {
            Ok(urls) => {
                let mut rejected = 0;
                for url in urls {
                    self.as_mut().import_clip(&QString::from(&url));
                    if !self.error().to_string().is_empty() {
                        rejected += 1;
                    }
                }
                if rejected > 0 {
                    self.set_error(QString::from(&format!(
                        "Skipped {rejected} unreadable media file(s). Download or copy them again."
                    )));
                }
            }
            Err(error) => self.set_error(QString::from(&error)),
        }
    }

    pub fn import_clip(mut self: Pin<&mut Self>, url: &QString) {
        match crate::library::clip_from_url(&url.to_string()) {
            Ok(clip) => {
                if !self.rust().clips.iter().any(|c| c.url == clip.url) {
                    let clip_url = clip.url.clone();
                    self.as_mut().rust_mut().clips.push(clip);
                    let json = serde_json::to_string(&self.rust().clips).unwrap();
                    self.as_mut().set_entries(QString::from(&json));
                    let qt_thread = self.qt_thread();
                    crate::thumbnails::enqueue(move || {
                        if let Some(thumbnail) = crate::thumbnails::generate(&clip_url) {
                            let _ = qt_thread.queue(move |mut bin| {
                                if let Some(clip) = bin
                                    .as_mut()
                                    .rust_mut()
                                    .clips
                                    .iter_mut()
                                    .find(|c| c.url == clip_url)
                                {
                                    clip.thumbnail = thumbnail;
                                    let json = serde_json::to_string(&bin.rust().clips).unwrap();
                                    bin.set_entries(QString::from(&json));
                                }
                            });
                        }
                    });
                }
                self.set_error(QString::default());
            }
            Err(error) => self.set_error(QString::from(&error)),
        }
    }

    pub fn remove_clip(mut self: Pin<&mut Self>, url: &QString) {
        let url = url.to_string();
        self.as_mut()
            .rust_mut()
            .clips
            .retain(|clip| clip.url != url);
        let json = serde_json::to_string(&self.rust().clips).unwrap();
        self.set_entries(QString::from(&json));
    }
}
