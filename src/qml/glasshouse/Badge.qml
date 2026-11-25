import QtQuick

// Count badge (sidebar) or a small word badge such as "New".
Rectangle {
    id: root
    property string text: ""
    property bool strong: false           // filled with the accent
    implicitHeight: 18
    implicitWidth: Math.max(implicitHeight, Math.round(label.implicitWidth + 12))
    width: implicitWidth; height: implicitHeight
    radius: height / 2
    color: strong ? Tokens.accent : Qt.rgba(1, 1, 1, 0.14)
    border.width: strong ? 1 : 0; border.color: Qt.rgba(1, 1, 1, 0.30)
    Txt {
        id: label
        anchors.centerIn: parent
        text: root.text; elide: Text.ElideNone
        color: root.strong ? "white" : Tokens.text
        font.pixelSize: Tokens.fsCaption; font.weight: Font.DemiBold
    }
}
