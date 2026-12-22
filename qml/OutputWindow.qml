import QtQuick
import QtMultimedia

Window {
    id: output
    property string targetScreenName: ""
    signal dismissed()
    signal fullscreenPreference(bool fullscreen)
    property alias videoSink: video.videoSink
    property alias captureItem: composition
    property var effects: []
    property real clockTime: 0
    property string shaderError: video.shaderError
    property bool hasFrame: false
    property int presentedFrames: 0
    onFrameSwapped: {
        presentedFrames++
        if (transitionActive && transitionFrames < 2) transitionFrames++
    }
    property int transitionFrames: 0
    property int transitionStyle: 0
    onTransitionActiveChanged: {
        transitionFrames = 0
        if (!transitionActive) incomingEffects = []
    }
    property bool blackout: false
    property real transitionProgress: 0
    property bool transitionActive: false
    property var incomingEffects: []
    property int incomingFitMode: VideoOutput.PreserveAspectFit
    property alias incomingSink: incoming.videoSink
    property bool incomingReady: incoming.shaderReady && transitionFrames >= 2 && blend.status !== ShaderEffect.Error
    property string incomingError: incoming.shaderError || (blend.status === ShaderEffect.Error ? blend.log : "")
    property bool liveReady: video.shaderReady
    property int fitMode: VideoOutput.PreserveAspectFit
    title: "Output"
    transientParent: null
    width: 960
    height: 540
    color: "black"
    // This is the only window that owns fullscreen operations. The control
    // window merely routes its button/shortcut to these methods.
    function present(fullscreen) {
        showNormal()
        if (fullscreen) fullscreenDelay.restart()
    }
    function restoreWindow() {
        fullscreenDelay.stop()
        fullscreenPreference(false)
        showNormal()
    }
    function toggleFullscreen() {
        if (visibility === Window.FullScreen || fullscreenDelay.running) restoreWindow()
        else { fullscreenPreference(true); fullscreenDelay.restart() }
    }
    Timer {
        id: fullscreenDelay
        interval: 180
        onTriggered: {
            if (output.visible && Qt.application.screens.some(s => s.name === output.targetScreenName))
                output.showFullScreen()
        }
    }
    Item {
        id: composition
        anchors.fill: parent
        Rectangle {
            id: outgoingCanvas
            anchors.fill: parent
            color: "black"
            visible: !output.blackout && output.hasFrame
            EffectsVideo {
                id: video
                objectName: "outputVideo"
                anchors.fill: parent
                fillMode: output.fitMode
                effects: output.effects
                clockTime: output.clockTime
            }
        }
        Rectangle {
            id: incomingCanvas
            anchors.fill: parent
            color: "black"
            visible: false
            EffectsVideo {
                id: incoming
                anchors.fill: parent
                effects: output.incomingEffects
                fillMode: output.incomingFitMode
                clockTime: output.clockTime
            }
        }
        ShaderEffectSource {
            id: fromTexture
            sourceItem: output.transitionActive ? outgoingCanvas : null
            hideSource: output.transitionActive && !output.blackout
            visible: false
            live: true
        }
        ShaderEffectSource {
            id: toTexture
            sourceItem: output.transitionActive ? incomingCanvas : null
            hideSource: true
            visible: false
            live: true
        }
        ShaderEffect {
            id: blend
            anchors.fill: parent
            visible: output.transitionActive && !output.blackout
            property variant outgoing: fromTexture
            property variant incoming: toTexture
            property real progress: output.transitionProgress
            property real style: output.transitionStyle
            property size resolution: Qt.size(width, height)
            fragmentShader: "qrc:/transitions/blend.frag.qsb"
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: output.visibility === Window.FullScreen ? Qt.BlankCursor : Qt.ArrowCursor
        onDoubleClicked: output.toggleFullscreen()
    }
    Shortcut { sequence: "Escape"; onActivated: output.restoreWindow() }
    Shortcut { sequence: "F11"; onActivated: output.toggleFullscreen() }
    onVisibleChanged: if (!visible) fullscreenDelay.stop()
    onClosing: close => { close.accepted = false; fullscreenDelay.stop(); dismissed() }
}
