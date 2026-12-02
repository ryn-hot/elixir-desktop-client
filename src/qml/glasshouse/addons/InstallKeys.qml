import QtQuick
import Elixir 1.0
import ".."

// The key step of the install sheet: one line ("Subtitle Finder asks for one key.") and one hidden
// field for each key the add-on asks for. The fields are rows of a keyed list, so a later answer
// keeps them, and what is typed in them, in place.
//
// What is typed lives in the fields and nowhere else. takeKeys() reads them at the moment the
// set-up really goes out, empties every field at once and gives { key: value } for the fields
// that hold something other than spaces; an empty field is left out (it is skipped, or keeps the
// saved key). Return in a field asks for Continue (`continueAsked`).
Column {
    id: root
    property var store: null                 // the install's store
    readonly property var words: store !== null ? store.words : null
    signal continueAsked()

    width: 478
    spacing: 0

    // Over a copy that is already installed an empty field keeps the saved key.
    readonly property bool overACopy: {
        if (store === null) {
            return false
        }
        if (store.choice && store.choice.instanceId !== "") {
            return true
        }
        var asked = store.view !== null && store.view.initial_request ? store.view.initial_request : null
        return asked !== null && asked.target !== null && asked.target !== undefined && asked.target.kind === "existing"
    }

    KeyedListModel { id: keyRows; keyFields: ["key"]; fields: ["key", "label"] }
    function feed() {
        var given = store !== null && store.review ? store.review.keys : []
        var rows = []
        for (var i = 0; i < given.length; ++i) {
            rows.push({ key: String(given[i].key), label: String(given[i].label) })
        }
        keyRows.setItems(rows)
    }
    Component.onCompleted: feed()
    Connections {
        target: root.store
        function onReviewChanged() { root.feed() }
    }

    function fieldAt(i) {
        return fields.itemAt(i)
    }
    function firstControl() {
        return fields.count > 0 ? fields.itemAt(0) : null
    }
    // The keyboard into the first field, so the key can be typed at once.
    function takeKeyboard() {
        var first = firstControl()
        if (first !== null) {
            first.takeFocus()
            return true
        }
        return false
    }
    function emptyAll() {
        for (var i = 0; i < fields.count; ++i) {
            var field = fields.itemAt(i)
            if (field !== null) {
                field.empty()
            }
        }
    }
    // Read, empty, hand over. The values exist only in what this returns.
    function takeKeys() {
        var values = {}
        for (var i = 0; i < fields.count; ++i) {
            var field = fields.itemAt(i)
            if (field !== null && field.holdsSomething) {
                values[field.key] = field.text
            }
        }
        emptyAll()
        return values
    }

    Txt {
        objectName: "installKeysLine"
        width: root.width
        text: root.words !== null ? root.words.keysLine(root.store.name, keyRows.count) : ""
        font.pixelSize: Tokens.fsControl; color: Tokens.text2
        wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
    }
    Item { visible: keyRows.count > 0; width: 1; height: 12 }
    Column {
        width: root.width
        spacing: 12
        Repeater {
            id: fields
            model: keyRows
            KeyField {
                required property var model
                width: root.width
                key: model.key
                label: model.label
                words: root.words.addons
                placeholder: root.words === null ? "" : root.overACopy ? root.words.keyPlaceholderKeep : root.words.keyPlaceholderNew
                lockLine: root.words.addons.keyHelper
                onAccepted: root.continueAsked()
            }
        }
    }
}
