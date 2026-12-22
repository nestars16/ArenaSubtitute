import QtQuick
import QtQuick.Window

Item {
    id: pass
    property var inputItem
    property var sourceTexture: null
    property bool hideInput: true
    property var spec
    property real clockTime: 0
    property string shaderError: shader.status === ShaderEffect.Error ? shader.log : ""
    // Qt 6.8 skips manager status updates on a shader-info cache hit.
    // A reused .qsb may stay Uncompiled even while rendering. The package has
    // already been compiled by qsb; wait for presentation and reject Error.
    property int presentedFrames: 0
    property bool shaderReady: presentedFrames >= 2 && shader.status !== ShaderEffect.Error
    Connections {
        target: pass.Window.window
        function onFrameSwapped() { if (pass.presentedFrames < 2) pass.presentedFrames++ }
    }
    ShaderEffectSource {
        id: captured
        anchors.fill: parent
        sourceItem: pass.sourceTexture ? null : pass.inputItem
        hideSource: pass.hideInput
        visible: false
        live: true
        textureSize: Qt.size(Math.max(1, pass.width), Math.max(1, pass.height))
    }
    ShaderEffect {
        id: shader
        anchors.fill: parent
        property variant source: pass.sourceTexture || captured
        property real amount: pass.spec ? pass.spec.amount : 1
        property real time: pass.clockTime
        property real p0: pass.spec && pass.spec.values.length > 0 ? pass.spec.values[0] : 0
        property real p1: pass.spec && pass.spec.values.length > 1 ? pass.spec.values[1] : 0
        property real p2: pass.spec && pass.spec.values.length > 2 ? pass.spec.values[2] : 0
        property real p3: pass.spec && pass.spec.values.length > 3 ? pass.spec.values[3] : 0
        property size resolution: Qt.size(width, height)
        fragmentShader: pass.spec ? pass.spec.shader : ""
        onFragmentShaderChanged: pass.presentedFrames = 0
    }
}
