import QtQuick
import ".."

// One row of a list of Live TV set-up: an add-on, a person, a playback, an allowed address, a
// key. An icon tile or a person's round initial, the title and one line under it, and at the
// right a status word and the row's buttons. Under the words, a note the row says after a change
// of its own, in one of four tones, with an optional button and a closed fold of the server's own
// code; and an optional fold of the row's own numbers. Nothing is cut: the words wrap (an address
// has no spaces, so it breaks anywhere) and the row grows for them. When the words would have
// less than 240 beside the buttons, the buttons go under the words.
//
//   title, line, lineTone   the words; lineTone text2 (default) | text3 (a greyer line)
//   icon, tone              an icon tile in that colour ("" = none)
//   initial                 a person's round initial ("" = none); wins over the tile
//   status                  { text, tone }: a status word, first at the right ("" text: none)
//   busy                    the row's own change is out: the row's buttons read it (busy: row.busy)
//   note, noteTone          the note ("" = none); noteTone calm | good | attention | bad
//   noteButton              a quiet button at the note's right ("" = none): sends notePressed()
//   noteFold                [{ label, value }]: a closed fold under the note ([] = none)
//   fold                    the row's own fold under its words, drawn while its rows are not
//                           empty: set fold.rows and fold.toggleName
//   last                    no hairline under it
//   words                   the set-up's words (LiveSetupText), for the folds' title
//   trail                   the row's buttons (default property), side by side, 8 apart
//
// A fold of the row opened by the person is handed to the page the row stands in (the first item
// above it with keepRowFoldInSight), which brings it into sight; a row drawn alone asks nobody.
Item {
    id: root
    property string title: ""
    property string line: ""
    property string lineTone: "text2"
    property string icon: ""
    property color tone: Tokens.teal
    property string initial: ""
    property var status: ({ text: "", tone: "" })
    property bool busy: false
    property string note: ""
    property string noteTone: "calm"
    property string noteButton: ""
    property var noteFold: []
    property bool last: false
    property var words: null
    default property alias trail: buttons.data
    property alias fold: rowFold
    signal notePressed()

    // A fold of the row was opened: the page around it, if any, brings it into sight.
    function foldOpened(fold) {
        for (var at = root.parent; at !== null && at !== undefined; at = at.parent) {
            if (typeof at.keepRowFoldInSight === "function") {
                at.keepRowFoldInSight(fold)
                return
            }
        }
    }
    function lengthOf(list) {
        return list !== null && list !== undefined && typeof list.length === "number" ? list.length : 0
    }
    readonly property string statusText: status && status.text !== undefined && status.text !== null ? String(status.text) : ""
    readonly property int textX: icon !== "" || initial !== "" ? 62 : 18
    // The width of the status word and the buttons together.
    readonly property real trailW: (statusWord.visible ? statusWord.width : 0) + buttons.width
                                   + (statusWord.visible && buttons.width > 0 ? 16 : 0)
    readonly property real trailH: Math.max(statusWord.visible ? statusWord.height : 0, buttons.height)
    readonly property bool stackedTrail: trailW > 0 && width - textX - 16 - trailW - 12 < 240
    // The part beside the tile: the words with 11 above and below, at least 58 (a title and one
    // line make 58, as drawn).
    readonly property real topH: Math.max(58, body.implicitHeight + 22)
    readonly property real trailTop: stackedTrail ? body.y + body.implicitHeight + 8 : Math.round((topH - trailH) / 2)
    readonly property real wordsBottom: stackedTrail ? trailTop + trailH : body.y + body.implicitHeight
    readonly property color noteInk: noteTone === "bad" ? Tokens.redText : noteTone === "good" ? Tokens.green
                                   : noteTone === "attention" ? Tokens.orange : Tokens.text2

    // Under a closed fold (its toggle is 40 tall, its words in the middle) the row ends at the
    // toggle's foot, so that the words stand 20 over the row's foot, as drawn; under anything
    // else 13.
    readonly property bool endsWithClosedFold: rowFold.visible ? !rowFold.open : noteFold.visible && !noteFold.open
    implicitWidth: 744
    implicitHeight: Math.max(topH, extras.height > 0 ? extras.y + extras.height + (endsWithClosedFold ? 0 : 13)
                                 : stackedTrail ? wordsBottom + 13 : 0)
    height: implicitHeight

    Accessible.role: Accessible.ListItem
    Accessible.name: title
    Accessible.description: [line, statusText, note].filter(function(one) { return one !== "" }).join(" ")

    IconTile {
        objectName: "liveSetupRowTile"
        visible: root.icon !== "" && root.initial === ""
        x: 18; y: 13; size: 32
        icon: root.icon !== "" ? root.icon : "live"
        tone: root.tone
    }
    Avatar {
        objectName: "liveSetupRowAvatar"
        visible: root.initial !== ""
        x: 18; y: 13; size: 32
        initials: root.initial
    }
    Column {
        id: body
        x: root.textX
        y: Math.round((root.topH - implicitHeight) / 2)
        width: root.stackedTrail || root.trailW === 0 ? root.width - root.textX - 18
                                                      : root.width - root.textX - 16 - root.trailW - 12
        spacing: 3
        Txt {
            objectName: "liveSetupRowTitle"
            width: parent.width
            text: root.title
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere; elide: Text.ElideNone
            font.pixelSize: Tokens.fsBody; font.weight: Font.Medium
        }
        Txt {
            objectName: "liveSetupRowLine"
            visible: root.line !== ""
            width: parent.width
            text: root.line
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere; elide: Text.ElideNone
            font.pixelSize: Tokens.fsSmall
            color: root.lineTone === "text3" ? Tokens.text3 : Tokens.text2
        }
    }
    // The status word first, then the buttons: at the right beside the words, or under them.
    StatusWord {
        id: statusWord
        objectName: "liveSetupRowStatus"
        visible: root.statusText !== ""
        x: root.stackedTrail ? root.textX : buttons.x - (buttons.width > 0 ? 16 : 0) - width
        y: root.trailTop + Math.round((root.trailH - height) / 2)
        text: root.statusText
        tone: root.status && root.status.tone ? String(root.status.tone) : "quiet"
    }
    Row {
        id: buttons
        x: root.stackedTrail ? root.textX + (statusWord.visible ? statusWord.width + 16 : 0) : root.width - 12 - width
        y: root.trailTop + Math.round((root.trailH - height) / 2)
        spacing: 8
    }
    // Under the words: the note, its fold, the row's own fold.
    Column {
        id: extras
        x: root.textX
        y: root.wordsBottom + 6
        width: root.width - root.textX - 18
        spacing: 4
        Item {
            objectName: "liveSetupRowNote"
            visible: root.note !== ""
            width: parent.width
            height: visible ? Math.max(noteText.implicitHeight, noteBtn.visible ? noteBtn.height : 0) + 4 : 0
            Icon {
                objectName: "liveSetupRowNoteIcon"
                y: 5
                name: root.noteTone === "good" ? "check" : root.noteTone === "calm" || root.noteTone === "" ? "info" : "warning"
                size: 13; strokeWidth: 2.0; color: root.noteInk
            }
            Txt {
                id: noteText
                objectName: "liveSetupRowNoteText"
                x: 19; y: 4
                width: parent.width - 19 - (noteBtn.visible ? noteBtn.width + 10 : 0)
                text: root.note
                wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
                font.pixelSize: Tokens.fsSmall; color: root.noteInk
            }
            Btn {
                id: noteBtn
                objectName: "liveSetupRowNoteButton"
                visible: root.noteButton !== ""
                anchors.right: parent.right; y: 0
                size: "small"; variant: "quiet"
                text: root.noteButton
                onClicked: root.notePressed()
            }
        }
        LiveFold {
            id: noteFold
            visible: root.note !== "" && root.lengthOf(root.noteFold) > 0
            width: parent.width
            toggleName: "liveSetupRowNoteFold"
            rows: root.noteFold
            // The fold under a note is named for what it holds, apart from the row's own fold.
            // The fold reads its title as foldWords of what it is handed.
            words: root.words ? ({ foldWords: root.words.noteFoldTitle }) : null
            onOpenChanged: if (open) root.foldOpened(noteFold)
        }
        LiveFold {
            id: rowFold
            visible: root.lengthOf(rows) > 0
            width: parent.width
            toggleName: "liveSetupRowFold"
            words: root.words ? root.words.text : null
            onOpenChanged: if (open) root.foldOpened(rowFold)
        }
    }
    Rectangle {
        objectName: "liveSetupRowHairline"
        visible: !root.last
        x: root.textX; width: root.width - root.textX - 18; height: 1
        anchors.bottom: parent.bottom
        color: Tokens.hairline
    }
}
