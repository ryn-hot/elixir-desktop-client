import QtQuick
import QtQuick.Controls
import ".."
import "../settings" as Settings

// The add-on store's page in the Glasshouse look: a search field and the kinds of add-on, then
// one calm list in up to three groups: what Elixir brings itself, what the server's own lists
// offer, and what other people publish in the add-on store. One line says when the store is not
// ready, and an install in hand. A row opens what it is about; its button starts the install
// sheet. What is drawn comes from the page's store; the words from StoreText.
//
// The store is told when the page is in sight (shown, someone signed in): it reads the store's
// settings, searches when the store can be searched, and asks nothing out of sight. A refusal of
// the server shows the add-on pages' panel in place of everything else.
//
// The install itself is the frame's: its one install store (frame.installs) and its sheet. This
// page makes neither. It reads the install store for each row's state and for the line of an
// install in hand, and asks the frame:
//   a row's "Install", About's "Install"     frame.openInstall(request), a plain request
//   "Set it up" on a got set, or in About    frame.openInstall(request), the set at its plan
//   "See steps" on a row or on the line      frame.seeInstall()
//   "Set it up", "See settings"              frame.openSettingsAt("sources.store")
// and opens itself, on its own stack with Back:
//   an installed row                         the add-on's own page (addonPage, with extensionId)
//   any other row                            "About this add-on", a sheet over the page
//   "Have a file from a developer?"          the developer's file sheet, over the page
//
// The keyboard: from the first turn in sight, the search field takes it when the store can be
// searched (it shows its ring, as a text field does); otherwise the page takes it and no control
// is ringed. It is never left with nobody: when its holder goes, the next row, the field or the
// page takes it, a turn later.
Item {
    id: root
    objectName: "communityMarketplaceView"     // the frame lights the sidebar by it

    // ---- what the frame or a page hands in ----
    property StackView stackView: null
    // { kind, capability, label }: which of the server's own add-ons to show; given once.
    property var filter: ({ kind: "", capability: "", label: "" })

    // ---- what the frame reads ----
    readonly property bool seeThrough: true    // drawn on the window's own wash
    readonly property string pageTitle: words.pageTitle

    // What the page opens. A test may put a stand-in here.
    property var addonPage: Qt.resolvedUrl("AddonPage.qml")

    // ---- the frame, its install store, the store and the words ----
    readonly property var frame: stackView !== null && stackView !== undefined && stackView.frame !== undefined
                                 && stackView.frame !== null ? stackView.frame : null
    readonly property var installs: frame !== null && frame.installs !== undefined && frame.installs !== null
                                    ? frame.installs : null
    readonly property bool active: visible && apiClient !== null && apiClient !== undefined
                                   && String(apiClient.authToken || "") !== ""
    readonly property alias store: store
    readonly property alias text: words
    StoreText { id: words }
    StorePageStore {
        id: store
        text: words
        installs: root.installs
        active: root.active
        filter: root.filter
    }

    // ---- what is drawn when ----
    readonly property string shownState: store.state
    // The store has judged the server's settings: the list and its groups are drawn.
    readonly property bool judgedState: ["notSetUp", "notConnected", "connecting", "couldNotConnect", "ready"].indexOf(shownState) >= 0
    // The calm panel for a person the server refuses (or, before its first answer, one whose role
    // says it will), the orange one while the server cannot tell who runs it.
    readonly property string panelKind: shownState === "notOwner" || (shownState === "loading" && store.guess === "notOwner")
                                        ? "notOwner" : shownState === "ownerNotTold" ? "ownerNotTold" : ""
    readonly property bool showBody: panelKind === "" && shownState !== "" && shownState !== "signedOut"
    readonly property bool showLoad: panelKind === "" && (shownState === "loading" || shownState === "failed")
    readonly property bool canSearch: shownState === "ready"

    // The store stopped or failed and the server will try again: said as "could not connect
    // yet", even when the server gives no time. From the store's last judgement, which stands
    // until the next one.
    readonly property bool runtimeDown: store.runtimeDown

    // "Try again" on the line was pressed and its search is out: the line keeps its button,
    // busy, until the search has ended.
    property bool retryOut: false
    Connections {
        target: store
        function onSearchStateChanged() {
            if (store.searchState !== "searching") {
                root.retryOut = false
            }
        }
        // What the store held is gone: the page's own two sheets close, the file's box empties.
        function onStartedAnew() { root.closeSheets() }
        // What a row offers may have changed: "About this add-on" follows it.
        function onRowsTold() { root.aboutSoon() }
        function onDimmedChanged() { root.aboutSoon() }
    }

    // The one status line: { kind, tone, mark, text, button, busy }; kind "" when none is shown.
    readonly property var lineLook: {
        var none = { kind: "", tone: "", mark: "", text: "", button: "", busy: false }
        if (!judgedState) {
            return none
        }
        if (installs !== null && installs.lineShown === true) {
            var tone = String(installs.lineTone || "")
            return { kind: "install",
                     tone: tone === "busy" ? "busy" : tone === "needs" ? "orange" : tone === "bad" ? "red" : "quiet",
                     mark: tone === "good" ? "check" : "",
                     text: words.lineOf(installs).text, button: words.seeStepsWords, busy: false }
        }
        var kind = ""
        var info = {}
        if (shownState === "notSetUp" || shownState === "notConnected" || shownState === "couldNotConnect") {
            kind = shownState
        } else if (shownState === "connecting") {
            kind = store.retryMinutes !== -1 || runtimeDown ? "retrying" : "connecting"
            info = { minutes: store.retryMinutes }
        } else if (store.searchState === "failed") {
            kind = "searchFailed"
            info = { why: store.searchWords }
        } else if (store.searchState === "searching") {
            kind = "searching"
        }
        if (kind === "") {
            return none
        }
        var said = words.status(kind, info)
        if (kind === "searching" && retryOut) {
            // The press is said on its own button: it stays, busy, through its search.
            return { kind: "searchFailed", tone: said.tone, mark: said.mark, text: said.text,
                     button: words.addons.tryAgainWords, busy: true }
        }
        return { kind: kind, tone: said.tone, mark: said.mark, text: said.text, button: said.button, busy: false }
    }

    // The words of the empty row of "From other people", or "" when no such row is drawn.
    readonly property string othersEmptyWords: {
        if (shownState === "notSetUp") {
            return words.othersNotSetUpWords
        }
        if (shownState === "notConnected" || shownState === "connecting" || shownState === "couldNotConnect") {
            return words.othersWaitingWords
        }
        if (shownState === "ready" && store.searchState === "nothing" && store.otherCount === 0) {
            var tag = store.shownFor.tag
            return words.nothingFound(store.shownFor.text, tag >= 0 && tag < words.tagLabels.length ? words.tagLabels[tag] : "")
        }
        return ""
    }

    // ---- what the parts ask for ----

    // A row itself: an installed add-on opens its own page; any other, "About this add-on".
    function openRow(id) {
        var row = store.rowOf(id)
        if (row === null) {
            return
        }
        if (row.state === "installed") {
            if (stackView) {
                stackView.push(addonPage, { stackView: stackView, extensionId: String(id) })
            }
            return
        }
        aboutSlot.active = true
        aboutSlot.item.show(store.aboutOf(id), String(id))
    }
    // "About this add-on" is open: it is shown again from its row as the row is now, a turn
    // later, once the store has worked its rows out; it closes when its row has gone.
    property bool aboutPending: false
    function aboutSoon() {
        if (!aboutPending && aboutSlot.item !== null && aboutSlot.item.visible) {
            aboutPending = true
            Qt.callLater(root.refreshAbout)
        }
    }
    function refreshAbout() {
        aboutPending = false
        var sheet = aboutSlot.item
        if (sheet === null || !sheet.visible) {
            return
        }
        if (store.rowOf(sheet.rowId) === null) {
            sheet.close()
            return
        }
        sheet.refresh(store.aboutOf(sheet.rowId))
    }
    // A row's button, or About's: the frame's install sheet, with a plain request, or its steps.
    function rowAction(id) {
        var row = store.rowOf(id)
        if (row === null || frame === null) {
            return
        }
        if (row.state === "installing" || row.state === "waiting") {
            frame.seeInstall()
            return
        }
        if ((row.state === "install" && row.canInstall === true) || row.state === "setUp") {
            var request = store.requestOf(id)
            if (request !== null) {
                frame.openInstall(request)
            }
        }
    }
    function seeSteps() {
        if (frame !== null) {
            frame.seeInstall()
        }
    }
    // "Set it up" and "See settings": the add-on store's rows in Settings.
    function openSettings() {
        if (frame !== null) {
            frame.openSettingsAt("sources.store")
        }
    }
    // The status line's button, by what the line says.
    function lineAction() {
        var kind = lineLook.kind
        if (kind === "install") {
            seeSteps()
        } else if (kind === "notConnected" || kind === "couldNotConnect") {
            openSettings()
        } else if (kind === "searchFailed" && !lineLook.busy) {
            retryOut = true
            store.tryAgain()
        }
    }
    // The panels' "Check again": the store's settings, and the install's store when it was
    // refused too.
    function checkAgain() {
        store.checkAgain()
        if (installs !== null && String(installs.state) === "refused") {
            installs.checkAgain()
        }
    }
    function openFile() {
        if (!canSearch) {
            return
        }
        fileSlot.active = true
        fileSlot.item.open()
    }
    // The developer's file was checked and "Install" pressed: the frame's install takes the held
    // check, from a plain copy of it.
    function installFile() {
        var p = JSON.parse(JSON.stringify(store.filePreview || ({})))
        function said(value) { return value === undefined || value === null ? "" : String(value) }
        if (frame === null) {
            return
        }
        frame.openInstall({ kind: "direct", extensionId: said(p.extension_id), releaseId: said(p.release_id),
                            name: said(p.name), publisher: said(p.publisher), version: said(p.version),
                            downloadUrl: "", packagePath: "", previewId: said(p.reference_id) })
        // The install holds the checked file now: the page forgets it, so the sheet opens empty
        // and nothing here lets go of it under the install.
        store.fileHanded()
    }
    function closeSheets() {
        if (aboutSlot.item !== null && aboutSlot.item.visible) {
            aboutSlot.item.close()
        }
        if (fileSlot.item !== null) {
            if (fileSlot.item.visible) {
                fileSlot.item.close()
            } else {
                fileSlot.item.empty()
            }
        }
    }

    // ---- the keyboard ----

    // From the first turn in sight, while it loads too: the field takes the keyboard when the
    // store can be searched, else the page itself, and no control is ringed. When the store turns
    // searchable later, the field takes it from the page. Coming back into sight, the same when
    // the keyboard is nowhere or on one of the page's own controls.
    property bool keyboardTaken: false
    function settled(state) {
        return state !== "" && state !== "signedOut"
    }
    function takeKeyboard(comingBack) {
        if (!visible || !settled(shownState) || (keyboardTaken && !comingBack)) {
            return
        }
        keyboardTaken = true
        Qt.callLater(function() {
            if (!root.visible || (comingBack && !root.keyboardNowhereOrHere())) {
                return
            }
            root.giveKeyboard()
        })
    }
    function giveKeyboard() {
        if (canSearch && search.visible && search.enabled) {
            search.takeFocus()
        } else {
            root.forceActiveFocus()
        }
    }
    // The store became searchable while the page or nobody held the keyboard: the field takes it.
    function fieldIfFree() {
        if (root.visible && canSearch && search.visible && search.enabled && (root.activeFocus || keyboardWithNobody())) {
            search.takeFocus()
        }
    }
    onShownStateChanged: {
        if (!settled(shownState)) {
            return
        }
        if (!keyboardTaken) {
            takeKeyboard(false)
        } else if (shownState === "ready") {
            Qt.callLater(root.fieldIfFree)
        }
    }
    // Going out of sight, the field lets the keyboard go to the page, so that letters typed
    // elsewhere never go into a hidden field. Coming back, the field takes it again as above.
    onVisibleChanged: {
        if (visible) {
            if (keyboardTaken) {
                takeKeyboard(true)
            }
        } else if (keyboardIn(search)) {
            root.forceActiveFocus()
        }
    }

    // No item has the keyboard, or only the window or a scope that holds the page.
    function keyboardWithNobody() {
        var window = root.Window.window
        var at = window ? window.activeFocusItem : null
        if (at === null || at === undefined || (window && at === window.contentItem)) {
            return true
        }
        for (var up = root.parent; up !== null && up !== undefined; up = up.parent) {
            if (up === at) {
                return true
            }
        }
        return false
    }
    // As above, or the page itself or something in it.
    function keyboardNowhereOrHere() {
        if (keyboardWithNobody()) {
            return true
        }
        var window = root.Window.window
        for (var down = window ? window.activeFocusItem : null; down !== null && down !== undefined; down = down.parent) {
            if (down === root) {
                return true
            }
        }
        return false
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
    function rescueKeyboard() {
        if (root.visible && root.keyboardTaken && root.handOff === null && root.keyboardWithNobody()) {
            root.forceActiveFocus()
        }
    }
    // A row that held the keyboard goes: the keyboard goes to the next row of its group, else the
    // one before, else the field when it can be typed in, else the page. A turn later, once the
    // list has settled, and only when the keyboard was left nowhere or is still in the row.
    property var handOff: null
    function rowGoing(repeater, index, item) {
        if (keyboardIn(item)) {
            handOff = { repeater: repeater, index: index, item: item }
            Qt.callLater(root.handOnKeyboard)
        }
    }
    function handOnKeyboard() {
        var was = handOff
        handOff = null
        if (was === null || (!(was.item && keyboardIn(was.item)) && !keyboardWithNobody())) {
            return
        }
        var count = was.repeater.count
        var next = count > 0 ? was.repeater.itemAt(Math.min(was.index, count - 1)) : null
        if (next !== null && next !== undefined && next.visible) {
            next.forceActiveFocus()
        } else if (search.visible && search.enabled) {
            search.takeFocus()
        } else {
            root.forceActiveFocus()
        }
    }

    Component.onDestruction: store.letGo()

    // ---- the page ----

    // One row of a group, from the store's keyed list.
    component GroupRow: StoreRow {
        required property var model
        required property int index
        property int rowCount: 0
        width: parent ? parent.width : 0
        text: words
        rowId: String(model.id)
        name: String(model.name)
        by: String(model.by)
        line: String(model.line)
        icon: String(model.icon)
        tone: String(model.tone)
        letter: String(model.letter)
        state: String(model.state)
        canInstall: model.canInstall === true
        canOpen: model.canOpen === true
        isSet: model.isSet === true
        source: String(model.source)
        last: index === rowCount - 1
        onOpened: root.openRow(rowId)
        onActed: root.rowAction(rowId)
    }
    // A group's head: its title and count, 32 tall.
    component GroupHead: Item {
        property alias title: head.title
        property alias detail: head.detail
        property alias link: head.link
        property alias headName: head.objectName
        signal linkClicked()
        width: parent ? parent.width : 0
        height: 32
        SectionHeader {
            id: head
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            small: true
            onLinkClicked: parent.linkClicked()
        }
    }

    Flickable {
        id: flick
        objectName: "storeScroller"
        anchors.fill: parent
        contentWidth: width
        contentHeight: panelSlot.active ? Math.max(height, panelSlot.y + panelSlot.height + 48) : body.y + body.height + 48
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Item {
            id: body
            objectName: "storeBody"
            x: Tokens.margin
            y: 26
            width: Math.max(0, Math.min(Tokens.contentW, flick.width - 2 * Tokens.margin))
            height: Math.max(list.y + list.height, noteSlot.active ? noteSlot.y + noteSlot.height : 0,
                             narrowSlot.active ? narrowSlot.y + narrowSlot.height : 0)
            visible: root.showBody
            // 1144 at a window of 1440 is wide; 704 at 1000 is not.
            readonly property bool wide: width >= 1000
            readonly property real listW: wide ? 800 : width

            Field {
                id: search
                objectName: "storeSearch"
                x: 0; y: 0
                width: body.wide ? 420 : body.width
                height: implicitHeight
                fieldH: 36
                icon: "search"
                placeholder: words.searchPlaceholder
                name: words.searchPlaceholder
                clearable: true
                error: store.tooLong ? words.tooLongWords : ""
                enabled: root.canSearch
                onEdited: function(said) { store.typed(said) }
                onAccepted: store.searchNow()
                // What the person typed before is kept by the store; the field shows it once.
                Component.onCompleted: text = store.query
            }
            Segmented {
                id: tags
                objectName: "storeTags"
                x: body.wide ? 436 : 0
                y: body.wide ? 2 : search.height + 12
                options: words.tagLabels
                index: store.tagIndex
                label: words.tagsLabel
                enabled: root.canSearch
                onPicked: function(i) { store.pickTag(i) }
            }

            Column {
                id: list
                objectName: "storeList"
                x: 0
                y: body.wide ? Math.max(58, search.height + 22) : tags.y + 32 + 14
                width: body.listW
                spacing: 0

                // A filter handed in: what it shows, and "Show all".
                Item {
                    visible: root.judgedState && store.filterActive
                    width: parent.width; height: 32
                    Txt {
                        objectName: "storeFilter"
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, parent.width - showAll.width - 12)
                        text: words.filterShowing(store.filter ? store.filter.label : "")
                        font.pixelSize: Tokens.fsControl; font.weight: Font.Medium; color: Tokens.text2
                    }
                    Btn {
                        id: showAll
                        objectName: "storeFilterShowAll"
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        variant: "quiet"; size: "small"
                        text: words.showAllWords
                        onClicked: store.showAll()
                    }
                }
                Item { visible: root.judgedState && store.filterActive; width: 1; height: 12 }

                // Before the first answer, and when it did not work, with "Try again".
                Settings.LoadNotice {
                    objectName: "storeLoad"
                    width: parent.width
                    loading: root.showLoad && (root.shownState === "loading" || store.checking)
                    failed: root.showLoad && root.shownState === "failed"
                    loadingWords: words.loadingWords
                    // The app's own reason, from the words file: the client's message is never
                    // quoted here as the server's.
                    failedWords: {
                        var why = words.storeFailure(store.failure)
                        return why === "" ? words.failedWords : words.failedWords + " " + why
                    }
                    detail: ""
                    onAgain: store.checkAgain()
                }

                StoreStatusLine {
                    id: status
                    objectName: "storeStatus"
                    visible: root.lineLook.kind !== ""
                    width: parent.width
                    tone: root.lineLook.tone
                    mark: root.lineLook.mark
                    text: root.lineLook.text
                    button: root.lineLook.button
                    buttonBusy: root.lineLook.busy
                    onClicked: root.lineAction()
                }
                Item { visible: status.visible; width: 1; height: 18 }

                // From Elixir.
                GroupHead {
                    visible: root.judgedState && store.elixirCount > 0
                    headName: "storeHeader:elixir"
                    title: words.fromElixir
                    detail: String(store.elixirCount)
                }
                Item { visible: root.judgedState && store.elixirCount > 0; width: 1; height: 4 }
                Group {
                    objectName: "storeGroup:elixir"
                    visible: root.judgedState && store.elixirCount > 0
                    width: parent.width
                    Repeater {
                        id: elixirRepeater
                        model: store.elixirRows
                        // Told before the row is taken down, while it still holds the keyboard.
                        onItemRemoved: function(index, item) { root.rowGoing(elixirRepeater, index, item) }
                        delegate: GroupRow { rowCount: store.elixirCount }
                    }
                }
                Item { visible: root.judgedState && store.elixirCount > 0; width: 1; height: 22 }

                // From your lists.
                GroupHead {
                    visible: root.judgedState && store.listCount > 0
                    headName: "storeHeader:lists"
                    title: words.fromLists
                    detail: String(store.listCount)
                }
                Item { visible: root.judgedState && store.listCount > 0; width: 1; height: 4 }
                Group {
                    objectName: "storeGroup:lists"
                    visible: root.judgedState && store.listCount > 0
                    width: parent.width
                    Repeater {
                        id: listRepeater
                        model: store.listRows
                        // Told before the row is taken down, while it still holds the keyboard.
                        onItemRemoved: function(index, item) { root.rowGoing(listRepeater, index, item) }
                        delegate: GroupRow { rowCount: store.listCount }
                    }
                }
                Item { visible: root.judgedState && store.listCount > 0; width: 1; height: 22 }

                // A filter that leaves none of the server's own add-ons.
                Txt {
                    objectName: "storeFilterNothing"
                    visible: root.judgedState && store.filterNothing
                    width: parent.width
                    text: words.filterNothingWords
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                    font.pixelSize: Tokens.fsControl; color: Tokens.text3
                }
                Item { visible: root.judgedState && store.filterNothing; width: 1; height: 22 }

                // From other people: the store's own order, never sorted here.
                GroupHead {
                    visible: root.judgedState
                    headName: "storeHeader:others"
                    title: words.fromOthers
                    detail: store.otherCount > 0 ? String(store.otherCount) : ""
                    link: store.orderLink ? words.storeOrderWords : ""
                    onLinkClicked: store.showStoreOrder()
                }
                Item { visible: others.visible; width: 1; height: 4 }
                Group {
                    id: others
                    objectName: "storeGroup:others"
                    visible: root.judgedState && (store.otherCount > 0 || root.othersEmptyWords !== "")
                    width: parent.width
                    // Nothing to show yet, and why.
                    Item {
                        objectName: "storeOthersEmpty"
                        visible: store.otherCount === 0 && root.othersEmptyWords !== ""
                        width: parent.width; height: 52
                        Txt {
                            id: emptyText
                            objectName: "storeOthersEmptyText"
                            x: 18; width: parent.width - 36
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.othersEmptyWords
                            font.pixelSize: Tokens.fsControl; color: Tokens.text3
                            HoverHandler { id: emptyHover }
                            ToolTip.visible: emptyHover.hovered && emptyText.truncated
                            ToolTip.text: emptyText.text
                            ToolTip.delay: 700
                        }
                    }
                    Repeater {
                        id: otherRepeater
                        model: store.otherRows
                        // Told before the row is taken down, while it still holds the keyboard.
                        onItemRemoved: function(index, item) { root.rowGoing(otherRepeater, index, item) }
                        delegate: GroupRow {
                            rowCount: store.otherCount
                            // Rows of a search that is no longer the client's own wait, dimmed.
                            opacity: store.dimmed ? 0.5 : 1
                        }
                    }
                }
                Item { visible: more.visible; width: 1; height: 10 }
                Btn {
                    id: more
                    objectName: "storeMoreResults"
                    visible: root.judgedState && store.moreResultsShown
                    x: -6
                    variant: "quiet"
                    text: words.moreResultsWords
                    onClicked: store.moreResults()
                }
            }

            // Beside the list in a wide window: what installing means, and the developer's link.
            Loader {
                id: noteSlot
                active: body.wide && root.judgedState
                visible: active
                x: body.listW + 24
                y: list.y + (status.visible ? status.y + status.height + 18 : 0)
                width: body.width - body.listW - 24
                sourceComponent: StoreNote {
                    text: words
                    linkEnabled: root.canSearch
                    onFileAsked: root.openFile()
                }
            }
            // Under the list in a narrow window: the note as one quiet line, and the link.
            Loader {
                id: narrowSlot
                active: !body.wide && root.judgedState
                visible: active
                x: 0
                y: list.y + list.height + 22
                width: body.width
                sourceComponent: Column {
                    spacing: 0
                    Txt {
                        objectName: "storeNarrowNote"
                        width: narrowSlot.width
                        text: words.narrowNote
                        wrapMode: Text.WordWrap; elide: Text.ElideNone
                        font.pixelSize: Tokens.fsSmall; color: Tokens.text3
                    }
                    Item { width: 1; height: 8 }
                    Btn {
                        objectName: "storeFileLink"
                        x: -6
                        variant: "quiet"
                        icon: "arrow-right"
                        text: words.fileLink
                        enabled: root.canSearch
                        onClicked: root.openFile()
                    }
                }
            }
        }

        // In place of everything else: the calm panel, or the orange one, in the page's middle.
        Loader {
            id: panelSlot
            active: root.panelKind !== ""
            visible: active
            x: Tokens.margin + Math.round((Math.max(0, Math.min(Tokens.contentW, flick.width - 2 * Tokens.margin)) - width) / 2)
            y: Math.max(26, Math.round((flick.height - height) / 2) - 24)
            sourceComponent: AddonsPanel {
                text: words.addons
                kind: root.panelKind
                busy: store.checking
                failWords: store.checkWords
                onClicked: root.checkAgain()
            }
        }
    }

    // The keyboard moved to a part of the page out of sight (Tab to a row further down): it is
    // scrolled into sight. When its holder went and nobody holds it, the page takes it.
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
        ignoreUnknownSignals: true
        function onActiveFocusItemChanged() {
            var window = root.Window.window
            if (window && window.activeFocusItem) {
                root.reveal(window.activeFocusItem)
            }
            if (root.keyboardTaken) {
                Qt.callLater(root.rescueKeyboard)
            }
        }
    }

    // The page's own two sheets, each built the first time it is wanted, centred over the page.
    // The install sheet is the frame's, not here.
    readonly property var aboutSheet: aboutSlot.item
    readonly property var fileSheet: fileSlot.item
    Item {
        id: sheets
        objectName: "storeSheets"
        anchors.fill: parent
        z: 10
        Loader {
            id: aboutSlot
            active: false
            sourceComponent: StoreAboutSheet {
                objectName: "storeAboutSheet"
                parent: sheets
                text: words
                onActed: function(id) { root.rowAction(id) }
            }
        }
        Loader {
            id: fileSlot
            active: false
            sourceComponent: StoreFileSheet {
                objectName: "storeFileSheet"
                parent: sheets
                text: words
                store: root.store
                onInstallAsked: root.installFile()
            }
        }
    }
}
