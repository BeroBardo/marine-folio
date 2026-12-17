import QtQuick
import QtQuick.Layouts
import "Format.js" as Format

// Properties (Alt+Return's sibling, Ctrl+I): what Dolphin's dialog shows.
// One item: its type, where it is, its size (a folder's counted off the UI
// thread), when it changed, who owns it, and its permissions as checkboxes
// that Apply writes (for one's own items). A file's SHA-256, SHA-1 or MD5 is
// found on request. Several items: how many and how big together.
FolioDialog {
    id: dialog

    property var paths: []
    property var info: ({})
    property int token: 0
    property double bytes: -1
    property int files: 0
    property int folders: 0
    property string problem: ""
    property string sum: ""
    property string sumKind: ""
    property bool summing: false
    // The permission bits as they are in the boxes.
    property int mode: 0
    property bool recursive: false
    readonly property bool single: paths.length === 1
    readonly property bool editable: single && !!info.ownsIt && !info.isLink
    readonly property bool measuring: bytes < 0

    title: single ? (info.name || "") : qsTr("%Ln Items", "", paths.length)
    cardWidth: 520
    visible: paths.length > 0
    onScrimClicked: close()

    function open(list) {
        problem = ""
        sum = ""
        sumKind = ""
        summing = false
        recursive = false
        paths = list
        info = list.length === 1 ? fileOps.properties(list[0]) : ({})
        mode = info.mode !== undefined ? info.mode : 0
        bytes = -1
        files = 0
        folders = 0
        token += 1
        fileOps.measure(list, token)
        forceActiveFocus()
    }
    function close() { paths = [] }
    function apply() {
        problem = fileOps.setMode(paths[0], mode, recursive && !!info.isDir)
        if (problem.length === 0)
            close()
    }
    function bit(mask) { return (mode & mask) !== 0 }
    function flip(mask, on) { mode = on ? (mode | mask) : (mode & ~mask) }
    function find(kind) {
        sum = ""
        sumKind = kind
        summing = true
        fileOps.checksum(paths[0], kind)
    }

    Keys.onEscapePressed: dialog.close()

    Connections {
        target: fileOps
        function onMeasured(measuredToken, total, fileCount, folderCount) {
            if (measuredToken !== dialog.token)
                return
            dialog.bytes = total
            dialog.files = fileCount
            dialog.folders = folderCount
        }
        function onChecksummed(path, algorithm, hex) {
            if (dialog.paths.length !== 1 || path !== dialog.paths[0] || algorithm !== dialog.sumKind)
                return
            dialog.summing = false
            dialog.sum = hex.length > 0 ? hex : qsTr("Couldn't read the file.")
        }
    }

    component Row2: RowLayout {
        id: row
        property string label
        property string value
        property bool selectable: true
        Layout.fillWidth: true
        spacing: 14
        visible: value.length > 0
        FolioText {
            Layout.preferredWidth: Math.round(110 * theme.textScale)
            Layout.alignment: Qt.AlignTop
            horizontalAlignment: Text.AlignLeft
            text: row.label
            color: theme.secondaryForeground
        }
        FolioText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignLeft
            wrapMode: Text.WrapAnywhere
            text: row.value
            color: theme.foreground
        }
    }

    Row2 { label: qsTr("Type"); value: dialog.single ? (dialog.info.typeName || dialog.info.mime || "") : "" }
    Row2 { label: qsTr("Opens with"); value: dialog.single && !dialog.info.isDir && dialog.info.mime ? fileOps.defaultAppName(dialog.info.mime) : "" }
    Row2 { label: qsTr("Location"); value: dialog.single ? (dialog.info.folder || "") : "" }
    Row2 { label: qsTr("Points to"); value: dialog.single && dialog.info.isLink ? dialog.info.linkTarget : "" }
    Row2 {
        label: qsTr("Size")
        value: {
            if (dialog.measuring)
                return qsTr("Measuring…")
            const total = Format.size(dialog.bytes)
            const inside = dialog.single && !dialog.info.isDir ? ""
                : dialog.folders > (dialog.single ? 1 : 0) || dialog.files > 0
                  ? qsTr("%Ln files", "", dialog.files) + (dialog.folders - (dialog.single && dialog.info.isDir ? 1 : 0) > 0
                        ? ", " + qsTr("%Ln folders", "", dialog.folders - (dialog.single && dialog.info.isDir ? 1 : 0)) : "")
                  : ""
            return inside.length > 0 ? total + " (" + inside + ")" : total
        }
    }
    Row2 { label: qsTr("Modified"); value: dialog.single && dialog.info.modified ? Format.stamp(dialog.info.modified, translator.dateLocale) : "" }
    Row2 { label: qsTr("Accessed"); value: dialog.single && dialog.info.accessed ? Format.stamp(dialog.info.accessed, translator.dateLocale) : "" }
    Row2 { label: qsTr("Owner"); value: dialog.single ? (dialog.info.owner || "") + " : " + (dialog.info.group || "") : "" }

    // Permissions: owner, group and others, each read, write and run.
    ColumnLayout {
        Layout.fillWidth: true
        visible: dialog.single && !dialog.info.isLink
        spacing: 6
        FolioText {
            text: qsTr("Permissions")
            color: theme.secondaryForeground
            horizontalAlignment: Text.AlignLeft
        }
        GridLayout {
            columns: 4
            columnSpacing: 18
            rowSpacing: 4
            Item { implicitWidth: 1 }
            FolioText { text: qsTr("Read"); color: theme.secondaryForeground }
            FolioText { text: qsTr("Write"); color: theme.secondaryForeground }
            FolioText { text: qsTr("Run"); color: theme.secondaryForeground }

            FolioText { text: qsTr("Owner"); color: theme.foreground }
            FolioCheckBox { enabled: dialog.editable; checked: dialog.bit(0400); onToggled: dialog.flip(0400, checked) }
            FolioCheckBox { enabled: dialog.editable; checked: dialog.bit(0200); onToggled: dialog.flip(0200, checked) }
            FolioCheckBox { enabled: dialog.editable; checked: dialog.bit(0100); onToggled: dialog.flip(0100, checked) }

            FolioText { text: qsTr("Group"); color: theme.foreground }
            FolioCheckBox { enabled: dialog.editable; checked: dialog.bit(0040); onToggled: dialog.flip(0040, checked) }
            FolioCheckBox { enabled: dialog.editable; checked: dialog.bit(0020); onToggled: dialog.flip(0020, checked) }
            FolioCheckBox { enabled: dialog.editable; checked: dialog.bit(0010); onToggled: dialog.flip(0010, checked) }

            FolioText { text: qsTr("Others"); color: theme.foreground }
            FolioCheckBox { enabled: dialog.editable; checked: dialog.bit(0004); onToggled: dialog.flip(0004, checked) }
            FolioCheckBox { enabled: dialog.editable; checked: dialog.bit(0002); onToggled: dialog.flip(0002, checked) }
            FolioCheckBox { enabled: dialog.editable; checked: dialog.bit(0001); onToggled: dialog.flip(0001, checked) }
        }
        FolioText {
            text: "0" + (dialog.mode & 07777).toString(8).padStart(3, "0")
            color: theme.secondaryForeground
        }
        FolioCheckBox {
            visible: !!dialog.info.isDir && dialog.editable
            text: qsTr("Apply to everything inside")
            checked: dialog.recursive
            onToggled: dialog.recursive = checked
        }
    }

    // Checksums, for a file.
    ColumnLayout {
        Layout.fillWidth: true
        visible: dialog.single && !dialog.info.isDir && !dialog.info.isLink
        spacing: 8
        Flow {
            Layout.fillWidth: true
            spacing: 8
            PlainButton { text: "SHA-256"; onClicked: dialog.find("sha256") }
            PlainButton { text: "SHA-1"; onClicked: dialog.find("sha1") }
            PlainButton { text: "MD5"; onClicked: dialog.find("md5") }
        }
        FolioText {
            Layout.fillWidth: true
            visible: dialog.summing || dialog.sum.length > 0
            horizontalAlignment: Text.AlignLeft
            wrapMode: Text.WrapAnywhere
            text: dialog.summing ? qsTr("Reading…") : dialog.sum
            color: theme.foreground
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
        PlainButton {
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: dialog.editable ? qsTr("Cancel") : qsTr("Close")
            onClicked: dialog.close()
        },
        PlainButton {
            visible: dialog.editable
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: qsTr("Apply")
            primary: true
            onClicked: dialog.apply()
        }
    ]
}
