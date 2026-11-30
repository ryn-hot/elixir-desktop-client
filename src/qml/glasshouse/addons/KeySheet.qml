import QtQuick
import ".."

// The key sheet: one field for each key or password asked for, the add-on's own sentence about
// what it is for, Cancel and Save. Used for an extra's "Add key" ("Save and turn on"), for an
// action that needs keys first (only the missing ones), for "Replace…" on a saved key, and for a
// secret setting of a section. The words of each use are AddonsText.keySheet()'s.
//
//     keySheet.start({ use: "extra", info: { title, description, requiredFields },
//                      keys: ["indexer.nzbgeek.api_key"], ask: row.ask,
//                      send: function(ask, values) { return store.addExtra(ask, id, values) } })
//
// On Save the fields are read, emptied at once, and `send(ask, values)` is called with
// values = [{ key, value }] in the order of `keys`; nothing here keeps them. The press runs under
// `ask` (the sheet's own Ask unless the opener hands in the Ask of the control that opened it, so
// that what follows the keys shows busy there). While it is out, Escape, the x and Cancel wait.
// When the first answer to this press ends well the sheet closes; when it does not, the sheet
// stays, its fields empty, with the reason under the field (or under them all when there are
// several), and the person types again.
Sheet {
    id: root
    objectName: "keySheet"
    width: 520

    property var words: ownWords            // the page's AddonsText
    property string use: ""                 // extra | action | replace | field
    property var info: ({})
    property var keys: []                   // the key of each field, in order
    property var send: null                 // function(ask, values): true when something was sent
    property bool blocked: false            // another save of the page is out
    property Item ask: ownAsk
    property Item ownAsk: Ask { canRetry: false }
    property string problem: ""             // why the last press did not work, in plain words
    signal saved()                          // the first answer to a press ended well

    AddonsText { id: ownWords }

    readonly property var look: words.keySheet(use, info)
    readonly property bool asking: ask !== null && ask.busy === true
    readonly property bool filled: {
        if (fields.count === 0) {
            return false
        }
        for (var i = 0; i < fields.count; ++i) {
            var field = fields.itemAt(i)
            if (field === null || !field.holdsSomething) {
                return false
            }
        }
        return true
    }
    readonly property bool saveLive: filled && !asking && !blocked && typeof send === "function"

    busy: asking
    title: look.title

    function start(config) {
        var c = config || ({})
        use = String(c.use || "")
        info = c.info || ({})
        keys = c.keys || []
        send = typeof c.send === "function" ? c.send : null
        ask = c.ask ? c.ask : ownAsk
        problem = ""
        open()
    }
    function fieldAt(i) {
        return fields.itemAt(i)
    }
    function emptyAll() {
        for (var i = 0; i < fields.count; ++i) {
            var field = fields.itemAt(i)
            if (field !== null) {
                field.empty()
            }
        }
    }

    // Save: read, empty, send. The values exist only in this call.
    function save() {
        if (!saveLive) {
            return false
        }
        var values = []
        for (var i = 0; i < fields.count; ++i) {
            values.push({ key: String(keys[i]), value: fields.itemAt(i).text })
        }
        emptyAll()
        problem = ""
        var pressing = ask
        var sent = send(pressing, values) === true
        values = null
        if (sent && pressing.busy) {
            watch(pressing)
        } else if (String(pressing.error || "") !== "") {
            problem = pressing.error
        }
        return sent
    }
    // Hears the end of this press's first request, and nothing after it.
    function watch(pressing) {
        var handler = function(worked, result) {
            pressing.finished.disconnect(handler)
            if (!root.opened) {
                return
            }
            if (worked) {
                root.saved()
                root.close()
            } else {
                root.problem = String(pressing.error || "")
            }
        }
        pressing.finished.connect(handler)
    }

    onOpened: {
        var first = fields.itemAt(0)
        if (first !== null) {
            first.takeFocus()
        }
    }
    onClosed: {
        emptyAll()
        problem = ""
        send = null
        ask = ownAsk
    }

    Txt {
        objectName: "keySheetLine"
        visible: root.look.line !== ""
        width: root.innerWidth
        text: root.look.line
        font.pixelSize: Tokens.fsControl; color: Tokens.text2
        wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
    }
    Item { visible: root.look.line !== ""; width: 1; height: 18 }
    Column {
        width: root.innerWidth
        spacing: 14
        Repeater {
            id: fields
            model: root.keys
            KeyField {
                required property int index
                required property var modelData
                width: root.innerWidth
                key: String(modelData)
                words: root.words
                label: index < root.look.fields.length ? root.look.fields[index].label : ""
                placeholder: index < root.look.fields.length ? root.look.fields[index].placeholder : ""
                lockLine: root.look.helper
                revealLabel: root.look.reveal
                concealLabel: root.look.conceal
                enabled: !root.asking
                // A field's own error: the reason under it when it is the only field.
                error: root.keys.length === 1 ? root.problem : ""
                onEdited: root.problem = ""
                onAccepted: root.save()
            }
        }
    }
    Item { width: 1; height: 6 }

    summary: [
        Txt {
            objectName: "keySheetProblem"
            visible: root.problem !== "" && root.keys.length > 1
            width: root.innerWidth
            topPadding: 4; bottomPadding: 12
            text: root.problem
            font.pixelSize: Tokens.fsSmall; color: Tokens.redText
            wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
    ]
    footer: [
        Btn {
            objectName: "keySheetCancel"
            text: root.look.cancel
            variant: "secondary"
            width: 110
            enabled: !root.asking
            onClicked: root.close()
        },
        Btn {
            objectName: "keySheetSave"
            text: root.asking ? root.look.busyButton : root.look.button
            variant: "primary"
            width: Math.max(root.use === "extra" ? 160 : 110, implicitWidth)
            sizeFor: root.look.busyButton
            busy: root.asking
            enabled: root.saveLive || root.asking
            onClicked: root.save()
        }
    ]
}
