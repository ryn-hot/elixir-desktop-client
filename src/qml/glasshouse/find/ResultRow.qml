import QtQuick
import ".."

// One search result of Find & Add, on the grid of a download's row so that the pills and the
// buttons line up down the list:
//   poster · title and year / what it is and who found it / what it is about · the pill and its
//   words (once it has been asked for) · its buttons at the right
//
// The row shows what the search store gives it and never changes itself. Its buttons come from
// the store's data ({ id, text, primary, enabled, busy }), and a press only asks (`pressed(id)`):
// the page owns the requests. A busy or switched-off button asks nothing.
//
// Each button is a Tab stop. Up and Down go to the row above and below (`above` and `below`,
// which the page sets), to the button of the same kind there when it has one.
//
// A row narrower than its grid needs (a narrow window) goes on two lines, as a download's row
// does: the words with the buttons at the right, then under the words the pill and its words.
// The buttons keep their own room, and nothing runs under them. The sentence beside the pill is
// never cut: on the grid it may take two lines, and when it needs more the row takes its
// two-line form, where the sentence wraps as far as it needs.
Item {
    id: root
    // what the search store gives for each row
    property string rowKey: ""
    property string title: ""
    property string yearWords: ""
    property string kindWords: ""
    property string foundWords: ""
    property string about: ""
    property string posterUrl: ""
    property bool asked: false
    property string pill: "other"
    property string pillWords: ""
    property string standingWords: ""
    property string sentenceTone: ""       // "" | attention | bad
    property var buttons: []
    property string errorWords: ""
    property string reasonWords: ""
    property string detailWords: ""        // the server's own words, quoted, shown under "Details"
    property bool canRetry: false
    // how it sits in the list
    property bool last: false
    property Item above: null
    property Item below: null

    signal pressed(string id)
    signal retryPressed()

    // The grid, from the drawing.
    readonly property int rowH: 88
    readonly property int wordsX: 82
    readonly property int pillX: 480
    readonly property int pillW: 116
    readonly property int sentX: pillX + pillW + 20
    readonly property int controlsRight: 18
    readonly property int controlsW: 264   // the widest pair: "Choose episodes…" and "Add show"
    readonly property int minSentence: 120
    readonly property bool wide: width >= sentX + minSentence + 24 + controlsW + controlsRight
                                 && (!asked || sentenceFit.lineCount <= 2)
    readonly property bool strongWords: sentenceTone !== "" || pill === "downloading"
    readonly property real narrowWordsH: standingSlot.item !== null ? standingSlot.item.wordsHeight : 0
    readonly property int lineTwo: !wide && asked ? Math.max(30, Math.ceil(narrowWordsH) + 10) : 0
    readonly property int band: rowH + lineTwo
    readonly property bool hasProblem: errorWords !== ""
    property bool detailsOpen: false
    onDetailWordsChanged: if (detailWords === "") detailsOpen = false
    readonly property int problemH: hasProblem ? 40 + (detailsOpen ? detailLine.height + 6 : 0) : 0

    implicitWidth: 1144
    implicitHeight: band + problemH
    height: implicitHeight

    Accessible.role: Accessible.ListItem
    Accessible.name: [title, yearWords, pillWords, standingWords].filter(function(w) { return w !== "" }).join(", ")
    Accessible.description: [errorWords, reasonWords].filter(function(w) { return w !== "" }).join(" ")

    // The entry of one button in the store's data, or null.
    function entry(id) {
        var list = buttons || []
        for (var i = 0; i < list.length; ++i) {
            if (list[i] && list[i].id === id) return list[i]
        }
        return null
    }
    readonly property var slots: [chooseBtn, addBtn, downloadsBtn, reviewBtn, openBtn]
    function usable(button) { return button.visible && button.enabled }
    // Puts the keyboard on this row: on the button of the kind asked for when it has one, else
    // the blue one, else the first that can be pressed. Returns whether it could.
    function takeKeyboard(prefer) {
        var wanted = null
        for (var i = 0; i < slots.length; ++i) {
            if (slots[i].buttonId === prefer && usable(slots[i])) wanted = slots[i]
        }
        for (var b = 0; wanted === null && b < slots.length; ++b) {
            if (usable(slots[b]) && slots[b].variant === "primary" && !slots[b].busy) wanted = slots[b]
        }
        for (var f = 0; wanted === null && f < slots.length; ++f) {
            if (usable(slots[f])) wanted = slots[f]
        }
        var retry = problemSlot.item !== null ? problemSlot.item.retry : null
        if (wanted === null && retry !== null && retry.visible) wanted = retry
        if (wanted === null) return false
        wanted.forceActiveFocus(Qt.TabFocusReason)
        return true
    }
    // A button that goes, or is switched off, while it has the keyboard hands it on, so the
    // keyboard stays in the row. An add that worked hands it to "See in Downloads".
    function keepKeyboard(lost) {
        var window = root.Window.window
        var holder = window ? window.activeFocusItem : null
        if (holder === null || holder === window.contentItem || !holder.visible || !holder.enabled) {
            takeKeyboard(lost === "add" ? "downloads" : lost)
        }
    }
    // Up and Down: the row above or below that can take the keyboard, or what holds the list.
    function move(step, from) {
        for (var next = step < 0 ? above : below; next !== null && next !== undefined;
             next = step < 0 ? next.above : next.below) {
            if (typeof next.takeKeyboard !== "function") {
                next.forceActiveFocus(Qt.TabFocusReason)
                return true
            }
            if (next.takeKeyboard(from)) return true
        }
        return false
    }
    Keys.onUpPressed: function(event) { event.accepted = move(-1, focusedId()) }
    Keys.onDownPressed: function(event) { event.accepted = move(1, focusedId()) }
    function focusedId() {
        for (var i = 0; i < slots.length; ++i) {
            if (slots[i].activeFocus) return slots[i].buttonId
        }
        return ""
    }

    Rectangle {
        visible: !root.last || root.hasProblem
        x: root.wordsX; width: Math.max(0, root.width - root.wordsX - 18); height: 1
        y: root.height - 1; color: Tokens.hairline
    }

    // ── the poster, or a plate with the title's first letter ──
    Item {
        x: 18; width: 48; height: 72; y: Math.round((root.rowH - height) / 2)
        Art {
            objectName: "resultPoster"
            anchors.fill: parent
            source: root.posterUrl; title: root.title; radius: Tokens.rTiny; decodeWidth: 96
        }
        Rectangle { anchors.fill: parent; radius: Tokens.rTiny; color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14) }
    }

    // ── three lines of words ──
    Column {
        id: wordsBox
        objectName: "resultAboutBox"
        x: root.wordsX
        width: Math.max(0, root.wide ? root.pillX - root.wordsX - 20 : controls.x - 20 - root.wordsX)
        y: Math.round((root.rowH - height) / 2)
        spacing: 4
        Item {
            width: parent.width; height: titleText.height
            Txt {
                id: titleText
                objectName: "resultTitle"
                width: Math.min(implicitWidth, parent.width - (yearText.visible ? yearText.implicitWidth + 8 : 0))
                text: root.title; font.pixelSize: Tokens.fsBody; font.weight: Font.DemiBold
            }
            Txt {
                id: yearText
                objectName: "resultYear"
                visible: text !== ""
                x: titleText.width + 8; anchors.baseline: titleText.baseline
                text: root.yearWords; font.pixelSize: Tokens.fsBody; color: Tokens.text3; elide: Text.ElideNone
            }
        }
        Txt {
            objectName: "resultSub"
            width: parent.width
            text: [root.kindWords, root.foundWords].filter(function(w) { return w !== "" }).join("  ·  ")
            font.pixelSize: Tokens.fsSmall; color: Tokens.text2
        }
        Txt {
            objectName: "resultAbout"
            visible: text !== ""
            width: parent.width
            maximumLineCount: 1
            text: root.about; font.pixelSize: Tokens.fsSmall; color: Tokens.text3
        }
    }

    // ── where it stands: on the grid when wide, on the second line when narrow ──
    Loader {
        id: standingSlot
        active: root.asked
        visible: active
        x: root.wide ? root.pillX : root.wordsX
        y: root.wide ? Math.round((root.rowH - 24) / 2) : root.rowH - 4
        width: root.wide ? Math.max(0, controls.x - 24 - root.pillX) : Math.max(0, root.width - root.wordsX - root.controlsRight)
        height: 24
        sourceComponent: Item {
            readonly property real wordsHeight: standingText.height
            Pill {
                objectName: "resultPill"
                width: root.pillW; height: 24
                kind: root.pill; text: root.pillWords
            }
            Txt {
                id: standingText
                objectName: "resultStanding"
                x: root.pillW + 20
                // On the grid, centred on the pill; on the second line, its first line beside it.
                y: root.wide ? Math.round((parent.height - height) / 2)
                             : Math.round((parent.height - height / Math.max(1, lineCount)) / 2)
                width: Math.max(0, parent.width - x)
                wrapMode: Text.WordWrap; elide: Text.ElideNone
                text: root.standingWords; font.pixelSize: Tokens.fsControl
                font.weight: root.strongWords ? Font.DemiBold : Font.Normal
                color: root.sentenceTone === "attention" ? Tokens.orange
                     : root.sentenceTone === "bad" ? Tokens.redText
                     : root.pill === "downloading" ? Tokens.text : Tokens.text2
            }
        }
    }

    // ── the buttons, in their own room at the right, always in the store's order ──
    // One button for each kind of press, bound to its entry, so a button keeps the keyboard
    // while the store updates the row in place.
    component Slot: Btn {
        id: slot
        property string buttonId: ""
        readonly property var given: root.entry(buttonId)
        objectName: "resultButton_" + buttonId
        visible: given !== null
        text: given !== null ? String(given.text) : ""
        variant: given !== null && given.primary === true ? "primary" : "secondary"
        // A busy button stays enabled, so that it keeps the keyboard; it takes no press.
        enabled: given !== null && (given.enabled !== false || given.busy === true)
        busy: given !== null && given.busy === true
        Accessible.description: root.title
        onClicked: if (given !== null && given.enabled !== false && !busy) root.pressed(buttonId)
        onActiveFocusChanged: if (!activeFocus) Qt.callLater(function() { if (!slot.visible || !slot.enabled) root.keepKeyboard(slot.buttonId) })
    }
    Row {
        id: controls
        anchors.right: parent.right; anchors.rightMargin: root.controlsRight
        y: Math.round((root.rowH - 32) / 2)
        spacing: 8
        Slot { id: chooseBtn; buttonId: "choose" }
        Slot {
            id: addBtn
            buttonId: "add"
            icon: "plus"
            // Keeps its width when it turns busy, so nothing beside it moves.
            width: Math.max(implicitWidth, root.entry("choose") !== null ? 112 : 100)
        }
        Slot { id: downloadsBtn; buttonId: "downloads" }
        Slot { id: reviewBtn; buttonId: "review" }
        Slot { id: openBtn; buttonId: "open" }
    }

    // ── what went wrong with its add, under the row ──
    Loader {
        id: problemSlot
        active: root.hasProblem
        visible: active
        y: root.band - 8; width: root.width
        height: root.problemH
        sourceComponent: Item {
            readonly property Item retry: retrySlot.item
            Row {
                id: problemRow
                x: root.wordsX; y: 20 - Math.round(height / 2)
                width: Math.max(0, (retrySlot.visible ? retrySlot.x : root.width - root.controlsRight) - 16 - root.wordsX)
                spacing: 8
                Icon { name: "warning"; size: 14; strokeWidth: 2.2; color: Tokens.redText; anchors.verticalCenter: parent.verticalCenter }
                Txt {
                    id: problemText
                    objectName: "resultProblem"
                    width: Math.min(implicitWidth, problemRow.width - 22)
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.errorWords; font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold; color: Tokens.redText
                }
                Txt {
                    objectName: "resultProblemReason"
                    visible: text !== ""
                    width: Math.max(0, Math.min(implicitWidth, problemRow.width - 22 - problemText.width - 8 - (detailsSlot.active ? 80 : 0)))
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.reasonWords; font.pixelSize: Tokens.fsControl; color: Tokens.text2
                }
                Loader {
                    id: detailsSlot
                    active: root.detailWords !== ""
                    visible: active
                    anchors.verticalCenter: parent.verticalCenter
                    sourceComponent: Btn {
                        objectName: "resultDetails"
                        size: "small"; variant: "quiet"; text: "Details"
                        Accessible.description: root.title
                        onClicked: root.detailsOpen = !root.detailsOpen
                    }
                }
            }
            Txt {
                objectName: "resultDetailWords"
                visible: root.detailsOpen
                x: root.wordsX + 22; y: 36
                width: Math.max(0, root.width - x - root.controlsRight)
                text: root.detailWords; font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
            Loader {
                id: retrySlot
                active: root.canRetry
                visible: active
                anchors.right: parent.right; anchors.rightMargin: root.controlsRight
                y: 20 - 13
                sourceComponent: Btn {
                    objectName: "resultTryAgain"
                    size: "small"; text: "Try again"; icon: "refresh"
                    Accessible.description: root.title
                    onClicked: root.retryPressed()
                }
            }
        }
    }
    // How many lines the sentence takes on the grid, measured apart from the sentence itself,
    // whose width follows the form the row takes.
    Txt {
        id: sentenceFit
        visible: false
        enabled: false
        width: Math.max(0, root.width - root.controlsRight - controls.width - 24 - root.sentX)
        text: root.standingWords; font.pixelSize: Tokens.fsControl
        font.weight: root.strongWords ? Font.DemiBold : Font.Normal
        wrapMode: Text.WordWrap; elide: Text.ElideNone
    }
    // The detail line's height, measured apart from the line itself, which is built only with
    // the failure.
    Txt {
        id: detailLine
        visible: false
        enabled: false
        width: Math.max(0, root.width - root.wordsX - 22 - root.controlsRight)
        text: root.detailWords; font.pixelSize: Tokens.fsSmall
        wrapMode: Text.WordWrap; elide: Text.ElideNone
    }
}
