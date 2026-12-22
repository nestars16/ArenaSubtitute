import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: panel
    required property var library
    property var stack: []
    property var previewItem: null
    property bool hasFrame: false
    property real clockTime: 0
    property bool browsing: true
    property var catalog: JSON.parse(library.catalog)
    property real previewAspect: previewItem && previewItem.height > 0 ? previewItem.width / previewItem.height : 16 / 9
    readonly property int previewCardCount: gallery.count
    function cardReady(index) {
        const tile = gallery.itemAtIndex(index)
        return tile && tile.previewReady
    }
    function isToggle(param) { return Math.abs(param.max - param.min - param.step) < 0.00001 }
    function addEffect(index) {
        if (index < 0 || index >= catalog.length || stack.length >= 8) return
        const effect = catalog[index]
        edited(stack.concat([Object.assign({}, effect, { enabled: true, amount: 1, values: effect.parameters.map(p => p.default) })]))
        browsing = false
    }
    ShaderEffectSource {
        id: sharedPreview
        sourceItem: panel.visible && panel.browsing && panel.hasFrame ? panel.previewItem : null
        hideSource: false
        live: panel.visible && panel.browsing && panel.hasFrame
        visible: false
        textureSize: Qt.size(320, Math.max(1, Math.round(320 / panel.previewAspect)))
    }
    signal edited(var stack)
    Theme { id: theme }
    spacing: 8
    function change(index, field, value) {
        const next = JSON.parse(JSON.stringify(stack))
        next[index][field] = value
        edited(next)
    }
    function parameter(index, param, value) {
        const values = stack[index].values.slice()
        values[param] = value
        change(index, "values", values)
    }
    function move(index, direction) {
        const next = stack.slice()
        const item = next.splice(index, 1)[0]
        next.splice(index + direction, 0, item)
        edited(next)
    }
    RowLayout {
        Layout.fillWidth: true
        AppButton { Layout.fillWidth: true; text: "Browse effects"; checked: panel.browsing; onClicked: panel.browsing = true }
        AppButton { Layout.fillWidth: true; text: "Stack · " + panel.stack.length; checked: !panel.browsing; onClicked: panel.browsing = false }
    }
    AppLabel { Layout.fillWidth: true; text: panel.browsing ? (panel.hasFrame ? "Click a preview to add that effect. Take sends it live." : "Select a clip to see effect previews.") : "Preview changes only. Take sends them live."; color: theme.muted; wrapMode: Text.WordWrap; font.pixelSize: 11 }
    GridView {
        id: gallery
        visible: panel.browsing
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 120
        clip: true
        cacheBuffer: 0
        cellWidth: width / Math.max(1, Math.floor(width / 155))
        cellHeight: (cellWidth - 10) / panel.previewAspect + 36
        model: panel.catalog
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        delegate: ItemDelegate {
            id: tile
            required property int index
            required property var modelData
            property bool inViewport: y + height > gallery.contentY && y < gallery.contentY + gallery.height
            property bool previewReady: !!effectLoader.item && effectLoader.item.shaderReady
            property var effectSpec: Object.assign({}, modelData, {enabled:true, amount:1, values:modelData.parameters.map(p => p.default)})
            width: gallery.cellWidth - 8
            height: gallery.cellHeight - 8
            padding: 3
            enabled: panel.hasFrame && panel.stack.length < 8
            onClicked: panel.addEffect(index)
            background: Rectangle { color: tile.hovered ? theme.hover : theme.raised; radius: 5; border.color: tile.activeFocus ? theme.accent : theme.stroke }
            contentItem: Column {
                spacing: 5
                Rectangle {
                    width: parent.width
                    height: width / panel.previewAspect
                    color: "black"
                    clip: true
                    Loader {
                        id: effectLoader
                        anchors.fill: parent
                        active: panel.visible && panel.browsing && panel.hasFrame && tile.inViewport
                        sourceComponent: EffectPass {
                            sourceTexture: sharedPreview
                            hideInput: false
                            spec: tile.effectSpec
                            clockTime: panel.clockTime
                        }
                    }
                    AppIcon { anchors.centerIn: parent; name: "film"; color: theme.muted; visible: !panel.hasFrame }
                }
                AppLabel { width: parent.width; text: tile.modelData.name; font.pixelSize: 11; leftPadding: 5 }
            }
            ToolTip.visible: hovered
            ToolTip.text: "Add " + modelData.name
            ToolTip.delay: 650
        }
    }
    ScrollView {
        visible: !panel.browsing
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        contentWidth: availableWidth
        ColumnLayout {
            width: parent.width
            spacing: 8
            Repeater {
                // Keep delegates alive while a slider is dragged.
                model: panel.stack.length
                Rectangle {
                    id: card
                    required property int index
                    property var effect: panel.stack[index]
                    Layout.fillWidth: true
                    implicitHeight: controls.implicitHeight + 20
                    color: theme.background
                    radius: 5
                    border.color: theme.stroke
                    ColumnLayout {
                        id: controls
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 5
                        RowLayout {
                            Layout.fillWidth: true
                            AppLabel { Layout.fillWidth: true; text: card.effect.name; font.weight: Font.DemiBold }
                            AppSwitch { checked: card.effect.enabled; Accessible.name: "Enable " + card.effect.name; onToggled: panel.change(card.index, "enabled", checked) }
                        }
                        RowLayout {
                            AppButton { text: "↑"; enabled: card.index > 0; tip: "Move earlier"; onClicked: panel.move(card.index, -1) }
                            AppButton { text: "↓"; enabled: card.index + 1 < panel.stack.length; tip: "Move later"; onClicked: panel.move(card.index, 1) }
                            Item { Layout.fillWidth: true }
                            AppButton { glyph: "trash"; tip: "Remove effect"; onClicked: panel.edited(panel.stack.filter((_, i) => i !== card.index)) }
                        }
                        AppLabel { text: "Strength · " + Math.round(card.effect.amount * 100) + "%"; color: theme.muted; font.pixelSize: 11 }
                        AppSlider { Layout.fillWidth: true; from: 0; to: 1; stepSize: 0.01; value: card.effect.amount; onMoved: panel.change(card.index, "amount", value) }
                        Repeater {
                            model: card.effect.parameters.length
                            ColumnLayout {
                                required property int index
                                property var param: card.effect.parameters[index]
                                Layout.fillWidth: true
                                spacing: 0
                                AppSwitch { Layout.fillWidth: true; visible: panel.isToggle(param); text: param.name; checked: card.effect.values[index] === param.max; onToggled: panel.parameter(card.index, index, checked ? param.max : param.min) }
                                AppLabel { visible: !panel.isToggle(param); text: param.name + " · " + Number(card.effect.values[index]).toFixed(param.step < 1 ? 2 : 0); color: theme.muted; font.pixelSize: 11 }
                                AppSlider { visible: !panel.isToggle(param); Layout.fillWidth: true; from: param.min; to: param.max; stepSize: param.step; value: card.effect.values[index]; onMoved: panel.parameter(card.index, index, value) }
                            }
                        }
                    }
                }
            }
            AppLabel { Layout.fillWidth: true; visible: panel.stack.length === 0; text: "Choose an effect in Browse effects. The stack runs from top to bottom."; wrapMode: Text.WordWrap; color: theme.muted }
        }
    }
    AppLabel { Layout.fillWidth: true; visible: text.length > 0; text: panel.library.error; color: theme.red; wrapMode: Text.Wrap; maximumLineCount: 5; font.pixelSize: 10 }
    AppButton { Layout.fillWidth: true; text: panel.library.busy ? "Loading shaders…" : "Reload effect library"; enabled: !panel.library.busy; onClicked: panel.library.reload() }
}
