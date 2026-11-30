import QtQuick
import ".."

// The account form of an add-on's page: the fields of the server's account section inline (words
// in a field with their label above, a key or a password in the one field for keys, which never
// shows what is saved: "Saved — type to replace"), then ONE button that saves every field that
// changed together ("Connect account" while nothing is set, else "Update account"; not live until
// a field changed), with its spinner and its own line. Return in any of the fields presses it. A
// switch or a choice of the section is a setting row that saves at once, as anywhere else.
//
// Its last row is the wait for an account connected in the browser: while the server waits for
// the person to finish there, a spinner, "Finish connecting in your browser." and "Cancel"; then
// "Account connected.", or, when the wait ended without it, the store's words for why ("The time to
// connect ran out. Connect again." when the server says the set-up ran out).
//
// The form is off while the page is locked (another save or button is out, or the add-on is
// gone). While its own save is out its fields keep the keyboard and cannot be typed in. After a
// save pressed with the keyboard on the button, the keyboard goes to the first field when it
// worked, and to the line's "Try again" when it did not (to the first field saved when there is
// none). When the store says to forget what was typed (a sign-out, another person), every key is
// emptied and every field shows the server's value again.
//
// The fields come from the section's own keyed list (`fieldRows`): an answer keeps each field's
// object, what is typed in it and the keyboard. A typed key is read at the press and emptied at
// once; nothing here keeps it.
Column {
    id: root
    property string sectionId: ""
    property var fieldRows: null               // the section's keyed list of { id, field }
    property var fields: []                    // the section's fields as sent, for what is set
    property var store: null                   // the page's AddonStore
    property var words: store !== null && store.text ? store.text : ownWords
    property bool last: true
    readonly property bool blocked: store !== null && store.locked === true && !saving.busy
    readonly property alias ask: saving
    signal secretAsked(var field, Item ask)

    AddonsText { id: ownWords }
    Ask { id: saving }

    function said(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    function listOf(value) {
        return value !== null && value !== undefined && typeof value === "object" && typeof value.length === "number" ? value : []
    }
    function kindOf(field) {
        var kind = said(field ? field.fieldType : "")
        if (!field) {
            return "value"
        }
        if (field.readonly === true) {
            return "row"
        }
        if (field.secret === true || kind === "password") {
            return "key"
        }
        if (kind === "toggle" || kind === "select") {
            return "row"
        }
        return kind === "text" || kind === "number" ? "words" : "row"
    }
    // A required field of the section holds a value: the account is set.
    readonly property bool configured: {
        var list = listOf(fields)
        for (var i = 0; i < list.length; ++i) {
            if (list[i] && list[i].required === true && said(list[i].value) !== "") {
                return true
            }
        }
        return false
    }
    // Something is typed that differs from what is saved.
    property int changes: 0
    function recount() {
        var n = 0
        for (var i = 0; i < editors.count; ++i) {
            var holder = editors.itemAt(i)
            if (holder !== null && holder.changed === true) {
                n += 1
            }
        }
        changes = n
    }
    readonly property bool live: changes > 0 && !blocked && !saving.busy

    // The ids of the fields the last press saved (their names, never what was typed in them).
    property var lastSaved: []
    // The button had the keyboard when it was pressed. It turns off when its ticket ends, before
    // the answer is told, and the keyboard then falls to what holds it.
    property bool keyboardOnButton: false
    // Reads what changed, empties every key field at once, and saves it all in one go.
    function submit() {
        if (!live || store === null) {
            return false
        }
        var typed = {}
        var ids = []
        for (var i = 0; i < editors.count; ++i) {
            var holder = editors.itemAt(i)
            if (holder !== null && holder.changed === true) {
                typed[holder.fieldId] = holder.typed()
                ids.push(holder.fieldId)
            }
        }
        lastSaved = ids
        keyboardOnButton = saveButton.activeFocus
        for (var e = 0; e < editors.count; ++e) {
            var one = editors.itemAt(e)
            if (one !== null) {
                one.emptyKey()
            }
        }
        var sent = store.saveAccount(saving, sectionId, typed)
        typed = null
        return sent
    }
    Connections {
        target: saving
        function onFinished(ok, result) {
            var hadKeyboard = root.keyboardOnButton
            root.keyboardOnButton = false
            if (ok) {
                root.putBackAll()
            }
            if (hadKeyboard) {
                Qt.callLater(function() { root.handKeyboardOn(ok) })
            }
        }
    }
    function putBackAll() {
        for (var i = 0; i < editors.count; ++i) {
            var holder = editors.itemAt(i)
            if (holder !== null) {
                holder.putBack()
            }
        }
    }
    // The first field shown, or the first of `ids` when given.
    function fieldFor(ids) {
        for (var i = 0; i < editors.count; ++i) {
            var holder = editors.itemAt(i)
            if (holder !== null && holder.visible && (ids.length === 0 || ids.indexOf(holder.fieldId) >= 0)) {
                return holder
            }
        }
        return null
    }
    // The keyboard is still on the button, or fell from it to nothing or to what holds it.
    function keyboardLeftNowhere() {
        var window = root.Window.window
        var at = window ? window.activeFocusItem : null
        if (at === null || at === undefined || at === saveButton) {
            return true
        }
        for (var up = saveButton; up !== null && up !== undefined; up = up.parent) {
            if (up === at) {
                return true
            }
        }
        return false
    }
    function handKeyboardOn(worked) {
        if (!keyboardLeftNowhere()) {
            return
        }
        if (!worked && feedback.takeTryAgain()) {
            return
        }
        var holder = worked ? fieldFor([]) : (fieldFor(lastSaved) || fieldFor([]))
        if (holder !== null) {
            holder.takeKeyboard()
        }
    }
    // The store says to forget what was typed: every key emptied, every field the server's again.
    Connections {
        target: root.store
        ignoreUnknownSignals: true
        function onForgetTyped() {
            for (var i = 0; i < editors.count; ++i) {
                var holder = editors.itemAt(i)
                if (holder !== null) {
                    holder.emptyKey()
                    holder.putBack()
                }
            }
        }
    }

    width: 744
    spacing: 0

    // ---- the fields, inline ----
    Item {
        width: parent.width
        height: form.implicitHeight + 36
        Column {
            id: form
            x: 18; y: 18
            width: parent.width - 36
            spacing: 14
            Repeater {
                id: editors
                model: root.fieldRows
                Item {
                    id: holder
                    required property var model
                    readonly property var field: model.field
                    readonly property string fieldId: root.said(model.id)
                    readonly property string kind: root.kindOf(field)
                    property bool edited: false
                    readonly property bool changed: kind === "words" ? edited
                                                  : kind === "key" ? (keyLoader.item !== null && keyLoader.item.holdsSomething)
                                                  : false
                    onChangedChanged: root.recount()
                    Component.onCompleted: root.recount()
                    Component.onDestruction: Qt.callLater(root.recount)
                    width: form.width
                    visible: kind === "words" || kind === "key"
                    height: visible ? (kind === "words" ? wordsLoader.height : keyLoader.height) : 0

                    function serverText() {
                        return field && field.value !== null && field.value !== undefined ? root.said(field.value) : ""
                    }
                    function followServer() {
                        if (kind === "words" && !edited && wordsLoader.item !== null && wordsLoader.item.text !== serverText()) {
                            wordsLoader.item.text = serverText()
                        }
                    }
                    function putBack() {
                        edited = false
                        followServer()
                    }
                    function typed() {
                        return kind === "words" ? (wordsLoader.item ? wordsLoader.item.text : "")
                             : kind === "key" ? (keyLoader.item ? keyLoader.item.text : "") : ""
                    }
                    function emptyKey() {
                        if (kind === "key" && keyLoader.item !== null) {
                            keyLoader.item.empty()
                        }
                    }
                    function takeKeyboard() {
                        var field = kind === "words" ? wordsLoader.item : kind === "key" ? keyLoader.item : null
                        if (field !== null) {
                            field.takeFocus()
                        }
                    }
                    onFieldChanged: followServer()

                    Loader {
                        id: wordsLoader
                        active: holder.kind === "words"
                        width: parent.width
                        onLoaded: holder.followServer()
                        sourceComponent: Field {
                            objectName: "addonAccountField:" + holder.fieldId
                            width: holder.width
                            fieldH: 32
                            label: holder.field ? root.said(holder.field.label) : ""
                            enabled: !root.blocked
                            readOnly: saving.busy
                            onEdited: holder.edited = true
                            onAccepted: root.submit()
                            onCancelled: if (holder.edited) holder.putBack()
                        }
                    }
                    Loader {
                        id: keyLoader
                        active: holder.kind === "key"
                        width: parent.width
                        sourceComponent: KeyField {
                            objectName: "addonAccountField:" + holder.fieldId
                            key: holder.fieldId
                            width: holder.width
                            words: root.words
                            label: holder.field ? root.said(holder.field.label) : ""
                            placeholder: holder.field && root.said(holder.field.value) === "saved" ? root.words.savedPlaceholder : ""
                            lockLine: root.words.keyHelper
                            enabled: !root.blocked
                            readOnly: saving.busy
                            onAccepted: root.submit()
                        }
                    }
                }
            }

            // ---- the one button, its spinner and its line ----
            Row {
                spacing: 10
                Btn {
                    id: saveButton
                    objectName: "extensionControlAccountSaveButton"
                    text: root.words.accountButton(root.configured)
                    variant: root.configured ? "secondary" : "primary"
                    busy: saving.busy
                    done: saving.done
                    enabled: root.live || saving.busy
                    onClicked: root.submit()
                }
                Spinner {
                    objectName: "extensionControlAccountSaveIndicator"
                    visible: saving.busy
                    anchors.verticalCenter: parent.verticalCenter
                    size: 15; color: Tokens.text2
                }
            }
            ActionLine {
                id: feedback
                objectName: "extensionControlAccountSaveFeedback"
                width: parent.width
                text: root.words
                ask: saving
                doneWords: root.words.accountSavedWords
            }
        }
    }

    // ---- the section's switches and choices, and its read-only values, as setting rows ----
    Repeater {
        model: root.fieldRows
        Loader {
            id: rowHolder
            required property var model
            readonly property var field: model.field
            active: root.kindOf(field) === "row"
            visible: active
            width: root.width
            sourceComponent: FieldRow {
                width: root.width
                field: rowHolder.field
                sectionId: root.sectionId
                store: root.store
                words: root.words
                last: false
                onSecretAsked: function(field, ask) { root.secretAsked(field, ask) }
            }
        }
    }

    // ---- the wait for an account connected in the browser ----
    Item {
        id: waitRow
        readonly property string setupState: root.store !== null ? root.said(root.store.setup.state) : ""
        visible: setupState === "waiting" || setupState === "done" || setupState === "ranOut"
        width: parent.width
        height: visible ? wait.height + 28 : 0
        Rectangle { width: parent.width - 36; x: 18; height: 1; color: Tokens.hairline }
        ActionLine {
            id: wait
            objectName: "addonSetupWait"
            readonly property string setupState: waitRow.setupState
            x: 18; y: 14
            width: parent.width - 36
            text: root.words
            words: setupState === "waiting" ? root.words.waitingWords
                 : setupState === "done" ? root.words.connectedWords
                 : setupState === "ranOut" ? (root.said(root.store.setup.words) !== "" ? root.said(root.store.setup.words)
                                                                                      : root.words.ranOutWords)
                 : ""
            tone: setupState === "done" ? "good" : ""
            wordsBusy: setupState === "waiting"
            buttonWords: setupState === "waiting" ? root.words.cancelWords : ""
            buttonName: "addonSetupCancel"
            onButtonPressed: if (root.store !== null) root.store.cancelConnect()
        }
    }
}
