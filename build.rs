use cxx_qt_build::{CxxQtBuilder, QmlModule};

fn main() {
    CxxQtBuilder::new_qml_module(QmlModule::new("Arena").qml_files([
        "qml/Main.qml",
        "qml/EffectPass.qml",
        "qml/EffectsVideo.qml",
        "qml/EffectsPanel.qml",
        "qml/AppSlider.qml",
        "qml/AppSwitch.qml",
        "qml/ImportDialog.qml",
        "qml/OutputWindow.qml",
        "qml/Theme.qml",
        "qml/AppIcon.qml",
        "qml/AppButton.qml",
        "qml/AppComboBox.qml",
        "qml/AppLabel.qml",
    ]))
    .qrc("transitions/transitions.qrc")
    .files(["src/bridge.rs", "src/media.rs", "src/effects.rs"])
    .qt_module("Network")
    .qt_module("Quick")
    .qt_module("Multimedia")
    .build();
}
