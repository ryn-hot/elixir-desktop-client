import QtQuick

// A dot and a short word that say how something stands: "On", "Needs you", "Off".
// tone: good (green) | attention (orange, "needs you") | bad (red) | quiet (grey, a choice made
// on purpose) | busy (a spinner in place of the dot).
Item {
    id: root
    property string text: ""
    property string tone: "good"
    readonly property color ink: tone === "good" ? Tokens.green : tone === "attention" ? Tokens.orange
                               : tone === "bad" ? Tokens.redText : Tokens.text3
    implicitHeight: 18
    implicitWidth: Math.ceil(word.implicitWidth) + 12
    width: implicitWidth; height: implicitHeight
    Accessible.role: Accessible.StaticText
    Accessible.name: text
    Rectangle {
        visible: root.tone !== "busy"
        width: 7; height: 7; radius: 3.5; color: root.ink
        anchors.verticalCenter: parent.verticalCenter
    }
    Spinner { visible: root.tone === "busy"; size: 9; color: Tokens.text2; anchors.verticalCenter: parent.verticalCenter; x: -1 }
    Txt {
        id: word
        objectName: "statusWord"
        x: 12; anchors.verticalCenter: parent.verticalCenter
        text: root.text; elide: Text.ElideNone
        font.pixelSize: Tokens.fsSmall; font.weight: Font.DemiBold
        color: root.tone === "busy" ? Tokens.text2 : root.ink
    }
}
