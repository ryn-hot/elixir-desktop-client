import QtQuick
import ".."
import "../Plain.js" as Plain

// "Wrong download…": what is wrong with the chosen copy, a note if the person likes, one sentence
// on what happens, and two buttons named for the deed. The words picked are sent as the reason.
//
// The reason and the note are the person's own and kept in the store per download, so a sheet
// opened again finds them. "It is wrong" is one request in this sheet's own Ask: busy on that
// button, the sheet cannot be closed while it is out, a failure is said here, and the sheet
// closes once the server has answered the decision (the pane calls answered(); the lists the
// client fetches afterwards are not waited for).
//
// The sheet belongs to the download it was opened for (forId): it sends only for that one.
//
// The drawing also has a tick "Let Elixir consider this copy again later". It is left out: the
// server's answer to a wrong download has no such choice ("Find another copy" has it).
Sheet {
    id: root
    objectName: "wrongDownloadSheet"
    property Item store: null               // the ReviewStore
    property int askLimit: 600000
    readonly property var reasons: ["It is a different show or film", "It is the wrong episode",
                                    "The quality is not what I want", "Something else"]
    readonly property string reason: store !== null ? store.wrongReason : ""
    readonly property alias asking: sending
    property string forId: ""               // the download it was opened for

    function ask(id) {
        forId = String(id || "")
        sending.clear()
        note.text = store !== null ? store.wrongNote : ""
        open()
    }
    function send() {
        var keeper = store
        if (keeper === null || sending.busy || keeper.chosenId !== forId || Plain.text(reason) === "") {
            return false
        }
        var why = reason
        var said = note.text
        return sending.run(function() { keeper.reject(why, said) })
    }
    // The server answered the decision for this download: the press is over and the sheet
    // closes. Returns the press's ticket, which the client's own lists still run under, or 0.
    function answered(id) {
        if (!sending.busy || id !== forId) {
            return 0
        }
        var ticket = sending.release()
        close()
        return ticket
    }

    title: "This is the wrong download?"
    subtitle: store === null ? "" : store.foundAs !== "" ? store.title + "  ·  " + store.foundAs : store.title
    busy: sending.busy
    width: 460
    onOpened: reasonPicker.forceActiveFocus()

    Ask {
        id: sending
        failWords: "Could not mark it as the wrong download."
        limit: root.askLimit
        onFinished: function(ok) {
            if (!ok && root.store !== null) root.store.forgetSent(root.forId)
            // Done, or another download is chosen by now: this sheet has nothing left to say.
            if (ok || (root.store !== null && root.store.chosenId !== root.forId)) root.close()
        }
    }

    Item { width: 1; height: 4 }
    Txt {
        width: root.innerWidth
        text: "What is wrong with it?"; font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2
    }
    Item { width: 1; height: 6 }
    Select {
        id: reasonPicker
        objectName: "wrongReason"
        width: root.innerWidth
        options: root.reasons
        value: root.reason !== "" ? root.reason : undefined
        placeholder: "Choose…"
        label: "What is wrong with it?"
        enabled: !sending.busy
        onPicked: function(value) { if (root.store !== null) root.store.setWrong(value, note.text) }
    }
    Item { width: 1; height: 16 }
    Field {
        id: note
        objectName: "wrongNote"
        width: root.innerWidth
        label: "Note, if you like"
        placeholder: "For example, it is the German version"
        enabled: !sending.busy
        onEdited: function(text) { if (root.store !== null) root.store.setWrong(root.reason, text) }
    }
    Item { width: 1; height: 18 }
    Rectangle { width: root.innerWidth; height: 1; color: Tokens.hairline }
    Item { width: 1; height: 14 }
    Row {
        width: root.innerWidth; spacing: 8
        Icon { name: "info"; size: 14; strokeWidth: 2.0; color: Tokens.text3; y: 1 }
        Txt {
            objectName: "wrongMessage"
            width: parent.width - 22
            text: "Elixir lets this copy go and keeps looking. What has downloaded is not deleted from the downloader."
            font.pixelSize: Tokens.fsSmall; color: Tokens.text2; wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
    }
    Item { width: 1; height: 10; visible: sending.error !== "" }
    Txt {
        objectName: "wrongProblem"
        visible: sending.error !== ""
        width: root.innerWidth
        text: sending.error
        font.pixelSize: Tokens.fsControl; color: Tokens.redText
        wrapMode: Text.WordWrap; elide: Text.ElideNone
    }
    Item { width: 1; height: 8 }

    footer: [
        Btn {
            objectName: "wrongKeep"
            text: "Keep it"
            width: 110
            enabled: !sending.busy
            onClicked: root.close()
        },
        Btn {
            objectName: "wrongSend"
            text: "It is wrong"
            variant: "primary"
            width: 110
            busy: sending.busy
            enabled: Plain.text(root.reason) !== ""
            Accessible.description: root.subtitle
            onClicked: root.send()
        }
    ]
}
