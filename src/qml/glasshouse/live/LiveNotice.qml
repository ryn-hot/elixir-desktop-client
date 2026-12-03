import QtQuick
import ".."

// The one notice line of Live TV, under the top row: 48 tall, as wide as the page's body. Calm
// (grey, with a mark of time for an older list or of information otherwise) when the person need
// not act; orange, with the look's "needs you" dot, only when the person can do something, and
// then it has its button. The sentence and its quieter note stand on one line: in a narrow window
// the note is cut first, then the sentence, and never runs under the button.
//
// The words come from the store's notice (LiveText.notice): kind, tone, text, note, button.
Item {
    id: root
    objectName: "liveNotice"
    property string kind: ""               // vpn | account | unreached | stale
    property string tone: "calm"           // calm | orange
    property string text: ""
    property string note: ""
    property string button: ""
    property bool buttonBusy: false        // the button's read is out
    signal clicked()
    readonly property bool warm: tone === "orange"
    readonly property alias buttonItem: btn

    implicitWidth: 1144
    height: 48
    Accessible.role: Accessible.StaticText
    Accessible.name: text
    Accessible.description: note

    Rectangle {
        anchors.fill: parent; radius: Tokens.rGroup
        color: root.warm ? Qt.rgba(Tokens.orange.r, Tokens.orange.g, Tokens.orange.b, 0.08) : Qt.rgba(1, 1, 1, 0.05)
        border.width: 1
        border.color: root.warm ? Qt.rgba(Tokens.orange.r, Tokens.orange.g, Tokens.orange.b, 0.30) : Tokens.groupBorder
    }
    Item {
        id: mark
        x: 16; width: 16; height: 16; anchors.verticalCenter: parent.verticalCenter
        Rectangle { objectName: "liveNoticeDot"; visible: root.warm; anchors.centerIn: parent; width: 8; height: 8; radius: 4; color: Tokens.orange }
        Icon {
            objectName: "liveNoticeMark"
            visible: !root.warm
            anchors.centerIn: parent
            name: root.kind === "stale" ? "clock" : "info"
            size: 15; strokeWidth: 2.0; color: Tokens.text2
        }
    }
    // The room for the words: from after the mark to before the button.
    readonly property real room: Math.max(0, (btn.visible ? btn.x - 16 : width - 16) - (mark.x + mark.width + 10))
    Txt {
        id: sentence
        objectName: "liveNoticeText"
        x: mark.x + mark.width + 10
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(Math.ceil(implicitWidth), root.room)
        text: root.text
        font.pixelSize: Tokens.fsBody; font.weight: Font.Medium
        color: root.warm ? Tokens.orange : Tokens.text
    }
    Txt {
        objectName: "liveNoticeNote"
        visible: root.note !== "" && width > 0
        x: sentence.x + sentence.width + 10
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, Math.min(Math.ceil(implicitWidth), root.room - sentence.width - 10))
        text: root.note
        font.pixelSize: Tokens.fsControl; color: Tokens.text2
    }
    Btn {
        id: btn
        objectName: "liveNoticeButton"
        visible: root.button !== ""
        anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
        text: root.button
        busy: root.buttonBusy
        onClicked: root.clicked()
    }
}
