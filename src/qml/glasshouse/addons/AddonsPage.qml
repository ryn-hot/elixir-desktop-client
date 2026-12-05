import QtQuick
import QtQuick.Controls
import ".."
import "../settings" as Settings

// The Add-ons page of the Glasshouse look: one card for each add-on on the server, ordered by
// name, with a summary over them, the banner about the add-on engine while it is unwell, and at
// the foot the way to the tools for fixing problems. The store holds what is known and asks the
// server; the words come from AddonsText; the page puts the parts together and opens what they
// ask to open.
//
// The store is told when the page is in sight (in front in its stack, its place shown, someone
// signed in): it asks for the status when the page first comes into sight, then every 5 seconds
// while it stays in sight, and once each time it comes back. Nothing is asked out of sight.
//
// The cards are drawn from the store's keyed list: an answer changes a card's dot, word, sentence
// and button in place, and no card is built anew. A press on a card belongs to that card: its
// button is busy, then done or back, and what went wrong is said in red on that card alone.
//
// What the page opens, each on its own stack with Back:
//   a card, or its "Fix" and the like     the add-on's own page (addonPage, with extensionId)
//   "Get more add-ons", "Get add-ons"      the add-on store (morePage)
//   "For fixing problems"                  the page for fixing problems, kept from the classic look (fixingPage)
//   "Open live TV"                         Live TV, through the frame's own function
//
// While the frame's one install is under way, the summary says so under its headline with "See
// steps", which opens the install's sheet through the frame. The page reads nothing for it: the
// install's own store, held by the frame, knows how it goes.
Item {
    id: root
    objectName: "extensionsView"               // the frame lights the sidebar by it

    // ---- what the frame hands in ----
    property StackView stackView: null
    property var openLiveRequested: null

    // ---- what the frame reads ----
    readonly property bool seeThrough: true    // drawn on the window's own wash
    readonly property string pageTitle: words.pageTitle

    // What the page opens. A test may put stand-ins here.
    property var addonPage: Qt.resolvedUrl("AddonPage.qml")
    property var morePage: Qt.resolvedUrl("StorePage.qml")
    property var fixingPage: Qt.resolvedUrl("../../views/AdvancedExtensionsView.qml")

    // ---- the frame, and its one install ----
    // The frame that holds this page's stack, or null (a test); its install, or null.
    readonly property var frame: stackView && stackView.frame !== undefined ? stackView.frame : null
    readonly property var installs: frame !== null && frame.installs !== undefined ? frame.installs : null

    // ---- the store and the words ----
    readonly property bool active: visible && apiClient !== null && apiClient !== undefined
                                   && String(apiClient.authToken || "") !== ""
    readonly property alias store: store
    readonly property alias text: words
    AddonsText { id: words }
    AddonsStore {
        id: store
        text: words
        active: root.active
    }

    // ---- what is drawn when ----
    readonly property string shownState: store.state
    readonly property bool showCards: shownState === "shown" || shownState === "stale"
    // The calm panel for a person the server refuses (or, before its first answer, one whose role
    // says it will), the orange one while the server cannot tell who runs it.
    readonly property string panelKind: shownState === "notOwner" || (shownState === "loading" && store.guess === "notOwner")
                                        ? "notOwner" : shownState === "ownerNotTold" ? "ownerNotTold" : ""
    readonly property bool showLoad: panelKind === "" && (shownState === "loading" || shownState === "failed")
    readonly property bool showFoot: panelKind === "" && (showCards || shownState === "failed")

    // ---- what the parts ask for ----

    // The card's one button, by what the store says it does.
    function act(id) {
        var row = store.rowOf(id)
        if (row === null) {
            return
        }
        if (row.action === "openPage") {
            openAddon(id)
        } else if (row.action === "openLive") {
            if (typeof openLiveRequested === "function") {
                openLiveRequested()
            } else {
                openAddon(id)
            }
        } else {
            store.press(id)
        }
    }
    // An item of a card's More.
    function pick(id, choice) {
        if (choice === "turnOff") {
            store.turnOff(id)
        } else if (choice === "turnOn") {
            store.turnOn(id)
        } else if (choice === "remove") {
            askRemove(id)
        }
    }
    function openAddon(id) {
        var row = store.rowOf(id)
        if (!stackView || row === null || row.canOpen !== true) {
            return
        }
        stackView.push(addonPage, { stackView: stackView, extensionId: String(id) })
    }
    // The add-on store, over this page on its own stack, showing every kind of add-on.
    function openMore() {
        if (stackView) {
            stackView.push(morePage, { stackView: stackView, filter: { kind: "", capability: "", label: "" } })
        }
    }
    function openFixing() {
        if (stackView) {
            stackView.push(fixingPage, { stackView: stackView, focusExtensionId: "" })
        }
    }

    // ---- the questions and the engine's sheet, each built the first time it is wanted ----
    readonly property var questionSheet: questionSlot.item
    readonly property var engineSheet: engineSlot.item
    function ask(question) {
        questionSlot.active = true
        questionSlot.item.ask(question)
    }
    // After yes, the card's More has nothing left to offer and turns off: when the keyboard was in
    // that card, the card takes it, so a person on the keyboard is not left nowhere. With the
    // pointer nothing takes the keyboard.
    function askRemove(id) {
        var row = store.rowOf(id)
        if (row === null || row.canRemove !== true) {
            return
        }
        var back = cardOf(id)
        if (back !== null && !keyboardIn(back)) {
            back = null
        }
        var q = words.removeQuestion(row.name, id)
        ask({ icon: "trash", title: q.title, message: q.message, confirmText: q.confirmText, cancelText: q.cancelText,
              destructive: true, accepted: function() {
                  store.remove(id)
                  if (back !== null && back.visible) {
                      back.forceActiveFocus()
                  }
              } })
    }
    // The card drawn for an add-on, or null.
    function cardOf(id) {
        for (var i = 0; i < cardRepeater.count; ++i) {
            var one = cardRepeater.itemAt(i)
            if (one !== null && one.addonId === String(id)) {
                return one
            }
        }
        return null
    }
    // Whether the keyboard is on `item` or on something inside it.
    function keyboardIn(item) {
        var window = root.Window.window
        for (var at = window ? window.activeFocusItem : null; at !== null && at !== undefined; at = at.parent) {
            if (at === item) {
                return true
            }
        }
        return false
    }
    // A card that held the keyboard goes (its add-on was removed): the keyboard goes to the next
    // card, else the one before, else "Get more add-ons". It is done a turn later, once the list
    // has settled, and only when the keyboard was left nowhere or is still in the card that goes.
    property var handOff: null
    function cardGoing(index, item) {
        if (keyboardIn(item)) {
            handOff = { index: index, item: item }
            Qt.callLater(root.handOnKeyboard)
        }
    }
    function handOnKeyboard() {
        var was = handOff
        handOff = null
        if (was === null || (!(was.item && keyboardIn(was.item)) && !keyboardNowhere())) {
            return
        }
        var count = cardRepeater.count
        var next = count > 0 ? cardRepeater.itemAt(Math.min(was.index, count - 1)) : summary.getMoreButton
        if (next !== null && next !== undefined && next.visible) {
            next.forceActiveFocus()
        }
    }
    // No item has the keyboard, or only the window or a scope that holds the page.
    function keyboardNowhere() {
        var window = root.Window.window
        var at = window ? window.activeFocusItem : null
        if (at === null || at === undefined || (window && at === window.contentItem)) {
            return true
        }
        for (var up = root; up !== null && up !== undefined; up = up.parent) {
            if (up === at) {
                return true
            }
        }
        return false
    }

    function askReset() {
        var q = words.resetQuestion
        ask({ icon: "refresh", title: q.title, message: q.message, confirmText: q.confirmText, cancelText: q.cancelText,
              destructive: false, accepted: function() { store.resetEngine() } })
    }
    function openEngine() {
        engineSlot.active = true
        store.engineSheetOpened()
        engineSlot.item.open()
    }

    // ---- the page ----

    Flickable {
        id: flick
        objectName: "addonsScroller"
        anchors.fill: parent
        contentWidth: width
        contentHeight: panelSlot.active ? Math.max(height, panelSlot.y + panelSlot.height + 48) : body.y + body.height + 48
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
            id: body
            x: Tokens.margin
            y: 26
            width: Math.max(0, Math.min(Tokens.contentW, flick.width - 2 * Tokens.margin))
            spacing: 0
            visible: root.panelKind === "" && root.shownState !== "" && root.shownState !== "signedOut"

            // Before the first answer, and when it did not work, with "Try again".
            Settings.LoadNotice {
                objectName: "addonsLoad"
                width: parent.width
                loading: root.showLoad && (root.shownState === "loading" || store.checking)
                failed: root.showLoad && root.shownState === "failed"
                loadingWords: words.listLoadingWords
                failedWords: words.listFailedWords
                detail: store.failure
                onAgain: store.checkAgain()
            }

            AddonsSummary {
                id: summary
                visible: root.showCards
                width: parent.width
                height: visible ? implicitHeight : 0
                text: words
                headline: store.headline
                detail: store.detail
                staleWords: store.staleWords
                showGet: !store.onlyBuiltIns
                checking: store.checking
                installs: root.installs
                frame: root.frame
                onGetMore: root.openMore()
                onCheckAgain: store.checkAgain()
            }
            Item { visible: root.showCards; width: 1; height: visible ? 20 : 0 }

            // Only while the add-on engine is unwell.
            Loader {
                id: bannerSlot
                active: root.showCards && store.engineWords.shown === true
                visible: active
                width: parent.width
                height: active ? 52 : 0
                sourceComponent: AddonsBanner {
                    tone: store.engineWords.tone
                    text: store.engineWords.text
                    note: store.engineWords.note
                    button: store.engineWords.button
                    onClicked: root.openEngine()
                }
            }
            Item { visible: bannerSlot.active; width: 1; height: visible ? 20 : 0 }

            Grid {
                id: grid
                objectName: "addonsGrid"
                visible: root.showCards
                // Two across while two cards of 480 fit, else one under the other.
                columns: body.width >= 976 ? 2 : 1
                columnSpacing: Tokens.gutter
                rowSpacing: Tokens.gutter
                readonly property int cardWidth: columns === 2 ? Math.floor((body.width - Tokens.gutter) / 2) : body.width
                Repeater {
                    id: cardRepeater
                    model: store.cards
                    // Told before the card is taken down, while it still holds the keyboard.
                    onItemRemoved: function(index, item) { root.cardGoing(index, item) }
                    delegate: AddonCard {
                        required property var model
                        width: grid.cardWidth
                        text: words
                        addonId: String(model.id)
                        name: String(model.name)
                        line: String(model.line)
                        icon: String(model.icon)
                        tone: String(model.tone)
                        statusWords: String(model.statusWords)
                        statusTone: String(model.statusTone)
                        sentence: String(model.sentence)
                        error: String(model.error)
                        action: String(model.action)
                        actionWords: String(model.actionWords)
                        actionStyle: String(model.actionStyle)
                        actionEnabled: model.actionEnabled === true
                        actionBusy: model.actionBusy === true
                        actionDone: model.actionDone === true
                        removing: model.removing === true
                        canTurnOff: model.canTurnOff === true
                        canTurnOn: model.canTurnOn === true
                        canRemove: model.canRemove === true
                        canOpen: model.canOpen === true
                        onOpened: root.openAddon(addonId)
                        onActed: root.act(addonId)
                        onPicked: function(choice) { root.pick(addonId, choice) }
                    }
                }
            }

            // Nothing from the add-on store yet: only what comes with Elixir.
            Item { visible: nothingSlot.active; width: 1; height: visible ? 40 : 0 }
            Loader {
                id: nothingSlot
                active: root.showCards && store.onlyBuiltIns
                visible: active
                x: Math.round((body.width - width) / 2)
                sourceComponent: AddonsPanel {
                    objectName: "addonsNothingFromStore"
                    buttonName: "addonsGetAddOns"
                    text: words
                    kind: "onlyBuiltIns"
                    onClicked: root.openMore()
                }
            }

            Item { visible: root.showFoot; width: 1; height: visible ? 32 : 0 }
            AddonsFootRow {
                visible: root.showFoot
                text: words
                onClicked: root.openFixing()
            }
        }

        // In place of everything else: the calm panel, or the orange one, in the page's middle.
        Loader {
            id: panelSlot
            active: root.panelKind !== ""
            visible: active
            x: body.x + Math.round((body.width - width) / 2)
            y: Math.max(26, Math.round((flick.height - height) / 2) - 24)
            sourceComponent: AddonsPanel {
                text: words
                kind: root.panelKind
                busy: store.checking
                failWords: store.checkWords
                onClicked: store.checkAgain()
            }
        }
    }

    // The keyboard moved to a part of the page out of sight (Tab to a card further down): it is
    // scrolled into sight.
    function reveal(item) {
        var inner = flick.contentItem
        var up = item
        while (up !== null && up !== undefined && up !== inner) {
            up = up.parent
        }
        if (up !== inner) {
            return
        }
        var top = item.mapToItem(inner, 0, 0).y
        var y = flick.contentY
        if (top + item.height > y + flick.height) {
            y = top + item.height - flick.height + 16
        }
        if (top < y) {
            y = top - 16
        }
        flick.contentY = Math.max(0, Math.min(Math.max(0, flick.contentHeight - flick.height), y))
    }
    Connections {
        target: root.visible ? root.Window.window : null
        function onActiveFocusItemChanged() {
            var window = root.Window.window
            if (window && window.activeFocusItem) {
                root.reveal(window.activeFocusItem)
            }
        }
    }

    // The questions and the engine's sheet are centred on this, above the page.
    Item {
        id: sheets
        objectName: "addonsSheets"
        anchors.fill: parent
        z: 10
        Loader {
            id: questionSlot
            active: false
            sourceComponent: ConfirmSheet {
                objectName: "addonsQuestion"
                parent: sheets
            }
        }
        Loader {
            id: engineSlot
            active: false
            sourceComponent: EngineSheet {
                objectName: "addonsEngineSheet"
                parent: sheets
                text: words
                lines: store.engineSheet
                resetting: store.resetTicket !== 0
                following: store.follow.state === "following"
                onResetAsked: root.askReset()
            }
        }
    }
}
