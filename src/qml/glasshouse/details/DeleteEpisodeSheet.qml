import QtQuick
import ".."

// Asks before one episode's file is deleted, with the true words: the file leaves the server's
// disk for good. "Delete and hide" is offered only where the server allows hiding.
//
// Each delete button has its own request, so only the pressed one shows busy and the other
// waits. While a request is out the sheet cannot be closed, so its answer is not lost; a failure
// is said here, and the sheet closes once the episode is gone. A request that gets no answer is
// given up after `askLimit`, so the sheet can be closed again.
//
//     deleteSheet.ask({ id: "...", label: "S2 · E4  The Night Market", canHide: true })
Sheet {
    id: root
    objectName: "deleteEpisodeSheet"
    property Item season: null             // the SeasonStore
    property string episodeId: ""
    property string label: ""
    property bool canHide: false
    property string lastFailed: ""         // "delete" | "hide": whose words are shown
    // How long a delete is waited for. The list passes its own; a test shortens it.
    property int askLimit: 60000
    readonly property string gaveUpWords: "No answer came. Check whether it was deleted before you try again."
    // "S2 · E4" from "S2 · E4  The Night Market"
    readonly property string shortLabel: label.split("  ")[0]
    readonly property string problem: lastFailed === "delete" ? deleting.error : lastFailed === "hide" ? hiding.error : ""

    function ask(row) {
        var given = row || ({})
        episodeId = String(given.id || "")
        label = String(given.label || "")
        canHide = given.canHide === true
        deleting.clear()
        hiding.clear()
        lastFailed = ""
        open()
    }
    function send(hide) {
        var id = episodeId
        var store = season
        if (id === "" || store === null) {
            return
        }
        var asking = hide ? hiding : deleting
        if (deleting.busy || hiding.busy) {
            return                              // one request at a time
        }
        lastFailed = ""
        asking.run(function() { store.deleteEpisode(id, hide) })
    }

    title: "Delete " + (shortLabel !== "" ? shortLabel : "this episode") + "?"
    busy: deleting.busy || hiding.busy
    width: 500

    Ask {
        id: deleting
        failWords: "Could not delete it."
        limit: root.askLimit
        gaveUpWords: root.gaveUpWords
        onFinished: function(ok) {
            if (ok) root.close()
            else if (deleting.error !== "") root.lastFailed = "delete"
        }
    }
    Ask {
        id: hiding
        failWords: "Could not delete it."
        limit: root.askLimit
        gaveUpWords: root.gaveUpWords
        onFinished: function(ok) {
            if (ok) root.close()
            else if (hiding.error !== "") root.lastFailed = "hide"
        }
    }
    Connections {
        target: root.season
        function onEpisodeDeleted(id, message) {
            if (root.opened && String(id) === root.episodeId) root.close()
        }
    }

    Txt {
        objectName: "deleteEpisodeMessage"
        width: root.innerWidth
        text: "Its file is removed from this server's disk. This cannot be undone."
        font.pixelSize: Tokens.fsBody; color: Tokens.text
        wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.25
    }
    Item { width: 1; height: 8; visible: root.canHide }
    Txt {
        objectName: "deleteEpisodeHideNote"
        visible: root.canHide
        width: root.innerWidth
        text: "Delete and hide also stops Elixir from getting it again, until you allow it again."
        font.pixelSize: Tokens.fsControl; color: Tokens.text2
        wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.25
    }
    Item { width: 1; height: 10; visible: root.problem !== "" }
    Txt {
        objectName: "deleteEpisodeProblem"
        visible: root.problem !== ""
        width: root.innerWidth
        text: root.problem
        font.pixelSize: Tokens.fsControl; color: Tokens.redText
        wrapMode: Text.WordWrap; elide: Text.ElideNone
    }
    Item { width: 1; height: 8 }

    footer: [
        Btn {
            objectName: "deleteEpisodeCancel"
            text: "Cancel"
            enabled: !root.busy
            onClicked: root.close()
        },
        Btn {
            objectName: "deleteEpisodeDelete"
            variant: "destructive"
            text: "Delete"
            busy: deleting.busy
            enabled: !hiding.busy
            Accessible.description: root.label
            onClicked: root.send(false)
        },
        Btn {
            objectName: "deleteEpisodeHide"
            visible: root.canHide
            variant: "destructive"
            text: "Delete and hide"
            busy: hiding.busy
            enabled: !deleting.busy
            Accessible.description: root.label
            onClicked: root.send(true)
        }
    ]
}
