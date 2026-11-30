import QtQuick
import ".."

// The one banner of the Add-ons page, shown only while the add-on engine on the server is unwell:
// one row 52 tall, as wide as the page's content. Orange when it needs the person, calm grey when
// it is coming back by itself. A mark, the sentence, a quieter note after it, and "See what's
// wrong" at the right. At a narrow width the note is cut first; the sentence never runs under
// the button.
Item {
    id: root
    objectName: "addonsBanner"
    property string tone: "orange"             // orange | calm
    property string text: ""
    property string note: ""
    AddonsText { id: ownWords }
    property string button: ownWords.seeWhatsWrong
    readonly property bool warm: tone === "orange"
    signal clicked()

    height: 52

    Rectangle {
        objectName: "addonsBannerFill"
        anchors.fill: parent; radius: Tokens.rGroup
        color: root.warm ? Qt.rgba(1, 0.62, 0.04, 0.08) : Tokens.group
        border.width: 1; border.color: root.warm ? Qt.rgba(1, 0.62, 0.04, 0.30) : Tokens.groupBorder
    }
    Icon {
        id: mark
        objectName: "addonsBannerMark"
        x: 18; anchors.verticalCenter: parent.verticalCenter
        name: root.warm ? "warning" : "info"; size: 16; strokeWidth: 2.1
        color: root.warm ? Tokens.orange : Tokens.text2
    }
    // The room left of the button.
    readonly property real room: Math.max(0, action.x - 16 - (mark.x + mark.width + 10))
    Txt {
        id: said
        objectName: "addonsBannerText"
        x: mark.x + mark.width + 10; anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, root.room)
        text: root.text
        font.pixelSize: Tokens.fsBody; font.weight: Font.Medium
        color: root.warm ? Tokens.orange : Tokens.text
    }
    Txt {
        objectName: "addonsBannerNote"
        x: said.x + said.width + 10; anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, action.x - 16 - x)
        visible: root.note !== "" && width > 24
        text: root.note
        font.pixelSize: Tokens.fsControl; color: Tokens.text2
    }
    Btn {
        id: action
        objectName: "addonsBannerButton"
        visible: root.button !== ""
        anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
        text: root.button
        onClicked: root.clicked()
    }
}
