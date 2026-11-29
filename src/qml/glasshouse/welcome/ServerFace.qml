import QtQuick
import ".."

// The Welcome card's "Choose a server" face: the servers found at home, those on the online
// account, "Look again", "Or type its address", the big "Continue" and the unfolding "More
// options". It goes in the card's scrolling middle, 340 wide.
//
// It shows what the store says and never changes itself: a press or a key goes to the store, and
// the store alone writes anything. The address field holds what the person typed; it takes its
// first words from the store once and then tells the store at every key.
//
// The rows are kept in a list of their own and changed in place, so that a row keeps its item
// (its keyboard focus, its hover) while it or another row changes: the store hands out a new
// array at every change.
//
//   store   a WelcomeStore
//   text    a WelcomeText
Item {
    id: root
    property var store: null
    property var text: null
    // A part of the face the person has just asked for (the options unfolded, the online account's
    // list after signing in to it): the card scrolls it into sight when its middle is cut. Not sent
    // while the face is being made, so coming back to the face does not scroll it.
    signal showWanted(Item part)
    property bool opened: false

    readonly property bool ready: store !== null && text !== null
    // "Look again" is not offered while the first look runs; after that it stays.
    property bool lookedOnce: false
    readonly property bool lookAgainShown: ready && (lookedOnce || !store.lookingHome || store.homeFound > 0)
    readonly property var statusWords: !text ? ({}) : ({
        answers: text.stateWords("answers"), checking: text.stateWords("checking"),
        notAnswering: text.stateWords("notAnswering"), noAddress: text.stateWords("noAddress")
    })

    implicitWidth: 340
    implicitHeight: body.implicitHeight

    // The keyboard goes to the address (the drawing of a first start has it there).
    function focusFirst() { address.takeFocus() }

    // Escape goes Back from a face that has Back; on a first start there is nowhere to go.
    Keys.onEscapePressed: function(event) {
        if (root.ready && root.store.canGoBack && root.store.linksLive) {
            root.store.back()
            event.accepted = true
        } else {
            event.accepted = false
        }
    }

    // ---- the rows, changed in place ----
    ListModel { id: homeModel }
    ListModel { id: accountModel }
    function sync(list, rows) {
        var wanted = rows || []
        for (var i = 0; i < wanted.length; ++i) {
            var one = wanted[i]
            var values = { key: String(one.key), name: String(one.name || ""), detail: String(one.detail || ""),
                           rowState: String(one.state || ""), inUse: one.inUse === true, address: String(one.address || "") }
            var at = -1
            for (var j = i; j < list.count && at < 0; ++j) {
                if (list.get(j).key === values.key) {
                    at = j
                }
            }
            if (at < 0) {
                list.insert(i, values)
                continue
            }
            if (at !== i) {
                list.move(at, i, 1)
            }
            var old = list.get(i)
            for (var role in values) {
                if (old[role] !== values[role]) {
                    list.setProperty(i, role, values[role])
                }
            }
        }
        while (list.count > wanted.length) {
            list.remove(list.count - 1)
        }
    }
    // Up and Down move between the rows of both lists that can be chosen; they choose nothing.
    function moveFrom(item, step) {
        var all = []
        for (var i = 0; i < homeRows.count; ++i) all.push(homeRows.itemAt(i))
        if (accountSection.visible) {
            for (var k = 0; k < accountRows.count; ++k) all.push(accountRows.itemAt(k))
        }
        var at = all.indexOf(item)
        if (at < 0) {
            return
        }
        for (var n = at + step; n >= 0 && n < all.length; n += step) {
            if (all[n] && all[n].canChoose) {
                all[n].forceActiveFocus(Qt.TabFocusReason)
                return
            }
        }
    }

    Connections {
        target: root.store
        function onHomeRowsChanged() { root.sync(homeModel, root.store.homeRows) }
        function onAccountRowsChanged() { root.sync(accountModel, root.store.accountRows) }
        function onLookingHomeChanged() { if (!root.store.lookingHome) root.lookedOnce = true }
        function onHomeFoundChanged() { if (root.store.homeFound > 0) root.lookedOnce = true }
        function onAccountShownChanged() { if (root.opened && root.store.accountShown) root.showWanted(accountSection) }
        function onFocusWanted(field, select) {
            if (field === "address") {
                address.takeFocus()
                if (select) address.selectAll()
            }
        }
    }
    // the keyboard to the address when the face opens, as the other faces do
    Timer { interval: 0; running: true; onTriggered: { root.focusFirst(); root.opened = true } }
    Component.onCompleted: {
        if (!ready) {
            return
        }
        sync(homeModel, store.homeRows)
        sync(accountModel, store.accountRows)
        lookedOnce = !store.lookingHome || store.homeFound > 0
        address.text = store.addressTyped
    }

    Column {
        id: body
        width: parent.width
        spacing: 0

        // "Servers at home" and "Look again"
        Item {
            width: parent.width; height: 32
            Txt {
                objectName: "serverHomeGroupTitle"
                anchors.verticalCenter: parent.verticalCenter
                text: root.text ? root.text.homeGroup : ""
                font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2
            }
            Btn {
                objectName: "serverLookAgain"
                visible: root.lookAgainShown
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                variant: "quiet"; size: "small"; icon: "refresh"
                text: root.text ? root.text.lookAgain : ""
                enabled: root.ready && root.store.linksLive
                onClicked: root.store.lookAgain()
            }
        }
        Item { width: 1; height: 4 }
        Group {
            objectName: "serverHomeGroup"
            width: parent.width
            Repeater {
                id: homeRows
                objectName: "serverHomeRows"
                model: homeModel
                delegate: ServerRow {
                    id: line
                    readonly property string key: model.key
                    objectName: "serverRow:home:" + index
                    width: parent ? parent.width : 0
                    name: model.name
                    detail: model.detail
                    status: model.rowState
                    inUse: model.inUse
                    statusWords: root.statusWords
                    inUseWords: root.text ? root.text.inUse : ""
                    chosen: root.ready && key === root.store.chosenKey
                    canChoose: root.ready && root.store.busy === "" && (status === "answers" || status === "checking")
                    divider: index < homeModel.count - 1 || homeWords.visible
                    onActivated: root.store.chooseServer(key)
                    Keys.onUpPressed: root.moveFrom(line, -1)
                    Keys.onDownPressed: root.moveFrom(line, 1)
                }
            }
            Item {
                id: homeWords
                visible: root.ready && root.store.homeWords !== ""
                width: parent.width
                height: Math.max(52, homeLine.height + 24)
                Row {
                    id: homeLine
                    anchors.centerIn: parent
                    spacing: 8
                    Spinner {
                        objectName: "serverHomeSpinner"
                        visible: root.ready && root.store.lookingHome && root.store.homeWords === root.text.homeLooking
                        size: 13; color: Tokens.text2
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Txt {
                        objectName: "serverHomeWords"
                        width: Math.min(Math.ceil(implicitWidth), homeWords.width - 48)
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.ready ? root.store.homeWords : ""
                        color: Tokens.text2; font.pixelSize: Tokens.fsControl
                        wrapMode: Text.WordWrap; elide: Text.ElideNone
                        horizontalAlignment: Text.AlignHCenter
                    }
                }
            }
        }

        // The online account's list, while signed in to it
        Column {
            id: accountSection
            visible: root.ready && root.store.accountShown
            width: parent.width
            spacing: 0
            Item { width: 1; height: 14 }
            Item {
                width: parent.width; height: 26
                Txt {
                    objectName: "serverAccountGroupTitle"
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.text ? root.text.accountGroup : ""
                    font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2
                }
            }
            Group {
                objectName: "serverAccountGroup"
                width: parent.width
                Repeater {
                    id: accountRows
                    objectName: "serverAccountRows"
                    model: accountModel
                    delegate: ServerRow {
                    id: line
                    readonly property string key: model.key
                    objectName: "serverRow:account:" + index
                    width: parent ? parent.width : 0
                    name: model.name
                    detail: model.detail
                    status: model.rowState
                    inUse: model.inUse
                    statusWords: root.statusWords
                    inUseWords: root.text ? root.text.inUse : ""
                    chosen: root.ready && key === root.store.chosenKey
                    canChoose: root.ready && root.store.busy === "" && (status === "answers" || status === "checking")
                    divider: index < accountModel.count - 1 || accountWords.visible
                    onActivated: root.store.chooseServer(key)
                    Keys.onUpPressed: root.moveFrom(line, -1)
                    Keys.onDownPressed: root.moveFrom(line, 1)
                }
                }
                Item {
                    id: accountWords
                    visible: root.ready && root.store.accountWords !== ""
                    width: parent.width
                    height: Math.max(52, accountLine.height + 24)
                    Txt {
                        id: accountLine
                        objectName: "serverAccountWords"
                        anchors.centerIn: parent
                        width: Math.min(Math.ceil(implicitWidth), accountWords.width - 32)
                        text: root.ready ? root.store.accountWords : ""
                        color: Tokens.text2; font.pixelSize: Tokens.fsControl
                        wrapMode: Text.WordWrap; elide: Text.ElideNone
                        horizontalAlignment: Text.AlignHCenter
                    }
                }
            }
        }

        // "Or type its address": taken only at Continue
        Item { width: 1; height: 20 }
        Field {
            id: address
            objectName: "serverAddress"
            width: parent.width
            fieldH: 40
            label: root.text ? root.text.typeAddress : ""
            spokenName: root.text ? root.text.addressLabel : ""
            softSelection: true
            placeholder: root.text ? root.text.addressPlaceholder : ""
            error: root.ready ? root.store.addressError : ""
            wrapError: true
            errorName: "serverAddressError"
            readOnly: root.ready && root.store.busy !== ""
            onEdited: function(typed) { root.store.typeAddress(typed) }
            onAccepted: if (root.store.canContinue) root.store.continueWithServer()
        }

        // the one big thing
        Item { width: 1; height: 24 }
        Btn {
            objectName: "serverContinue"
            width: parent.width
            variant: "primary"; size: "large"; glow: true
            text: root.ready ? root.store.buttonWords : ""
            busy: root.ready && root.store.busy === "check"
            enabled: root.ready && (root.store.canContinue || root.store.busy === "check")
            onClicked: root.store.continueWithServer()
        }

        // "More options", and the options themselves, built only when open
        Item { width: 1; height: 10 }
        // The button and what it unfolds, as one part: unfolded, it is shown from the button down.
        Column {
            id: moreSection
            width: parent.width
            spacing: 0
            Btn {
                objectName: "serverMore"
                anchors.horizontalCenter: parent.horizontalCenter
                variant: "quiet"
                readonly property bool open: root.ready && root.store.moreOpen
                text: !root.text ? "" : open ? root.text.fewerOptions : root.text.moreOptions
                icon: open ? "chevron-up" : "chevron-down"
                onClicked: root.store.toggleMore()
            }
            Loader {
                id: options
                objectName: "serverMoreOptions"
                width: parent.width
                // closed, it takes no room (a Loader keeps the last item's size otherwise)
                height: item !== null ? item.implicitHeight : 0
                active: root.ready && root.store.moreOpen
                sourceComponent: Component { MoreOptions { store: root.store; text: root.text } }
                onLoaded: if (root.opened) root.showWanted(moreSection)
            }
        }
    }
}
