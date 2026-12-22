import QtQuick
import QtQuick.Controls

ComboBox {
    id: control
    Theme { id: theme }
    implicitHeight: 32
    implicitWidth: 180
    leftPadding: 10
    rightPadding: 30
    font.pixelSize: 12
    contentItem: AppLabel { text: control.displayText; color: control.enabled ? theme.text : theme.muted }
    indicator: AppIcon { name: "chevron"; x: parent.width - width - 7; y: (parent.height-height)/2; color: theme.muted }
    background: Rectangle { radius: 4; color: control.hovered ? theme.hover : theme.raised; border.color: control.activeFocus ? theme.accent : theme.stroke }
    delegate: ItemDelegate {
        required property int index
        width: control.width
        height: 32
        highlighted: control.highlightedIndex === index
        contentItem: AppLabel { text: control.textAt(index) }
        background: Rectangle { color: parent.highlighted ? theme.selection : theme.raised }
    }
    popup: Popup {
        y: control.height + 4
        width: control.width
        padding: 4
        implicitHeight: Math.min(contentItem.implicitHeight + 8, 260)
        background: Rectangle { color: theme.raised; border.color: theme.stroke; radius: 5 }
        contentItem: ListView {
            clip: true
            implicitHeight: contentHeight
            model: control.popup.visible ? control.delegateModel : null
            currentIndex: control.highlightedIndex
            ScrollIndicator.vertical: ScrollIndicator {}
        }
    }
}
