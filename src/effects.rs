#[cxx_qt::bridge]
pub mod ffi {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }
    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qproperty(QString, catalog)]
        #[qproperty(QString, error)]
        #[qproperty(bool, busy)]
        type Effects = super::EffectsRust;
        #[qinvokable]
        fn reload(self: Pin<&mut Self>);
    }
    impl cxx_qt::Threading for Effects {}
}
use cxx_qt::Threading;
use cxx_qt_lib::QString;
use std::pin::Pin;
pub struct EffectsRust {
    catalog: QString,
    error: QString,
    busy: bool,
}
impl Default for EffectsRust {
    fn default() -> Self {
        Self {
            catalog: QString::from("[]"),
            error: QString::default(),
            busy: false,
        }
    }
}
impl ffi::Effects {
    pub fn reload(mut self: Pin<&mut Self>) {
        if *self.busy() {
            return;
        }
        self.as_mut().set_busy(true);
        let qt_thread = self.qt_thread();
        std::thread::spawn(move || {
            let args: Vec<_> = std::env::args().collect();
            let storage = crate::presets::storage_dir(&args);
            let user = storage.join("effects");
            let mut errors = Vec::new();
            if let Err(e) = std::fs::create_dir_all(&user) {
                errors.push(format!("Cannot create effects folder: {e}"));
            }
            let bundled = std::env::var_os("VISUALS_BUILTIN_EFFECTS")
                .map(std::path::PathBuf::from)
                .unwrap_or_else(|| {
                    std::path::PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("effects")
                });
            let (effects, load_errors) =
                crate::effect_packages::discover(&[bundled, user], &storage.join("shader-cache"));
            errors.extend(load_errors);
            let json = serde_json::to_string(&effects).unwrap();
            let _ = qt_thread.queue(move |mut object| {
                object.as_mut().set_catalog(QString::from(&json));
                object.as_mut().set_error(QString::from(&errors.join("\n")));
                object.set_busy(false);
            });
        });
    }
}
