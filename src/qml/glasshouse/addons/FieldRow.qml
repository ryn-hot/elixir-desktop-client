import QtQuick
import QtQuick.Controls
import ".."

// One setting of a section of the server's page, as the kit's settings row: the server's label
// and description as sent, and by its kind:
//   toggle   a switch                                  (saved when flipped)
//   select   a choice, 150 wide                        (saved when picked)
//   editor   words or a number in a field, with Save   (Return saves, Escape puts the server's value back)
//   secret   "Saved" / "Not set" and "Replace…" / "Add…", which asks the page for the key sheet
//   value    a value that cannot be changed here, in plain words ("Saved" / "Not set" for a key),
//            at most half the row, cut in the middle and whole on hover
// Each save runs under the row's own Ask (`ask`): the row goes busy, then says "Saved" for a
// moment, or why it did not work with "Try again" under the help.
//
// A switch and a choice never change themselves: they show the field's value as the page last
// had it from the server, busy on the old value until the answer says the new one. A text field
// shows the server's value until the person types; once typed, the typed words stay through
// later answers until a save that worked or Escape puts the server's value back. While its own
// save is out the field keeps the keyboard and cannot be typed in. After a save pressed with the
// keyboard on "Save", the keyboard goes back to the field when it worked, and to "Try again" when
// it did not (to the field when there is none). When the store says to forget what was typed (a
// sign-out, another person), the field shows the server's value again.
//
// The row's controls are off while the page is locked (another save or button is out, or the
// add-on is gone).
//
//     FieldRow { field: model.field; sectionId: section.id; store: page.store; last: index === count - 1
//                onSecretAsked: function(field, ask) { page.askForSecret(field, ask) } }
SettingsRow {
    id: root
    property var field: null                // a copy of the server's field
    property string sectionId: ""
    property var store: null                // the page's AddonStore
    property var words: store !== null && store.text ? store.text : ownWords
    // Another save or button of the page is out: this row's controls wait.
    property bool blocked: store !== null && store.locked === true && !ownAsk.busy
    property bool edited: false             // the person has typed in the field since the server's value
    readonly property alias rowAsk: ownAsk
    signal secretAsked(var field, Item ask)

    AddonsText { id: ownWords }
    Ask { id: ownAsk; failWords: root.words.saveFailWords }

    function said(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    readonly property string fieldId: field ? said(field.id) : ""
    readonly property string kind: field ? said(field.fieldType) : ""
    // toggle | select | editor | secret | value
    readonly property string form: !field ? "value"
        : field.readonly === true ? "value"
        : field.secret === true || kind === "password" ? "secret"
        : kind === "toggle" ? "toggle"
        : kind === "select" ? "select"
        : kind === "text" || kind === "number" ? "editor"
        : "value"
    readonly property bool settling: store !== null && store.settling === true
    // A value that cannot be changed here, in plain words; a key's only as "Saved" or "Not set".
    readonly property string valueWords: !field ? ""
        : field.secret === true || kind === "password" ? words.secretValueWords(field.value)
        : words.valueWords(field.value, field.options)
    // The server's value as words, read from the field each time: a binding could still hold the
    // last field's when the field changes.
    function serverText() {
        return field && field.value !== null && field.value !== undefined ? said(field.value) : ""
    }

    objectName: fieldId !== "" ? "addonField:" + fieldId : ""
    // A value that cannot be changed is never saved: no room is kept beside it for "Saved".
    ask: form === "value" ? null : ownAsk
    title: field ? said(field.label) : ""
    help: field ? said(field.description) : ""
    savedWords: words.savedWords
    stacked: form === "editor"
    Accessible.description: {
        var said = problem !== "" ? help + " " + problem : help
        return form === "value" ? (said !== "" ? valueWords + ". " + said : valueWords) : said
    }

    // ---- the editor ----

    // What the server says, into the field, unless the person has typed.
    function followServer() {
        var server = serverText()
        if (form === "editor" && !edited && editorLoader.item !== null && editorLoader.item.text !== server) {
            editorLoader.item.text = server
        }
    }
    function putBack() {
        edited = false
        followServer()
    }
    function saveTyped() {
        var editor = editorLoader.item
        if (editor === null || store === null || blocked || ownAsk.busy) {
            return false
        }
        keyboardOnSave = editor.saveHasKeyboard()
        return store.saveField(ownAsk, field, editor.text)
    }
    // "Save" had the keyboard when it was pressed. It turns off when its ticket ends, before the
    // answer is told, and the keyboard then falls to what holds it.
    property bool keyboardOnSave: false
    onFieldChanged: followServer()
    // A save that worked: the server's value again (the answer's, once the page has it). Where
    // "Save" had the keyboard, it goes to the field, or after a failure to "Try again".
    Connections {
        target: ownAsk
        function onFinished(ok, result) {
            if (root.form !== "editor") {
                return
            }
            var hadKeyboard = root.keyboardOnSave
            root.keyboardOnSave = false
            if (ok) {
                root.putBack()
                Qt.callLater(root.followServer)
            }
            if (hadKeyboard) {
                Qt.callLater(function() { root.handKeyboardOn(ok) })
            }
        }
    }
    function handKeyboardOn(worked) {
        var editor = editorLoader.item
        if (editor === null || !keyboardLeftNowhere(editor.saveItem())) {
            return
        }
        var again = worked ? null : findTryAgain(root)
        if (again !== null && again.visible && again.enabled) {
            again.forceActiveFocus()
        } else if (editorLoader.item !== null) {
            editorLoader.item.takeField()
        }
    }
    // The keyboard is still on `button`, or fell from it to nothing or to what holds it.
    function keyboardLeftNowhere(button) {
        var window = root.Window.window
        var at = window ? window.activeFocusItem : null
        if (at === null || at === undefined || at === button) {
            return true
        }
        for (var up = button; up !== null && up !== undefined; up = up.parent) {
            if (up === at) {
                return true
            }
        }
        return false
    }
    function findTryAgain(item) {
        for (var i = 0; i < item.children.length; ++i) {
            var one = item.children[i]
            if (one.objectName === "rowTryAgain") {
                return one
            }
            var below = findTryAgain(one)
            if (below !== null) {
                return below
            }
        }
        return null
    }
    // The store says to forget what was typed: the server's value again.
    Connections {
        target: root.store
        ignoreUnknownSignals: true
        function onForgetTyped() {
            if (root.edited) {
                root.putBack()
            }
        }
    }

    // ---- the control, by kind ----

    Loader {
        id: switchLoader
        active: root.form === "toggle"
        visible: active
        sourceComponent: Toggle {
            objectName: "addonToggle:" + root.fieldId
            checked: root.field !== null && root.field.value === true
            busy: ownAsk.busy || root.settling
            working: ownAsk.slow
            label: root.title
            enabled: !root.blocked
            onAsked: function(wanted) {
                if (root.store !== null) {
                    root.store.saveField(ownAsk, root.field, wanted)
                }
            }
        }
    }
    Loader {
        id: choiceLoader
        active: root.form === "select"
        visible: active
        sourceComponent: Select {
            objectName: "addonSelect:" + root.fieldId
            width: 150
            options: root.field !== null && root.field.options ? root.field.options : []
            value: root.field !== null ? root.field.value : undefined
            busy: ownAsk.busy || root.settling
            label: root.title
            enabled: !root.blocked
            onPicked: function(wanted) {
                if (root.store !== null) {
                    root.store.saveField(ownAsk, root.field, wanted)
                }
            }
        }
    }
    Loader {
        id: editorLoader
        active: root.form === "editor"
        visible: active
        width: root.innerWidth
        onLoaded: root.followServer()
        sourceComponent: Row {
            id: editorRow
            property alias text: editor.text
            width: root.innerWidth
            spacing: 8
            Field {
                id: editor
                objectName: "extensionControlFieldEditor_" + root.fieldId
                width: editorRow.width - 8 - saveButton.width
                fieldH: 32
                name: root.title
                readOnly: ownAsk.busy
                onEdited: root.edited = true
                onAccepted: root.saveTyped()
                onCancelled: if (root.edited) root.putBack()
            }
            Btn {
                id: saveButton
                objectName: "extensionControlFieldSaveButton_" + root.fieldId
                text: ownAsk.busy ? root.words.savingWords : root.words.saveWords
                sizeFor: root.words.savingWords
                busy: ownAsk.busy
                done: ownAsk.done
                enabled: (root.edited && !root.blocked) || ownAsk.busy
                onClicked: root.saveTyped()
            }
            function selectAll() { editor.selectAll() }
            function saveHasKeyboard() { return saveButton.activeFocus }
            function saveItem() { return saveButton }
            function takeField() { editor.takeFocus() }
        }
    }
    Loader {
        id: secretLoader
        active: root.form === "secret"
        visible: active
        sourceComponent: Row {
            spacing: 12
            Txt {
                objectName: "addonFieldValue:" + root.fieldId
                anchors.verticalCenter: parent.verticalCenter
                text: root.words.secretValueWords(root.field !== null ? root.field.value : null)
                font.pixelSize: Tokens.fsControl; color: Tokens.text2; elide: Text.ElideNone
            }
            Btn {
                objectName: "addonFieldReplace:" + root.fieldId
                anchors.verticalCenter: parent.verticalCenter
                text: root.words.secretButton(root.field !== null ? root.field.value : null)
                busy: ownAsk.busy
                enabled: !root.blocked || ownAsk.busy
                onClicked: root.secretAsked(root.field, ownAsk)
            }
        }
    }
    Loader {
        id: valueLoader
        active: root.form === "value"
        visible: active
        sourceComponent: Txt {
            id: valueText
            objectName: "addonFieldValue:" + root.fieldId
            width: Math.min(Math.ceil(implicitWidth), root.width * 0.5)
            text: root.valueWords
            font.pixelSize: Tokens.fsControl; color: Tokens.text2; elide: Text.ElideMiddle
            HoverHandler { id: valueHover }
            ToolTip.visible: valueHover.hovered && valueText.truncated
            ToolTip.text: valueText.text
            ToolTip.delay: 700
        }
    }
}
