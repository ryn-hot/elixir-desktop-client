import QtQuick
import ".."

// The panel a page of add-ons shows in place of its cards when nobody may look, or under them
// when there is nothing from the add-on store yet. An icon tile, one sentence, a quieter line, and
// for some a command's name in a fixed-width font and one button. Calm and grey, or orange when
// the person must act (the server cannot tell yet who runs it). Its height follows its words.
//
// Its words come from AddonsText by kind:
//   notOwner       the server refuses this person: only the one who runs it looks after add-ons
//   ownerNotTold   the server cannot tell yet who runs it: the command, and "Check again"
//   onlyBuiltIns   nothing from the add-on store yet: "Get add-ons"
// The add-on's own page uses it as it is, for the same two refusals.
Item {
    id: root
    objectName: "addonsPanel"

    // The words; a page hands in its own, else the panel keeps its own.
    property var text: null
    property string kind: ""
    property string buttonName: "addonsPanelButton"
    property bool busy: false                  // the button's request is out
    property string failWords: ""              // in red under the button, when its request did not work
    signal clicked()

    AddonsText { id: ownWords }
    readonly property var said: (root.text !== null ? root.text : ownWords).panel(kind)
    readonly property bool warm: said.tone === "orange"
    readonly property string monospace: Qt.platform.os === "osx" ? "Menlo" : Qt.platform.os === "windows" ? "Consolas" : "monospace"

    width: kind === "onlyBuiltIns" ? 520 : 560
    height: column.implicitHeight + 64

    Rectangle {
        anchors.fill: parent; radius: Tokens.rGroup
        color: root.warm ? Qt.rgba(1, 0.62, 0.04, 0.07) : Tokens.group
        border.width: 1; border.color: root.warm ? Qt.rgba(1, 0.62, 0.04, 0.28) : Tokens.groupBorder
    }
    Column {
        id: column
        objectName: "addonsPanelColumn"
        x: 32; y: 32; width: root.width - 64
        spacing: 0
        IconTile {
            objectName: "addonsPanelTile"
            anchors.horizontalCenter: parent.horizontalCenter
            size: 44
            icon: root.said.icon !== "" ? root.said.icon : "grid"
            tone: root.said.tile === "orange" ? Tokens.orange : root.said.tile === "accent" ? Tokens.accent : Tokens.grey
        }
        Item { width: 1; height: 16 }
        Txt {
            objectName: "addonsPanelText"
            width: parent.width; horizontalAlignment: Text.AlignHCenter
            text: root.said.text
            wrapMode: Text.WordWrap; elide: Text.ElideNone
            font.pixelSize: Tokens.fsTitle3; font.weight: Font.DemiBold
            color: root.warm ? Tokens.orange : Tokens.text
        }
        Item { visible: root.said.line !== ""; width: 1; height: 6 }
        Txt {
            objectName: "addonsPanelLine"
            visible: root.said.line !== ""
            width: parent.width; horizontalAlignment: Text.AlignHCenter
            text: root.said.line
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
            font.pixelSize: Tokens.fsControl; color: Tokens.text2
        }
        Item { visible: root.said.code !== ""; width: 1; height: 10 }
        Txt {
            objectName: "addonsPanelCode"
            visible: root.said.code !== ""
            width: parent.width; horizontalAlignment: Text.AlignHCenter
            text: root.said.code
            elide: Text.ElideNone
            font.pixelSize: Tokens.fsSmall; font.family: root.monospace; color: Tokens.text3
        }
        Item { visible: root.said.button !== ""; width: 1; height: 20 }
        Btn {
            objectName: root.buttonName
            visible: root.said.button !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.said.button
            icon: root.said.buttonIcon
            variant: "secondary"
            busy: root.busy
            onClicked: root.clicked()
        }
        Item { visible: root.failWords !== ""; width: 1; height: 10 }
        Txt {
            objectName: "addonsPanelFailed"
            visible: root.failWords !== ""
            width: parent.width; horizontalAlignment: Text.AlignHCenter
            text: root.failWords
            wrapMode: Text.WordWrap; elide: Text.ElideNone
            font.pixelSize: Tokens.fsControl; color: Tokens.redText
        }
    }
}
