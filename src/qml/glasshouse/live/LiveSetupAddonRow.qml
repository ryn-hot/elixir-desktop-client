import QtQuick
import ".."

// One add-on that brings Live TV, in "Where Live TV comes from": its name, its status word, how
// many are watching it or why it is off, and at the right "Turn on" (the owner, only where the
// add-on's own copy was turned off) and a More menu with "Open add-on" (only for an add-on the app
// can name) and "Turn off for everyone…" (only for someone allowed to). The More is drawn only
// when its menu holds something. Turning off asks first; turning on takes nothing away and asks
// nothing. Every word and every right comes from the store's row: the part works none of them
// out.
//
//   row     the store's row of `sources`, as the page's Repeater hands it (row: model)
//   store   the set-up's store (for its words and the changes)
//   page    what asks a question first and opens an add-on: page.confirm(question) and
//           page.frame.openAddon(extensionId, instanceId)
LiveSetupRow {
    id: root
    property var row: ({})
    property var store: null
    property var page: null

    function field(name, fallback) {
        var value = row ? row[name] : undefined
        return value === undefined || value === null ? fallback : value
    }
    readonly property string providerId: String(field("providerId", ""))
    readonly property bool canOpen: field("canOpen", false) === true
    readonly property bool canTurnOff: field("canTurnOff", false) === true
    readonly property bool canTurnOn: field("canTurnOn", false) === true
    readonly property var setupWords: store ? store.words : null
    // The name a question gives the add-on: its own, or, among two or more nameless add-ons, the
    // number its row reads ("Add-on 2"); one nameless add-on is "this add-on".
    readonly property string askedName: {
        var name = String(field("name", ""))
        var title = String(field("title", ""))
        return name !== "" ? name : setupWords && title !== setupWords.addonWord ? title : ""
    }

    function openAddon() {
        if (page && page.frame && typeof page.frame.openAddon === "function") {
            page.frame.openAddon(String(field("extensionId", "")), String(field("instanceId", "")))
        }
    }
    function askTurnOff() {
        if (!store || !page || typeof page.confirm !== "function") {
            return
        }
        var id = providerId
        var s = store
        var q = setupWords.question("turnOff", { addonName: askedName, isOwner: s.isOwner,
                                                  turnOnHere: field("turnOnHere", false) === true })
        q.accepted = function() { s.turnOff(id) }
        page.confirm(q)
    }

    objectName: "liveSetupAddon:" + providerId
    words: setupWords
    icon: "live"
    tone: Tokens.teal
    title: String(field("title", ""))
    line: String(field("line", ""))
    lineTone: String(field("lineTone", "text2"))
    status: ({ text: String(field("word", "")), tone: String(field("tone", "")) })
    busy: field("busy", false) === true
    note: String(field("note", ""))
    noteTone: String(field("noteTone", "calm"))
    // A refusal for a missing account or key offers the add-on's own page, where the app can
    // name the add-on.
    noteButton: field("noteAction", "") === "open" && canOpen && setupWords ? setupWords.openAddon : ""
    noteFold: setupWords ? setupWords.failureFold(field("noteCode", ""), field("noteSaid", "")) : []
    onNotePressed: openAddon()

    Btn {
        objectName: "liveSetupTurnOn"
        visible: root.canTurnOn
        variant: "secondary"
        text: root.setupWords ? root.setupWords.turnOn : ""
        busy: root.busy
        onClicked: if (root.store) root.store.turnOn(root.providerId)
    }
    MoreMenu {
        id: more
        objectName: "liveSetupAddonMore"
        visible: root.canOpen || root.canTurnOff
        size: 32; iconSize: 16
        tabStop: true
        label: root.setupWords ? root.setupWords.more(root.title) : ""
        // While this row's own change is out, turning off again would be turned away without a
        // word: it is greyed until the answer.
        items: {
            var out = []
            if (!root.setupWords) {
                return out
            }
            if (root.canOpen) {
                out.push({ id: "open", text: root.setupWords.openAddon })
            }
            if (root.canTurnOff) {
                out.push({ id: "turnOff", text: root.setupWords.turnOffItem, destructive: true, enabled: !root.busy })
            }
            return out
        }
        onPicked: function(id) {
            if (id === "open") {
                root.openAddon()
            } else if (id === "turnOff") {
                root.askTurnOff()
            }
        }
    }
}
