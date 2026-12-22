import QtQuick
import QtQuick.Controls

Slider {
    id: slider
    Theme { id: theme }
    implicitHeight: 26
    background: Rectangle {
        x: slider.leftPadding
        y: slider.topPadding + slider.availableHeight / 2 - height / 2
        width: slider.availableWidth
        height: 4
        radius: 2
        color: theme.stroke
        Rectangle { width: slider.visualPosition * parent.width; height: parent.height; radius: 2; color: theme.accent }
    }
    handle: Rectangle {
        x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
        y: slider.topPadding + slider.availableHeight / 2 - height / 2
        width: 12; height: 12; radius: 6
        color: slider.pressed ? "white" : theme.accent
        border.color: slider.activeFocus ? "white" : theme.stroke
    }
}
