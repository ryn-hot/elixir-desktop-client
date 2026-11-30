import QtQuick
import ".."

// The one field for every key, password and file an add-on needs: the kit's field with dots in
// place of the words and an eye that shows them while it is on.
//
// The eye closes by itself when the keyboard goes to anything that is not this field's own text
// or its eye, when the window loses the keyboard, when the field leaves sight, and when the field
// is emptied. Pressing the eye while the keyboard is elsewhere brings the keyboard into the field,
// so what is shown is what is being typed.
//
// What is typed lives in the field's own text and nowhere else: nothing here copies it, logs it
// or names it for a screen reader. Whoever sends it reads `text` at the press and calls empty()
// at once.
//
// Under the field, a small lock and `lockLine` ("Kept on your server. It is never shown again.");
// an error takes its place, in red, and wraps. Set `lockLine`, not the kit's `helper`.
//
//     KeyField { key: "api_key"; label: "Key"; placeholder: "Paste the key" }
Field {
    id: root
    property string key: ""                 // the key's name: the field's test names follow it
    property var words: ownWords            // the page's AddonsText
    // Something other than spaces is typed. A fact about the words, never the words.
    readonly property bool holdsSomething: text.trim().length > 0
    property string lockLine: words.keyHelper

    AddonsText { id: ownWords }

    objectName: key !== "" ? "keySheetField:" + key : ""
    revealName: key !== "" ? "keySheetReveal:" + key : "fieldReveal"
    errorName: key !== "" ? "keySheetError:" + key : "fieldError"
    echoMode: TextInput.Password
    revealable: true
    revealLabel: words.revealLabel
    concealLabel: words.concealLabel
    fieldH: 36
    wrapError: true
    implicitHeight: (label !== "" ? 22 : 0) + fieldH + (error !== "" ? underH : lockLine !== "" ? Math.max(22, 7 + lockRow.height) : 0)

    // Empties the field and closes the eye. Nothing typed can be brought back by undo afterwards.
    function empty() {
        revealed = false
        clear()
    }

    // The keyboard is on this field's text or on its eye.
    function keyboardInside() {
        var window = root.Window.window
        var at = window ? window.activeFocusItem : null
        for (var up = at; up !== null && up !== undefined; up = up.parent) {
            if (up === root) {
                return true
            }
        }
        return false
    }
    function closeEyeIfLeft() {
        if (revealed && !keyboardInside()) {
            revealed = false
        }
    }

    onRevealedChanged: {
        if (revealed && !keyboardInside()) {
            takeFocus()
        }
    }
    onVisibleChanged: if (!visible) revealed = false
    onEnabledChanged: if (!enabled) revealed = false

    Row {
        id: lockRow
        objectName: "keyFieldLockLine"
        visible: root.error === "" && root.lockLine !== ""
        y: (root.label !== "" ? 22 : 0) + root.fieldH + 9
        width: root.width
        spacing: 6
        Icon { id: lockMark; name: "lock"; size: 13; strokeWidth: 2.0; color: Tokens.text3; y: 1 }
        Txt {
            width: root.width - lockMark.width - 6
            text: root.lockLine
            font.pixelSize: Tokens.fsSmall; color: Tokens.text3
            wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
    }

    Connections {
        target: root.revealed ? root.Window.window : null
        function onActiveFocusItemChanged() { root.closeEyeIfLeft() }
        function onActiveChanged() {
            var window = root.Window.window
            if (window && !window.active) {
                root.revealed = false
            }
        }
    }
}
