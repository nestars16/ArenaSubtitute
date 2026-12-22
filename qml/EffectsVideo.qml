import QtQuick
import QtMultimedia

Item {
    id: view
    property alias videoSink: video.videoSink
    property int fillMode: VideoOutput.PreserveAspectFit
    property var effects: []
    property real clockTime: 0
    property var passes: []
    property string shaderError: passes.map(pass => pass.shaderError).filter(error => error.length).join("\n")
    property string diagnostics: passes.map(pass => pass.spec.id + ":" + pass.shaderReady + ":" + pass.shaderError).join(" | ")
    property bool shaderReady: passes.every(pass => pass.shaderReady)
    clip: true
    VideoOutput { id: video; anchors.fill: parent; fillMode: view.fillMode }
    Component { id: passComponent; EffectPass {} }
    function updatePasses() {
        const enabled = effects.filter(effect => effect.enabled)
        let reusable = enabled.length === passes.length
        for (let i = 0; reusable && i < enabled.length; i++)
            reusable = passes[i].spec.shader === enabled[i].shader
        if (reusable) {
            for (let i = 0; i < enabled.length; i++) passes[i].spec = enabled[i]
            return
        }
        for (const pass of passes) { pass.inputItem = null; pass.visible = false; pass.destroy() }
        const next = []
        let input = video
        for (const spec of enabled) {
            const pass = passComponent.createObject(view, {
                inputItem: input, spec: spec,
                width: Qt.binding(() => view.width), height: Qt.binding(() => view.height),
                clockTime: Qt.binding(() => view.clockTime)
            })
            next.push(pass)
            input = pass
        }
        passes = next
    }
    onEffectsChanged: updatePasses()
    Component.onCompleted: updatePasses()
}
