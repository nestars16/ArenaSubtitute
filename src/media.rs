//! Qt multimedia bindings and playback policy, implemented entirely in Rust.
//! The Qt library and CXX-Qt-generated bridge remain native dependencies.
#[cxx_qt::bridge]
pub mod ffi {
    unsafe extern "C++" {
        include!(<QtMultimedia/QVideoFrame>);
        type QVideoFrame;
        #[rust_name = "is_valid"]
        fn isValid(self: &QVideoFrame) -> bool;
        include!("cxx-qt-lib/qurl.h");
        type QUrl = cxx_qt_lib::QUrl;
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
        include!("cxx-qt-lib/qcoreapplication.h");
        type QCoreApplication;
        #[Self = "QCoreApplication"]
        fn exit(code: i32);
    }

    unsafe extern "C++Qt" {
        include!(<QtMultimedia/QMediaPlayer>);
        #[qobject]
        type QMediaPlayer;
        fn play(self: Pin<&mut QMediaPlayer>);
        fn pause(self: Pin<&mut QMediaPlayer>);
        fn stop(self: Pin<&mut QMediaPlayer>);
        #[rust_name = "is_playing"]
        fn isPlaying(self: &QMediaPlayer) -> bool;
        #[rust_name = "set_source"]
        fn setSource(self: Pin<&mut QMediaPlayer>, source: &QUrl);
        #[rust_name = "set_loops"]
        fn setLoops(self: Pin<&mut QMediaPlayer>, loops: i32);

        include!(<QtMultimedia/QVideoSink>);
        #[qobject]
        type QVideoSink;
        #[rust_name = "set_video_frame"]
        fn setVideoFrame(self: Pin<&mut QVideoSink>, frame: &QVideoFrame);
    }

    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[base = QMediaPlayer]
        #[qproperty(bool, loaded)]
        #[qproperty(QString, failure)]
        type MediaEngine = super::MediaEngineRust;
        #[qinvokable]
        fn play_clip(self: Pin<&mut MediaEngine>, source: &QUrl);
        #[qinvokable]
        fn toggle_pause(self: Pin<&mut MediaEngine>);
        #[qinvokable]
        fn restart(self: Pin<&mut MediaEngine>);
        #[qinvokable]
        fn clear(self: Pin<&mut MediaEngine>);

        #[qobject]
        #[qml_element]
        #[base = QVideoSink]
        type FrameRouter = super::FrameRouterRust;
        #[qinvokable]
        unsafe fn forward(
            self: Pin<&mut FrameRouter>,
            frame: &QVideoFrame,
            target: *mut QVideoSink,
        ) -> bool;
    }
}

use cxx_qt::casting::Upcast;
use cxx_qt_lib::{QString, QUrl};
use std::pin::Pin;

#[derive(Default)]
pub struct MediaEngineRust {
    loaded: bool,
    failure: QString,
}

impl ffi::MediaEngine {
    pub fn play_clip(mut self: Pin<&mut Self>, source: &QUrl) {
        self.as_mut().clear();
        match crate::library::clip_from_url(&source.to_string().to_string()) {
            Ok(_) => {
                self.as_mut().set_loaded(true);
                let mut player: Pin<&mut ffi::QMediaPlayer> = self.upcast_pin();
                player.as_mut().set_loops(-1);
                player.as_mut().set_source(source);
                player.play();
            }
            Err(error) => self.set_failure(QString::from(&error)),
        }
    }

    pub fn toggle_pause(self: Pin<&mut Self>) {
        if !*self.loaded() {
            return;
        }
        let player: Pin<&mut ffi::QMediaPlayer> = self.upcast_pin();
        if player.is_playing() {
            player.pause();
        } else {
            player.play();
        }
    }

    pub fn restart(self: Pin<&mut Self>) {
        if !*self.loaded() {
            return;
        }
        let mut player: Pin<&mut ffi::QMediaPlayer> = self.upcast_pin();
        player.as_mut().stop();
        player.play();
    }

    pub fn clear(mut self: Pin<&mut Self>) {
        self.as_mut().set_loaded(false);
        self.as_mut().set_failure(QString::default());
        let mut player: Pin<&mut ffi::QMediaPlayer> = self.upcast_pin();
        player.as_mut().stop();
        player.set_source(&QUrl::default());
    }
}

#[derive(Default)]
pub struct FrameRouterRust;

impl ffi::FrameRouter {
    /// Sends the same decoded frame to a QML VideoOutput. No pointer is retained.
    ///
    /// # Safety
    /// `target` must be null or a live QVideoSink on the calling GUI thread.
    /// QML passes its owned VideoOutput.videoSink synchronously.
    pub unsafe fn forward(
        self: Pin<&mut Self>,
        frame: &ffi::QVideoFrame,
        target: *mut ffi::QVideoSink,
    ) -> bool {
        if target.is_null() || !frame.is_valid() {
            return false;
        }
        // SAFETY: QML owns the target for this synchronous call; QObject addresses
        // are stable. We neither store the pointer nor access it from a worker.
        unsafe {
            Pin::new_unchecked(&mut *target).set_video_frame(frame);
        }
        true
    }
}
