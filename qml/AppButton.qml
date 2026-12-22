import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Button {
    id: button
    property string glyph: ""
    property string tip: text
    property bool primary: false
    property bool subtle: false
    property bool danger: false
    Theme { id: theme }
    implicitHeight: 32
    implicitWidth: Math.max(32, contents.implicitWidth + (text.length ? 24 : 16))
    padding: 8
    horizontalPadding: text.length ? 12 : 8
    hoverEnabled: true
    opacity: enabled ? 1 : 0.35
    Accessible.name: tip
    background: Rectangle {
        radius: 4
        color: button.down ? theme.selection : button.primary ? (button.hovered ? "#405d85" : theme.selection)
               : button.checked ? theme.selection : button.hovered ? theme.hover : button.subtle ? "transparent" : theme.raised
        border.width: button.activeFocus || (!button.subtle && !button.primary) ? 1 : 0
        border.color: button.primary || button.activeFocus ? theme.accent : button.checked ? "#5a80b3" : theme.stroke
    }
    contentItem: RowLayout {
        id: contents
        spacing: 7
        AppIcon {
            visible: button.glyph.length > 0
            name: button.glyph
            color: button.danger ? theme.red : theme.text
            Layout.alignment: Qt.AlignHCenter
        }
        AppLabel {
            visible: button.text.length > 0
            text: button.text
            font.weight: button.primary ? Font.DemiBold : Font.Normal
            color: button.danger ? theme.red : theme.text
            horizontalAlignment: Text.AlignHCenter
            Layout.fillWidth: true
        }
    }
    ToolTip {
        visible: button.hovered && button.tip.length > 0
        delay: 650
        text: button.tip
        contentItem: AppLabel { text: button.tip; wrapMode: Text.Wrap; color: theme.text }
        background: Rectangle { color: theme.raised; border.color: theme.stroke; radius: 4 }
    }
}
