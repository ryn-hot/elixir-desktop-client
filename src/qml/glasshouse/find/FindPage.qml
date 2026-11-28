import QtQuick
import QtQuick.Controls
import ".."
import "../settings" as Settings
import "../downloads" as Downloads

// Find & Add in the Glasshouse look: a large search field, the kind, the results as rows, and
// the way each result is added. The page is about a name; where new titles come from is one
// quiet line under the headline.
//
// The page holds the stores and puts the parts together. The search store holds the words, the
// kind, "Search in", the states and the rows; the Settings store holds where new titles come
// from (the same saved choice as in Settings); a Downloads store that asks for nothing reads the
// list the frame keeps fresh, so that a result's pill is the very one Downloads shows; the scope
// store holds the sheet "Add <title>". Nothing is asked while the page is hidden or nobody is
// signed in.
//
// Each row's add runs in a request of that row's own, kept by the page rather than by the row,
// so that its answer is taken even when the row has gone from the list by then. While it runs
// that row's button is busy and every other row stays usable; what went wrong is said under the
// row. The sheet is built the first time it is asked for.
Item {
    id: root
    objectName: "findMediaView"             // the frame, the tools and the tests know this page by it

    // ---- what the opener hands in ----
    property StackView stackView: null

    // ---- what the frame reads ----
    readonly property bool seeThrough: true // drawn on the window's own wash
    readonly property string pageTitle: "Find & Add"
    readonly property var frame: stackView && stackView.frame !== undefined ? stackView.frame : null
    // Puts the words into the field and searches at once.
    function setSearchQuery(text) {
        var words = text === undefined || text === null ? "" : String(text)
        searchStore.setQuery(words)
        input.text = words
        searchStore.searchNow()
    }

    // What the rows open. A test may put stand-ins here.
    property var reviewPage: stackView && stackView.reviewPage !== undefined ? stackView.reviewPage
                                                                            : Qt.resolvedUrl("../downloads/ReviewPage.qml")
    property var detailsPage: stackView && stackView.detailsPage !== undefined ? stackView.detailsPage
                                                                              : Qt.resolvedUrl("../details/DetailsPage.qml")
    property var progressPage: Qt.resolvedUrl("../downloads/DownloadsPage.qml")
    // How long things are waited for. A test shortens them.
    property int typingPause: 350
    property int slowAfter: 8000
    property int searchLimit: 30000
    property int loadLimit: 60000
    property int askLimit: 60000

    function toast(text, detail, options) {
        if (frame !== null && typeof frame.toast === "function") {
            frame.toast(text, detail || "", options || ({}))
        }
    }
    // Another place of the app: "settings" or "extensions".
    function openPlace(id) {
        if (frame !== null && typeof frame.open === "function") {
            frame.open(id)
        }
    }

    // ---- the stores ----
    readonly property bool active: visible && String(apiClient.authToken || "") !== ""
    readonly property alias search: searchStore
    readonly property alias scope: scopeStore
    readonly property alias routes: findStore
    // The sheet "Add <title>" once made, null before.
    readonly property var addSheet: sheetSlot.item

    Settings.FindStore { id: findStore; loadLimit: root.loadLimit }
    Downloads.DownloadsStore { id: downloadsStore; active: false; listening: root.standingWanted }
    // The downloads list says where a result stands, so it is wanted only while results are on
    // screen. With none (the page as it opens, or nothing typed) the list is neither taken nor
    // listened for: taking it was half of what opening this page cost.
    readonly property bool standingWanted: active && searchStore.rows.count > 0
    onStandingWantedChanged: {
        if (standingWanted) {
            takeDownloads()
        }
    }
    SearchStore {
        id: searchStore
        active: root.active
        find: findStore
        downloads: downloadsStore
        typingPause: root.typingPause
        slowAfter: root.slowAfter
        searchLimit: root.searchLimit
        loadLimit: root.loadLimit
    }
    ScopeStore {
        id: scopeStore
        active: root.active
        loadLimit: root.loadLimit
    }

    // Each time the page comes into sight: where new titles come from is asked for again (a load
    // that failed, or a change made elsewhere, is seen; the store keeps to one request at a
    // time). The downloads list the client holds is taken when results are on screen
    // (`standingWanted`), so a result already in Downloads never offers a second add while the
    // next list is awaited.
    property bool shownBefore: false
    function whenShown() {
        if (!active) {
            return
        }
        findStore.load()
        if (!(sheetSlot.item !== null && sheetSlot.item.visible)) {
            Qt.callLater(giveKeyboardBack)
        }
    }
    onActiveChanged: whenShown()
    Connections {
        target: apiClient
        function onAuthTokenChanged() {
            if (String(apiClient.authToken || "") === "") {
                root.lastFocus = null           // nothing of a session that ended
            }
        }
    }
    Component.onCompleted: whenShown()
    // The client keeps its last list across a sign-out and a change of server, so what it holds
    // is this sign-in's only once the frame has heard a list in it. Before that nothing is taken:
    // the list's own news, which the Downloads store takes by itself, brings this sign-in's.
    function takeDownloads() {
        if (frame !== null && frame.downloadsHeard === true) {
            downloadsStore.take()
        }
    }

    // The keyboard goes to the field the first time the page is shown. Coming back (from
    // Downloads, a review or a title), the control inside the page that had it gets it back;
    // the field only when none did, or that control has gone.
    property Item lastFocus: null
    function inside(item) {
        for (var up = item; up !== null && up !== undefined; up = up.parent) {
            if (up === root) return true
        }
        return false
    }
    Connections {
        target: root.Window.window
        function onActiveFocusItemChanged() {
            var holder = root.Window.window ? root.Window.window.activeFocusItem : null
            // While the page is being hidden the keyboard passes through what holds the
            // control (hidden by then): that is not a control to give it back to.
            if (holder !== null && holder !== root && holder.visible && root.active && root.inside(holder)) {
                root.lastFocus = holder
            }
        }
    }
    function giveKeyboardBack() {
        var back = shownBefore ? lastFocus : null
        shownBefore = true
        if (back !== null && inside(back) && back.visible && back.enabled) {
            back.forceActiveFocus(Qt.TabFocusReason)
        } else {
            field.takeKeyboard()
        }
    }
    // The stack gives the keyboard to the page itself when it comes back on top, after the page
    // was shown: it is passed on to the control that had it.
    onActiveFocusChanged: if (activeFocus && active && shownBefore) Qt.callLater(giveKeyboardBack)
    // The field follows the words when they change other than by typing (a sign-out empties them).
    Connections {
        target: searchStore
        function onQueryChanged() {
            if (input.text !== searchStore.query) {
                input.text = searchStore.query
            }
        }
    }
    // The sheet's add was taken on: the row takes its id, and a notice says what was asked for.
    Connections {
        target: scopeStore
        function onAdded(rowKey, intentId, words) {
            searchStore.noteAdded(rowKey, intentId)
            if (String(words || "") !== "") {
                root.toast(words, "", ({}))
            }
        }
    }

    // ---- the rows' adds: one request each, kept by the page ----

    property var asks: ({})
    property int asksMade: 0
    function askOf(key) {
        return asksMade >= 0 && asks[key] !== undefined ? asks[key] : null
    }
    function askFor(key) {
        var ask = askOf(key)
        if (ask === null) {
            ask = askComponent.createObject(root, { rowKey: key, limit: askLimit })
            var all = asks
            all[key] = ask
            asks = all
            asksMade += 1
        }
        return ask
    }
    Component {
        id: askComponent
        Ask {
            id: rowAsk
            property string rowKey: ""
            failWords: searchStore.addFailWords
            onFinished: function(ok, result) { searchStore.addEnded(rowAsk.rowKey, ok, result) }
        }
    }
    function add(key) {
        var ask = askFor(key)
        if (ask.busy) {
            return false
        }
        var keeper = searchStore
        return ask.run(function() { keeper.add(key, ask.ticket) })
    }

    // ---- what a row's press opens ----

    function rowPressed(key, id) {
        var row = searchStore.rowOf(key)
        if (row === null) {
            return
        }
        if (id === "add") {
            add(key)
        } else if (id === "choose") {
            openSheet(key)
        } else if (!stackView) {
            return
        } else if (id === "downloads") {
            // With no id of its own (an answer that could not be tied to this row), Downloads
            // opens on no download in particular rather than on one it cannot find. A download
            // the list does not hold yet was just asked for: Downloads says it is being set up.
            var downloadId = String(row.downloadId || "")
            if (downloadId === "") {
                stackView.push(progressPage, { stackView: stackView })
            } else {
                stackView.push(progressPage, { stackView: stackView, focusIntentId: downloadId,
                                               justAsked: downloadsStore.rows.indexOfKey(downloadId) < 0 })
            }
        } else if (id === "review") {
            stackView.push(reviewPage, { stackView: stackView, releaseId: String(row.releaseId),
                                         subscriptionId: String(row.subscriptionId) })
        } else if (id === "open") {
            stackView.push(detailsPage, { mediaId: String(row.mediaItemId), stackView: stackView })
        }
    }
    // The sheet is opened and closed through its store only.
    function openSheet(key) {
        var item = searchStore.itemOf(key)
        if (item === null) {
            return
        }
        var kind = searchStore.kindOfResult(key)
        scopeStore.open(kind, item, searchStore.sourceForScope(kind), searchStore.sourceOptions(kind), key)
        sheetSlot.active = true
    }
    Loader {
        id: sheetSlot
        active: false
        sourceComponent: AddSheet {
            store: scopeStore
            askLimit: root.askLimit
            onSettingsWanted: root.openPlace("settings")
            onAddOnsWanted: root.openPlace("extensions")
        }
    }

    // ---- the rows: built ten at once, then ten a frame, for every answer ----

    readonly property int buildStep: 10
    property int built: buildStep
    readonly property int rowCount: searchStore.rows.count
    // The store gives `results` a new list each time it takes an answer (and when it drops
    // them), before the rows follow: the rows of each answer start from ten again. Rows already
    // built stay built.
    readonly property var answerShown: searchStore.results
    onAnswerShownChanged: built = buildStep
    FrameAnimation {
        running: root.built < root.rowCount
        onTriggered: root.built += root.buildStep
    }
    // Bumped when rows come, go or are built, so that each looks up its neighbours again: at
    // most once a frame, however many rows came in it.
    property int links: 0
    property bool linksDue: false
    function relink() { linksDue = true }
    FrameAnimation {
        running: root.linksDue
        onTriggered: {
            root.linksDue = false
            root.links += 1
        }
    }
    function rowAt(i) {
        var holder = i >= 0 ? rowRepeater.itemAt(i) : null
        return holder !== null ? holder.row : null
    }

    // ---- what is drawn ----

    readonly property string searchState: searchStore.searchState
    readonly property bool failedState: searchState === "failed" || searchState === "tooLong"
    readonly property bool hasRows: rowCount > 0
    readonly property string countText: searchStore.countWords !== "" ? searchStore.countWords
                                       : hasRows && searchState === "short" ? searchStore.stateWords : ""
    readonly property bool showMessage: !hasRows && ["empty", "short", "first", "nothing"].indexOf(searchState) >= 0
    property bool failDetailsOpen: false
    property bool noteDetailsOpen: false
    readonly property string serverWords: searchStore.stateServerWords
    onServerWordsChanged: failDetailsOpen = false
    readonly property string noteDetail: searchStore.noteDetailWords
    onNoteDetailChanged: noteDetailsOpen = false
    // Too narrow for the field, the kind and "Search in" on one line: "Search in" goes to the end
    // of the count line, and the field takes the room left beside the kind.
    readonly property bool narrowTop: body.width < 600 + 16 + kinds.width + 24 + searchIn.implicitWidth
    readonly property color orangeInk: "#FFB340"
    // The Settings store turns a save away before its record is in and while the record is held
    // (a save or a switch out, or the record behind). The line is busy only while something it
    // waits on is out: a save, a switch, or the record's load. With nothing out (a load that
    // failed or was given up on) it waits for nothing, and a press asks for the record again.
    readonly property bool recordRefused: !findStore.loaded || findStore.recordBusy
    readonly property bool recordOut: findStore.saving || findStore.switching > 0 || findStore.loadTicket !== 0

    Flickable {
        id: flick
        objectName: "findScroller"
        anchors.fill: parent
        contentWidth: width
        contentHeight: body.y + body.height + 48
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
            id: body
            x: Tokens.margin
            y: 26
            width: Math.max(0, Math.min(Tokens.contentW, flick.width - 2 * Tokens.margin))
            spacing: 0

            Txt {
                objectName: "findHeadline"
                width: parent.width
                text: root.pageTitle
                font.pixelSize: 28; font.weight: Font.Bold; font.letterSpacing: -0.4
            }

            // Where new titles of the kind shown come from.
            Item { visible: where.visible; width: 1; height: visible ? 6 : 0 }
            WhereLine {
                id: where
                objectName: "findWhere"
                visible: searchStore.whereShown
                width: parent.width
                height: visible ? implicitHeight : 0
                words: searchStore.whereWords
                tone: searchStore.whereTone
                action: searchStore.whereAction
                actionWords: searchStore.whereActionWords
                options: searchStore.changeOptions
                value: searchStore.changeValue
                saving: searchStore.kind === "series" ? findStore.seriesSaving
                      : searchStore.kind === "anime" ? findStore.animeSaving : findStore.movieSaving
                held: root.recordRefused && root.recordOut
                unready: root.recordRefused && !root.recordOut
                onPicked: function(value) { findStore.setRoute(searchStore.kind, value) }
                onAddOnsWanted: root.openPlace("extensions")
                onRecordWanted: findStore.load()
            }

            // The field, the kind and, when more than one add-on can search, "Search in".
            Item { width: 1; height: 22 }
            Item {
                id: searchRow
                width: parent.width; height: 44

                Item {
                    id: field
                    objectName: "findField"
                    width: root.narrowTop ? Math.max(160, parent.width - kinds.width - 16) : 600
                    height: 44
                    readonly property bool focused: input.activeFocus
                    // For Up from the first row: the keyboard comes back here.
                    function takeKeyboard() {
                        input.forceActiveFocus(Qt.TabFocusReason)
                        return true
                    }
                    Rectangle {   // focus ring, outside the field
                        anchors.fill: parent; anchors.margins: -3; radius: Tokens.rGroup + 3
                        color: "transparent"; border.width: 3; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.45)
                        opacity: field.focused ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
                    }
                    Rectangle {
                        anchors.fill: parent; radius: Tokens.rGroup
                        color: field.focused ? Qt.rgba(0, 0, 0, 0.34) : fieldHover.hovered ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(1, 1, 1, 0.08)
                        border.width: 1
                        border.color: field.focused ? Tokens.accent : Qt.rgba(1, 1, 1, 0.10)
                        Behavior on color { ColorAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
                    }
                    Icon {
                        x: 15; anchors.verticalCenter: parent.verticalCenter
                        name: "search"; size: 17; strokeWidth: 2.0; color: Tokens.text2
                    }
                    HoverHandler { id: fieldHover; cursorShape: Qt.IBeamCursor }
                    // A click anywhere in the box, not only on the words, puts the keyboard in it;
                    // never taken from the words themselves, which need the press to place the cursor.
                    TapHandler {
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        grabPermissions: PointerHandler.CanTakeOverFromHandlersOfDifferentType | PointerHandler.ApprovesTakeOverByAnything
                        onTapped: input.forceActiveFocus()
                    }
                    TextInput {
                        id: input
                        objectName: "findInput"
                        x: 44; anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, ends.x - 12 - x)
                        color: Tokens.text; renderType: Tokens.textRender
                        font.family: Tokens.fontFamily; font.pixelSize: Tokens.fsHeadline
                        selectionColor: Tokens.accent; selectedTextColor: "white"
                        clip: true
                        activeFocusOnTab: true
                        Accessible.role: Accessible.EditableText
                        Accessible.name: searchStore.placeholderWords
                        onTextEdited: searchStore.setQuery(text)
                        onAccepted: searchStore.searchNow()
                        // Escape empties the field when it holds words, as the clear x does.
                        Keys.onEscapePressed: function(event) {
                            event.accepted = text !== ""
                            if (event.accepted) clearX.clear()
                        }
                        // Down goes to the first result.
                        Keys.onDownPressed: function(event) {
                            var first = root.rowAt(0)
                            event.accepted = first !== null && first.takeKeyboard("")
                        }
                    }
                    Txt {
                        objectName: "findPlaceholder"
                        visible: input.text === ""
                        x: input.x; anchors.verticalCenter: parent.verticalCenter
                        width: input.width
                        text: searchStore.placeholderWords
                        color: Tokens.text3; font.pixelSize: Tokens.fsHeadline
                    }
                    // The spinner whenever the count line says "Searching" (the typing pause too),
                    // and the clear x.
                    Row {
                        id: ends
                        anchors.right: parent.right; anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10
                        Spinner {
                            objectName: "findSpinner"
                            visible: searchStore.searching || root.searchState === "first" || root.searchState === "again"
                            running: visible
                            size: 16; color: Tokens.text2
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Item {
                            id: clearX
                            objectName: "findClear"
                            visible: input.text !== ""
                            width: 18; height: 18
                            anchors.verticalCenter: parent.verticalCenter
                            Accessible.role: Accessible.Button
                            Accessible.name: "Clear"
                            Accessible.onPressAction: clearX.clear()
                            function clear() {
                                input.text = ""
                                searchStore.setQuery("")
                                input.forceActiveFocus()
                            }
                            Rectangle {
                                anchors.fill: parent; radius: 9
                                color: clearTap.pressed ? Qt.rgba(1, 1, 1, 0.32) : Qt.rgba(1, 1, 1, 0.20)
                                Icon { anchors.centerIn: parent; name: "close"; size: 10; strokeWidth: 2.6; color: Qt.rgba(0.05, 0.055, 0.07, 0.95) }
                            }
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            TapHandler { id: clearTap; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: clearX.clear() }
                        }
                    }
                }
                Segmented {
                    id: kinds
                    objectName: "findKinds"
                    x: field.width + 16
                    segH: 44; padH: 16
                    label: "Kind"
                    options: searchStore.kindTabs.map(function(one) { return one.text })
                    index: searchStore.kindTabs.map(function(one) { return one.id }).indexOf(searchStore.kind)
                    onPicked: function(i) {
                        if (i >= 0 && i < searchStore.kindTabs.length) searchStore.setKind(searchStore.kindTabs[i].id)
                    }
                }
                // At the right of the row, or at the end of the count line in a narrow window.
                SearchInMenu {
                    id: searchIn
                    objectName: "findSearchIn"
                    parent: root.narrowTop ? countRow : searchRow
                    visible: searchStore.searchInShown
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    words: searchStore.searchInWords
                    options: searchStore.searchInOptions
                    onPicked: function(id, wanted) { searchStore.setPicked(id, wanted) }
                }
            }

            // The count line: "6 results for “lantern”", or "Searching for “lanterns”…".
            Item {
                visible: countRow.visible
                width: 1; height: visible ? 22 : 0
            }
            // Its showing follows the store, never "Search in" inside it, so "Search in" stays
            // there after "Nothing found" and after a failure.
            Item {
                id: countRow
                visible: root.countText !== "" || (root.narrowTop && searchStore.searchInShown && searchStore.query.trim() !== "")
                width: parent.width; height: visible ? 24 : 0
                Txt {
                    objectName: "findCount"
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, parent.width - (root.narrowTop && searchStore.searchInShown ? searchIn.width + 12 : 0))
                    text: root.countText
                    font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold; color: Tokens.text2
                }
            }
            // After 8 seconds, quietly: an add-on can be slow.
            Item {
                visible: searchStore.slowWords !== "" && root.hasRows
                width: parent.width; height: visible ? slowLine.implicitHeight + 4 : 0
                Txt {
                    id: slowLine
                    objectName: "findSlow"
                    width: parent.width
                    text: searchStore.slowWords
                    font.pixelSize: Tokens.fsSmall; color: Tokens.text3
                }
            }

            // The search failed, or took too long: red, with the reason and "Try again". Any rows
            // already shown stay under it, dimmed.
            Item { visible: root.failedState; width: 1; height: visible ? 16 : 0 }
            Loader {
                active: root.failedState
                visible: active
                width: parent.width
                sourceComponent: Rectangle {
                    objectName: "findFailed"
                    width: body.width
                    height: 52 + (root.failDetailsOpen ? serverLine.implicitHeight + 12 : 0)
                    radius: Tokens.rGroup
                    color: Qt.rgba(1, 0.27, 0.23, 0.08); border.width: 1; border.color: Qt.rgba(1, 0.27, 0.23, 0.26)
                    Icon {
                        id: failMark
                        x: 16; y: 26 - height / 2
                        name: "warning"; size: 17; strokeWidth: 2.1; color: Tokens.redText
                    }
                    Txt {
                        id: failWords
                        objectName: "findFailedWords"
                        x: failMark.x + failMark.width + 10; y: 26 - height / 2
                        width: Math.min(implicitWidth, failButtons.x - x - 16)
                        text: searchStore.stateWords; font.pixelSize: Tokens.fsBody; font.weight: Font.DemiBold; color: Tokens.redText
                    }
                    Txt {
                        objectName: "findFailedReason"
                        x: failWords.x + failWords.width + 10; y: failWords.y + failWords.baselineOffset - baselineOffset
                        width: Math.max(0, failButtons.x - x - 16)
                        text: searchStore.stateDetailWords; font.pixelSize: Tokens.fsControl; color: Tokens.text2
                    }
                    Row {
                        id: failButtons
                        anchors.right: parent.right; anchors.rightMargin: 12
                        y: 26 - height / 2
                        spacing: 8
                        Btn {
                            objectName: "findFailedDetails"
                            visible: root.serverWords !== ""
                            variant: "quiet"; size: "small"; text: "Details"
                            anchors.verticalCenter: parent.verticalCenter
                            onClicked: root.failDetailsOpen = !root.failDetailsOpen
                        }
                        Btn {
                            objectName: "findRetry"
                            visible: searchStore.canRetrySearch
                            text: "Try again"; icon: "refresh"
                            anchors.verticalCenter: parent.verticalCenter
                            onClicked: searchStore.retrySearch()
                        }
                    }
                    Txt {
                        id: serverLine
                        objectName: "findFailedServer"
                        visible: root.failDetailsOpen
                        x: failWords.x; y: 46
                        width: parent.width - x - 16
                        text: root.serverWords; font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                        wrapMode: Text.WordWrap; elide: Text.ElideNone
                    }
                }
            }

            // One add-on or more could not search: orange, with what they said under "Details".
            // The note is about the answer shown: while a search for other words or another kind
            // is out it is not shown, so it never seems to be about the search not yet answered.
            Item { visible: noteSlot.visible; width: 1; height: visible ? 6 : 0 }
            Loader {
                id: noteSlot
                readonly property bool ownOut: searchStore.searching && searchStore.askedQuery === searchStore.shownQuery
                                               && searchStore.askedKind === searchStore.shownKind
                active: searchStore.noteWords !== "" && !root.failedState && (!searchStore.searching || ownOut)
                visible: active
                width: parent.width
                sourceComponent: Rectangle {
                    objectName: "findNote"
                    width: body.width
                    height: 48 + (root.noteDetailsOpen ? noteLine.implicitHeight + 10 : 0)
                    radius: Tokens.rGroup
                    color: Qt.rgba(1, 0.62, 0.04, 0.07); border.width: 1; border.color: Qt.rgba(1, 0.62, 0.04, 0.26)
                    Icon {
                        id: noteMark
                        x: 18; y: 24 - height / 2
                        name: "warning"; size: 17; strokeWidth: 2.1; color: root.orangeInk
                    }
                    Txt {
                        objectName: "findNoteWords"
                        x: noteMark.x + noteMark.width + 10; y: 24 - height / 2
                        width: Math.max(0, noteButtons.x - x - 16)
                        text: searchStore.noteWords
                        font.pixelSize: Tokens.fsBody; font.weight: Font.DemiBold; color: root.orangeInk
                    }
                    Row {
                        id: noteButtons
                        anchors.right: parent.right; anchors.rightMargin: 18
                        y: 24 - height / 2
                        spacing: 8
                        Btn {
                            objectName: "findNoteDetails"
                            visible: root.noteDetail !== ""
                            anchors.verticalCenter: parent.verticalCenter
                            variant: "quiet"; size: "small"; text: "Details"
                            onClicked: root.noteDetailsOpen = !root.noteDetailsOpen
                        }
                        // Nothing came back because an add-on could not search: trying again may
                        // help. Busy while that search is out; a press then does nothing.
                        Btn {
                            objectName: "findNoteRetry"
                            visible: !root.hasRows && (searchStore.searching || searchStore.canRetrySearch)
                            anchors.verticalCenter: parent.verticalCenter
                            size: "small"; text: "Try again"; icon: "refresh"
                            busy: noteSlot.ownOut
                            onClicked: if (!busy && searchStore.canRetrySearch) searchStore.retrySearch()
                        }
                    }
                    Txt {
                        id: noteLine
                        objectName: "findNoteDetailWords"
                        visible: root.noteDetailsOpen
                        x: noteMark.x + noteMark.width + 10; y: 42
                        width: parent.width - x - 18
                        text: root.noteDetail; font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                        wrapMode: Text.WordWrap; elide: Text.ElideNone
                    }
                }
            }

            // Nothing typed, too short, the first search, nothing found: said where the results go.
            Loader {
                active: root.showMessage
                visible: active
                width: parent.width
                sourceComponent: Item {
                    readonly property bool first: root.searchState === "empty"
                    // The first state stands in the middle of what is left of the page.
                    readonly property real lead: first ? Math.max(48, Math.round((flick.height - body.y - searchRow.y - 44 - message.height) / 2) - 40) : 24
                    width: body.width
                    height: lead + message.height
                    Column {
                        id: message
                        y: parent.lead
                        width: parent.width
                        spacing: 0
                        Rectangle {
                            objectName: "findEmptyMark"
                            visible: parent.parent.first
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 56; height: visible ? 56 : 0; radius: 28
                            color: Qt.rgba(1, 1, 1, 0.06); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.08)
                            Icon { anchors.centerIn: parent; name: "search"; size: 24; strokeWidth: 1.9; color: Tokens.text3 }
                        }
                        Item { visible: parent.parent.first; width: 1; height: visible ? 16 : 0 }
                        Txt {
                            objectName: "findStateWords"
                            readonly property bool strong: root.searchState === "nothing"
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.min(460, parent.width)
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.15
                            text: searchStore.stateWords
                            font.pixelSize: strong ? Tokens.fsHeadline : Tokens.fsBody
                            font.weight: strong ? Font.DemiBold : Font.Normal
                            color: strong ? Tokens.text : Tokens.text2
                        }
                        Item { visible: detail.visible; width: 1; height: visible ? 6 : 0 }
                        Txt {
                            id: detail
                            objectName: "findStateDetail"
                            visible: text !== ""
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.min(460, parent.width)
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap; elide: Text.ElideNone
                            text: searchStore.stateDetailWords
                            font.pixelSize: Tokens.fsControl; color: Tokens.text2
                        }
                        Item { visible: slowFirst.visible; width: 1; height: visible ? 6 : 0 }
                        Txt {
                            id: slowFirst
                            objectName: "findSlow"
                            visible: searchStore.slowWords !== ""
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: searchStore.slowWords
                            font.pixelSize: Tokens.fsSmall; color: Tokens.text3
                        }
                    }
                }
            }

            // The results. A new search keeps them, dimmed, until its answer comes.
            Item { visible: rowsGroup.visible; width: 1; height: visible ? (root.countText !== "" || countRow.visible ? 6 : 16) : 0 }
            Group {
                id: rowsGroup
                objectName: "findRows"
                visible: root.hasRows
                width: parent.width
                opacity: searchStore.dimmed ? 0.55 : 1
                Behavior on opacity { NumberAnimation { duration: Tokens.dState; easing.type: Tokens.ease } }
                Repeater {
                    id: rowRepeater
                    model: searchStore.rows
                    onItemAdded: root.relink()
                    onItemRemoved: root.relink()
                    Item {
                        id: holder
                        required property int index
                        required property var model
                        readonly property string rowKey: String(model.key)
                        readonly property Item row: slot.item
                        width: rowsGroup.width
                        // A row not built yet holds a row's room, so the page does not jump.
                        height: slot.item !== null ? slot.item.height : 88
                        readonly property bool due: index < root.built
                        onDueChanged: if (due) slot.active = true
                        Component.onCompleted: if (due) slot.active = true
                        Loader {
                            id: slot
                            active: false
                            width: holder.width
                            onLoaded: root.relink()
                            sourceComponent: ResultRow {
                                objectName: "resultRow"
                                width: holder.width
                                rowKey: holder.rowKey
                                title: holder.model.title
                                yearWords: holder.model.yearWords
                                kindWords: holder.model.kindWords
                                foundWords: holder.model.foundWords
                                about: holder.model.about
                                posterUrl: holder.model.posterUrl
                                asked: holder.model.asked === true
                                pill: holder.model.pill !== "" ? holder.model.pill : "other"
                                pillWords: holder.model.pillWords
                                standingWords: holder.model.standingWords
                                sentenceTone: holder.model.sentenceTone
                                buttons: holder.model.buttons
                                errorWords: holder.model.errorWords
                                reasonWords: holder.model.reasonWords
                                detailWords: holder.model.detailWords
                                canRetry: holder.model.canAdd === true
                                last: holder.index === root.rowCount - 1
                                above: { root.links; return holder.index > 0 ? root.rowAt(holder.index - 1) : field }
                                below: { root.links; return root.rowAt(holder.index + 1) }
                                onPressed: function(id) { root.rowPressed(holder.rowKey, id) }
                                onRetryPressed: root.add(holder.rowKey)
                            }
                        }
                    }
                }
            }
        }
    }
}
