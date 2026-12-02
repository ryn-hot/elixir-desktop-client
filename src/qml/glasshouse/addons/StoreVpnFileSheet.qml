import QtQuick
import ".."

// "Use your own VPN file": one hidden field for a WireGuard file of the person's own, for the
// add-on store only. Above the field it says what kind of file the server takes. Save hands the field to the store, which reads it and empties it at once;
// nothing here keeps the words. When the server took the file the sheet closes; when it did not,
// the sheet stays with the reason and an empty field, and the person pastes the file again.
// Closing it in any way, and the store forgetting what was typed (a sign-out, another person),
// empty the field too.
//
//     StoreVpnFileSheet { store: page.storeSettings }
Sheet {
    id: root
    objectName: "storeVpnFileSheet"
    width: 520

    property Item store: null               // the StoreSettingsStore
    property var words: store !== null ? store.text : ownWords
    readonly property alias field: fileField
    readonly property alias ask: fileAsk

    StoreText { id: ownWords }

    readonly property var look: words.fileSheet
    title: look.title
    busy: fileAsk.busy

    // The file is never kept for "Try again": the person pastes it again.
    Ask {
        id: fileAsk
        failWords: root.words.fileCouldNot
        canRetry: false
        patience: 15000
        limit: 60000
        onFinished: function(ok) {
            if (ok && root.opened) {
                root.close()
            }
        }
    }

    // A file the store cannot send just now (another change or connection press is out) stays in
    // the field, and the sheet says to try again in a moment.
    function save() {
        if (!fileField.holdsSomething || fileAsk.busy || root.store === null) {
            return false
        }
        fileAsk.clear()
        if (root.store.saveFile(fileAsk, fileField)) {
            return true
        }
        if (fileAsk.error === "") {
            fileAsk.fail(root.words.fileCouldNot + " " + root.words.tryInAMoment)
        }
        return false
    }

    onAboutToShow: fileAsk.clear()
    onOpened: fileField.takeFocus()
    onClosed: {
        fileField.empty()
        fileAsk.clear()
    }
    Connections {
        target: root.store
        function onForgetTyped() {
            fileField.empty()
            if (root.opened || root.visible) {
                root.close()
            }
        }
    }

    Txt {
        objectName: "storeVpnFileLine"
        width: root.innerWidth
        text: root.look.line
        font.pixelSize: Tokens.fsControl; color: Tokens.text2
        wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
    }
    // What kind of file the server takes, read before the file is pasted: a wrong one is
    // otherwise learned only from the server's refusal.
    Item { width: 1; height: 8 }
    Txt {
        objectName: "storeVpnFileKind"
        width: root.innerWidth
        text: root.look.kind
        font.pixelSize: Tokens.fsControl; color: Tokens.text2
        wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
    }
    Item { width: 1; height: 8 }
    Txt {
        objectName: "storeVpnFileNeeds"
        width: root.innerWidth
        text: root.look.needs
        font.pixelSize: Tokens.fsControl; color: Tokens.text2
        wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
    }
    Item { width: 1; height: 18 }
    KeyField {
        id: fileField
        objectName: "storeVpnFileField"
        width: root.innerWidth
        key: "vpnFile"
        words: root.words.addons
        label: root.look.label
        placeholder: root.look.placeholder
        lockLine: root.look.helper
        // Read-only, not off, while its file is out: the keyboard stays in the field.
        readOnly: fileAsk.busy
        onEdited: if (fileAsk.error !== "") fileAsk.clear()
        onAccepted: root.save()
    }
    Item { width: 1; height: 6 }

    summary: [
        Txt {
            objectName: "storeVpnFileProblem"
            visible: fileAsk.error !== ""
            width: root.innerWidth
            topPadding: 4; bottomPadding: 12
            text: fileAsk.error
            font.pixelSize: Tokens.fsSmall; color: Tokens.redText
            wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
    ]
    footer: [
        Btn {
            objectName: "storeVpnFileCancel"
            text: root.look.cancel
            variant: "secondary"
            width: 110
            enabled: !fileAsk.busy
            onClicked: root.close()
        },
        Btn {
            objectName: "storeVpnFileSave"
            variant: "primary"
            width: Math.max(110, implicitWidth)
            text: fileAsk.busy ? root.look.busy : root.look.save
            sizeFor: root.look.busy
            busy: fileAsk.busy
            enabled: (fileField.holdsSomething && root.store !== null && root.store.vpnFree()) || fileAsk.busy
            onClicked: root.save()
        }
    ]
}
