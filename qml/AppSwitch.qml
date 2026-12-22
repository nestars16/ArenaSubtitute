import QtQuick
import QtQuick.Controls

Switch {
    id: control
    Theme { id: theme }
    implicitWidth: text.length ? label.implicitWidth + 8 : 44
    implicitHeight: 30
    padding: 3
    spacing: 10
    opacity: enabled ? 1 : 0.4
    indicator: Rectangle {
        x: control.width - width - control.rightPadding
        y: (control.height - height) / 2
        width: 36; height: 20; radius: 10
        color: control.checked ? theme.selection : theme.background
        border.color: control.activeFocus || control.checked ? theme.accent : theme.stroke
        Rectangle {
            x: 3 + control.visualPosition * 16
            y: 3; width: 14; height: 14; radius: 7
            color: control.checked ? theme.accent : theme.muted
        }
    }
    contentItem: AppLabel {
        id: label
        text: control.text
        rightPadding: control.indicator.width + control.spacing
        color: theme.text
    }
}
