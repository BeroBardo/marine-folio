import QtQuick

// The heading over a group of files: its name, with a hairline running out
// from it.
Item {
    id: heading
    property string label

    FolioText {
        id: text
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 6
        text: heading.label
        color: theme.accent
        font.weight: Font.DemiBold
    }
    Rectangle {
        anchors.left: text.right
        anchors.leftMargin: 12
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: text.verticalCenter
        height: 1
        color: Qt.alpha(theme.foreground, 0.14)
    }
}
