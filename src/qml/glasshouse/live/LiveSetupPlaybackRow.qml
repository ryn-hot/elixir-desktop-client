import QtQuick
import ".."

// One playback in "Watching now": who is watching (their round initial, or a grey person for
// someone on another account), the add-on and since when, a quiet state word ("Playing",
// "Starting", "Picking up again": the list is not read by the clock, so a word that is on its way
// carries no busy mark), "Stop…", and a closed "Details for fixing problems" fold with the
// playback's number, how it reaches the person, its state, the pictures tried and the renewals.
// "Stop…" asks first. A stop refused because the playback moved on is sent once more by the
// store, and the button stays busy through it; what is said afterwards is the row's note.
//
//   row     the store's row of `watching`, as the page's Repeater hands it (row: model)
//   store   the set-up's store (for its words and the stop)
//   page    what asks a question first: page.confirm(question)
LiveSetupRow {
    id: root
    property var row: ({})
    property var store: null
    property var page: null

    function field(name, fallback) {
        var value = row ? row[name] : undefined
        return value === undefined || value === null ? fallback : value
    }
    readonly property string sessionId: String(field("sessionId", ""))
    readonly property bool known: field("known", false) === true
    readonly property var setupWords: store ? store.words : null

    function askStop() {
        if (!store || !page || typeof page.confirm !== "function") {
            return
        }
        var id = sessionId
        var s = store
        var q = setupWords.question("stop", { name: known ? title : "" })
        q.accepted = function() { s.stop(id) }
        page.confirm(q)
    }

    objectName: "liveSetupPlayback:" + sessionId
    words: setupWords
    initial: known ? String(field("initial", "")) : ""
    icon: initial === "" ? "user" : ""
    tone: Tokens.grey
    title: String(field("title", ""))
    line: String(field("line", ""))
    status: ({ text: String(field("word", "")), tone: String(field("tone", "")) })
    busy: field("busy", false) === true
    note: String(field("note", ""))
    noteTone: String(field("noteTone", "calm"))
    noteFold: setupWords ? setupWords.failureFold(field("noteCode", ""), field("noteSaid", "")) : []
    fold.toggleName: "liveSetupPlaybackFold"
    fold.rows: setupWords ? setupWords.playbackFold({
        foldNumber: field("foldNumber", ""), foldWay: field("foldWay", ""), foldState: field("foldState", ""),
        foldRevision: field("foldRevision", ""), foldFailovers: field("foldFailovers", ""), foldRenewals: field("foldRenewals", "")
    }) : []

    Btn {
        objectName: "liveSetupStop"
        visible: root.field("canStop", false) === true
        variant: "secondary"
        text: root.setupWords ? root.setupWords.stop : ""
        busy: root.busy
        onClicked: root.askStop()
    }
}
