import QtQuick
import ".."

// One person in "Who can watch": the profile's round initial and name, and one line: that the
// owner's or an admin's own profile can always watch, what was set here just now ("Set just now:
// can only browse", one per add-on when two or more bring Live TV), or that Elixir can't show
// what is set. "Change…" is offered only where the store says the person may change it; it asks
// the page to open "Change who can watch" for this profile. A refusal of a change is said in that
// sheet, never on the row, so the row has no note.
//
//   row     the store's row of `people`, as the page's Repeater hands it (row: model)
//   store   the set-up's store (for its words)
//   changeAsked(person)   "Change…" was pressed; person is { profileId, name }
LiveSetupRow {
    id: root
    property var row: ({})
    property var store: null
    signal changeAsked(var person)

    function field(name, fallback) {
        var value = row ? row[name] : undefined
        return value === undefined || value === null ? fallback : value
    }
    readonly property string profileId: String(field("profileId", ""))
    readonly property bool canChange: field("canChange", false) === true
    readonly property var setupWords: store ? store.words : null

    objectName: "liveSetupPerson:" + profileId
    words: setupWords
    initial: String(field("initial", ""))
    // A profile with no name has no initial: the grey person's tile stands in for it.
    icon: initial === "" ? "user" : ""
    tone: Tokens.grey
    title: String(field("name", ""))
    line: String(field("line", ""))
    lineTone: String(field("lineTone", "text3"))
    busy: field("busy", false) === true

    Btn {
        objectName: "liveSetupChange"
        visible: root.canChange
        variant: "secondary"
        text: root.setupWords ? root.setupWords.change : ""
        busy: root.busy
        onClicked: root.changeAsked({ profileId: root.profileId, name: root.title })
    }
}
