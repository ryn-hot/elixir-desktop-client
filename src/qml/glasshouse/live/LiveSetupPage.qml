import QtQuick
import QtQuick.Controls
import ".."

// Live TV set-up: where Live TV comes from, who can watch it, who is watching now, the rule for
// using the VPN, and, folded as rarely needed, the allowed addresses and the security keys. It is
// a page of the Settings place, pushed over the Settings page, and the toolbar shows "Settings"
// over it (it has no title of its own and no search).
//
// The page draws what its store says and works nothing out itself, save four things: which
// question is asked before a change that takes something away, which group is brought into sight,
// whether a folded group is open, and the keyboard. Each group is drawn only for a person the
// server lets use it; a group that is left out takes no room. In a wide window "Protect Live TV"
// stands in a column of its own at the right; in a narrow one every group is in one column, in
// the same order. The groups are siblings in their order, so the keyboard's Tab walks them in it.
//
// The keyboard is the Settings page's: Qt's own Tab chain and each control's own keys, with no
// rule of arrows and no keys of the page's own. The page takes the keyboard itself, ringing no
// control, when it is opened at a group. When a control goes from under the keyboard (a row that
// leaves, a button that hides) and nobody holds it, the page takes it. The frame takes the
// keyboard out of a place out of sight and gives it back itself; when the page comes back into
// sight it asks the frame first, and takes the keyboard only when nobody has it.
//
// When the store starts anew (a change of sign-in, server, profile or rights) every sheet, question
// and menu closes at once, and the folds close. When the page goes out of sight by any road, its
// sheets, question and menus close at once too, and a change that is out goes on to its end.
// A keyboard left on an item nobody sees, inside the page or outside it, is taken by the page
// when it is in sight and on top, after the frame's own giving back.
//
// What the frame and the Settings page hand in: stackView, group (one of sources, who, watching,
// protect, addresses, keys, or "" for the top), keeper (the Settings page's keeper of set-up's
// notes). What they call: showGroup(key). What the toolbar reads: refreshShown, refreshBusy,
// refreshLabel, refreshNow().
Item {
    id: root
    objectName: "liveSetupPage"

    // ---- what the frame hands in ----
    property var stackView: null
    property string group: ""
    property var keeper: null

    // ---- what the frame reads ----
    readonly property bool seeThrough: true    // drawn on the window's own wash
    // The toolbar's Refresh, offered while the groups or the switched-off panel are shown.
    readonly property bool refreshShown: store.state === "shown" || store.state === "off"
    readonly property bool refreshBusy: store.refreshBusy
    readonly property string refreshLabel: words.refreshName
    function refreshNow() { store.refresh() }

    // The frame that holds this page's stack, or null (a test).
    readonly property var frame: stackView && stackView.frame !== undefined ? stackView.frame : null

    // ---- the store and the words ----
    readonly property bool windowShown: Window.visibility !== Window.Hidden && Window.visibility !== Window.Minimized
    readonly property bool active: visible && windowShown && apiClient !== null && apiClient !== undefined
                                   && String(apiClient.authToken || "") !== ""
    LiveSetupStore {
        id: store
        keeper: root.keeper
        active: root.active
    }
    readonly property alias store: store
    readonly property var words: store.words
    readonly property var text: store.text
    readonly property alias question: question
    readonly property alias whoSheet: whoSheet
    readonly property alias addressSheet: addressSheet
    readonly property alias keySheet: keySheet
    readonly property alias scroller: scroller
    readonly property alias keepTimer: keepTimer

    // ---- the measures: two columns of 744 and 376 in a wide window, one column in a narrow one ----
    readonly property int margin: width < 868 ? 16 : Tokens.margin
    readonly property int contentW: Math.max(0, width - 2 * margin)
    readonly property bool twoColumns: contentW >= 1000
    readonly property int rightW: 376
    readonly property int leftW: twoColumns ? contentW - 24 - rightW : Math.min(contentW, 860)

    readonly property var groupKeys: ["sources", "who", "watching", "protect", "addresses", "keys"]

    // ---- the folded groups ----
    // What was chosen for a folded group: true open, false folded, no key while nothing was
    // chosen. With nothing chosen, the security keys are open for a person who may use them
    // alone (the store says so once it has read the person's rights).
    property var foldOpen: ({})
    function isOpen(key) {
        return foldOpen[key] !== undefined ? foldOpen[key] === true : (key === "keys" && store.keysAlone)
    }
    function setFold(key, open) {
        var next = {}
        for (var k in foldOpen) {
            next[k] = foldOpen[k]
        }
        next[key] = open
        foldOpen = next
    }
    function toggleFold(key) {
        var open = !isOpen(key)
        // The person's own act: the wish to keep the place the page opened at ends, as at a press.
        holding = false
        setFold(key, open)
        if (open) {
            foldShown = key
            store.openGroup(key)
            Qt.callLater(root.showFold)
        } else if (foldShown === key) {
            foldShown = ""
        }
    }
    // A fold opened by a press: once its rows have arrived (or it says why not), its head and
    // first rows are brought into sight, the page moved only as far as it must, and not at all
    // when they are in sight already. The rows are drawn a moment after the group's state says
    // they came, so the group is looked at again as it grows for a quarter of a second; then it
    // is left alone. A scroll by the person drops it.
    property string foldShown: ""
    function showFold() {
        var key = foldShown
        if (key === "") {
            return
        }
        if (!drawn(key) || !isOpen(key)) {
            foldShown = ""
            return
        }
        var state = store.groupState(key)
        if (state === "loading" || state === "folded") {
            return
        }
        keepInSight(groupItem(key))
        if (!foldTimer.running) {
            foldTimer.start()
        }
    }
    Timer {
        id: foldTimer
        interval: 250
        onTriggered: root.foldShown = ""
    }

    // A row's own fold ("Details for fixing problems" of a playback, a fault, an add-on's note),
    // opened by the person: once its rows are drawn it is brought into sight as an opened group
    // is, the page moved only as far as it must and not at all when it is in sight already. It is
    // looked at again as it grows for a quarter of a second, then left alone. Never while the
    // person is scrolling; a scroll by the person drops it. The rows hand it in themselves.
    property var rowFoldShown: null
    function keepRowFoldInSight(fold) {
        if (fold === null || fold === undefined || scroller.moving || scroller.dragging) {
            return
        }
        // The person's own act: the wish to keep a group asked for in sight ends, as at a press.
        holding = false
        rowFoldShown = fold
        rowFoldTimer.restart()
        Qt.callLater(root.showRowFold)
    }
    function showRowFold() {
        var fold = rowFoldShown
        if (fold === null || fold === undefined) {
            return
        }
        if (fold.open !== true || !shownNow(fold) || scroller.moving || scroller.dragging) {
            rowFoldShown = null
            return
        }
        var at = fold.mapToItem(scroller.contentItem, 0, 0)
        keepAreaInSight(at.y, fold.height)
    }
    Timer {
        id: rowFoldTimer
        interval: 250
        onTriggered: root.rowFoldShown = null
    }
    Connections {
        target: root.rowFoldShown
        ignoreUnknownSignals: true
        function onHeightChanged() { Qt.callLater(root.showRowFold) }
    }

    // ---- what is drawn ----
    // A group is drawn while the page shows its groups and the store does not leave it out. Its
    // rows stay made while the page shows a panel or its busy mark, until the store's own state
    // of the group takes them away: a menu of a row can still be closed when the page starts anew.
    function drawn(key) {
        return store.state === "shown" && store.groupState(key) !== "hidden"
    }
    function groupItem(key) {
        switch (key) {
        case "sources": return sourcesGroup
        case "who": return whoGroup
        case "watching": return watchingGroup
        case "protect": return protectGroup
        case "addresses": return addressesGroup
        case "keys": return keysGroup
        }
        return null
    }
    // "Rarely needed" over the folded groups, only when something stands above it.
    readonly property bool rarelyShown: (drawn("addresses") || drawn("keys"))
                                        && (drawn("sources") || drawn("who") || drawn("watching") || drawn("protect"))
    readonly property bool footShown: store.state === "shown" && store.footLines.length > 0
    // Where each part stands: the left column from the top, group 4 at the top of the right one
    // in a wide window; 20 between groups, 18 before "Rarely needed", 6 after it, 10 between the
    // two folded groups, 18 before the foot.
    readonly property var places: {
        var p = { sources: 88, who: 88, watching: 88, protect: 88, rarely: 88, addresses: 88, keys: 88, foot: 88, bottom: 88 }
        var y = 88
        var any = false
        function put(key, height, gap) {
            p[key] = any ? y + gap : y
            y = p[key] + height
            any = true
        }
        if (drawn("sources")) {
            put("sources", sourcesGroup.height, 20)
        }
        if (drawn("who")) {
            put("who", whoGroup.height, 20)
        }
        if (drawn("watching")) {
            put("watching", watchingGroup.height, 20)
        }
        if (drawn("protect") && !twoColumns) {
            put("protect", protectGroup.height, 20)
        }
        var afterRarely = false
        if (rarelyShown) {
            put("rarely", 20 + 6, 18)
            afterRarely = true
        }
        if (drawn("addresses")) {
            put("addresses", addressesGroup.height, afterRarely ? 0 : 20)
            afterRarely = false
        }
        if (drawn("keys")) {
            put("keys", keysGroup.height, afterRarely ? 0 : drawn("addresses") ? 10 : 20)
        }
        if (footShown) {
            put("foot", foot.height, 18)
        }
        var right = drawn("protect") && twoColumns ? 88 + protectGroup.height : 0
        p.bottom = Math.max(y, right)
        return p
    }

    // ---- opened at a group ----
    // The group asked for, kept in sight while the groups above it fill: until none of them is
    // loading, five seconds have passed, or the person scrolls, presses or opens or closes a fold.
    property string wanted: ""
    property bool wishDue: false               // asked for while out of sight: done when in sight
    property bool holding: false
    property double heldSince: 0
    function clock() {
        return typeof store.now === "function" ? Number(store.now()) : Date.now()
    }
    // The one road to a group: the frame's, the Settings page's and the opening's.
    function showGroup(key) {
        var k = key === undefined || key === null ? "" : String(key)
        wanted = groupKeys.indexOf(k) >= 0 ? k : ""
        heldSince = clock()
        holding = true
        wishDue = true
        if (inSight()) {
            doWish()
        }
    }
    function doWish() {
        wishDue = false
        if (wanted === "addresses" || wanted === "keys") {
            if (!isOpen(wanted)) {
                setFold(wanted, true)
            }
            store.openGroup(wanted)
        }
        bringIntoSight()
        root.forceActiveFocus()
    }
    // The wanted group in sight, the page moved only as far as it must; the top of the page when
    // no group is wanted.
    function bringIntoSight() {
        var item = wanted !== "" && drawn(wanted) ? groupItem(wanted) : null
        if (item === null) {
            scroller.contentY = 0
            return
        }
        keepInSight(item)
    }
    // An item of the page in sight, the page moved only as far as it must. An item wholly in
    // sight is left where it is (one taller than the window: while its top is in the window's
    // upper half). Otherwise its foot comes up to 16 over the window's foot when it fits, its
    // top down to 16 under the window's top when it is above or does not fit.
    function keepInSight(item) {
        keepAreaInSight(item.y, item.height)
    }
    // The same for a stretch of the page, from `top` (in the page's scrolled content) `height` tall.
    function keepAreaInSight(top, height) {
        var h = scroller.height
        var from = scroller.contentY
        var bottom = top + height
        var fits = height + 32 <= h
        if (fits ? top >= from && bottom <= from + h : top >= from && top <= from + h / 2) {
            return
        }
        var to = fits && top >= from ? bottom + 16 - h : top - 16
        var most = Math.max(0, scroller.contentHeight - h)
        scroller.contentY = Math.max(0, Math.min(most, to))
    }
    function aboveLoading() {
        if (store.state === "loading") {
            return true
        }
        var at = groupKeys.indexOf(wanted)
        for (var i = 0; i < at; ++i) {
            if (store.groupState(groupKeys[i]) === "loading") {
                return true
            }
        }
        return false
    }
    function keepWish() {
        if (!holding) {
            return
        }
        if (clock() - heldSince >= 5000) {
            holding = false
            return
        }
        bringIntoSight()
        if (!aboveLoading()) {
            holding = false
        }
    }
    Timer {
        id: keepTimer
        interval: 150
        repeat: true
        running: root.holding && root.visible && root.windowShown
        onTriggered: root.keepWish()
    }
    Component.onCompleted: {
        showGroup(group)
        if (wishDue) {
            Qt.callLater(root.comeBack)
        }
    }

    // ---- the keyboard ----
    // Every item up to the window shown, and the window shown. A page still sliding in counts.
    function inSight() {
        var window = root.Window.window
        if (!window || !window.visible || !windowShown) {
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
    // The page is on top of its stack, or in none.
    function onTop() {
        return root.StackView.view === null || root.StackView.status === StackView.Active
    }
    function shownNow(item) {
        for (var at = item; at !== null && at !== undefined && at !== root; at = at.parent) {
            if (!at.visible || !at.enabled) {
                return false
            }
        }
        return item !== null && item !== undefined
    }
    // Nobody holds the keyboard: nothing does, or something that holds the page (the window, the
    // frame, the page's stack, the place), or an item of the page no longer shown or pressable.
    function nobodyHas(at) {
        if (at === null || at === undefined) {
            return true
        }
        var window = root.Window.window
        if ((window && at === window.contentItem) || at.objectName === "glasshouseFrame"
                || (frame !== null && at === frame) || (stackView !== null && at === stackView)) {
            return true
        }
        for (var up = root.parent; up !== null && up !== undefined; up = up.parent) {
            if (up === at) {
                return true
            }
        }
        // An item of the page that is not a control (a scope the keyboard fell back to when its
        // row went), or a control no longer shown or pressable.
        for (var it = at.parent; it !== null && it !== undefined; it = it.parent) {
            if (it === root) {
                return at.activeFocusOnTab !== true || !shownNow(at)
            }
        }
        // Outside the page, an item not shown anywhere (a field of the toolbar hidden over this
        // page, a page under this one): a control shown outside it, as the sidebar, keeps it.
        return !shownAnywhere(at)
    }
    // The item and everything it stands in are shown.
    function shownAnywhere(item) {
        for (var at = item; at !== null && at !== undefined; at = at.parent) {
            if (!at.visible) {
                return false
            }
        }
        return true
    }
    // A turn after anything the page shows has changed, after a sheet, question or menu closed,
    // and on top again: when nobody holds the keyboard, the page itself takes it, no control
    // ringed. The panel for someone who may use nothing gives its "Back" the keyboard the page
    // holds.
    function takeKeyboardIfNobody() {
        if (!inSight() || !onTop()) {
            return
        }
        var window = root.Window.window
        var at = window.activeFocusItem
        if (nobodyHas(at)) {
            root.forceActiveFocus()
            at = window.activeFocusItem
        }
        if (at === root && store.state === "none" && panel.visible && shownNow(panel.buttonItem)) {
            panel.buttonItem.forceActiveFocus()
        }
    }
    function later() {
        Qt.callLater(root.takeKeyboardIfNobody)
    }
    // Back in sight: the frame gives back the control it took, if it can; otherwise a wish kept
    // while out of sight is done, and the page takes the keyboard only when nobody has it.
    function comeBack() {
        if (!inSight()) {
            return
        }
        if (frame !== null && typeof frame.keyboardBackInPlace === "function" && frame.keyboardBackInPlace()) {
            return
        }
        if (wishDue) {
            doWish()
        }
        takeKeyboardIfNobody()
    }
    // Out of sight by any road (its place hidden, another page put over it), the page closes its
    // sheets, its question and its menus at once; a change that is out goes on to its end in the
    // store. Back in sight, nothing is open.
    onVisibleChanged: {
        if (visible) {
            Qt.callLater(root.comeBack)
        } else {
            root.closeAway()
        }
    }
    StackView.onActivated: root.later()
    StackView.onDeactivating: root.closeAway()
    function closeAway() {
        closeMenus(scroller.contentItem)
        var popups = [question, whoSheet, addressSheet, keySheet]
        for (var i = 0; i < popups.length; ++i) {
            if (popups[i].visible) {
                closeMenus(popups[i].contentItem)
            }
            closeAtOnce(popups[i])
        }
    }
    // The item that holds the keyboard, whoever's it is: if it is hidden, inside the page or
    // outside it, the window tells nobody, so the page looks a turn later.
    property var keyboardOn: null
    Connections {
        target: root.keyboardOn
        ignoreUnknownSignals: true
        function onVisibleChanged() {
            if (root) {
                root.later()
            }
        }
    }

    // ---- starting anew ----
    // A popup closed at once, with no fade, whatever it was doing.
    function closeAtOnce(popup) {
        if (popup === null || !popup.visible) {
            return
        }
        var fade = popup.exit
        popup.exit = null
        popup.close()
        popup.exit = fade
    }
    function closeMenus(item) {
        if (item === null || item === undefined) {
            return
        }
        if (typeof item.closeMenu === "function" && (item.open === true || item.menuShowing === true)) {
            item.closeMenu()
        }
        var kids = item.children
        for (var i = 0; kids && i < kids.length; ++i) {
            closeMenus(kids[i])
        }
    }
    function dropEverything() {
        closeMenus(scroller.contentItem)
        closeAtOnce(question)
        closeAtOnce(whoSheet)
        closeAtOnce(addressSheet)
        closeAtOnce(keySheet)
        foldOpen = ({})
        foldShown = ""
        rowFoldShown = null
        wanted = ""
        holding = false
        wishDue = false
        later()
    }

    // ---- what is drawn ----
    Flickable {
        id: scroller
        objectName: "liveSetupScroller"
        anchors.fill: parent
        contentWidth: width
        contentHeight: store.state === "shown" ? root.places.bottom + 32
                     : store.state === "loading" ? 88 + 24 + 32
                     : panel.visible ? panel.y + panel.height + 32 : 0
        flickableDirection: Flickable.VerticalFlick
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        onMovementStarted: {
            root.holding = false
            root.foldShown = ""
            root.rowFoldShown = null
        }

        // A press in the page ends a wish to keep a group in sight.
        PointHandler {
            onActiveChanged: if (active) root.holding = false
        }

        // The heading, as the Settings pane heads its group.
        Row {
            objectName: "liveSetupHeading"
            visible: store.state === "loading" || store.state === "shown"
            x: root.margin; y: 18
            spacing: 12
            IconTile {
                size: 36; icon: "live"; tone: Tokens.teal
                anchors.verticalCenter: parent.verticalCenter
            }
            Column {
                spacing: 2
                anchors.verticalCenter: parent.verticalCenter
                Txt {
                    text: root.words.pageTitle
                    font.pixelSize: 26; font.weight: Font.Bold; font.letterSpacing: -0.4
                }
                Txt {
                    objectName: "liveSetupHeadingLine"
                    width: Math.min(implicitWidth, Math.max(0, root.contentW - 48))
                    // Naming only what this person sees: the keys alone, or more.
                    text: root.words.pageLineOf({ keysAlone: store.keysAlone })
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                    font.pixelSize: Tokens.fsControl; color: Tokens.text2
                }
            }
        }
        Spinner {
            objectName: "liveSetupLoading"
            visible: store.state === "loading"
            running: visible
            x: Math.round((root.width - width) / 2); y: 88
            size: 24; color: Tokens.text2
            Accessible.role: Accessible.Indicator
            Accessible.name: root.words.loadingName
        }
        // One calm panel for the whole page: Live TV switched off on the server, or nothing here
        // the person may use.
        LivePanel {
            id: panel
            readonly property var offWords: root.text.panel("off", { isOwner: store.isOwner })
            visible: store.state === "off" || store.state === "none"
            x: Math.round((root.width - width) / 2); y: 40
            width: Math.min(520, root.contentW)
            icon: store.state === "none" ? "lock" : "live"
            text: store.state === "none" ? root.words.noneText : offWords.text
            line: store.state === "none" ? root.text.askOwnerWords : offWords.line
            button: store.state === "none" ? root.words.back : ""
            buttonName: "liveSetupPanelBack"
            onClicked: {
                if (store.state === "none" && root.stackView !== null && root.stackView.currentItem === root) {
                    root.stackView.pop()
                }
            }
        }

        // 1. Where Live TV comes from
        LiveSetupGroup {
            id: sourcesGroup
            x: root.margin; y: root.places.sources
            width: root.leftW
            key: "sources"
            words: store.words
            title: root.words.sourcesHeading
            visible: root.drawn("sources")
            state: store.groupState("sources")
            status: store.groupStatus("sources")
            help: store.groupHelp("sources")
            failure: store.groupFailure("sources")
            foldRows: store.groupFold("sources")
            emptyWords: root.words.sourcesEmpty
            emptyButton: store.isOwner ? root.words.openStore : ""
            onEmptyPressed: {
                if (root.frame !== null && typeof root.frame.openStore === "function") {
                    root.frame.openStore()
                }
            }
            onRetried: store.retry("sources")
            Column {
                Repeater {
                    id: sourceRows
                    model: store.sources
                    LiveSetupAddonRow {
                        width: parent.width
                        row: model
                        store: root.store
                        page: root
                        last: sourceRows !== null && index === sourceRows.count - 1
                    }
                }
            }
        }
        // 2. Who can watch
        LiveSetupGroup {
            id: whoGroup
            x: root.margin; y: root.places.who
            width: root.leftW
            key: "who"
            words: store.words
            title: root.words.whoHeading
            visible: root.drawn("who")
            state: store.groupState("who")
            status: store.groupStatus("who")
            help: store.groupHelp("who")
            failure: store.groupFailure("who")
            foldRows: store.groupFold("who")
            note: root.words.whoNote
            onRetried: store.retry("who")
            Column {
                Repeater {
                    id: peopleRows
                    model: store.people
                    LiveSetupPersonRow {
                        width: parent.width
                        row: model
                        store: root.store
                        last: peopleRows !== null && index === peopleRows.count - 1
                        onChangeAsked: function(person) { whoSheet.openFor(person) }
                    }
                }
            }
        }
        // 3. Watching now, with the playbacks that stopped with a fault under it
        LiveSetupGroup {
            id: watchingGroup
            x: root.margin; y: root.places.watching
            width: root.leftW
            key: "watching"
            words: store.words
            title: root.words.watchingHeading
            visible: root.drawn("watching")
            state: store.groupState("watching")
            status: store.groupStatus("watching")
            help: store.groupHelp("watching")
            failure: store.groupFailure("watching")
            foldRows: store.groupFold("watching")
            emptyWords: root.words.watchingEmpty
            emptyButtonName: "liveSetupGroupEmptyButton"
            onRetried: store.retry("watching")
            below: Component {
                LiveSetupFaults { width: parent.width; store: root.store }
            }
            Column {
                Repeater {
                    id: watchingRows
                    model: store.watching
                    LiveSetupPlaybackRow {
                        width: parent.width
                        row: model
                        store: root.store
                        page: root
                        last: watchingRows !== null && index === watchingRows.count - 1
                    }
                }
            }
        }
        // 4. Protect Live TV: the right column in a wide window, else under group 3
        LiveSetupGroup {
            id: protectGroup
            x: root.twoColumns ? root.margin + root.leftW + 24 : root.margin
            y: root.twoColumns ? 88 : root.places.protect
            width: root.twoColumns ? root.rightW : root.leftW
            key: "protect"
            words: store.words
            title: root.words.protectHeading
            visible: root.drawn("protect")
            state: store.groupState("protect")
            status: store.groupStatus("protect")
            help: store.groupHelp("protect")
            warning: store.orangeLine
            failure: store.groupFailure("protect")
            foldRows: store.groupFold("protect")
            note: root.words.savedAsChanged
            noteIcon: "check-circle"
            onRetried: store.retry("protect")
            LiveSetupProtect { store: root.store; page: root }
        }
        Txt {
            objectName: "liveSetupRarely"
            visible: root.rarelyShown
            x: root.margin + 2; y: root.places.rarely
            height: 20
            verticalAlignment: Text.AlignVCenter
            text: root.words.advancedHeading
            font.pixelSize: Tokens.fsCaption; font.weight: Font.DemiBold; color: Tokens.text3
        }
        // 5. Allowed addresses, folded
        LiveSetupFoldGroup {
            id: addressesGroup
            x: root.margin; y: root.places.addresses
            width: root.leftW
            key: "addresses"
            words: store.words
            title: root.words.addressesHeading
            summary: root.words.addressesLine
            detail: store.groupState("addresses") === "shown" ? String(store.addresses.count) : ""
            open: root.isOpen("addresses")
            visible: root.drawn("addresses")
            state: store.groupState("addresses")
            failure: store.groupFailure("addresses")
            foldRows: store.groupFold("addresses")
            emptyWords: store.addressesEmptyWords
            onToggled: root.toggleFold("addresses")
            onHeightChanged: if (root.foldShown === "addresses") Qt.callLater(root.showFold)
            onRetried: store.retry("addresses")
            lead: Component {
                LiveSetupAddressRow.AddonChoice { store: root.store }
            }
            Column {
                Repeater {
                    model: store.addresses
                    LiveSetupAddressRow {
                        width: parent.width
                        store: root.store
                        page: root
                        sheet: addressSheet
                        ruleId: model.ruleId
                        title: model.title
                        line: model.line
                        busy: model.busy
                        note: model.note
                        noteTone: model.noteTone
                        noteCode: model.noteCode
                        noteSaid: model.noteSaid
                    }
                }
                LiveSetupAddressRow.AddFoot { width: parent.width; store: root.store; sheet: addressSheet }
            }
        }
        // 6. Security keys, folded (open at once for a person who may use them alone)
        LiveSetupFoldGroup {
            id: keysGroup
            x: root.margin; y: root.places.keys
            width: root.leftW
            key: "keys"
            words: store.words
            title: root.words.keysHeading
            summary: root.words.keysLine
            open: root.isOpen("keys")
            visible: root.drawn("keys")
            state: store.groupState("keys")
            failure: store.groupFailure("keys")
            foldRows: store.groupFold("keys")
            onToggled: root.toggleFold("keys")
            onHeightChanged: if (root.foldShown === "keys") Qt.callLater(root.showFold)
            onRetried: store.retry("keys")
            Column {
                Repeater {
                    id: keyRows
                    model: store.keys
                    LiveSetupKeyRow {
                        width: parent.width
                        store: root.store
                        sheet: keySheet
                        domain: model.domain
                        name: model.name
                        title: model.title
                        line: model.line
                        busy: model.busy
                        note: model.note
                        noteTone: model.noteTone
                        noteCode: model.noteCode
                        noteSaid: model.noteSaid
                        last: keyRows !== null && index === keyRows.count - 1
                    }
                }
            }
        }
        // What the person cannot do here, and who can: one line each, under the left column.
        Column {
            id: foot
            objectName: "liveSetupFoot"
            visible: root.footShown
            x: root.margin; y: root.places.foot
            width: root.leftW
            spacing: 6
            Repeater {
                model: store.footLines
                Row {
                    required property var modelData
                    objectName: "liveSetupFoot_" + modelData.key
                    x: 2
                    spacing: 7
                    Icon { y: 1; name: "lock"; size: 14; color: Tokens.text3 }
                    Txt {
                        objectName: "liveSetupFootText"
                        width: Math.max(0, foot.width - 2 - 21)
                        text: modelData.words
                        wrapMode: Text.WordWrap; elide: Text.ElideNone
                        font.pixelSize: Tokens.fsSmall; color: Tokens.text3
                    }
                }
            }
        }
    }
    // How far down the page you are, when it is taller than the window.
    Rectangle {
        visible: scroller.contentHeight > scroller.height + 1
        x: root.width - 5; width: 3; radius: 1.5
        y: scroller.height * scroller.visibleArea.yPosition + 2
        height: Math.max(24, scroller.height * scroller.visibleArea.heightRatio - 4)
        color: Qt.rgba(1, 1, 1, scroller.moving ? 0.34 : 0.16)
        Behavior on color { ColorAnimation { duration: 200 } }
    }

    // ---- the sheets and the question ----
    function confirm(q) { question.ask(q) }
    ConfirmSheet { id: question; objectName: "liveSetupQuestion" }
    LiveSetupWhoSheet { id: whoSheet; store: root.store }
    LiveSetupAddressSheet { id: addressSheet; store: root.store; page: root }
    LiveSetupKeySheet { id: keySheet; store: root.store; page: root }

    // The store's state is heard through a binding: the store's own "state" stands over the
    // item's, whose change signal has the same name. The groups go when the page leaves them:
    // their menus close first.
    readonly property string storeState: store.state
    onStoreStateChanged: {
        if (storeState !== "shown") {
            closeMenus(scroller.contentItem)
        }
        later()
    }

    // Made after the sheets, so that the page hears the store's new start first and closes them
    // at once, before their own closing with a fade.
    Connections {
        target: store
        function onStartedAnew() { root.dropEverything() }
        function onSourcesStateChanged() { root.later() }
        function onWhoStateChanged() { root.later() }
        function onWatchingStateChanged() { root.later() }
        function onProtectStateChanged() { root.later() }
        function onAddressesStateChanged() { root.later(); Qt.callLater(root.showFold) }
        function onKeysStateChanged() { root.later(); Qt.callLater(root.showFold) }
        function onFaultsAllChanged() { root.later() }
    }
    Connections { target: store.sources; function onCountChanged() { root.later() } }
    Connections { target: store.people; function onCountChanged() { root.later() } }
    Connections { target: store.watching; function onCountChanged() { root.later() } }
    Connections { target: store.faults; function onCountChanged() { root.later() } }
    Connections { target: store.addresses; function onCountChanged() { root.later() } }
    Connections { target: store.keys; function onCountChanged() { root.later() } }
    // In this Qt a control that only hides keeps the keyboard, and the window tells nobody: its
    // keys would still act, out of sight. So the page looks a turn after anything it draws may
    // have changed under the keyboard: each presenting of the store (its choices of add-on are
    // given anew every time), a change of "For whom", of the rule, of the change out, and of a
    // row's values (its buttons and its note).
    Connections {
        target: store
        function onAddonChoicesChanged() { root.later() }
        function onWhomChanged() { root.later() }
        function onRuleChanged() { root.later() }
        function onChangingChanged() { root.later() }
        function onProtectBusyChanged() { root.later() }
        function onNoVpnChanged() { root.later() }
        function onWeakerModesChanged() { root.later() }
        function onProtectNoteChanged() { root.later() }
    }
    Connections { target: store.sources; function onDataChanged() { root.later() } }
    Connections { target: store.people; function onDataChanged() { root.later() } }
    Connections { target: store.watching; function onDataChanged() { root.later() } }
    Connections { target: store.faults; function onDataChanged() { root.later() } }
    Connections { target: store.addresses; function onDataChanged() { root.later() } }
    Connections { target: store.keys; function onDataChanged() { root.later() } }
    // A control that is greyed while it holds the keyboard (a More whose last item went) leaves it
    // on the scope around it, inside the page, where no key does anything: the page takes it then
    // too. (A control that only hides does not move it: the watch above is for that.) Only an
    // item inside the page counts, so the frame's own handing back is left alone.
    function strandedInPage(at) {
        if (at === null || at === undefined || at === root) {
            return false
        }
        for (var up = at.parent; up !== null && up !== undefined; up = up.parent) {
            if (up === root) {
                return nobodyHas(at)
            }
        }
        return false
    }
    // (While the page itself is being taken down, it hears the window no more.)
    Connections {
        target: root ? root.Window.window : null
        ignoreUnknownSignals: true
        function onActiveFocusItemChanged() {
            if (!root) {
                return
            }
            var window = root.Window.window
            root.keyboardOn = window ? window.activeFocusItem : null
            if (window && root.strandedInPage(window.activeFocusItem)) {
                root.later()
            }
        }
    }
    Connections { target: question; function onClosed() { root.later() } }
    Connections { target: whoSheet; function onClosed() { root.later() } }
    Connections { target: addressSheet; function onClosed() { root.later() } }
    Connections { target: keySheet; function onClosed() { root.later() } }
}
