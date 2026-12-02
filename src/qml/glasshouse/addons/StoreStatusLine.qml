import QtQuick
import QtQuick.Controls
import ".."

// The add-on store's one status line, shown only when it matters: the store getting ready, not
// set up or not reachable, a search under way or one that did not work, an install in hand. A
// quiet rounded row, 52 tall: a spinner or a mark, one sentence, and at most one button on the
// right. A long sentence wraps to a second line, is cut after it and shown whole on hover, and is
// read whole by a screen reader.
//
//   tone       busy (a turning spinner) | quiet (a grey mark: `mark`, else "info") | orange | red
//   text       the sentence
//   button     the button's words, "" for none; buttonBusy while its own press is out
Item {
    id: root
    property string tone: "quiet"
    property string mark: ""
    property string text: ""
    property string button: ""
    property bool buttonBusy: false
    signal clicked()

    // What a screen reader says of the line: the whole sentence, cut or not.
    readonly property string spoken: text
    readonly property bool warm: tone === "orange" || tone === "red"
    readonly property color hue: tone === "orange" ? Tokens.orange : Tokens.red

    width: 800
    height: Math.max(52, Math.ceil(said.height) + 24)
    implicitHeight: height

    Accessible.role: Accessible.StaticText
    Accessible.name: text
    Accessible.description: spoken

    Rectangle {
        objectName: "storeStatusBack"
        anchors.fill: parent; radius: Tokens.rGroup
        color: root.warm ? Qt.rgba(root.hue.r, root.hue.g, root.hue.b, 0.08) : Tokens.group
        border.width: 1
        border.color: root.warm ? Qt.rgba(root.hue.r, root.hue.g, root.hue.b, 0.30) : Tokens.groupBorder
    }
    Item {
        x: 18; anchors.verticalCenter: parent.verticalCenter
        width: 16; height: 16
        Spinner {
            objectName: "storeStatusSpinner"
            visible: root.tone === "busy"
            running: visible
            anchors.centerIn: parent
            size: 15; color: Tokens.text2
        }
        Icon {
            objectName: "storeStatusMark"
            visible: root.tone !== "busy"
            anchors.centerIn: parent
            size: 15
            name: root.warm ? "warning" : root.mark !== "" ? root.mark : "info"
            strokeWidth: root.warm ? 2.2 : 2.0
            color: root.tone === "red" ? Tokens.redText : root.tone === "orange" ? Tokens.orange : Tokens.text3
        }
    }
    Txt {
        id: said
        objectName: "storeStatusText"
        x: 44
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, (action.visible ? action.x - 12 : root.width - 18) - x)
        text: root.text
        wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
        font.pixelSize: Tokens.fsControl; font.weight: Font.Medium
        color: root.tone === "red" ? Tokens.redText : root.tone === "orange" ? Tokens.orange : Tokens.text
        HoverHandler { id: saidHover }
        ToolTip.visible: saidHover.hovered && said.truncated
        ToolTip.text: said.text
        ToolTip.delay: 700
    }
    Btn {
        id: action
        objectName: "storeStatusButton"
        visible: root.button !== ""
        anchors.right: parent.right; anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        variant: "secondary"
        text: root.button
        busy: root.buttonBusy
        onClicked: root.clicked()
    }
}
