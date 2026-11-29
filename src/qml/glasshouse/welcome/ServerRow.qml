import QtQuick
import ".."

// One server in the card's short list, 52 tall, inside the kit's grouped surface: a tick for the
// one in use, the name, under it where it is, and at the right whether it answers. A server that
// does not answer, or has no address, is greyed and cannot be chosen.
//
//   name, detail    "Living Room Server", "living-room.local · At home" ("" for no detail)
//   status          "answers" | "checking" | "notAnswering" | "noAddress"
//   statusWords     the word for each status, { answers: …, checking: …, … }, from the page
//   inUse           the tick: the server Elixir uses now; inUseWords say so to a screen reader
//   chosen          the row Continue will take
//   canChoose       whether a press chooses it (by default: when it answers or is being checked)
//   divider         a hairline under the row (off for a group's last row)
//   activated()     the person chose the row (pointer, Return, Enter or Space)
Item {
    id: root
    objectName: "serverRow"
    property string name: ""
    property string detail: ""
    property string status: "checking"
    property var statusWords: ({})
    property bool inUse: false
    property string inUseWords: ""
    property bool chosen: false
    property bool canChoose: status === "answers" || status === "checking"
    property bool divider: true
    signal activated()

    readonly property bool dim: status === "notAnswering" || status === "noAddress"
    readonly property string word: statusWords && statusWords[status] !== undefined ? String(statusWords[status]) : ""
    function choose() { if (canChoose) activated() }

    implicitWidth: 340
    implicitHeight: 52
    // A row that cannot be chosen still shows but is no stop for Tab (nor for the face's arrow keys).
    activeFocusOnTab: canChoose
    // One of a set, the chosen one checked, as the kit's ChoiceList says it.
    Accessible.role: Accessible.RadioButton
    Accessible.checkable: true
    Accessible.checked: chosen
    Accessible.name: [name, detail, word, inUse ? inUseWords : ""].filter(function(part) { return part !== "" }).join(", ")
    Accessible.onPressAction: root.choose()
    Keys.onReturnPressed: root.choose()
    Keys.onEnterPressed: root.choose()
    Keys.onSpacePressed: root.choose()

    Rectangle {   // the row Continue will take
        objectName: "serverRowChosen"
        visible: root.chosen
        anchors.fill: parent; anchors.margins: 3; radius: Tokens.rControl
        color: Tokens.accentSoft
    }
    Rectangle {   // hover
        visible: hover.hovered && root.canChoose && !root.chosen
        anchors.fill: parent; anchors.margins: 3; radius: Tokens.rControl
        color: Qt.rgba(1, 1, 1, 0.05)
    }
    Rectangle {   // keyboard focus ring, drawn just inside the group's edge
        objectName: "serverRowFocus"
        visible: root.activeFocus
        anchors.fill: parent; anchors.margins: 3; radius: Tokens.rControl
        color: "transparent"; border.width: 3; border.color: Qt.rgba(Tokens.accent.r, Tokens.accent.g, Tokens.accent.b, 0.6)
    }
    Item {   // tick column
        x: 12; width: 16; height: parent.height
        Icon {
            objectName: "serverRowTick"
            visible: root.inUse
            anchors.centerIn: parent
            name: "check"; size: 14; color: Tokens.accentText; strokeWidth: 2.6
        }
    }
    Column {
        x: 36
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, statusWord.x - x - 10)
        spacing: 2
        Txt {
            objectName: "serverRowName"
            width: parent.width
            text: root.name
            color: root.dim ? Tokens.text3 : Tokens.text
            font.pixelSize: Tokens.fsBody; font.weight: Font.DemiBold
        }
        Txt {
            objectName: "serverRowDetail"
            width: parent.width
            visible: root.detail !== ""
            text: root.detail
            color: root.dim ? Tokens.text4 : Tokens.text2
            font.pixelSize: Tokens.fsSmall
        }
    }
    StatusWord {
        id: statusWord
        objectName: "serverRowStatus"
        x: root.width - 14 - width
        anchors.verticalCenter: parent.verticalCenter
        text: root.word
        tone: root.status === "answers" ? "good" : root.status === "checking" ? "busy" : "quiet"
    }
    Rectangle {
        objectName: "serverRowDivider"
        visible: root.divider
        x: 36; anchors.bottom: parent.bottom
        width: parent.width - x; height: 1; color: Tokens.hairline
    }
    HoverHandler { id: hover; cursorShape: root.canChoose ? Qt.PointingHandCursor : Qt.ArrowCursor }
    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.choose() }
}
