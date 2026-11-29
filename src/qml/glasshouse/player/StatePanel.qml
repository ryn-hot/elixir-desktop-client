import QtQuick
import ".."

// What the page shows when nothing plays and nothing starts, in the middle of the window:
//   "Finished" and "Back", large over the last picture, with no panel (no sentence, no "Try
//   again": the film simply ran out);
//   "Playback stopped", a sentence and "Back", in a calm glass panel;
//   "No answer came from the server.", "Try again" and "Back", in a panel with the orange
//   "needs you" sign.
// The keyboard starts on its first button, so Return does the obvious thing. Its ring is drawn
// only once a key was used on the panel: nobody used the keyboard to get there, and over the
// dimmed picture a ring at once reads as a choice already made.
//
//   title, sentence     the words ("" for no sentence)
//   againText           "Try again"; "" hides it
//   backText            "Back"
//   showFocus           whether the keyboard's place is drawn; the panel turns it on at the
//                       first key pressed on it
//   againRequested()    "Try again"
//   backRequested()     "Back"
Item {
    id: root
    objectName: "playerStatePanel"
    property string title: ""
    property string sentence: ""
    property string againText: ""
    property string backText: "Back"
    property bool showFocus: false
    signal againRequested()
    signal backRequested()

    // The plain end: the title and Back alone, straight on the picture.
    readonly property bool plain: sentence === "" && againText === ""
    readonly property bool needsYou: againText !== ""

    width: plain ? endColumn.implicitWidth : Math.min(400, parent ? parent.width - 64 : 400)
    height: plain ? endColumn.implicitHeight : body.implicitHeight + 48
    Accessible.role: Accessible.AlertMessage
    Accessible.name: sentence !== "" ? title + " " + sentence : title

    // The first button there is, given the keyboard.
    function focusFirst() {
        var first = findFirst()
        if (first !== null) {
            first.forceActiveFocus()
        }
    }
    function findFirst() {
        if (plain) {
            return endBack
        }
        return againText !== "" ? panelAgain : panelBack
    }
    Component.onCompleted: focusFirst()
    onVisibleChanged: if (visible) focusFirst()
    onPlainChanged: if (visible) Qt.callLater(focusFirst)
    onAgainTextChanged: if (visible) Qt.callLater(focusFirst)
    // A key on a button shows where the keyboard is from then on. Return, Enter and Space are
    // the button's own and press it at once.
    function keyUsed(event) {
        showFocus = true
        event.accepted = false
    }

    // ---- the plain end ----
    Column {
        id: endColumn
        visible: root.plain
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 18
        Txt {
            objectName: "playerStateTitle"
            visible: root.plain
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.title; font.pixelSize: Tokens.fsTitle1; font.weight: Font.Bold; elide: Text.ElideNone
        }
        Btn {
            id: endBack
            objectName: root.plain ? "playerStateBack" : ""
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.backText; icon: "chevron-left"; size: "large"; variant: "secondary"; onArt: true
            focused: activeFocus && root.showFocus
            Keys.onPressed: function(event) { root.keyUsed(event) }
            onClicked: root.backRequested()
        }
    }

    // ---- the panel ----
    PressShield { anchors.fill: parent; visible: !root.plain }
    PlayerGlass { anchors.fill: parent; visible: !root.plain; radius: Tokens.rPanel; strong: true }
    Column {
        id: body
        visible: !root.plain
        x: 24; y: 24; width: root.width - 48
        spacing: 0
        Row {
            spacing: 12
            Rectangle {
                objectName: "playerStateSign"
                visible: root.needsYou
                width: 32; height: 32; radius: 9
                anchors.verticalCenter: parent.verticalCenter
                color: Qt.rgba(Tokens.orange.r, Tokens.orange.g, Tokens.orange.b, 0.20)
                Icon { anchors.centerIn: parent; name: "warning"; size: 17; color: Tokens.orange }
            }
            Txt {
                objectName: root.plain ? "" : "playerStateTitle"
                anchors.verticalCenter: parent.verticalCenter
                width: body.width - (root.needsYou ? 44 : 0)
                text: root.title; font.pixelSize: Tokens.fsTitle3; font.weight: Font.Bold
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
        }
        Item { visible: root.sentence !== ""; width: 1; height: 10 }
        Txt {
            objectName: "playerStateSentence"
            visible: root.sentence !== ""
            width: body.width
            text: root.sentence; font.pixelSize: Tokens.fsBody; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
        Item { width: 1; height: 22 }
        Flow {
            width: body.width
            spacing: 8
            Btn {
                id: panelAgain
                objectName: "playerStateAgain"
                visible: root.againText !== ""
                text: root.againText; variant: "primary"
                focused: activeFocus && root.showFocus
                Keys.onPressed: function(event) { root.keyUsed(event) }
                onClicked: root.againRequested()
            }
            Btn {
                id: panelBack
                objectName: root.plain ? "" : "playerStateBack"
                text: root.backText
                // Alone, Back is the one thing to do; beside "Try again" it is the other choice.
                variant: root.againText !== "" ? "secondary" : "primary"
                icon: root.againText !== "" ? "" : "chevron-left"
                focused: activeFocus && root.showFocus
                Keys.onPressed: function(event) { root.keyUsed(event) }
                onClicked: root.backRequested()
            }
        }
    }
}
