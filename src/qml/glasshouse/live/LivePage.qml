import QtQuick
import QtQuick.Controls
import ".."

// Live TV in the Glasshouse look: the add-ons that bring it, the chosen add-on's lists, and one
// grid of cards of the list shown, with one notice line under the top row and "Show more" under
// the grid; or, when there is nothing to show or nobody may look, one calm panel. The store asks
// the server and holds what is known; the words come from LiveText; the page puts the parts
// together and opens what they ask to open.
//
// The grid is a Repeater over the store's keyed list, never a view that recycles its cards: a
// card is made once and kept while its programme stays, so a read changes a card where it is, the
// pointer and the keyboard stay with their card, and the scroll keeps the card that stood at the
// top of the view where it stood, also when a programme comes in above it. A choice of another
// add-on or list goes back to the top.
//
// The store is told when the page is in sight (in front in its stack, its window shown, someone
// signed in): it asks when the page first comes into sight and keeps the list fresh only while it
// stays there. Nothing is asked out of sight.
//
// What the page opens, on its own stack, each with Back:
//   a card (a click, Return or Space)          the programme's page, with its own names
//   a card's play button, once the programme   the player, with exactly its names; or the
//   has been read                              programme's page when it cannot play
// and, through the frame: an add-on's page ("Connect <name>…"), the add-on store ("Open the add-on
// store"), Settings at the VPN's row ("Set it up").
//
// The keyboard. Tab reaches the top row, the notice's button, each card and its play button,
// "Show more" and the panel's button; the arrows move between cards; Return or Space opens a card,
// or plays on its play button. Who has the keyboard follows one rule, kept in one place
// (keepKeyboard, giveKeyboard and takeBack below):
//   - Only in sight. The page gives the keyboard to anything, or takes it back, only while it is in
//     sight: in front in its stack, every item up to the window shown, the window shown. Out of
//     sight it never takes it, so no key reaches a page nobody sees.
//   - Left in sight of nobody. The frame keeps the page when another place is shown and leaves the
//     keyboard where it was. As the page goes out of sight with the keyboard on one of its controls,
//     the page holds it itself and takes every key but Tab, so no key acts on a control nobody sees
//     and the card it remembers stays. Back in sight, that control has the keyboard again.
//   - Where it goes. When the page hands the keyboard on, it goes to the card that last had it (on
//     its play button if that had it and can still be pressed), else the first card, else the
//     lists (the segmented control or the choice, whichever is shown), else the panel's button,
//     else the notice's button (the line alone, when nothing can be shown and the one add-on needs
//     its account). With none of them there, the page holds the keyboard itself and waits.
//   - Opening. The frame gives the page the keyboard as Live TV opens, and the page takes it itself
//     when it first comes on top of its stack in sight; either way it hands it on at once.
//   - Arriving. While the page holds the keyboard itself (the first read is still out, or a list is
//     being read), it hands it on as soon as cards, lists or a panel's button come.
//   - Going. A control that holds the keyboard and turns hidden or disabled hands it on as above:
//     the panel's button, the notice's button, a control of the top row. When "Show more" or its
//     "Try again" goes, it goes to "Show more" while that reads, else to the last card. A card that
//     goes hands it to the card now at its place; a card whose play button goes takes it itself.
//   - The Filter panel. Opened by a key or by the pointer, its first control has it. While it is open, Tab
//     and Shift+Tab go round inside it, Tab from under it goes into it, and no card under it opens
//     by a key. After "Clear filters" the panel's first control has it. Escape closes the panel and
//     gives the keyboard back to "Filter". Opening a programme or the player closes the panel.
//   - Back on top. When the page is on top again (Back from the programme or the player) and in
//     sight, it takes the keyboard back and gives it to the card that was opened, or whose play
//     button was pressed, else as above, whether that card was pressed by key or by pointer. That
//     card is where the person was, so the grid does not move.
FocusScope {
    id: root
    objectName: "liveView"                     // the frame lights the sidebar by it

    // ---- what the frame hands in ----
    property var stackView: null

    // ---- what the frame reads ----
    readonly property bool seeThrough: true    // drawn on the window's own wash
    readonly property string pageTitle: "Live TV"
    // The toolbar's refresh, drawn by the frame for the page on top: offered in every state but
    // the first read and signed out, so a panel with nothing to show (switched off, no Live TV yet,
    // not allowed) can be asked again at once, as after installing an add-on.
    readonly property bool refreshShown: store.state !== "loading" && store.state !== "signedOut"
    readonly property bool refreshBusy: store.refreshBusy
    readonly property string refreshLabel: "Refresh Live streams"
    function refreshNow() { store.refresh() }

    // What the page opens. A test may put stand-ins here.
    property var programmePage: Qt.resolvedUrl("ProgrammePage.qml")
    property var playerPage: Qt.resolvedUrl("LivePlayerPage.qml")

    // The frame that holds this page's stack, or null (a test).
    readonly property var frame: stackView && stackView.frame !== undefined ? stackView.frame : null

    // ---- the store and the words ----
    readonly property bool windowShown: Window.visibility !== Window.Hidden && Window.visibility !== Window.Minimized
    readonly property bool active: visible && windowShown && apiClient !== null && apiClient !== undefined
                                   && String(apiClient.authToken || "") !== ""
    readonly property alias store: store
    readonly property alias text: liveWords
    LiveText { id: liveWords }
    LiveStore {
        id: store
        text: liveWords
        active: root.active
    }

    // ---- what tests read ----
    readonly property var filterPanel: filterSlot.item
    property int cardsTakenDown: 0             // cards destroyed since the page was made

    // ---- the measures (the drawing's 32 margin, 16 in a narrow window) ----
    readonly property int margin: width < 868 ? 16 : Tokens.margin
    readonly property int contentW: Math.max(0, width - 2 * margin)
    readonly property int columns: contentW >= 1000 ? 3 : 2
    readonly property real cardW: Math.floor((contentW - Tokens.gutter * (columns - 1)) / columns)

    // ---- opening ----

    // A card: the programme's page, with the row's newest key read at the press. Nothing opens
    // under the open Filter panel. The card opened is the one the keyboard comes back to.
    function openCard(key) {
        var row = store.rowOf(key)
        if (!stackView || row === null || filterOpen) {
            return
        }
        remember(key, false)
        stackView.push(programmePage, { stackView: stackView, providerId: row.providerId, itemKey: row.itemKey,
                                        card: row, addon: store.addonOf(row.providerId), listStore: store,
                                        given: undefined })
    }
    function openPlayer(h) {
        if (!stackView) {
            return
        }
        closeFilter(false)
        var end = h.listedEnd
        stackView.push(playerPage, { stackView: stackView, providerId: h.providerId, itemKey: h.itemKey,
                                     streamOptionKey: h.streamOptionKey, title: h.title,
                                     listedEnd: typeof end === "number" && isFinite(end) ? end : null,
                                     provider: h.provider, programme: h.programme })
    }
    function openProgramme(w) {
        if (!stackView) {
            return
        }
        closeFilter(false)
        stackView.push(programmePage, { stackView: stackView, providerId: w.providerId, itemKey: w.itemKey,
                                        card: w.card, addon: w.addon, listStore: store, given: w.given })
    }
    Connections {
        target: store
        function onOpened(kind, what) {
            if (kind === "player") {
                root.openPlayer(what)
            } else if (kind === "programme") {
                root.openProgramme(what)
            }
        }
    }

    // The panel's button and the notice's button, by what the words say they do.
    function panelAct(action) {
        if (action === "retry") {
            store.refresh()
        } else if (action === "clearFilters") {
            store.clearFilters()
        } else if (action === "openStore") {
            if (frame !== null && typeof frame.openStore === "function") {
                frame.openStore()
            }
        } else if (action === "connect") {
            openAddonOf(store.addons.length > 0 ? store.addons[0] : null)
        }
    }
    function noticeAct(action, addonId) {
        if (action === "refresh") {
            store.refresh()
        } else if (action === "setUp") {
            if (frame !== null && typeof frame.openSettingsAt === "function") {
                frame.openSettingsAt("server.live-protect")
            }
        } else if (action === "connect") {
            openAddonOf(store.addonOf(addonId))
        }
    }
    // The add-on's page, for the copy of the add-on the row is: an add-on can be installed twice.
    function openAddonOf(row) {
        if (row !== null && row !== undefined && frame !== null && typeof frame.openAddon === "function") {
            frame.openAddon(row.extensionId, row.instanceId)
        }
    }

    // ---- the Filter panel, built the first time it is wanted ----
    property bool filterOpen: false
    function toggleFilter() {
        if (filterOpen) {
            closeFilter(false)
            return
        }
        filterSlot.active = true
        filterOpen = true
        // The panel takes the keyboard however it was opened: with the keyboard left on a control
        // under it, Tab would walk the controls under the shield.
        filterSlot.item.takeKeyboard()
    }
    // Closed by Escape (the keyboard goes back to "Filter"), a press outside, or the list going.
    function closeFilter(giveBack) {
        if (!filterOpen) {
            return
        }
        var inside = filterSlot.item !== null && keyboardIn(filterSlot.item)
        filterOpen = false
        if ((giveBack || inside) && topRow.filterButton.visible) {
            topRow.filterButton.forceActiveFocus()
        }
    }
    Connections {
        target: store
        function onListIdChanged() { root.closeFilter(false); root.toTop() }
        function onAddonIdChanged() { root.closeFilter(false); root.toTop() }
        function onStateChanged() { if (store.state !== "shown") root.closeFilter(false) }
    }
    Keys.onEscapePressed: function(event) {
        if (!root.visible) {
            event.accepted = true               // out of sight: taken, and nothing closes
            return
        }
        if (filterOpen) {
            closeFilter(true)
            event.accepted = true
        }
    }

    // ---- the keyboard (the rule is in the header) ----
    property string focusKey: ""               // the card whose card or play button last had the keyboard, or was opened
    property bool focusOnPlay: false           // and whether it was the play button
    property Item holder: null                 // the control of the page that last had the keyboard
    // The card opened, or whose play button was pressed, is the one the keyboard comes back to.
    function remember(key, onPlay) {
        if (focusKey !== key) {
            focusKey = key
            focusOnPlay = onPlay
        }
    }
    // Covered by the programme's page or the player, until the page takes the keyboard back. Meanwhile
    // the stack hands the keyboard back to whatever had it before; that is neither remembered nor
    // scrolled to.
    property bool covered: false
    StackView.onDeactivated: covered = true
    function keyboardIn(item) {
        var window = root.Window ? root.Window.window : null
        for (var at = window ? window.activeFocusItem : null; at !== null && at !== undefined; at = at.parent) {
            if (at === item) {
                return true
            }
        }
        return false
    }
    // In front in its stack, every item up to the window shown, and the window shown.
    function inSight() {
        var window = root.Window ? root.Window.window : null
        if (!window || !window.visible || !windowShown) {
            return false
        }
        if (root.StackView.view !== null && root.StackView.status !== StackView.Active) {
            return false
        }
        for (var at = root; at !== null && at !== undefined; at = at.parent) {
            if (!at.visible) {
                return false
            }
            if (at === window.contentItem) {
                return true
            }
        }
        return false
    }
    // The item and every item up to the page shown and pressable.
    function shownNow(item) {
        for (var at = item; at !== null && at !== undefined && at !== root; at = at.parent) {
            if (!at.visible || !at.enabled) {
                return false
            }
        }
        return item !== null && item !== undefined
    }
    // Not a control: the page itself, or a scope the keyboard fell back to. The words of a text
    // field of the Filter panel are a control, though the panel keeps them out of the window's
    // own Tab order.
    function parked(item) {
        if (item === root) {
            return true
        }
        if (item.activeFocusOnTab) {
            return false
        }
        var sheet = filterSlot.item
        return sheet === null || sheet.controlOf(item) === null
    }
    function cardOf(key) {
        for (var i = 0; i < cardRepeater.count; ++i) {
            var one = cardRepeater.itemAt(i)
            if (one !== null && one.key === key) {
                return one
            }
        }
        return null
    }
    function lastCard() {
        return cardRepeater.count > 0 ? cardRepeater.itemAt(cardRepeater.count - 1) : null
    }
    // Where the keyboard goes: the card (or play button) that had it, else the first card, else
    // the lists shown, else the panel's button, else the notice's button. With none of them, the
    // page keeps it.
    function giveKeyboard() {
        var card = focusKey !== "" ? cardOf(focusKey) : null
        if (card !== null) {
            var play = focusOnPlay ? card.playButton : null
            if (play !== null && play.visible && play.enabled) {
                play.forceActiveFocus()
            } else {
                card.forceActiveFocus()
            }
            return
        }
        if (cardRepeater.count > 0 && cardRepeater.itemAt(0) !== null) {
            cardRepeater.itemAt(0).forceActiveFocus()
            return
        }
        var lists = topRow.listsControl
        if (topRow.visible && shownNow(lists)) {
            lists.forceActiveFocus()
            return
        }
        if (shownNow(panel.buttonItem)) {
            panel.buttonItem.forceActiveFocus()
            return
        }
        if (shownNow(notice.buttonItem)) {
            notice.buttonItem.forceActiveFocus()
        }
    }
    // The one check, made a turn after anything the page shows has changed: the keyboard held by
    // the page itself, or by a control that is no longer shown, is handed on.
    function keepKeyboard() {
        if (!inSight() || !keyboardIn(root)) {
            return
        }
        var item = root.Window.window.activeFocusItem
        var sheet = filterOpen ? filterSlot.item : null
        if (sheet !== null && (parked(item) || (keyboardIn(sheet) && !shownNow(item)))) {
            sheet.takeKeyboard()
            return
        }
        if (!parked(item) && shownNow(item)) {
            return
        }
        var was = parked(item) ? holder : item
        if (was !== null && (was === showMore || was === moreRetry)) {
            if (shownNow(showMore)) {
                showMore.forceActiveFocus()
                return
            }
            var last = lastCard()
            if (last !== null) {
                last.forceActiveFocus()
                return
            }
        }
        giveKeyboard()
    }
    onActiveFocusChanged: {
        if (activeFocus) {
            Qt.callLater(root.keepKeyboard)
        } else {
            away = null                         // the keyboard left the page: nothing to give back
        }
    }
    // Out of sight with the keyboard on a control: the page holds it itself, remembering the control
    // and how it came there, and every key but Tab is taken here, before any control could act.
    property Item away: null
    property int awayReason: Qt.OtherFocusReason
    property bool returning: false
    onVisibleChanged: {
        if (!visible) {
            parkKeyboard()
        } else if (away !== null) {
            Qt.callLater(root.comeBack)
        }
    }
    function parkKeyboard() {
        var window = root.Window ? root.Window.window : null
        if (!window || !keyboardIn(root) || window.activeFocusItem === root) {
            return
        }
        if (root.StackView.view !== null && root.StackView.status !== StackView.Active) {
            return                              // covered: the page over it holds the keyboard
        }
        away = window.activeFocusItem
        // A control of the kit knows how the keyboard came (its ring may show only after Tab).
        awayReason = typeof away.focusReason === "number" ? away.focusReason : Qt.OtherFocusReason
        // Each control in the way lets go, up to the page.
        for (var step = 0; step < 32 && window.activeFocusItem !== root && keyboardIn(root); ++step) {
            window.activeFocusItem.focus = false
        }
    }
    Keys.onPressed: function(event) {
        if (!root.visible && event.key !== Qt.Key_Tab && event.key !== Qt.Key_Backtab) {
            event.accepted = true
        }
    }
    // Back in sight, still holding the keyboard: the control that had it has it again, as it came
    // there, without moving the grid; when that control has gone, the rule gives it on.
    function comeBack() {
        var item = away
        var reason = awayReason
        away = null
        var window = root.Window ? root.Window.window : null
        if (!inSight() || !window || window.activeFocusItem !== root) {
            return
        }
        if (item !== null && shownNow(item)) {
            returning = true
            item.forceActiveFocus(reason)
            returning = false
        } else {
            keepKeyboard()
        }
    }
    Connections {
        target: store
        function onStateChanged() { Qt.callLater(root.keepKeyboard) }
        function onCountChanged() { Qt.callLater(root.keepKeyboard) }
        function onListsChanged() { Qt.callLater(root.keepKeyboard) }
        function onListIdChanged() { Qt.callLater(root.keepKeyboard) }
        function onHasMoreChanged() { Qt.callLater(root.keepKeyboard) }
        function onMoreBusyChanged() { Qt.callLater(root.keepKeyboard) }
        function onMoreFailureChanged() { Qt.callLater(root.keepKeyboard) }
        function onReadingChanged() { Qt.callLater(root.keepKeyboard) }
        function onNoticeChanged() { Qt.callLater(root.keepKeyboard) }
        function onPanelChanged() { Qt.callLater(root.keepKeyboard) }
        function onPlayingChanged() { Qt.callLater(root.keepKeyboard) }
    }
    Connections {
        target: topRow
        function onListsControlChanged() { Qt.callLater(root.keepKeyboard) }
    }
    // On top (opened, or Back from the programme or the player), and in sight: the keyboard comes
    // to the page. What held it inside the page before the page was covered is not trusted: a card
    // keeps the keyboard while it is hidden, so it is given again where the rule says.
    StackView.onActivated: Qt.callLater(root.takeBack)
    function takeBack() {
        if (root.StackView.view !== null && root.StackView.status !== StackView.Active) {
            return                              // covered again before this turn came
        }
        covered = false
        if (!inSight()) {
            return
        }
        if (!root.activeFocus) {
            root.forceActiveFocus()
        }
        giveKeyboard()
    }
    // The arrows between cards: left and right one card, up and down one row, held at the ends.
    function moveFrom(key, step) {
        var at = store.cards.indexOfKey(key)
        var count = cardRepeater.count
        if (at < 0 || count === 0) {
            return
        }
        var next = Math.max(0, Math.min(count - 1, at + step))
        var card = cardRepeater.itemAt(next)
        if (card !== null) {
            card.forceActiveFocus()
        }
    }
    // A card that goes while it holds the keyboard hands it to the card now at its place, else
    // the last card, else the lists. Done a turn later, once the list has settled.
    property var handOff: null
    function cardGoing(index, item) {
        if (keyboardIn(item)) {
            handOff = { index: index }
            Qt.callLater(root.handOnKeyboard)
        }
    }
    function handOnKeyboard() {
        var was = handOff
        handOff = null
        if (was === null || !inSight()) {
            return
        }
        var count = cardRepeater.count
        if (count > 0) {
            var next = cardRepeater.itemAt(Math.min(was.index, count - 1))
            if (next !== null) {
                next.forceActiveFocus()
                return
            }
        }
        if (topRow.visible && shownNow(topRow.listsControl)) {
            topRow.listsControl.forceActiveFocus()
        }
    }

    // ---- keeping the place ----
    // The first card whose top is in sight, and how far below the top of the view it stands. A
    // read can put a programme above it; once the grid has been laid out again the view is moved
    // so that card stands where it stood.
    property string anchorKey: ""
    property real anchorOffset: 0
    property bool placing: false
    function noteAnchor() {
        if (placing) {
            return
        }
        anchorKey = ""
        for (var i = 0; i < cardRepeater.count; ++i) {
            var one = cardRepeater.itemAt(i)
            if (one === null) {
                continue
            }
            var top = one.mapToItem(flick.contentItem, 0, 0).y
            if (top >= flick.contentY - 0.5) {
                anchorKey = one.key
                anchorOffset = top - flick.contentY
                return
            }
        }
    }
    function keepPlace() {
        var card = anchorKey !== "" ? cardOf(anchorKey) : null
        if (card === null) {
            noteAnchor()
            return
        }
        var want = card.mapToItem(flick.contentItem, 0, 0).y - anchorOffset
        want = Math.max(0, Math.min(Math.max(0, flick.contentHeight - flick.height), want))
        if (Math.abs(want - flick.contentY) >= 0.5) {
            placing = true
            flick.contentY = want
            placing = false
        }
        noteAnchor()
    }
    function toTop() {
        placing = true
        flick.contentY = 0
        placing = false
        anchorKey = ""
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
        target: root !== null && root.visible && root.Window ? root.Window.window : null
        function onActiveFocusItemChanged() {
            if (root === null) {
                return
            }
            var window = root.Window ? root.Window.window : null
            var item = window ? window.activeFocusItem : null
            if (item && !root.covered) {
                if (!root.returning) {
                    root.reveal(item)
                }
                if (!root.parked(item) && root.keyboardIn(root)) {
                    root.holder = item
                }
            }
        }
    }

    // ---- the page ----

    // The one rounded shape every card's picture is cut to.
    ArtMask { id: pictureMask; width: root.cardW; height: Math.round(root.cardW * 9 / 16) }

    // The first read, or a list or filter being read with no card to show: a spinner, and
    // "Still loading…" after five seconds of either.
    readonly property bool pageLoading: store.state === "shown" && store.count === 0
                                        && (store.readKind === "choose" || store.readKind === "filter")
    readonly property bool waiting: store.state === "loading" || pageLoading
    readonly property bool stillLoading: stillTimer.done && waiting
    onWaitingChanged: if (!waiting) stillTimer.done = false
    Timer {
        id: stillTimer
        objectName: "liveStillLoading"
        property bool done: false
        interval: 5000
        running: root.waiting && root.active && !done
        onTriggered: done = true
    }
    readonly property string panelKind: {
        var s = store.state
        if (store.panel.text === "" || s === "loading" || s === "signedOut") {
            return ""
        }
        if (s !== "shown") {
            return s
        }
        if (store.panel.text === liveWords.readListFailedWords) {
            return "listFailed"
        }
        return store.anyFilterSet ? "noMatch" : "emptyList"
    }

    Flickable {
        id: flick
        objectName: "liveScroller"
        anchors.fill: parent
        contentWidth: width
        contentHeight: body.y + body.height + 40
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        onContentYChanged: root.noteAnchor()

        Column {
            id: body
            x: root.margin
            y: 24
            width: root.contentW
            spacing: 0

            LiveTopRow {
                id: topRow
                visible: store.lists.length > 0
                width: body.width
                height: visible ? 32 : 0
                store: store
                words: liveWords
                filterOpen: root.filterOpen
                onFilterAsked: root.toggleFilter()
            }
            Item { visible: topRow.visible && notice.visible; width: 1; height: visible ? 16 : 0 }
            LiveNotice {
                id: notice
                visible: store.notice.kind !== ""
                width: body.width
                height: visible ? 48 : 0
                kind: store.notice.kind
                tone: store.notice.tone
                text: store.notice.text
                note: store.notice.note
                button: store.notice.button
                buttonBusy: store.notice.action === "refresh" && store.refreshBusy
                onClicked: root.noticeAct(store.notice.action, store.notice.addonId)
            }
            Item { visible: grid.visible && (topRow.visible || notice.visible); width: 1; height: visible ? 24 : 0 }

            // One grid of cards, in the add-on's own order.
            Grid {
                id: grid
                objectName: "liveGrid"
                visible: store.count > 0
                columns: root.columns
                columnSpacing: Tokens.gutter
                rowSpacing: 24
                opacity: store.dimmed ? 0.5 : 1
                Behavior on opacity { NumberAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
                onPositioningComplete: Qt.callLater(root.keepPlace)
                Repeater {
                    id: cardRepeater
                    model: store.cards
                    // Told before the card is taken down, while it still holds the keyboard.
                    onItemRemoved: function(index, item) { root.cardGoing(index, item) }
                    delegate: LiveCard {
                        id: card
                        words: liveWords
                        cardW: root.cardW
                        mask: pictureMask
                        otherPlaying: store.playing !== "" && store.playing !== key
                        onOpened: root.openCard(key)
                        onPlayed: {
                            if (root.filterOpen) {
                                return
                            }
                            root.remember(key, false)
                            store.play(key)
                        }
                        onKeyboardTaken: function(onPlay) {
                            if (!root.covered) {
                                root.focusKey = key
                                root.focusOnPlay = onPlay
                            }
                        }
                        Keys.onLeftPressed: root.moveFrom(key, -1)
                        Keys.onRightPressed: root.moveFrom(key, 1)
                        Keys.onUpPressed: root.moveFrom(key, -root.columns)
                        Keys.onDownPressed: root.moveFrom(key, root.columns)
                        Component.onDestruction: root.cardsTakenDown += 1
                    }
                }
            }

            // "Show more", its failure said on its row with "Try again".
            Item {
                id: moreRow
                readonly property bool failed: store.moreFailure.words !== undefined
                visible: grid.visible && (store.hasMore || store.moreBusy || failed)
                width: body.width
                height: visible ? 8 + moreLine.height : 0
                Row {
                    id: moreLine
                    y: 8
                    x: Math.round((parent.width - width) / 2)
                    spacing: 12
                    Btn {
                        id: showMore
                        objectName: "liveShowMore"
                        visible: store.hasMore || store.moreBusy
                        variant: "secondary"
                        text: liveWords.showMoreWords
                        busy: store.moreBusy
                        enabled: !store.reading || store.moreBusy
                        onClicked: store.showMore()
                    }
                    // Never cut: it wraps to a second line when the row is narrow.
                    Txt {
                        objectName: "liveShowMoreFailure"
                        visible: moreRow.failed
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(Math.ceil(implicitWidth), body.width - 260)
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        text: moreRow.failed ? String(store.moreFailure.words) : ""
                        font.pixelSize: Tokens.fsControl; color: Tokens.text2
                    }
                    Btn {
                        id: moreRetry
                        objectName: "liveShowMoreRetry"
                        visible: moreRow.failed && store.moreFailure.canRetry === true
                        variant: "quiet"
                        text: liveWords.tryAgainWords
                        enabled: !store.reading
                        onClicked: store.showMore()
                    }
                }
            }

            // The calm panel, in the cards' place.
            Item { visible: root.panelKind !== "" && (topRow.visible || notice.visible); width: 1; height: visible ? 40 : 0 }
            Item {
                visible: root.panelKind !== ""
                width: body.width
                height: visible ? panel.height : 0
                LivePanel {
                    id: panel
                    x: Math.round((parent.width - width) / 2)
                    kind: root.panelKind
                    icon: store.panel.icon
                    text: store.panel.text
                    line: store.panel.line
                    button: store.panel.button
                    busy: store.panel.action === "retry" && store.reading
                    onClicked: root.panelAct(store.panel.action)
                }
            }

            // Before the first answer: the spinner where the panel would be, and words after a while.
            Item {
                visible: store.state === "loading" || root.pageLoading
                width: body.width
                height: visible ? 24 + 16 + 24 : 0
                Spinner {
                    objectName: "liveLoading"
                    visible: store.state === "loading"
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 16
                    size: 24
                    color: Tokens.text2
                    Accessible.role: Accessible.Indicator
                    Accessible.name: "Loading Live catalogs"
                }
                Spinner {
                    objectName: "livePageLoading"
                    visible: root.pageLoading
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 16
                    size: 24
                    color: Tokens.text2
                    Accessible.role: Accessible.Indicator
                    Accessible.name: "Loading Live events"
                }
                Txt {
                    objectName: "liveStillLoadingText"
                    visible: root.stillLoading
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 16 + 24 + 10
                    text: liveWords.stillLoadingWords
                    font.pixelSize: Tokens.fsControl; color: Tokens.text3
                }
            }
        }
    }

    // Over the page: the Filter panel, under its button, its right edge on the button's. While it is
    // open it follows the button: when "Filter" grows or shrinks with its count, when the row is
    // laid out again, and when the window's width changes.
    Item {
        id: sheets
        objectName: "liveSheets"
        anchors.fill: parent
        z: 10
        // A press outside the open panel closes it and presses nothing else.
        PressShield {
            anchors.fill: parent
            visible: root.filterOpen
            onPressed: root.closeFilter(false)
        }
        readonly property point filterAt: {
            var deps = [flick.contentY, flick.width, body.x, body.width, topRow.y, topRow.width, root.filterOpen,
                        topRow.filterRight, topRow.filterBottom]
            var p = topRow.mapToItem(sheets, topRow.filterRight, topRow.filterBottom)
            return Qt.point(p.x, p.y)
        }
        Loader {
            id: filterSlot
            active: false
            x: sheets.filterAt.x - (item ? item.width : 300)
            y: sheets.filterAt.y + 8
            sourceComponent: LiveFilterPanel {
                objectName: "liveFilterPanel"
                visible: root.filterOpen
                store: root.store
                words: root.text
                maxHeight: root.height - filterSlot.y - 16
                onCloseAsked: root.closeFilter(true)
            }
        }
    }
}
