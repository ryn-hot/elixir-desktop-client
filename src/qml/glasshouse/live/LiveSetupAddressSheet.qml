import QtQuick
import ".."

// "Add an address" and "Edit an address": the eight values of an allowed address under plain
// labels. The draft is the store's, which keeps a half-typed address through every read of the
// page: each control shows the store's draft and each edit goes to the store. Every rule the app
// checks before sending is the store's sentence under the field it breaks, and the sheet's
// button waits, greyed, while any is broken (an untouched empty address included, though it is
// not told off until its field was typed in or left) and, when editing, while nothing changed.
// Adding asks nothing more; saving a change asks the page's question first, since people
// watching the add-on are stopped. A refusal or a wait is said at the sheet's foot, with the
// server's own code in a closed fold. The sheet closes on its own only when the change worked;
// Cancel, Escape and the x close it otherwise, and closing it drops the draft. When the page
// starts anew (a change of sign-in, server, profile or rights) it closes at once.
//
//     LiveSetupAddressSheet { id: addressSheet; store: store; page: page }
//     addressSheet.openFor("")          a new address
//     addressSheet.openFor(ruleId)      that address
Sheet {
    id: root
    objectName: "liveSetupAddressSheet"
    property var store: null
    property var page: null              // anything with confirm(question)
    // Opened on an address that is there (its title and button say so until it has closed).
    property bool editing: false

    readonly property var words: store !== null ? store.words : null
    readonly property var draft: store !== null && store.draft ? store.draft : ({})
    readonly property var problems: store !== null && store.draftProblems ? store.draftProblems : ({})
    readonly property var note: store !== null && store.sheetNote ? store.sheetNote : ({})
    readonly property string noteWords: note.words !== undefined && note.words !== null ? String(note.words) : ""
    readonly property bool mayAccept: store !== null && store.draftReady && !store.sheetReading

    function said(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    function openFor(ruleId) {
        if (store === null) {
            return
        }
        var id = said(ruleId)
        store.beginAddress(id)
        if (Object.keys(store.draft).length === 0) {
            return
        }
        editing = id !== ""
        open()
    }
    function accept() {
        if (!mayAccept || store.sheetBusy) {
            return
        }
        if (!editing) {
            store.saveAddress()
            return
        }
        if (page === null || typeof page.confirm !== "function") {
            return
        }
        var q = words.question("changeAddress", { addonName: store.addressAddonName })
        var at = store
        q.accepted = function() { at.saveAddress() }
        page.confirm(q)
    }
    function edited(field, text) {
        store.setDraft(field, text)
        store.touchDraft(field)
    }
    function left(field, focused) {
        if (!focused && opened && store !== null) {
            store.touchDraft(field)
        }
    }

    title: !words ? "" : editing ? words.addressEditTitle : words.addressAddTitle
    subtitle: words && store !== null ? words.addressFor(store.addressAddonName) : ""
    busy: store !== null && store.sheetBusy
    width: 560
    onClosed: if (store !== null) store.dropSheet()

    Connections {
        target: root.store
        ignoreUnknownSignals: true
        function onSheetSucceeded(sheet) {
            if (sheet === "address" && root.visible) {
                root.close()
            }
        }
        // A change of sign-in, server, profile or rights: whatever was under way is cut off.
        function onStartedAnew() {
            if (root.visible) {
                root.close()
            }
        }
    }

    // A tick with its sentence under it.
    component Tick: Column {
        id: tick
        property string name: ""
        property string field: ""
        property string text: ""
        width: 512
        spacing: 0
        topPadding: 4
        bottomPadding: 4
        Item {
            width: parent.width
            height: 32
            Check {
                objectName: tick.name
                anchors.verticalCenter: parent.verticalCenter
                text: tick.text
                checked: root.draft[tick.field] === true
                onAsked: function(wanted) { root.store.setDraft(tick.field, wanted) }
            }
        }
        Row {
            visible: root.said(root.problems[tick.field]) !== ""
            x: 26
            spacing: 6
            topPadding: 2
            Icon { y: 1; name: "warning"; size: 13; strokeWidth: 2.0; color: Tokens.redText }
            Txt {
                objectName: tick.name + "Error"
                width: Math.max(0, tick.width - 26 - 19)
                text: root.said(root.problems[tick.field])
                wrapMode: Text.WordWrap; elide: Text.ElideNone
                font.pixelSize: Tokens.fsSmall; color: Tokens.redText
            }
        }
    }

    Row {
        width: root.innerWidth
        spacing: 16
        Column {
            width: 168
            spacing: 0
            Txt {
                objectName: "liveSetupAddressKindLabel"
                height: 22
                text: root.words ? root.words.kindLabel : ""
                font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2
            }
            Select {
                objectName: "liveSetupAddressKind"
                width: 168
                options: root.words ? root.words.kindChoices : []
                value: root.said(root.draft.kind)
                label: root.words ? root.words.kindLabel : ""
                menuEdge: "left"
                keyboardBack: true
                onPicked: function(value) { root.store.setDraft("kind", value) }
            }
        }
        Column {
            spacing: 0
            Txt {
                objectName: "liveSetupAddressWhereLabel"
                height: 22
                text: root.words ? root.words.placeLabel : ""
                font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2
            }
            Segmented {
                objectName: "liveSetupAddressWhere"
                padH: 12
                options: root.words ? root.words.placeChoices : []
                index: {
                    var list = root.words ? root.words.placeChoices : []
                    for (var i = 0; i < list.length; ++i) {
                        if (list[i].value === root.draft.place) {
                            return i
                        }
                    }
                    return 0
                }
                label: root.words ? root.words.placeLabel : ""
                onPicked: function(i) { root.store.setDraft("place", root.words.placeChoices[i].value) }
            }
        }
    }
    Item { width: 1; height: 14 }
    Field {
        objectName: "liveSetupAddressHost"
        width: root.innerWidth
        label: root.words ? root.words.hostLabel : ""
        placeholder: root.words ? root.words.hostExample : ""
        text: root.said(root.draft.host)
        errorName: "liveSetupAddressHostError"
        wrapError: true
        error: root.said(root.problems.host)
        onEdited: function(text) { root.edited("host", text) }
        onFocusedChanged: root.left("host", focused)
    }
    Item { width: 1; height: 14 }
    Row {
        width: root.innerWidth
        spacing: 16
        Field {
            objectName: "liveSetupAddressPort"
            width: 120
            label: root.words ? root.words.portLabel : ""
            text: root.said(root.draft.port)
            errorName: "liveSetupAddressPortError"
            wrapError: true
            error: root.said(root.problems.port)
            onEdited: function(text) { root.edited("port", text) }
            onFocusedChanged: root.left("port", focused)
        }
        Field {
            objectName: "liveSetupAddressPath"
            width: root.innerWidth - 120 - 16
            label: root.words ? root.words.pathLabel : ""
            text: root.said(root.draft.path)
            errorName: "liveSetupAddressPathError"
            wrapError: true
            error: root.said(root.problems.path)
            onEdited: function(text) { root.edited("path", text) }
            onFocusedChanged: root.left("path", focused)
        }
    }
    Item { width: 1; height: 16 }
    Rectangle { width: root.innerWidth; height: 1; color: Tokens.hairline }
    Item { width: 1; height: 8 }
    Tick {
        width: root.innerWidth
        name: "liveSetupAddressFetch"; field: "fetch"
        text: root.words ? root.words.fetchTick : ""
    }
    Tick {
        width: root.innerWidth
        name: "liveSetupAddressSignIn"; field: "signIn"
        text: root.words ? root.words.signInTick : ""
    }
    Tick {
        width: root.innerWidth
        name: "liveSetupAddressDirect"; field: "direct"
        text: root.words ? root.words.directTick : ""
    }
    Item { width: 1; height: 8 }

    summary: [
        Item {
            width: root.innerWidth
            visible: root.noteWords !== ""
            height: visible ? problem.height + 16 : 0
            LiveSetupWarning.Note {
                id: problem
                objectName: "liveSetupAddressProblem"
                y: 4
                width: parent.width
                words: root.noteWords
                tone: root.note.tone ? String(root.note.tone) : "calm"
                foldRows: root.note.foldRows ? root.note.foldRows : []
                foldWords: root.store !== null ? root.store.text : null
                textName: "liveSetupAddressProblemText"
                toggleName: "liveSetupSheetNoteFold"
            }
        }
    ]
    footer: [
        Btn {
            objectName: "liveSetupAddressCancel"
            width: 100
            variant: "secondary"
            text: root.words ? root.words.cancel : ""
            enabled: !root.busy
            onClicked: root.close()
        },
        Btn {
            objectName: "liveSetupAddressAccept"
            width: 120
            variant: "primary"
            text: !root.words ? "" : root.editing ? root.words.save : root.words.addAddressButton
            enabled: root.mayAccept
            busy: root.store !== null && root.store.sheetBusy
            onClicked: root.accept()
        }
    ]
}
