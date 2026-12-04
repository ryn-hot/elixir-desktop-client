import QtQuick
import ".."

// The orange line of Live TV set-up: a faint orange box with the look's "needs you" dot and its
// words in orange, said before what it warns of. "Protect Live TV" shows it when Live TV must use
// the VPN and the VPN isn't ready; "Use another key" shows it before changing the key that
// protects sign-in links. The words wrap and the box grows for them.
//
//     LiveSetupWarning { width: parent.width; text: store.orangeLine }
//
// Note, below, is a note said after a change, in a sheet or at the foot of a group's card,
// drawn as a row's note is: an icon and words in one of four tones (calm grey, good green,
// attention orange, bad red), and under it, when the store kept the server's own code, a closed
// fold of it.
Rectangle {
    id: root
    property string text: ""

    implicitWidth: 376
    implicitHeight: body.implicitHeight + 20
    height: implicitHeight
    radius: Tokens.rControl
    color: Qt.rgba(Tokens.orange.r, Tokens.orange.g, Tokens.orange.b, 0.08)
    border.width: 1
    border.color: Qt.rgba(Tokens.orange.r, Tokens.orange.g, Tokens.orange.b, 0.28)
    Accessible.role: Accessible.StaticText
    Accessible.name: text

    Rectangle {
        objectName: "liveSetupWarningDot"
        x: 13; y: 15
        width: 8; height: 8; radius: 4
        color: Tokens.orange
    }
    Txt {
        id: body
        objectName: "liveSetupWarningText"
        x: 32; y: 10
        width: Math.max(0, root.width - 32 - 12)
        text: root.text
        wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        font.pixelSize: Tokens.fsControl; color: Tokens.orange
    }

    // A note in one of four tones, with the server's own code in a closed fold under it.
    //   words      the note ("" draws nothing and takes no room)
    //   tone       calm | good | attention | bad
    //   foldRows   [{ label, value }] of the fold ([] = none)
    //   foldWords  Live TV's words (LiveText): the fold's title is its noteFoldWords
    //   textName   the objectName of the words; toggleName the fold's toggle
    component Note: Column {
        id: note
        property string words: ""
        property string tone: "calm"
        property var foldRows: []
        property var foldWords: null
        property string textName: ""
        property string toggleName: "liveSetupSheetNoteFold"
        readonly property color ink: tone === "bad" ? Tokens.redText : tone === "good" ? Tokens.green
                                   : tone === "attention" ? Tokens.orange : Tokens.text2
        readonly property int foldCount: foldRows !== null && foldRows !== undefined && typeof foldRows.length === "number" ? foldRows.length : 0

        visible: words !== ""
        width: 376
        spacing: 4
        Accessible.role: Accessible.StaticText
        Accessible.name: words

        Item {
            width: parent.width
            height: noteWords.implicitHeight + 4
            Icon {
                objectName: "liveSetupNoteIcon"
                y: 5
                name: note.tone === "good" ? "check" : note.tone === "bad" || note.tone === "attention" ? "warning" : "info"
                size: 13; strokeWidth: 2.0; color: note.ink
            }
            Txt {
                id: noteWords
                objectName: note.textName
                x: 19; y: 4
                width: Math.max(0, parent.width - 19)
                text: note.words
                wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
                font.pixelSize: Tokens.fsSmall; color: note.ink
            }
        }
        LiveFold {
            visible: note.foldCount > 0
            width: parent.width
            toggleName: note.toggleName
            rows: note.foldRows
            // The fold under a note has a title of its own; the fold reads its title as foldWords
            // of what it is handed.
            words: note.foldWords ? ({ foldWords: note.foldWords.noteFoldWords }) : null
        }
    }
}
