mod bridge;
mod effect_packages;
mod effects;
mod library;
mod media;
mod presets;
mod thumbnails;

use cxx_qt::casting::Upcast;
use cxx_qt_lib::{QGuiApplication, QQmlApplicationEngine, QQmlEngine, QUrl};
use std::pin::Pin;

fn main() {
    let mut app = QGuiApplication::new();
    let mut engine = QQmlApplicationEngine::new();
    engine
        .pin_mut()
        .on_object_creation_failed(|_, _| {
            // Loading happens before exec(), so exit the process on startup failure.
            std::process::exit(1);
        })
        .release();
    {
        let mut base: Pin<&mut QQmlEngine> = engine.pin_mut().upcast_pin();
        base.as_mut()
            .on_quit(|_| media::ffi::QCoreApplication::exit(0))
            .release();
        base.on_exit(|_, code| media::ffi::QCoreApplication::exit(code))
            .release();
    }
    engine
        .pin_mut()
        .load(&QUrl::from("qrc:/qt/qml/Arena/qml/Main.qml"));
    let code = app.pin_mut().exec();
    drop(engine);
    drop(app);
    std::process::exit(code);
}
