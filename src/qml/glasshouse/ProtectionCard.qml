import QtQuick

// Says, in plain words, whether downloads are protected right now: "Downloads are protected",
// what protects them, a line of detail, and a dot with a short word ("On", "Off") at the right.
// tone: good (green) | attention (orange) | bad (red) | "" (grey, nothing to say either way).
// The card is tinted in its tone. It only shows: the words come ready from the store. In a
// narrow place the line of detail wraps to a second line before it is cut, and the card grows.
Rectangle {
    id: root
    property string title: ""
    property string sub: ""                // what protects them: "Free built-in VPN"
    property string detail: ""             // "Your address is hidden from other downloaders."
    property string word: ""               // "On", "Off"
    property string tone: ""

    readonly property color ink: tone === "good" ? Tokens.green : tone === "attention" ? Tokens.orange
                               : tone === "bad" ? Tokens.red : Tokens.grey
    readonly property color wordInk: tone === "bad" ? Tokens.redText : ink
    readonly property string icon: tone === "good" ? "shield-check" : tone === "attention" || tone === "bad" ? "warning" : "shield"

    implicitWidth: 470; implicitHeight: Math.max(64, lines.implicitHeight + 24)
    radius: Tokens.rGroup
    color: Qt.rgba(ink.r, ink.g, ink.b, 0.08)
    border.width: 1; border.color: Qt.rgba(ink.r, ink.g, ink.b, 0.24)
    Accessible.role: Accessible.StaticText
    Accessible.name: [title, word].filter(function(w) { return w !== "" }).join(", ")
    Accessible.description: [sub, detail].filter(function(w) { return w !== "" }).join(". ")

    Rectangle {
        x: 14; anchors.verticalCenter: parent.verticalCenter
        width: 36; height: 36; radius: 18
        color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.18)
        Icon { objectName: "protectionIcon"; anchors.centerIn: parent; name: root.icon; size: 20; color: root.ink; strokeWidth: 1.9 }
    }
    Column {
        id: lines
        x: 62; anchors.verticalCenter: parent.verticalCenter; spacing: 3
        width: Math.max(0, (root.word !== "" ? wordRow.x - 12 : root.width - 16) - 62)
        Row {
            width: parent.width
            spacing: 8
            Txt {
                id: titleText
                objectName: "protectionTitle"
                width: Math.min(implicitWidth, parent.width)
                text: root.title; font.pixelSize: Tokens.fsBody; font.weight: Font.DemiBold
            }
            Txt {
                objectName: "protectionSub"
                visible: text !== ""
                width: Math.max(0, Math.min(implicitWidth, parent.width - titleText.width - 8))
                text: root.sub; font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                anchors.baseline: titleText.baseline
            }
        }
        Txt {
            objectName: "protectionDetail"
            visible: text !== ""
            width: parent.width
            wrapMode: Text.WordWrap; maximumLineCount: 2
            text: root.detail; font.pixelSize: Tokens.fsSmall; color: Tokens.text2
        }
    }
    Row {
        id: wordRow
        visible: root.word !== ""
        anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter; spacing: 6
        Rectangle { objectName: "protectionDot"; width: 7; height: 7; radius: 3.5; color: root.wordInk; anchors.verticalCenter: parent.verticalCenter }
        Txt {
            objectName: "protectionWord"
            text: root.word; elide: Text.ElideNone
            font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold; color: root.wordInk
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
