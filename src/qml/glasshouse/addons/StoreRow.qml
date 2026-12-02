import QtQuick
import QtQuick.Controls
import ".."

// One add-on in a group of the add-on store's page: a calm row, 64 tall. Its tile, its name with
// who made it beside it, and one line of what it does never move, whatever its state; only the
// right end changes, growing to the left: "Install", or "Installed" in quiet words, or the
// install going on with "See steps", or "Set it up" for a set the server has got and that is not
// set up yet.
//
// An add-on from other people has no picture: its tile is a quiet grey one with the first letter
// of its name. A name that is long is cut so that who made it stays in sight; a cut name or line
// is shown whole on hover.
//
// The row shows what it is given and keeps nothing. A press says which part was pressed:
//   opened()     the row itself (a click, Return, Enter or Space on it)
//   acted()      its button ("Install", "See steps" or "Set it up")
// The button shows no busy: the install sheet is where the press is followed.
Item {
    id: root
    objectName: "storeRow:" + rowId

    // The words: the page's StoreText. Read through say() and sayOf(), which give "" while there
    // are none (the row can outlive them for a moment when the page is taken down).
    property var text: null
    function say(name) {
        return text !== null && text !== undefined && text[name] !== undefined ? String(text[name]) : ""
    }
    function sayOf(name, value) {
        return text !== null && text !== undefined && typeof text[name] === "function" ? String(text[name](value)) : ""
    }

    // The row, as the page's store gives it.
    property string rowId: ""
    property string name: ""
    property string by: ""                     // "by <publisher>", or ""
    property string line: ""
    property string icon: ""                   // "" draws the lettered tile
    property string tone: "grey"               // the name of a colour of Tokens
    property string letter: ""
    property string state: "install"           // install | installed | installing | waiting | setUp
    property bool canInstall: false
    property bool canOpen: false
    property bool isSet: false
    property string source: ""
    property bool last: false                  // the group's last row: no hairline under it

    signal opened()
    signal acted()

    readonly property bool going: state === "installing" || state === "waiting"
    readonly property bool setUp: state === "setUp"
    readonly property string stateWords: state === "installed" ? say("installedWords")
                                       : state === "installing" ? say("installingRowWords")
                                       : state === "waiting" ? say("waitingRowWords")
                                       : setUp ? say("notSetUpRowWords") : ""

    width: 800
    height: 64
    implicitWidth: 800
    implicitHeight: 64

    // The row is one stop of the keyboard; its button is the next.
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: stateWords !== "" && text ? text.rowName(name, stateWords) : name
    Accessible.description: line
    Accessible.onPressAction: root.opened()
    Keys.onReturnPressed: function(event) { keyOpen(event) }
    Keys.onEnterPressed: function(event) { keyOpen(event) }
    Keys.onSpacePressed: function(event) { keyOpen(event) }
    function keyOpen(event) {
        event.accepted = true
        if (!event.isAutoRepeat) {
            root.opened()
        }
    }

    // The keyboard's ring round the whole row.
    Rectangle {
        objectName: "storeRowRing"
        visible: root.activeFocus
        anchors.fill: parent; anchors.margins: -2; radius: Tokens.rGroup
        color: "transparent"; border.width: 3; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
    }

    // The whole row opens what it is about; the button takes its own press first.
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: root.opened()
    }

    // ---- what it is: never moves ----
    IconTile {
        objectName: "storeRowTile"
        visible: root.icon !== ""
        x: 16; anchors.verticalCenter: parent.verticalCenter
        size: 36
        icon: root.icon !== "" ? root.icon : "grid"
        tone: Tokens[root.tone] !== undefined && typeof Tokens[root.tone] !== "function" ? Tokens[root.tone] : Tokens.grey
    }
    // The store sends no picture: a quiet tile with the name's first letter.
    Rectangle {
        objectName: "storeRowLetterTile"
        visible: root.icon === ""
        x: 16; anchors.verticalCenter: parent.verticalCenter
        width: 36; height: 36; radius: 10
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.lighter(Tokens.grey, 1.18) }
            GradientStop { position: 1.0; color: Qt.darker(Tokens.grey, 1.12) }
        }
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)
        Txt {
            objectName: "storeRowLetter"
            anchors.centerIn: parent
            text: root.letter
            font.pixelSize: 17; font.weight: Font.DemiBold; color: "white"; elide: Text.ElideNone
        }
    }
    Column {
        id: words_
        x: 66; anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, trail.x - 66 - 20)
        spacing: 3
        Item {
            width: parent.width
            height: Math.max(nameText.implicitHeight, byText.implicitHeight)
            Txt {
                id: nameText
                objectName: "storeRowName"
                // At most 60% of the room, so that who made it is never pushed out.
                width: Math.min(Math.ceil(implicitWidth), Math.floor(words_.width * 0.6))
                anchors.baseline: byText.baseline
                text: root.name
                font.pixelSize: Tokens.fsHeadline; font.weight: Font.DemiBold
                HoverHandler { id: nameHover }
                ToolTip.visible: nameHover.hovered && nameText.truncated
                ToolTip.text: nameText.text
                ToolTip.delay: 700
            }
            Txt {
                id: byText
                objectName: "storeRowBy"
                x: nameText.width + 8
                anchors.bottom: parent.bottom
                width: Math.max(0, parent.width - x)
                text: root.by
                font.pixelSize: Tokens.fsSmall; color: Tokens.text3
            }
        }
        Txt {
            id: lineText
            objectName: "storeRowLine"
            width: parent.width
            text: root.line
            font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            HoverHandler { id: lineHover }
            ToolTip.visible: lineHover.hovered && lineText.truncated
            ToolTip.text: lineText.text
            ToolTip.delay: 700
        }
    }

    // ---- how it stands: one thing at the right, growing to the left ----
    Row {
        id: trail
        anchors.right: parent.right; anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10
        Row {
            objectName: "storeRowInstalled:" + root.rowId
            visible: root.state === "installed"
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            Icon {
                name: "check"; size: 13; strokeWidth: 2.4; color: Tokens.green
                anchors.verticalCenter: parent.verticalCenter
            }
            Txt {
                objectName: "storeRowInstalledWords"
                text: root.say("installedWords")
                font.pixelSize: Tokens.fsControl; font.weight: Font.Medium; color: Tokens.text2
                elide: Text.ElideNone
                anchors.verticalCenter: parent.verticalCenter
            }
        }
        StatusWord {
            objectName: "storeRowState:" + root.rowId
            visible: root.going || root.setUp
            anchors.verticalCenter: parent.verticalCenter
            tone: root.setUp ? "quiet" : root.state === "waiting" ? "attention" : "busy"
            text: root.stateWords
        }
        Btn {
            id: button
            objectName: "storeRowButton:" + root.rowId
            visible: root.state !== "installed"
            anchors.verticalCenter: parent.verticalCenter
            width: 96
            variant: "secondary"
            text: root.going ? root.say("seeStepsWords") : root.setUp ? root.say("setUpRowWords") : root.say("installWords")
            enabled: root.state !== "install" || root.canInstall
            Accessible.name: root.going ? root.sayOf("seeStepsFor", root.name)
                           : root.setUp ? root.sayOf("setUpFor", root.name) : root.sayOf("installFor", root.name)
            onClicked: root.acted()
        }
    }

    Rectangle {
        objectName: "storeRowHairline"
        visible: !root.last
        x: 66; width: Math.max(0, parent.width - x - 16); height: 1
        anchors.bottom: parent.bottom
        color: Tokens.hairline
    }
}
