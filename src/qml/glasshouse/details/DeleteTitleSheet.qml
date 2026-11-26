import QtQuick
import QtQuick.Controls
import ".."

// The question before a whole title is deleted, with the true words: its files leave the
// server's disk for good. When whatever tracks the title would only fetch it again, a second
// button deletes it and stops the tracking.
//
// The sheet is held inside an Item because the Sheet already has a `title` of its own (the
// words at its top), and this part's `title` is the title's store.
//
//     DeleteTitleSheet { id: deleting; title: titleStore; sheetParent: page.sheetParent; onDeleted: ... }
//     deleting.ask()
Item {
    id: root
    property var title: null                // the TitleStore
    property Item sheetParent: null         // the full-size item the sheet is centred on
    property int askLimit: 60000            // how long a delete is waited for
    readonly property alias sheet: sheet
    readonly property bool opened: sheet.opened
    readonly property bool busy: deleting.busy || deletingAll.busy
    signal deleted(string message)

    readonly property bool isShow: title !== null && title.isSeries
    readonly property bool canStopTracking: title !== null && title.canStopTracking === true
    readonly property string heading: isShow ? "Delete this show?" : "Delete this movie?"
    readonly property string warning: "Its files are removed from this server's disk. This cannot be undone."
    readonly property string trackingWords: {
        if (!canStopTracking) {
            return ""
        }
        // Elixir's own monitoring or a manager, by name; nothing is said when nothing tracks it.
        var tracker = String(title.trackerName || "")
        return tracker !== "" ? tracker + " may get it again unless you also stop tracking it." : ""
    }
    // What went wrong with the last press, said above the buttons.
    readonly property string problem: deleting.error !== "" ? deleting.error : deletingAll.error

    function ask() {
        if (title === null) {
            return
        }
        if (!busy) {
            deleting.clear()
            deletingAll.clear()
        }
        sheet.open()
    }
    function send(stopTracking) {
        if (busy || title === null) {
            return
        }
        // Only the newest press has something to say.
        (stopTracking ? deleting : deletingAll).clear()
        var store = title
        var asking = stopTracking ? deletingAll : deleting
        asking.run(function() { store.deleteTitle(stopTracking) })
    }

    // A delete that gets no answer is given up, so the sheet can be closed. It may still
    // happen, so a deletion heard after that is passed on even with the sheet closed.
    readonly property string gaveUpWords: "No answer came. Check whether it was deleted before you try again."
    property bool unanswered: false
    Ask {
        id: deleting
        failWords: "Could not delete it."
        limit: root.askLimit
        gaveUpWords: root.gaveUpWords
        onFinished: function(ok, result) { root.unanswered = result && result.gaveUp === true }
    }
    Ask {
        id: deletingAll
        failWords: "Could not delete it."
        limit: root.askLimit
        gaveUpWords: root.gaveUpWords
        onFinished: function(ok, result) { root.unanswered = result && result.gaveUp === true }
    }

    // The store says the title is gone, whoever asked: the sheet has nothing left to ask.
    Connections {
        target: root.title
        ignoreUnknownSignals: true
        function onDeleted(message) {
            if (sheet.opened || sheet.visible || root.unanswered) {
                root.unanswered = false
                sheet.close()
                root.deleted(String(message))
            }
        }
    }

    Sheet {
        id: sheet
        objectName: "deleteTitleSheet"
        parent: root.sheetParent !== null ? root.sheetParent : Overlay.overlay
        width: 480
        title: root.heading
        // Nothing closes it while a request is out, so its answer is not lost.
        busy: root.busy

        Item { width: 1; height: 4 }
        Txt {
            objectName: "deleteTitleWarning"
            width: sheet.innerWidth
            text: root.warning
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.25
            font.pixelSize: Tokens.fsBody; color: Tokens.text2
        }
        Item { width: 1; height: root.trackingWords !== "" ? 8 : 0 }
        Txt {
            objectName: "deleteTitleTracking"
            visible: root.trackingWords !== ""
            width: sheet.innerWidth
            text: root.trackingWords
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.25
            font.pixelSize: Tokens.fsBody; color: Tokens.text2
        }
        Item { width: 1; height: root.problem !== "" ? 14 : 0 }
        Item {
            visible: root.problem !== ""
            width: sheet.innerWidth
            height: problemWords.implicitHeight
            Icon { x: 0; y: 2; name: "warning"; size: 15; color: Tokens.redText; strokeWidth: 2.0 }
            Txt {
                id: problemWords
                objectName: "deleteTitleProblem"
                x: 24; width: parent.width - 24
                text: root.problem
                wrapMode: Text.WordWrap; elide: Text.ElideNone
                font.pixelSize: Tokens.fsControl; color: Tokens.text
            }
        }
        Item { width: 1; height: 16 }

        footer: [
            Btn {
                objectName: "deleteTitleCancel"
                text: "Cancel"
                enabled: !root.busy
                onClicked: sheet.close()
            },
            Btn {
                objectName: "deleteTitleDelete"
                text: "Delete"
                variant: "destructive"
                busy: deleting.busy
                enabled: !deletingAll.busy
                onClicked: root.send(false)
            },
            Btn {
                objectName: "deleteTitleStopTracking"
                visible: root.canStopTracking
                text: "Delete and stop tracking"
                variant: "destructive"
                busy: deletingAll.busy
                enabled: !deleting.busy
                onClicked: root.send(true)
            }
        ]
    }
}
