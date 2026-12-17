import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

// Renaming several items at once (F2 with a selection): a pattern for the
// new names ([name] and [ext] for the old ones, # for a counter), a find
// and replace on the old name, and the result for each, before anything
// changes. Enter renames them all; one undo puts them back.
FolioDialog {
    id: dialog

    property var paths: []
    property string problem: ""
    property var names: []
    cardWidth: 600
    title: qsTr("Rename %Ln Items", "", paths.length)
    visible: paths.length > 0
    onScrimClicked: close()

    function open(list) {
        problem = ""
        patternField.text = "[name]"
        findField.text = ""
        replaceField.text = ""
        startField.text = "1"
        regexBox.checked = false
        paths = list
        refresh()
        patternField.forceActiveFocus()
        patternField.selectAll()
    }
    function close() { paths = [] }
    function refresh() {
        names = fileOps.renamePreview(paths, patternField.text, findField.text, replaceField.text,
                                      parseInt(startField.text) || 0, regexBox.checked)
        problem = ""
    }
    function submit() {
        problem = fileOps.renameMany(paths, names)
        if (problem.length === 0)
            close()
    }
    function leaf(path) { return path.slice(path.lastIndexOf("/") + 1) }

    Keys.onEscapePressed: dialog.close()

    FolioText {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignLeft
        wrapMode: Text.Wrap
        color: theme.secondaryForeground
        text: qsTr("[name] is the old name, [ext] its extension, and # a counter: ## gives 01, 02, 03…")
    }
    PlainField {
        id: patternField
        Layout.fillWidth: true
        onTextChanged: dialog.refresh()
        onAccepted: dialog.submit()
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        PlainField { id: findField; Layout.fillWidth: true; placeholderText: qsTr("Find"); onTextChanged: dialog.refresh(); onAccepted: dialog.submit() }
        PlainField { id: replaceField; Layout.fillWidth: true; placeholderText: qsTr("Replace with"); onTextChanged: dialog.refresh(); onAccepted: dialog.submit() }
        PlainField { id: startField; Layout.preferredWidth: Math.round(70 * theme.textScale); inputMethodHints: Qt.ImhDigitsOnly; onTextChanged: dialog.refresh(); onAccepted: dialog.submit() }
    }
    FolioCheckBox { id: regexBox; text: qsTr("Find is a regular expression"); onToggled: dialog.refresh() }

    ListView {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(contentHeight, Math.round(220 * theme.textScale))
        clip: true
        model: dialog.paths
        boundsBehavior: Flickable.StopAtBounds
        delegate: RowLayout {
            required property int index
            required property string modelData
            width: ListView.view.width
            spacing: 10
            FolioText {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                horizontalAlignment: Text.AlignLeft
                elide: Text.ElideMiddle
                color: theme.secondaryForeground
                text: dialog.leaf(modelData)
            }
            FolioText { text: "→"; color: theme.secondaryForeground }
            FolioText {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                horizontalAlignment: Text.AlignLeft
                elide: Text.ElideMiddle
                readonly property string next: dialog.names[index] ?? ""
                color: next === dialog.leaf(modelData) ? theme.secondaryForeground : theme.brightForeground
                text: next
            }
        }
    }
    FolioText {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignLeft
        visible: dialog.problem.length > 0
        text: dialog.problem
        color: theme.red
        wrapMode: Text.Wrap
    }
    actions: [
        PlainButton { width: Math.min(implicitWidth, dialog.actionsWidth); text: qsTr("Cancel"); onClicked: dialog.close() },
        PlainButton { width: Math.min(implicitWidth, dialog.actionsWidth); text: qsTr("Rename"); primary: true; onClicked: dialog.submit() }
    ]
}
