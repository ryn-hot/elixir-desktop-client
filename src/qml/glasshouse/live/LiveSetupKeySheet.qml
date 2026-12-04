import QtQuick
import ".."

// "Use another key": which key is used for one purpose, chosen by the name of a key already set
// up on the server. A name is typed, never a key: Elixir never shows a key's value. Before the
// key that protects sign-in links, an orange line says first that everyone watching through the
// server is stopped; it is the only warning, with no question after it. The store's rules are
// said under the field (no name, a name of the wrong form, the name already in use), and "Use
// this key" waits, greyed, while one is broken; an untouched empty field is not told off. A name
// the server does not hold is said under the field too; any other refusal or a wait at the
// sheet's foot, with the server's own code in a closed fold. The sheet closes on its own only
// when the change worked; Cancel, Escape and the x close it otherwise. When the page starts anew
// it closes at once.
//
//     LiveSetupKeySheet { id: keySheet; store: store; page: page }
//     keySheet.openFor(domain, nameInUse)
Sheet {
    id: root
    objectName: "liveSetupKeySheet"
    property var store: null
    property var page: null
    // The key the sheet is for: { domain, name } of its row, kept until the sheet has closed.
    property var keyRow: ({ domain: "", name: "" })
    // The name of the key in use now: the store's, as its row shows it, else the one given at
    // opening.
    readonly property string inUseName: {
        var held = store !== null && store.keyNames ? store.keyNames[keyRow.domain] : undefined
        var n = held === undefined || held === null ? "" : String(held)
        return n !== "" ? n : keyRow.name
    }
    // The field was edited since the sheet opened.
    property bool typed: false

    readonly property var words: store !== null ? store.words : null
    readonly property var draft: store !== null && store.keyDraft ? store.keyDraft : ({})
    readonly property string draftName: draft.name !== undefined && draft.name !== null ? String(draft.name) : ""
    readonly property string problem: draft.problem !== undefined && draft.problem !== null ? String(draft.problem) : ""
    readonly property var note: store !== null && store.sheetNote ? store.sheetNote : ({})
    readonly property string noteWords: note.words !== undefined && note.words !== null ? String(note.words) : ""
    readonly property bool noteOnField: note.field === "name"
    readonly property bool mayUse: store !== null && Object.keys(draft).length > 0 && problem === ""
                                   && store.keysRevision >= 1 && !store.sheetReading
    // Under the field: the rule the name breaks once something was typed, else a refusal that
    // names the field.
    readonly property string fieldError: problem !== "" && (typed || draftName !== "") ? problem
                                       : noteOnField ? noteWords : ""

    function openFor(domain, name) {
        if (store === null) {
            return
        }
        store.beginKey(domain)
        if (Object.keys(store.keyDraft).length === 0) {
            return
        }
        keyRow = { domain: String(domain), name: name === undefined || name === null ? "" : String(name) }
        typed = false
        open()
    }

    title: words ? words.keySheetTitle(keyRow.domain) : ""
    // A key the server names with nothing is said in words, never as an empty name.
    subtitle: !words ? "" : inUseName.trim() === "" ? words.noKeyNamed : words.keySheetInUse(inUseName)
    busy: store !== null && store.sheetBusy
    width: 520
    onClosed: if (store !== null) store.dropSheet()

    Connections {
        target: root.store
        ignoreUnknownSignals: true
        function onSheetSucceeded(sheet) {
            if (sheet === "key" && root.visible) {
                root.close()
            }
        }
        function onStartedAnew() {
            if (root.visible) {
                root.close()
            }
        }
    }

    LiveSetupWarning {
        objectName: "liveSetupKeyWarning"
        visible: root.keyRow.domain === "token_hash"
        width: root.innerWidth
        text: root.words ? root.words.keyStopsAll : ""
    }
    Item { visible: root.keyRow.domain === "token_hash"; width: 1; height: 16 }
    Field {
        objectName: "liveSetupKeyName"
        width: root.innerWidth
        label: root.words ? root.words.keyNameLabel : ""
        text: root.draftName
        errorName: "liveSetupKeyNameError"
        wrapError: true
        error: root.fieldError
        onEdited: function(text) {
            root.typed = true
            root.store.setKeyName(text)
        }
    }
    Item { width: 1; height: 12 }
    Txt {
        objectName: "liveSetupKeyHelp"
        width: root.innerWidth
        text: root.words ? root.words.keyHelp : ""
        wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        font.pixelSize: Tokens.fsSmall; color: Tokens.text3
    }
    Item { width: 1; height: 8 }

    summary: [
        Item {
            width: root.innerWidth
            visible: root.noteWords !== "" && !root.noteOnField
            height: visible ? problemNote.height + 16 : 0
            LiveSetupWarning.Note {
                id: problemNote
                objectName: "liveSetupKeyProblem"
                y: 4
                width: parent.width
                words: root.noteOnField ? "" : root.noteWords
                tone: root.note.tone ? String(root.note.tone) : "calm"
                foldRows: root.note.foldRows ? root.note.foldRows : []
                foldWords: root.store !== null ? root.store.text : null
                textName: "liveSetupKeyProblemText"
                toggleName: "liveSetupSheetNoteFold"
            }
        }
    ]
    footer: [
        Btn {
            objectName: "liveSetupKeyCancel"
            width: 100
            variant: "secondary"
            text: root.words ? root.words.cancel : ""
            enabled: !root.busy
            onClicked: root.close()
        },
        Btn {
            objectName: "liveSetupKeyUse"
            width: 124
            variant: "primary"
            text: root.words ? root.words.useKey : ""
            enabled: root.mayUse
            busy: root.store !== null && root.store.sheetBusy
            onClicked: if (root.mayUse) root.store.useKey()
        }
    ]
}
