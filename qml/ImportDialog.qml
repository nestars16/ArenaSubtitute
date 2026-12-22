import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Dialog {
    id: dialog
    required property var mediaBin
    property var listing: JSON.parse(mediaBin.browser)
    property var selected: []
    signal folderAdded(var folder)
    signal filesImported(var urls)
    property bool foldersOnly: false
    function openFolder() { foldersOnly = true; open() }
    function navigate(path) { selected = []; mediaBin.browse(path) }
    modal: true
    anchors.centerIn: parent
    width: Math.min(880, parent.width - 48)
    height: Math.min(590, parent.height - 48)
    padding: 20
    closePolicy: Popup.CloseOnEscape
    onOpened: {
        selected = []
        navigate(listing.path || mediaBin.startup_folder || ".")
    }
    onClosed: foldersOnly = false
    Theme { id: theme }
    background: Rectangle { color: theme.panel; radius: 8; border.color: theme.stroke }
    Overlay.modal: Rectangle { color: "#99000000" }
    header: Item {
        implicitHeight: 62
        AppLabel { x: 20; anchors.verticalCenter: parent.verticalCenter; text: dialog.foldersOnly ? "Add saved folder" : "Import media"; font.pixelSize: 16; font.weight: Font.DemiBold }
        AppButton { anchors.right: parent.right; anchors.rightMargin: 20; anchors.verticalCenter: parent.verticalCenter; text: "Close"; subtle: true; onClicked: dialog.reject() }
    }
    contentItem: ColumnLayout {
        spacing: 14
        RowLayout {
            Layout.fillWidth: true
            AppButton { text: "Up"; enabled: !!dialog.listing.parent && dialog.listing.parent !== dialog.listing.path; onClicked: dialog.navigate(dialog.listing.parent) }
            TextField {
                id: pathField
                Layout.fillWidth: true
                text: dialog.listing.path || ""
                placeholderText: "Folder path"
                color: theme.text
                placeholderTextColor: theme.muted
                selectByMouse: true
                font.pixelSize: 12
                implicitHeight: 32
                background: Rectangle { color: theme.background; radius: 4; border.color: pathField.activeFocus ? theme.accent : theme.stroke }
                onAccepted: dialog.navigate(text)
            }
            AppButton { text: "Go"; onClicked: dialog.navigate(pathField.text) }

        }
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 16
            ListView {
                id: files
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 3
                model: dialog.listing.entries || []
                ScrollBar.vertical: ScrollBar {}
                delegate: ItemDelegate {
                    id: row
                    required property var modelData
                    width: ListView.view.width
                    height: 38
                    property bool picked: dialog.selected.includes(modelData.url)
                    background: Rectangle { radius: 4; color: row.picked ? theme.selection : row.hovered ? theme.hover : "transparent"; border.color: row.activeFocus ? theme.accent : "transparent" }
                    contentItem: RowLayout {
                        spacing: 10
                        AppIcon { name: row.modelData.directory ? "folder" : "film"; color: row.picked ? theme.accent : theme.muted }
                        AppLabel { Layout.fillWidth: true; text: row.modelData.name }
                        AppLabel { text: row.modelData.directory ? "Open ›" : row.picked ? "Selected" : ""; color: theme.muted; font.pixelSize: 10 }
                    }
                    onClicked: {
                        if (modelData.directory) dialog.navigate(modelData.url)
                        else dialog.selected = picked ? dialog.selected.filter(url => url !== modelData.url) : dialog.selected.concat([modelData.url])
                    }
                }
                AppLabel { anchors.centerIn: parent; visible: files.count === 0; text: "No matching media or folders"; color: theme.muted }
            }
        }
        AppLabel { Layout.fillWidth: true; visible: text.length > 0; text: dialog.mediaBin.error; color: theme.red; wrapMode: Text.WordWrap; font.pixelSize: 11 }
        RowLayout {
            Layout.fillWidth: true
            AppLabel { text: dialog.selected.length ? dialog.selected.length + " selected" : "GIF · MP4 · MOV · MKV · WebM · AVI"; color: theme.muted; font.pixelSize: 11 }
            Item { Layout.fillWidth: true }
            AppButton { text: "Cancel"; onClicked: dialog.reject() }
            AppButton { text: "Add saved folder"; enabled: !!dialog.listing.url; primary: dialog.foldersOnly; onClicked: { dialog.mediaBin.save_folder(dialog.listing.url); if (dialog.mediaBin.error.length === 0) { const folders = JSON.parse(dialog.mediaBin.folders); const folder = folders.find(f => f.url === dialog.listing.url); if (folder) dialog.folderAdded(folder); dialog.accept() } } }
            AppButton { text: "Import selected"; primary: !dialog.foldersOnly; enabled: dialog.selected.length > 0; onClicked: { for (const url of dialog.selected) dialog.mediaBin.import_clip(url); dialog.filesImported(dialog.selected); dialog.accept() } }
        }
    }
}
