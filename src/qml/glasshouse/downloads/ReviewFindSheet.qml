import QtQuick
import ".."

// The question before "Find another copy": what happens, and whether the copies the person
// turned down before may be considered too. The tick is the person's own and kept in the store
// per download. Nothing is sent from here: "Find another copy" closes the question and the
// pane sends, busy on its own button.
//
//     findSheet.ask(function(alsoTurnedDown) { ... })
Sheet {
    id: root
    objectName: "reviewFindSheet"
    property Item store: null               // the ReviewStore
    property var whenAccepted: null

    function ask(accepted) {
        whenAccepted = typeof accepted === "function" ? accepted : null
        open()
    }
    function accept() {
        var then = whenAccepted
        var also = store !== null && store.alsoTurnedDown
        whenAccepted = null
        close()
        if (then) {
            then(also)
        }
    }
    onClosed: whenAccepted = null
    onOpened: keep.forceActiveFocus()

    title: store !== null ? "Look for another copy of " + store.title + "?" : ""
    width: 460

    Item { width: 1; height: 2 }
    Txt {
        objectName: "reviewFindMessage"
        width: root.innerWidth
        text: "This copy is let go and Elixir looks again. What has downloaded so far stays in the downloader."
        font.pixelSize: Tokens.fsControl; color: Tokens.text2
        wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.25
    }
    Item { width: 1; height: 16 }
    Check {
        objectName: "reviewFindAlso"
        width: root.innerWidth
        text: "Also consider copies I turned down before"
        checked: root.store !== null && root.store.alsoTurnedDown
        onAsked: function(wanted) { if (root.store !== null) root.store.setAlsoTurnedDown(wanted) }
    }
    Item { width: 1; height: 12 }

    footer: [
        Btn {
            id: keep
            objectName: "reviewFindCancel"
            text: "Keep this copy"
            onClicked: root.close()
        },
        Btn {
            objectName: "reviewFindAccept"
            text: "Find another copy"
            variant: "primary"
            onClicked: root.accept()
        }
    ]
}
