import QtQuick
import QtQuick.Layouts

// Select by pattern (Ctrl+Alt+A): *.png, IMG_??.jpg, or just part of a name.
// What matches is selected in the folder shown, and says how many.
FolioDialog {
    id: dialog

    property bool opened: false
    property string said: ""
    title: qsTr("Select by Pattern")
    cardWidth: 460
    visible: opened
    onScrimClicked: close()

    function open() {
        said = ""
        opened = true
        field.text = ""
        field.forceActiveFocus()
    }
    function close() { opened = false }
    function submit() {
        const count = backend.folder.selectMatching(field.text, addBox.checked)
        if (count === 0) {
            said = qsTr("Nothing here matches.")
            return
        }
        close()
        backend.showMessage(qsTr("Selected %Ln items.", "", count))
    }

    Keys.onEscapePressed: dialog.close()

    PlainField {
        id: field
        Layout.fillWidth: true
        placeholderText: qsTr("*.png")
        onAccepted: dialog.submit()
    }
    FolioCheckBox { id: addBox; text: qsTr("Add to the selection") }
    FolioText {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignLeft
        visible: dialog.said.length > 0
        text: dialog.said
        color: theme.red
    }
    actions: [
        PlainButton { width: Math.min(implicitWidth, dialog.actionsWidth); text: qsTr("Cancel"); onClicked: dialog.close() },
        PlainButton { width: Math.min(implicitWidth, dialog.actionsWidth); text: qsTr("Select"); primary: true; onClicked: dialog.submit() }
    ]
}
