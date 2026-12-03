import QtQuick
import ".."

// The calm panel of Live TV, in the place of the cards when there is nothing to show or nobody
// may look: an icon tile, one sentence, a quieter line and at most one button, centred, 520
// wide, its height following its words. The words come from the store's panel
// (LiveText.panel): text, line, button and icon.
Item {
    id: root
    objectName: "livePanel"
    property string kind: ""               // off | noLive | notAllowed | unreachable | nothingReady | noMatch | emptyList | listFailed
    property string icon: "live"
    property string text: ""
    property string line: ""
    property string button: ""
    property bool busy: false              // the button's read is out
    // The button's own name, for a page whose panel has a button of another meaning.
    property string buttonName: "livePanelButton"
    signal clicked()
    readonly property alias buttonItem: btn

    width: 520
    height: column.implicitHeight + 64
    Accessible.role: Accessible.StaticText
    Accessible.name: text
    Accessible.description: line

    Rectangle {
        anchors.fill: parent; radius: Tokens.rGroup
        color: Tokens.group
        border.width: 1; border.color: Tokens.groupBorder
    }
    Column {
        id: column
        x: 32; y: 32; width: root.width - 64
        spacing: 0
        IconTile {
            objectName: "livePanelTile"
            anchors.horizontalCenter: parent.horizontalCenter
            size: 44
            icon: root.icon !== "" ? root.icon : "live"
            tone: Tokens.grey
        }
        Item { width: 1; height: 16 }
        Txt {
            objectName: "livePanelText"
            width: parent.width; horizontalAlignment: Text.AlignHCenter
            text: root.text
            wrapMode: Text.WordWrap; elide: Text.ElideNone
            font.pixelSize: Tokens.fsTitle3; font.weight: Font.DemiBold
        }
        Item { visible: root.line !== ""; width: 1; height: 6 }
        Txt {
            objectName: "livePanelLine"
            visible: root.line !== ""
            width: parent.width; horizontalAlignment: Text.AlignHCenter
            text: root.line
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
            font.pixelSize: Tokens.fsControl; color: Tokens.text2
        }
        Item { visible: root.button !== ""; width: 1; height: 20 }
        Btn {
            id: btn
            objectName: root.buttonName
            visible: root.button !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.button
            variant: "secondary"
            busy: root.busy
            onClicked: root.clicked()
        }
    }
}
