import QtQuick
import ".."

// One key of "Security keys": what the key protects, the name of the key in use (a name can be
// long and wraps anywhere; a key's value is never shown), and "Change…", which opens "Use another
// key" for it. After a change the row says what came of it ("Key changed just now.", how many
// playbacks were stopped, "Nothing changed."), and a refusal said on the row keeps the server's
// own code in a closed fold under it.
//
//     LiveSetupKeyRow {
//         store: store; sheet: keySheet
//         domain: model.domain; name: model.name; title: model.title; line: model.line; busy: model.busy
//         note: model.note; noteTone: model.noteTone; noteCode: model.noteCode; noteSaid: model.noteSaid
//     }
LiveSetupRow {
    id: root
    property var store: null
    property var sheet: null             // the page's LiveSetupKeySheet
    property string domain: ""           // envelope, token_hash or audit
    property string name: ""             // the name of the key in use
    property string noteCode: ""
    property string noteSaid: ""

    objectName: "liveSetupKey:" + domain
    words: store !== null ? store.words : null
    noteFold: words ? words.failureFold(noteCode, noteSaid) : []

    Btn {
        objectName: "liveSetupKeyChange"
        variant: "secondary"
        text: root.words ? root.words.change : ""
        busy: root.busy
        onClicked: if (root.sheet !== null) root.sheet.openFor(root.domain, root.name)
    }
}
