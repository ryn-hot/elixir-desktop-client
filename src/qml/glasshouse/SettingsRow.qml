import QtQuick

// One setting: a plain title, a help line under it, and its control on the right.
// When that would leave the words less than 180 px, the control goes under the words instead,
// with the spinner, "Saved" or the note beside it, or under it when there is no room beside it.
//
// What the row can say about itself, besides the control:
//   detail      a live line under the help ("Downloads are waiting: the VPN is down."), in the
//               colour of `detailTone`: "" (quiet) | good | attention | bad
//   ask         the request behind the control (an Ask). The row shows a spinner beside the
//               control once the answer takes longer than a moment, "Saved" for a moment when it
//               worked, and what went wrong under the help, with "Try again". A request that
//               takes long says so quietly and the row stays busy.
//   note        a small word beside the control, e.g. "Always on"
//   ownProgress the control is a button that shows busy and done itself, so the row adds only
//               what went wrong
// stacked puts a wide control (a list, a block) under the text; give it the width `innerWidth`.
// A stacked row's own button ("Check again", "Look again") goes in `actions`, at the top right,
// level with the title.
//
// A pressable row is one button that opens something: the whole row is pressed, by the pointer
// and by Return, Enter or Space, and sends `activated()`. It holds no control; it shows `status`
// (a status word in `statusTone`: good | attention | bad | quiet | busy) and a chevron where a
// row's control would be.
Item {
    id: root
    property string title: ""
    property string help: ""
    property string detail: ""
    property string detailTone: ""
    property string note: ""
    property string noteIcon: ""
    property Item ask: null
    property string savedWords: "Saved"
    property bool ownProgress: false
    property bool last: false
    property bool stacked: false
    property bool shown: true              // false takes the row away; a section counts the rows that show
    property bool pressable: false
    property string status: ""
    property string statusTone: "good"
    signal activated()
    readonly property bool isSettingsRow: true
    visible: shown
    property bool flashing: false          // lit for a moment, when a search brought the person here
    default property alias control: slot.data
    property alias actions: actionSlot.data
    readonly property real innerWidth: width - 36
    readonly property bool asking: !ownProgress && ask !== null && ask.slow === true
    readonly property bool saved: (!ownProgress && ask !== null && ask.done === true) || savedHere
    // For a setting kept on this computer, which is saved the moment it is set: no request to
    // wait for, so the row is told to say "Saved" for a moment.
    property bool savedHere: false
    function noteSaved() { savedHere = true; savedOff.restart() }
    // Set on a row that saves on this computer (and so calls noteSaved): room for "Saved" is then
    // kept from the start, and the words do not wrap again when it appears.
    property bool savesHere: false
    readonly property string problem: ask !== null ? String(ask.error || "") : ""
    // The request is taking long; the row says it is still going, quietly, and stays busy.
    readonly property string stillGoing: ask !== null && ask.waiting === true ? String(ask.stillGoing || "") : ""
    // The change was made, but the list the app fetches afterwards did not arrive.
    // It is said until the next press, not only for the moment "Saved" shows.
    readonly property string staleWords: ask !== null && ask.stale === true ? "What is shown here may be out of date." : ""
    readonly property color detailInk: detailTone === "good" ? Tokens.green : detailTone === "attention" ? Tokens.orange
                                     : detailTone === "bad" ? Tokens.redText : Tokens.text2
    // Room kept beside the control for the spinner, "Saved" or the note, so that the words do
    // not wrap again when one of them appears, and are never drawn over.
    readonly property bool keepsRoom: (ask !== null && !ownProgress) || note !== "" || savesHere
    readonly property real feedbackRoom: stacked ? 0 : keepsRoom || savedHere
                                         ? Math.max(Math.ceil(roomMetrics.advanceWidth(savedWords)) + 30, note !== "" ? Math.ceil(roomMetrics.advanceWidth(note)) + 30 : 0) : 0
    // Too narrow for the words beside the control: the control goes under them. Only the room
    // kept from the start counts, so a row does not flip while "Saved" shows for a moment.
    readonly property bool under: !stacked && !pressable && slot.width > 0
                                  && width - 36 - slot.width - 24 - (keepsRoom ? feedbackRoom : 0) < 180
    // A control under the words that leaves no room beside it: the spinner, "Saved" or the note
    // goes under the control, and the line for it is kept from the start.
    readonly property bool feedbackBelow: under && keepsRoom && slot.width + feedbackRoom > width - 36
    implicitWidth: 720
    implicitHeight: stacked ? Math.max(words.implicitHeight, topRight.height - 4) + (slot.height > 0 ? slot.height + 12 : 0) + 32
                    : under ? words.implicitHeight + 12 + trailing.height + (feedbackBelow ? 6 + feedback.height : 0) + 32
                    : Math.max(78, words.implicitHeight + 38, trailing.height + 28, pressTrail.height + 28)
    height: implicitHeight
    // A pressable row is a Tab stop. Set here in order, not bound: a row that stops being
    // pressable while it holds the keyboard gives it up FIRST, to the focus scope around it with
    // no control ringed (what owns the scope decides who takes it next), and only then leaves the
    // Tab order. Qt refuses to take the active focus item out of the Tab order, which would leave
    // the keyboard on a row that draws no ring and does nothing. A row that is not pressable can
    // still be given the keyboard by code, and lets every key through.
    activeFocusOnTab: false
    Component.onCompleted: activeFocusOnTab = pressable
    onPressableChanged: {
        if (!pressable && root.focus && root.activeFocus) {
            root.focus = false
        }
        activeFocusOnTab = pressable
    }
    Accessible.role: pressable ? Accessible.Button : Accessible.Grouping
    Accessible.name: title
    // what went wrong is part of what the row says, for a screen reader too
    Accessible.description: pressable ? [help, status, problem].filter(function(one) { return one !== "" }).join(" ")
                                      : problem !== "" ? help + " " + problem : help
    Accessible.onPressAction: if (pressable) activated()
    Keys.onReturnPressed: function(event) { keyPressed(event) }
    Keys.onEnterPressed: function(event) { keyPressed(event) }
    Keys.onSpacePressed: function(event) { keyPressed(event) }
    // A pressable row is pressed once by Return, Enter or Space; a held key's repeats do nothing
    // more. Any other row lets the key go on, as a row always has, so that a key its control
    // does not take reaches what holds the row.
    function keyPressed(event) {
        if (!pressable) {
            event.accepted = false
            return
        }
        event.accepted = true
        if (!event.isAutoRepeat) {
            activated()
        }
    }

    FontMetrics { id: roomMetrics; font.family: Tokens.fontFamily; font.pixelSize: Tokens.fsSmall }
    function flash() { flashing = true; flashOff.restart() }
    Timer { id: flashOff; interval: 1400; onTriggered: root.flashing = false }
    Timer { id: savedOff; interval: 2200; onTriggered: root.savedHere = false }
    Rectangle {
        anchors.fill: parent; anchors.margins: 4; radius: Tokens.rControl
        color: Tokens.accentSoft
        opacity: root.flashing ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 260; easing.type: Tokens.ease } }
    }
    // A pressable row lights under the pointer and darkens while pressed, and is ringed while it
    // has the keyboard.
    Rectangle {
        objectName: "rowPressFill"
        visible: root.pressable
        anchors.fill: parent; anchors.margins: 4; radius: Tokens.rControl
        color: rowTap.pressed ? Qt.rgba(0, 0, 0, 0.22) : rowHover.hovered ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.0)
    }
    Rectangle {
        objectName: "rowRing"
        visible: root.pressable && root.activeFocus
        anchors.fill: parent; anchors.margins: 3; radius: Tokens.rGroup - 2
        color: "transparent"; border.width: 3; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.55)
    }

    Column {
        id: words
        x: 18; y: root.stacked || root.under ? 16 : Math.round((parent.height - implicitHeight) / 2)
        width: root.stacked ? parent.width - 36 - (topRight.width > 0 ? topRight.width + 16 : 0)
             : root.under ? parent.width - 36
             : parent.width - 36 - trailing.width - 24 - root.feedbackRoom - (root.pressable ? pressTrail.width + 12 : 0)
        spacing: 3
        Txt { objectName: "rowTitle"; width: parent.width; text: root.title; font.pixelSize: Tokens.fsBody; font.weight: Font.Medium; wrapMode: Text.WordWrap; elide: Text.ElideNone }
        Txt {
            objectName: "rowHelp"
            visible: root.help !== ""
            width: parent.width; text: root.help; font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
        Txt {
            objectName: "rowDetail"
            visible: root.detail !== ""
            width: parent.width; text: root.detail; font.pixelSize: Tokens.fsSmall; color: root.detailInk
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
        Txt {
            objectName: "rowWaiting"
            visible: root.stillGoing !== ""
            width: parent.width; text: root.stillGoing; font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
        Txt {
            objectName: "rowStale"
            visible: root.staleWords !== ""
            width: parent.width; text: root.staleWords; font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
        // what went wrong, beside the setting it belongs to
        Item {
            objectName: "rowProblem"
            visible: root.problem !== ""
            width: parent.width; height: visible ? Math.max(problemText.implicitHeight, again.visible ? again.height : 0) + 4 : 0
            Icon { id: problemIcon; y: 5; name: "warning"; size: 13; color: Tokens.redText; strokeWidth: 2.0 }
            Txt {
                id: problemText
                objectName: "rowProblemText"
                x: 19; y: 4; width: parent.width - 19 - (again.visible ? again.width + 10 : 0)
                text: root.problem; font.pixelSize: Tokens.fsSmall; color: Tokens.redText
                wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
            }
            Btn {
                id: again
                objectName: "rowTryAgain"
                visible: root.ask !== null && root.ask.offersRetry === true
                anchors.right: parent.right; y: 0
                size: "small"; variant: "quiet"; text: "Try again"
                onClicked: if (root.ask) root.ask.retry()
            }
        }
    }
    // spinner, then "Saved", or the note: in the room kept for them beside the control (after
    // it, when the control is under the words, or under it when there is no room after it)
    Row {
        id: feedback
        objectName: "rowState"
        visible: root.asking || root.saved || root.note !== ""
        spacing: 5
        x: root.stacked ? topRight.x - width - (topRight.width > 0 ? 12 : 0)
         : root.feedbackBelow ? 18
         : root.under ? trailing.x + trailing.width + 10 : trailing.x - width - 10
        y: root.stacked ? 18
         : root.feedbackBelow ? trailing.y + trailing.height + 6
         : root.under ? trailing.y + Math.round((trailing.height - height) / 2) : Math.round((parent.height - height) / 2)
        height: 16
        Spinner { visible: root.asking; size: 13; color: Tokens.text2; anchors.verticalCenter: parent.verticalCenter }
        Icon { visible: root.saved && !root.asking; name: "check"; size: 13; strokeWidth: 2.4; color: Tokens.green; anchors.verticalCenter: parent.verticalCenter }
        Txt {
            objectName: "rowSaved"
            visible: root.saved && !root.asking
            text: root.savedWords; font.pixelSize: Tokens.fsSmall; color: Tokens.green; elide: Text.ElideNone
            anchors.verticalCenter: parent.verticalCenter
        }
        Icon { visible: !root.asking && !root.saved && root.noteIcon !== ""; name: root.noteIcon !== "" ? root.noteIcon : "dot"; size: 12; strokeWidth: 2.2; color: Tokens.text3; anchors.verticalCenter: parent.verticalCenter }
        Txt {
            objectName: "rowNote"
            visible: !root.asking && !root.saved && root.note !== ""
            text: root.note; font.pixelSize: Tokens.fsSmall; color: Tokens.text3; elide: Text.ElideNone
            anchors.verticalCenter: parent.verticalCenter
        }
    }
    // a stacked row's own button, at the top right, level with the title
    Item {
        id: topRight
        width: actionSlot.width; height: actionSlot.height
        x: parent.width - width - 18
        y: 12
        Row { id: actionSlot; spacing: 10 }
    }
    Item {
        id: trailing
        width: slot.width; height: slot.height
        x: root.stacked || root.under ? 18 : parent.width - width - 18
        y: root.stacked ? words.y + Math.max(words.implicitHeight, topRight.height) + 12
         : root.under ? words.y + words.implicitHeight + 12 : Math.round((parent.height - height) / 2)
        Row { id: slot; spacing: 10 }
    }
    // A pressable row's status word and chevron, in place of a control.
    Row {
        id: pressTrail
        visible: root.pressable
        width: visible ? implicitWidth : 0
        height: visible ? implicitHeight : 0
        x: parent.width - width - 18
        y: Math.round((parent.height - height) / 2)
        spacing: 12
        StatusWord {
            objectName: "rowStatus"
            visible: root.status !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.status; tone: root.statusTone
        }
        Item {
            objectName: "rowChevron"
            width: 32; height: 32
            Icon { anchors.centerIn: parent; name: "chevron-right"; size: 13; strokeWidth: 2.4; color: Tokens.text3 }
        }
    }
    HoverHandler { id: rowHover; enabled: root.pressable; cursorShape: Qt.PointingHandCursor }
    TapHandler { id: rowTap; enabled: root.pressable; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.activated() }
    Rectangle {
        visible: !root.last
        x: 18; width: parent.width - 36; height: 1; anchors.bottom: parent.bottom; color: Tokens.hairline
    }
}
