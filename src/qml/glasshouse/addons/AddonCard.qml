import QtQuick
import QtQuick.Controls
import ".."

// One add-on's card on the Add-ons page: 120 tall, as wide as its column.
//
// Its top says what the add-on is and never moves: the tile, the name, the add-on's own line and,
// at the top right, its status word. Its foot says how it is now and changes in place: what is
// true now (or, after a press that did not work, why; and for an add-on that is not working, its
// sentence too, in red with the mark), the one button that matters now, and More. The button sits
// in a slot of fixed width that ends just before More, at its own natural width, right-aligned: a
// word that changes never pushes anything, and the card never changes size or place whatever its
// status. The sentence takes the room the button leaves (up to More when there is no button) and
// wraps to two lines at most, so a reason is read whole; one longer still is cut after its second
// line and shown whole on hover. A cut name or line is shown whole on hover too.
//
// The card shows what it is given and keeps nothing. A press says which part was pressed:
//   opened()       the card itself (a click, Return, Enter or Space on it): open the add-on's page
//   acted()        its one button
//   picked(id)     an item of More: turnOff | turnOn | remove
Item {
    id: root
    objectName: "addonCard:" + addonId

    // The words; the page hands in its own, else the card keeps its own.
    property var text: null
    AddonsText { id: ownWords }
    readonly property var wordList: text !== null && text !== undefined ? text : ownWords

    // The row, as the store gives it.
    property string addonId: ""
    property string name: ""
    property string line: ""
    property string icon: "sliders"
    property string tone: "grey"               // the name of a colour of Tokens
    property string statusWords: ""
    property string statusTone: "quiet"        // good | attention | bad | quiet | busy
    property string sentence: ""
    property string error: ""                  // "" or why the last press did not work
    property string action: ""
    property string actionWords: ""
    property string actionStyle: ""            // primary | secondary | quiet
    property bool actionEnabled: false
    property bool actionBusy: false
    property bool actionDone: false
    property bool removing: false
    property bool canTurnOff: false
    property bool canTurnOn: false
    property bool canRemove: false
    property bool canOpen: true

    signal opened()
    signal acted()
    signal picked(string id)

    // The room kept for the button, whatever it says.
    readonly property int slotWidth: 160
    // The foot's line in red with the mark: why a press did not work, or a "Not working" add-on.
    readonly property bool alarm: error !== "" || statusTone === "bad"

    // More's items: only what may be done to this add-on now.
    readonly property var moreItems: {
        var out = []
        if (canTurnOff) {
            out.push({ id: "turnOff", text: root.wordList.turnOffWords })
        } else if (canTurnOn) {
            out.push({ id: "turnOn", text: root.wordList.turnOnWords })
        }
        if (canRemove) {
            out.push({ id: "remove", text: root.wordList.removeWords, destructive: true })
        }
        return out
    }

    width: 564
    height: 120
    implicitWidth: 564
    implicitHeight: 120

    // The card is one stop of the keyboard; its button and More are the next two.
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: wordList.cardName(name, statusWords)
    Accessible.description: error !== "" ? error : sentence
    Accessible.onPressAction: open()
    Keys.onReturnPressed: function(event) { keyOpen(event) }
    Keys.onEnterPressed: function(event) { keyOpen(event) }
    Keys.onSpacePressed: function(event) { keyOpen(event) }

    function open() {
        if (canOpen) {
            opened()
        }
    }
    function keyOpen(event) {
        event.accepted = true
        if (!event.isAutoRepeat) {
            open()
        }
    }
    // A control of the card had the keyboard and was turned off or went (its button turned
    // "Starting", say): the keyboard goes to the card rather than to nowhere.
    function keyboardBack() {
        if (!root.visible || !root.enabled) {
            return
        }
        // Nowhere: no item, or a scope that holds the card (the page's stack, the window).
        var window = root.Window.window
        var at = window ? window.activeFocusItem : null
        var nowhere = at === null || at === undefined
        for (var up = root.parent; !nowhere && up !== null && up !== undefined; up = up.parent) {
            nowhere = up === at
        }
        if (nowhere || (window && at === window.contentItem)) {
            root.forceActiveFocus()
        }
    }

    // The keyboard's ring round the whole card.
    Rectangle {
        objectName: "addonFocusRing"
        visible: root.activeFocus
        anchors.fill: parent; anchors.margins: -4; radius: Tokens.rGroup + 4
        color: "transparent"; border.width: 3; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
    }
    Rectangle {
        anchors.fill: parent; radius: Tokens.rGroup
        color: Tokens.group; border.width: 1; border.color: Tokens.groupBorder
    }

    // The whole card opens the add-on's page; the button and More take their own presses first.
    HoverHandler { enabled: root.canOpen; cursorShape: Qt.PointingHandCursor }
    TapHandler {
        enabled: root.canOpen
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: root.open()
    }

    // ---- what it is: never moves ----
    IconTile {
        objectName: "addonTile"
        x: 16; y: 16; size: 40
        icon: root.icon
        tone: Tokens[root.tone] !== undefined && typeof Tokens[root.tone] !== "function" ? Tokens[root.tone] : Tokens.grey
    }
    Column {
        x: 68; y: 17; spacing: 3
        width: Math.max(0, root.width - 68 - 16 - word.width - 16)
        Txt {
            id: nameText
            objectName: "addonName"
            width: parent.width
            text: root.name
            font.pixelSize: Tokens.fsHeadline; font.weight: Font.DemiBold
            HoverHandler { id: nameHover }
            ToolTip.visible: nameHover.hovered && nameText.truncated
            ToolTip.text: nameText.text
            ToolTip.delay: 700
        }
        Txt {
            id: lineText
            objectName: "addonLine"
            width: parent.width
            text: root.line
            font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            HoverHandler { id: lineHover }
            ToolTip.visible: lineHover.hovered && lineText.truncated
            ToolTip.text: lineText.text
            ToolTip.delay: 700
        }
    }
    // The word grows to the left only: it is held by its right edge.
    StatusWord {
        id: word
        objectName: "addonStatus:" + root.addonId
        anchors.right: parent.right; anchors.rightMargin: 18
        y: 17
        text: root.statusWords
        tone: root.statusTone
    }

    Rectangle { objectName: "addonHairline"; x: 16; y: 70; width: root.width - 32; height: 1; color: Tokens.hairline }

    // ---- how it is now: changes in place ----
    Item {
        id: foot
        y: 71; width: root.width; height: root.height - 71

        // Up to 12 before the button as it is drawn now, or before More when there is none.
        Item {
            x: 16
            width: Math.max(0, (button.visible ? slot.x + slot.width - button.width : more.x) - 12 - x)
            height: parent.height
            Icon {
                id: mark
                objectName: "addonErrorMark"
                visible: root.alarm
                // On the first line's middle, whether the line is one or two.
                y: said.y + Math.round((said.lineCount > 1 ? said.height / said.lineCount : said.height) / 2 - height / 2)
                name: "warning"; size: 13; strokeWidth: 2.2; color: Tokens.redText
            }
            Txt {
                id: said
                objectName: "addonSentence:" + root.addonId
                x: root.alarm ? mark.width + 6 : 0
                width: parent.width - x
                anchors.verticalCenter: parent.verticalCenter
                text: root.error !== "" ? root.error : root.sentence
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
                font.pixelSize: Tokens.fsControl
                color: root.alarm ? Tokens.redText : Tokens.text2
                // The whole line, when it is cut, on hover.
                HoverHandler { id: saidHover }
                ToolTip.visible: saidHover.hovered && said.truncated
                ToolTip.text: said.text
                ToolTip.delay: 700
            }
        }

        // The button's slot: its place and width never change; the button keeps its own width.
        Item {
            id: slot
            objectName: "addonActionSlot"
            width: root.slotWidth; height: 32
            anchors.right: more.left; anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            Btn {
                id: button
                objectName: "addonAction:" + root.addonId
                visible: root.actionWords !== ""
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: root.actionWords
                // Sized for its own words, so the spinner and the tick do not widen it.
                sizeFor: root.actionWords
                variant: root.actionStyle !== "" ? root.actionStyle : "secondary"
                enabled: root.actionEnabled && !root.actionBusy
                busy: root.actionBusy
                done: root.actionDone
                Accessible.name: root.wordList.actionName(root.actionWords, root.name)
                onClicked: root.acted()
                onActiveFocusChanged: if (!activeFocus && (!enabled || !visible)) Qt.callLater(root.keyboardBack)
            }
            // A button that is busy or turned off takes no press, and the press does not open the
            // card under it either.
            PressShield {
                anchors.fill: button
                visible: button.visible && !button.live
            }
        }

        MoreMenu {
            id: more
            objectName: "addonMore:" + root.addonId
            anchors.right: parent.right; anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            size: 32
            items: root.moreItems
            label: root.wordList.moreFor(root.name)
            onPicked: function(id) { root.picked(id) }
            onHasKeyboardChanged: if (!hasKeyboard && root.moreItems.length === 0) Qt.callLater(root.keyboardBack)
        }
    }
}
