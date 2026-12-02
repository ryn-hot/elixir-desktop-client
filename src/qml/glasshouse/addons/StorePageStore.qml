import QtQuick
import Elixir 1.0
import "../settings" as Settings
import "../Plain.js" as Plain

// The add-on store's page asks the server only while it is in sight, one request of a kind at a
// time, each with a limit. It reads the store's settings to know whether the store can be
// searched, searches when it can, and keeps its own rows in three keyed lists, so an answer
// changes rows in place and builds none anew. A refusal of the server is said once, and nothing
// is asked after it until Check again.
//
// What it asks, and when:
//   - the store's settings, when the page first comes into sight, every 5 seconds while it is
//     loading or connecting and every 20 seconds otherwise, once each time it comes back into
//     sight, and on "Check again". The person the client takes for the owner is asked by the
//     client's poll; anyone else by one plain read, so that the server's refusal decides;
//   - once the settings were first judged: the install under way (a turn later, through the
//     install's store, for the owner only), the list of installed add-ons only when the client
//     holds none (asked again with a later answer in sight until one read of it worked), and
//     the search when the store can be searched;
//   - the search: a start after a pause in the typing, at once for a tag or Enter; its reads a
//     quarter of a second after the first answer, every second while the store is still
//     checking, every 25 seconds once it is ready. A search wanted while one is out goes when
//     that one has ended. A start the person did not ask for (the store's own, after a search
//     ran out, was replaced or held none) goes no sooner than a second after the last start, and
//     after three such starts in a row that gave no search of its own the store stops and says
//     the search failed, with Try again;
//   - a developer's file, when the person asks for its check. A check pressed while the client
//     reads the install waits for that read to end (15 seconds at most), then goes.
// Nothing is sent from inside a signal of the client: a timer, a turn later, or the end of a
// request sends it. Nothing is asked out of sight.
//
// What the client empties (at a sign-out, a change of server or of person, or a save in Settings
// that failed) is never taken as an answer: the store starts anew when it is in sight, and marks
// what it holds as old when it is not, to start anew when it comes back.
//
// The page sets `text`, `installs`, `filter` and `active`, and calls:
//     checkAgain()                     "Check again", "Try again" under the loading notice
//     typed(words), searchNow(), pickTag(i), tryAgain(), moreResults(), showStoreOrder(), showAll()
//     rowOf(id), aboutOf(id), requestOf(id)
//     checkFile(words), fileEdited(), dropFile(), fileHanded() (after "Install")
//     installRefused(kind)             (also heard by itself from the install's store)
//     letGo()                          when the page goes
Item {
    id: root
    visible: false
    objectName: "storePageStore"

    // Told whenever what the store held is gone: the page closes its own sheets on it.
    signal startedAnew()
    // Told after the rows were taken or worked out again: what a row offers may have changed.
    signal rowsTold()

    // ---- handed in by the page ----

    // The words. The page hands in its own; a store on its own makes one.
    property StoreText text: StoreText {}
    // The frame's install store, or null (then the catalogue alone decides each row's state).
    property var installs: null
    // In sight and signed in.
    property bool active: false
    // No new search while the install sheet is open or an install is choosing where to go: a new
    // search empties where an install can go. Reads of the held search go on.
    property bool holdSearch: installs !== null && installs !== undefined
                              && (installs.sheetOpen === true || String(installs.state) === "choosing")
    // { kind, capability, label }: which of the server's own add-ons to show.
    property var filter: ({ kind: "", capability: "", label: "" })
    readonly property bool filterActive: filterKind() !== "" || filterCapability() !== ""

    // ---- what the page shows ----

    // "" before the first sight; then loading | failed | notOwner | ownerNotTold | notSetUp |
    // notConnected | connecting | couldNotConnect | ready | signedOut.
    property string state: ""
    // The client emptied the store's settings while the page was out of sight: what is held is
    // old, and the store starts anew when it comes back into sight.
    property bool stale: false
    // Before the first answer, a guess of the panel, from the person's role.
    readonly property string guess: {
        var role = apiClient ? String(apiClient.homeRole || "") : ""
        return role !== "" && role !== "owner" ? "notOwner" : ""
    }
    // Whole minutes until the store tries to connect again; -1 when the server gave no time.
    property int retryMinutes: -1
    // The last judgement found the store stopped or failed: the page says "could not connect
    // yet" by it, and it stands until the next judgement.
    property bool runtimeDown: false
    // The message of a first settings read that did not work, for the loading notice.
    property string failure: ""
    // Under the orange panel's "Check again" when its read did not work for another reason.
    property string checkWords: ""

    // The three groups of rows, each keyed by the add-on's id. Every field is ready to show:
    //   id, name, by, line          the id, the name, "by <publisher>" and its one line
    //   icon, tone                  the tile's icon and the name of its colour in Tokens ("" for a
    //                               lettered tile), letter (the lettered tile's letter)
    //   state                       install | installed | installing | waiting | setUp (a set
    //                               from a list that the server has got and not set up yet)
    //   canInstall, canOpen         the row's button may install it; the row opens its page
    //   isSet                       it stands for a set of add-ons
    //   source                      elixir | list | store
    KeyedListModel {
        id: elixirList
        keyFields: ["id"]
        fields: ["id", "name", "by", "line", "icon", "tone", "letter", "state", "canInstall", "canOpen", "isSet", "source"]
    }
    KeyedListModel {
        id: listList
        keyFields: ["id"]
        fields: ["id", "name", "by", "line", "icon", "tone", "letter", "state", "canInstall", "canOpen", "isSet", "source"]
    }
    KeyedListModel {
        id: otherList
        keyFields: ["id"]
        fields: ["id", "name", "by", "line", "icon", "tone", "letter", "state", "canInstall", "canOpen", "isSet", "source"]
    }
    readonly property alias elixirRows: elixirList
    readonly property alias listRows: listList
    readonly property alias otherRows: otherList
    property int elixirCount: 0
    property int listCount: 0
    property int otherCount: 0
    // The filter leaves none of the server's own add-ons.
    readonly property bool filterNothing: filterActive && judged(state) && elixirCount + listCount === 0

    // The search, as the person typed and chose it.
    property string query: ""
    property int tagIndex: 0                 // 0 All, 1 Movies, 2 TV shows, 3 Anime, 4 Live
    property bool tooLong: false             // more than 256 bytes: nothing can be sent
    // "" | searching | shown | nothing | failed | tooLong
    property string searchState: ""
    property string searchWords: ""          // the red line's words while failed
    // The rows from other people belong to a search that is no longer the client's own and
    // fresh: they offer no install.
    property bool dimmed: false
    property string nextCursor: ""
    property bool orderLink: false           // "Show in the store's order" is offered
    readonly property bool moreResultsShown: ownQueryId !== "" && nextCursor !== "" && searchTicket === 0
                                             && (ownPhase === "ready" || ownPhase === "unavailable")
                                             && query.trim() === String(shownFor.text) && tagIndex === shownFor.tag

    // The developer's file: "" | waiting | checking | shown | failed | expired.
    property string fileState: ""
    property string fileWords: ""
    property var filePreview: ({})
    property bool fileSlow: false

    // ---- the requests out; 0 when none ----
    property double settingsTicket: 0
    property double searchTicket: 0
    property double catalogueTicket: 0
    property double fileTicket: 0
    // What sent the read that is out: first | clock | sight | check | afterSearch; and the
    // search's: start | more | poll.
    property string settingsKind: ""
    property string searchKind: ""
    readonly property bool checking: settingsTicket !== 0 && settingsKind === "check"

    // ---- the search this store started ----
    property string ownQueryId: ""           // "" when the client holds none of this store's own
    property string ownPhase: ""             // its phase: checking | ready | unavailable
    property var asked: ({ text: "", tag: -1, cursor: "" })
    property var shownFor: ({ text: "", tag: -1 })
    property bool searchOwed: false          // a start is wanted, and goes when it may
    // The start owed was asked by the person (typed words, Enter, a tag, More results, Try
    // again): it goes at once. Any other goes no sooner than `startGap` after the last start.
    property bool personOwed: false
    property bool startByPerson: false       // the start out was the person's
    property double lastStartAt: -1          // when the last start went out, by `now`
    // Starts in a row that gave the store no search of its own; the last person's start begins
    // the count anew. At `ownlessLimit` the store stops and says the search failed.
    property int ownlessStarts: 0
    // Replaced once and searched again by itself; kept until the words or the tag change, or
    // "Try again", so a second replace is said.
    property bool replacedOnce: false
    property int pollsDone: 0
    property bool searchFailed: false

    // ---- how long things are waited for, and how often. Tests shorten them or swap the clock ----
    property int readLimit: 30000            // the settings and the list of add-ons
    property int searchLimit: 45000          // a start with its first read
    property int fileLimit: 160000           // a developer's file: the client allows 150 seconds
    property int fileWaitLimit: 15000        // a file's check waiting for the install read
    property int fileSlowAfter: 10000
    property int pauseMs: 400
    property int quickPauseMs: 150
    property int connectingEvery: 5000
    property int settingsEvery: 20000
    property int firstPollAfter: 250
    property int checkingEvery: 1000
    property int readyEvery: 25000
    property int startGap: 1000              // between starts the store owes itself
    property int ownlessLimit: 3
    property var now: function() { return Date.now() }

    // ---- what the store remembers ----
    property bool started: false
    property bool released: false
    // id -> the plain facts "About this add-on" and an install need; filled from copies only.
    property var kept: ({})
    property var lastIds: []                 // the ids of the previous answer of the own search
    property var lostSettings: []            // settings reads given up on, whose end may still come
    property bool readPending: false
    property bool kickPending: false
    property bool lookPending: false
    property bool patchPending: false
    property bool filePending: false
    property bool ownFetch: false            // the store's own plain read is emptying the settings
    property bool catalogueRead: false       // a read of the list of installed add-ons worked
    property string fileHeld: ""             // a pasted file waiting for the install read to end

    // The client's own words for a request it turned away while a sign-in, a profile or a server
    // changes.
    readonly property var changeWords: ["Sign-out is in progress.", "Profile selection is in progress.", "Signed out.",
                                        "Server changed.", "Profile changed."]
    readonly property string replacedSaid: "Marketplace search was replaced, expired, stopped or is busy. Retry the search."
    readonly property string notConnectedSaid: "Protected marketplace search is not connected."
    readonly property var tagNames: ["", "movies", "tv", "anime", "live"]

    // ---- small helpers ----

    function words(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    function signedIn() {
        return words(apiClient.authToken) !== ""
    }
    // A plain copy of what the client hands out: never a window onto its next answer.
    function copied(value, fallback) {
        if (value === undefined || value === null) {
            return fallback
        }
        return JSON.parse(JSON.stringify(value))
    }
    function isEmptyMap(value) {
        return value === undefined || value === null || typeof value !== "object" || Object.keys(value).length === 0
    }
    // A list from the client is read by its length and index.
    function holds(list, name) {
        var given = text.addons.listOf(list)
        for (var i = 0; i < given.length; ++i) {
            if (String(given[i]) === name) {
                return true
            }
        }
        return false
    }
    function judged(value) {
        return value === "notSetUp" || value === "notConnected" || value === "connecting" || value === "couldNotConnect"
            || value === "ready"
    }
    function filterKind() {
        return filter ? words(filter.kind) : ""
    }
    function filterCapability() {
        return filter ? words(filter.capability) : ""
    }
    function tagsOf(index) {
        var name = index > 0 && index < tagNames.length ? tagNames[index] : ""
        return name === "" ? [] : [name]
    }
    // The client's own test of the owner, word for word: it polls the settings only for them.
    function clientCallsOwner() {
        var caps = apiClient.capabilities
        return words(apiClient.homeRole) === "owner" && words(apiClient.activeProfileType) === "account"
            && holds(caps, "settings_manage") && holds(caps, "extensions_manage") && holds(caps, "server_admin")
    }

    // ---- starting, coming back, starting anew ----

    onActiveChanged: {
        if (!active || released) {
            return
        }
        if (!started) {
            start()
        } else {
            sight()
        }
    }
    Component.onCompleted: if (active) start()
    onFilterChanged: if (judged(state)) takeLocal()
    onHoldSearchChanged: if (!holdSearch && searchOwed) kickSoon()

    // The first time the page is in sight: the store's settings alone.
    function start() {
        if (started || released) {
            return
        }
        started = true
        if (!signedIn()) {
            forget()
            return
        }
        state = "loading"
        readSettings("first")
    }

    // The page comes back into sight.
    function sight() {
        if (!started) {
            start()
            return
        }
        if (stale) {
            stale = false
            startAnew()
            return
        }
        if (state === "notOwner" || state === "ownerNotTold" || state === "signedOut" || state === "") {
            return
        }
        readSettings("sight")
        if (!judged(state)) {
            return
        }
        lookSoon()
        if (state === "ready" && ownQueryId === "" && !searchFailed) {
            searchOwed = true
        }
        if (searchOwed) {
            kickSoon()
        } else {
            startSearchClock(phaseInterval())
        }
        saySearch()
    }

    // Everything held is forgotten and the store reads again a turn later. The words typed and
    // the tag chosen stay: they are the person's.
    function startAnew() {
        if (!started || released || !signedIn()) {
            return
        }
        stale = false
        state = "loading"
        clearAll()
        startedAnew()
        if (!readPending) {
            readPending = true
            Qt.callLater(root.readFirst)
        }
    }
    function readFirst() {
        readPending = false
        if (active && state === "loading") {
            readSettings("first")
        }
    }

    // The server refused: nothing shown, nothing out, and nothing asked again (but "Check again"
    // for a server that cannot tell yet who runs it).
    function refuse(next) {
        state = next
        clearAll()
        startedAnew()
    }
    function installRefused(kind) {
        if (released || !started || state === "signedOut") {
            return
        }
        if (kind === "owner") {
            refuse("notOwner")
        } else if (kind === "setUp" || kind === "set-up") {
            refuse("ownerNotTold")
        }
    }

    // Signed out: everything stops, and later ends are let go.
    function forget() {
        state = "signedOut"
        stale = false
        clearAll()
        startedAnew()
    }

    function clearAll() {
        elixirList.clear()
        listList.clear()
        otherList.clear()
        elixirCount = 0
        listCount = 0
        otherCount = 0
        kept = ({})
        lastIds = []
        ownQueryId = ""
        ownPhase = ""
        asked = ({ text: "", tag: -1, cursor: "" })
        shownFor = ({ text: "", tag: -1 })
        nextCursor = ""
        orderLink = false
        searchWords = ""
        searchFailed = false
        searchOwed = false
        personOwed = false
        startByPerson = false
        ownlessStarts = 0
        replacedOnce = false
        pollsDone = 0
        dimmed = false
        checkWords = ""
        failure = ""
        retryMinutes = -1
        runtimeDown = false
        catalogueRead = false
        settingsTicket = 0
        searchTicket = 0
        catalogueTicket = 0
        lostSettings = []
        searchClock.stop()
        typingPause.stop()
        dropFile()
        saySearch()
    }

    // ---- the store's settings ----

    // One settings read, unless one is out, the page is out of sight, signed out, or the state
    // forbids it. Returns whether it was asked for.
    function readSettings(kind) {
        if (released || !started || settingsTicket !== 0 || !active || !signedIn()) {
            return false
        }
        if (state === "" || state === "notOwner" || state === "signedOut") {
            return false
        }
        if (state === "ownerNotTold" && kind !== "check") {
            return false
        }
        settingsKind = kind
        var owner = clientCallsOwner()
        var ticket = apiClient.beginRequestTicket()
        settingsTicket = ticket
        if (owner) {
            apiClient.pollMarketplaceSettings()
        } else {
            // The client's poll would send nothing for this person, and nobody would hear the
            // server's refusal: one plain read, which empties the held answer first.
            ownFetch = true
            apiClient.fetchMarketplaceSettings()
            ownFetch = false
        }
        apiClient.endRequestTicket(ticket)
        return true
    }

    // "Check again" and "Try again". A read already out answers the press: it is taken as the
    // press's own, so the button shows busy until it ends.
    function checkAgain() {
        if (released || state === "notOwner" || state === "signedOut") {
            return false
        }
        checkWords = ""
        var sent = readSettings("check")
        if (!sent && settingsTicket !== 0) {
            settingsKind = "check"
        }
        return sent
    }

    function settingsEnded(ok, result) {
        settingsTicket = 0
        // The clock counts from the end of the last read, so no clock read follows another by a
        // moment.
        if (settingsClock.running) {
            settingsClock.restart()
        }
        var message = Plain.firstMessage(result)
        if (result.cancelled === true || (!ok && changeWords.indexOf(message) >= 0)) {
            return
        }
        if (result.notSent === true) {
            // Another settings read or a save was out: the clock tries again.
            return
        }
        if (ok) {
            settingsWorked()
            return
        }
        var refused = Plain.storeRefusal(message)
        if (refused !== "") {
            refuse(refused === "owner" ? "notOwner" : "ownerNotTold")
            return
        }
        if (state === "loading" || state === "failed") {
            state = "failed"
            failure = message
        } else if (state === "ownerNotTold") {
            checkWords = text.addons.checkFailed(result)
        }
        // In a judged state the last judgement stands until the next read.
    }

    function settingsWorked() {
        if (released || state === "" || state === "notOwner" || state === "signedOut") {
            return
        }
        var verdict = judge(copied(apiClient.marketplaceSettings, ({})))
        if (verdict.state === "") {
            // Not a fresh answer: nothing changes.
            return
        }
        var before = state
        var first = !judged(before)
        failure = ""
        checkWords = ""
        retryMinutes = verdict.minutes
        runtimeDown = verdict.down
        state = verdict.state
        if (first) {
            lookSoon()
        }
        // The list of installed add-ons, when the client holds none, until one read of it has
        // worked: a first answer out of sight, or a read that failed, is made good by the next
        // answer in sight.
        if (!catalogueRead && text.addons.listOf(apiClient.extensionsInstalled).length === 0) {
            loadCatalogue()
        }
        if (first) {
            takeLocal()
        }
        patchStates()
        if (state === "ready" && before !== "ready") {
            if (ownQueryId === "") {
                searchOwed = true
                kick()
            } else {
                // A search held from before: what the client told of it while the store was not
                // ready was not taken. Take it now; when it ran out or was replaced, the search
                // is owed again. Otherwise its reads go on.
                searchTold()
                if (ownQueryId !== "") {
                    startSearchClock(phaseInterval())
                }
            }
        }
        saySearch()
    }

    // { state, minutes, down } of a plain copy of the settings answer; state "" for an answer
    // that is not fresh (the client's own "unknown", or an emptied one). The minutes are counted
    // by the words' one function, so this page and Settings say the same time.
    function judge(settings) {
        if (settings === null || typeof settings !== "object" || settings.runtime_fresh !== true) {
            return { state: "", minutes: -1, down: false }
        }
        var runtime = settings.runtime !== null && typeof settings.runtime === "object" ? settings.runtime : ({})
        var part = runtime.participation !== null && typeof runtime.participation === "object" ? runtime.participation : ({})
        var roles = part.applied_roles !== null && typeof part.applied_roles === "object" ? part.applied_roles : ({})
        var startup = settings.startup !== null && typeof settings.startup === "object" ? settings.startup : ({})
        var setup = settings.provider_setup !== null && typeof settings.provider_setup === "object" ? settings.provider_setup : null
        var chosen = settings.settings !== null && typeof settings.settings === "object" ? settings.settings : ({})
        var status = words(settings.runtime_status)
        if (status === "running" && settings.participation_applied === true && part.phase === "running"
                && roles.consumer === true) {
            return { state: "ready", minutes: -1, down: false }
        }
        if (startup.configured === false) {
            return { state: "notSetUp", minutes: -1, down: false }
        }
        if ((typeof chosen.revision === "number" && chosen.revision < 1)
                || (setup !== null && setup.schema_version === 1 && !(setup.enabled === true && setup.consent_current === true))) {
            return { state: "notConnected", minutes: -1, down: false }
        }
        var down = status === "failed" || status === "stopped"
        if (down && startup.retry_owner_present !== true) {
            return { state: "couldNotConnect", minutes: -1, down: true }
        }
        return { state: "connecting", minutes: text.retryMinutes(status, startup), down: down }
    }

    // The install under way is read by the install's store, a turn later, for the owner only.
    function lookSoon() {
        if (installs === null || installs === undefined || lookPending || !clientCallsOwner()) {
            return
        }
        lookPending = true
        Qt.callLater(root.lookNow)
    }
    function lookNow() {
        lookPending = false
        if (released || !active || !judged(state) || installs === null || installs === undefined) {
            return
        }
        installs.lookOnce()
    }

    // ---- the list of installed add-ons ----

    function loadCatalogue() {
        if (released || catalogueTicket !== 0 || !active || !signedIn()) {
            return false
        }
        var ticket = apiClient.beginRequestTicket()
        catalogueTicket = ticket
        apiClient.fetchExtensionsCatalog()
        apiClient.endRequestTicket(ticket)
        return true
    }
    function catalogueEnded(ok, result) {
        catalogueTicket = 0
        if (ok) {
            catalogueRead = true
        }
        if (ok && judged(state)) {
            takeLocal()
            patchStates()
        }
        // A failure says nothing: the rows the client already holds stay, and the next settings
        // answer asks again.
    }

    // ---- the search ----

    // A start may go now.
    function mayStart() {
        return !released && searchTicket === 0 && state === "ready" && active && !holdSearch && !tooLong && signedIn()
    }
    // A start goes when one is owed and it may; otherwise it waits for the end of the search out,
    // the search's clock, or the install sheet to close. A start the person did not ask for waits
    // until a second has passed since the last start went out, so no answer can make the store
    // start again and again.
    function kick() {
        kickPending = false
        if (!searchOwed || !mayStart()) {
            saySearch()
            return false
        }
        if (!personOwed && lastStartAt >= 0) {
            var wait = lastStartAt + startGap - now()
            if (wait > 0) {
                startSearchClock(Math.ceil(wait))
                saySearch()
                return false
            }
        }
        search("")
        return true
    }
    function kickSoon() {
        if (!kickPending) {
            kickPending = true
            Qt.callLater(root.kick)
        }
    }

    function search(cursor) {
        searchOwed = false
        startByPerson = personOwed
        personOwed = false
        if (startByPerson) {
            ownlessStarts = 0
        }
        lastStartAt = now()
        var said = query.trim()
        var tag = tagIndex
        if (!(asked.text === said && asked.tag === tag)) {
            replacedOnce = false
        }
        asked = { text: said, tag: tag, cursor: cursor }
        searchKind = cursor === "" ? "start" : "more"
        pollsDone = 0
        orderLink = false
        lastIds = []
        searchFailed = false
        searchWords = ""
        ownQueryId = ""
        ownPhase = ""
        nextCursor = ""
        searchClock.stop()
        if (otherCount > 0 && !dimmed) {
            // The old rows stay, dimmed, until the first answer replaces them in place.
            dimmed = true
            patchStates()
        }
        var ticket = apiClient.beginRequestTicket()
        searchTicket = ticket
        apiClient.startMarketplaceSearch(said, tagsOf(tag), cursor)
        apiClient.endRequestTicket(ticket)
        saySearch()
    }

    // One read of the held search.
    function poll() {
        if (released || searchTicket !== 0 || ownQueryId === "" || !active || state !== "ready" || !signedIn()) {
            return false
        }
        searchKind = "poll"
        var ticket = apiClient.beginRequestTicket()
        searchTicket = ticket
        apiClient.pollMarketplaceSearch()
        apiClient.endRequestTicket(ticket)
        return true
    }

    // Whether the search the client holds at the end of a request is this store's own. At the
    // end of its own start that worked, the ticket says it is, whatever words and tag the
    // server's answer echoes: the client keeps one search, and this start just made it. A read
    // of a held search is the store's own only by the search's id. A search the client marks as
    // run out is nobody's.
    function heldIsOwn(view, kind) {
        if (view === null || typeof view !== "object" || typeof view.query_id !== "string" || view.query_id === ""
                || words(view.phase) === "stale") {
            return false
        }
        return kind === "poll" ? view.query_id === ownQueryId : true
    }
    // A start ended without a search of the store's own and the search is owed again. Starts the
    // store made by itself are counted; at the limit it stops and says the search failed, until
    // the person tries again. Returns whether it stopped.
    function startGaveNone(kind) {
        if (kind === "poll") {
            return false
        }
        if (!startByPerson) {
            ownlessStarts += 1
        }
        if (ownlessStarts >= ownlessLimit) {
            failSearchWith(text.searchFailed({}))
            return true
        }
        return false
    }

    function searchEnded(ok, result) {
        var kind = searchKind
        searchTicket = 0
        var message = Plain.firstMessage(result)
        if (result.cancelled === true || (!ok && changeWords.indexOf(message) >= 0)) {
            if (ownQueryId === "" && !startGaveNone(kind)) {
                // Turned away while a sign-in, a profile or a server changes: the clock tries
                // again, in sight.
                searchOwed = true
                startSearchClock(checkingEvery)
            }
            saySearch()
            return
        }
        if (result.notSent === true) {
            // Someone else's search was out, or none was held to read: tried again in a second.
            if (kind === "poll") {
                ownQueryId = ""
                ownPhase = ""
            }
            if (!startGaveNone(kind)) {
                searchOwed = true
                startSearchClock(checkingEvery)
            }
            saySearch()
            return
        }
        if (ok) {
            var view = copied(apiClient.marketplaceSearch, ({}))
            if (heldIsOwn(view, kind)) {
                ownlessStarts = 0
                ownQueryId = view.query_id
                ownPhase = words(view.phase)
                shownFor = { text: asked.text, tag: asked.tag }
                pollsDone += 1
                nextCursor = typeof view.next_cursor === "string" ? view.next_cursor : ""
                dimmed = false
                takeOthers(copied(apiClient.marketplaceSearchResults, []))
                if (ownPhase === "unavailable") {
                    searchFailed = true
                    searchWords = text.searchUnavailableWords
                } else {
                    startSearchClock(phaseInterval())
                }
            } else if (words(view.phase) === "unavailable" && typeof view.query_id !== "string") {
                // The client could not take the answer and holds none.
                failSearchWith(text.searchUnavailableWords)
            } else {
                // The client holds another search, or one that ran out: this store's own is owed.
                ownQueryId = ""
                ownPhase = ""
                if (otherCount > 0) {
                    dimmed = true
                }
                if (!startGaveNone(kind)) {
                    searchOwed = true
                }
            }
        } else {
            var refused = Plain.storeRefusal(message)
            if (refused !== "") {
                refuse(refused === "owner" ? "notOwner" : "ownerNotTold")
                return
            }
            if (message === replacedSaid && !replacedOnce) {
                // Replaced once: searched again without a word.
                replacedOnce = true
                ownQueryId = ""
                ownPhase = ""
                if (otherCount > 0) {
                    dimmed = true
                }
                if (!startGaveNone(kind)) {
                    searchOwed = true
                }
            } else {
                failSearchWith(text.searchFailed(result))
                if (message === notConnectedSaid) {
                    // The line follows the store's real state.
                    readSettings("afterSearch")
                }
            }
        }
        patchStates()
        saySearch()
        if (searchOwed) {
            kick()
        }
    }
    // Nothing more is asked for the search until "Try again", new words or a tag.
    function failSearchWith(said) {
        searchFailed = true
        searchWords = said
        searchOwed = false
        personOwed = false
        ownQueryId = ""
        ownPhase = ""
        nextCursor = ""
        dimmed = true
        searchClock.stop()
    }

    function phaseInterval() {
        if (ownQueryId === "") {
            return 0
        }
        if (ownPhase === "checking") {
            return pollsDone === 1 ? firstPollAfter : checkingEvery
        }
        return ownPhase === "ready" ? readyEvery : 0
    }
    function startSearchClock(interval) {
        if (interval > 0) {
            searchClock.interval = interval
            searchClock.restart()
        }
    }

    // What the client tells of its search, taken only when no search of this store is out (the
    // client's own changes during a request are its road to the request's end, never an answer).
    function searchTold() {
        if (released || !started || searchTicket !== 0 || state !== "ready" || ownQueryId === "") {
            return
        }
        var view = copied(apiClient.marketplaceSearch, ({}))
        if (words(view.query_id) === ownQueryId && words(view.phase) !== "stale") {
            var rows = copied(apiClient.marketplaceSearchResults, [])
            if (rows.length > 0) {
                takeOthers(rows)
            }
            return
        }
        // Run out, emptied or replaced by another search: the rows stay, dimmed, and the search is
        // asked again, a turn later and only in sight. Never "nothing found".
        ownQueryId = ""
        ownPhase = ""
        nextCursor = ""
        if (otherCount > 0) {
            dimmed = true
        }
        searchOwed = true
        searchClock.stop()
        patchStates()
        saySearch()
        if (active) {
            kickSoon()
        }
    }

    function saySearch() {
        var next = ""
        if (tooLong) {
            next = "tooLong"
        } else if (searchFailed) {
            next = "failed"
        } else if ((searchTicket !== 0 && searchKind !== "poll") || ownPhase === "checking") {
            next = "searching"
        } else if (ownQueryId !== "" && ownPhase === "ready") {
            next = otherCount > 0 ? "shown" : "nothing"
        } else if (searchOwed && state === "ready") {
            next = "searching"
        }
        searchState = next
    }

    // ---- what the person does with the search ----

    function typed(said) {
        query = words(said)
        tooLong = text.byteCount(query.trim()) > 256
        typingPause.interval = ownQueryId !== "" && ownPhase === "ready" && otherCount > 0 ? quickPauseMs : pauseMs
        typingPause.restart()
        saySearch()
    }
    // The pause after typing ended, Enter, or a tag.
    function wordsSettled() {
        if (released || tooLong) {
            saySearch()
            return
        }
        var said = query.trim()
        if (ownQueryId !== "" && said === shownFor.text && tagIndex === shownFor.tag) {
            return
        }
        if (searchTicket !== 0 && searchKind !== "poll" && said === asked.text && tagIndex === asked.tag) {
            return
        }
        searchOwed = true
        personOwed = true
        kick()
    }
    function searchNow() {
        typingPause.stop()
        wordsSettled()
    }
    function pickTag(index) {
        tagIndex = index
        typingPause.stop()
        wordsSettled()
    }
    function tryAgain() {
        replacedOnce = false
        searchFailed = false
        searchWords = ""
        searchOwed = true
        personOwed = true
        kick()
    }
    // The next page of the same search. The client holds one search, so it replaces this one.
    function moreResults() {
        if (!moreResultsShown || !mayStart()) {
            return false
        }
        personOwed = true
        search(nextCursor)
        return true
    }
    // The rows in the order of the newest answer. Nothing is sent.
    function showStoreOrder() {
        apiClient.acceptMarketplaceSearchResults()
        orderLink = false
        if (ownQueryId !== "") {
            takeOthers(copied(apiClient.marketplaceSearchResults, []))
        }
    }
    function showAll() {
        filter = { kind: "", capability: "", label: "" }
        takeLocal()
    }

    // ---- the rows ----

    function installedById() {
        var installed = copied(apiClient.extensionsInstalled, [])
        var byId = {}
        for (var i = 0; i < installed.length; ++i) {
            if (installed[i] && installed[i].extension_id !== undefined) {
                byId[String(installed[i].extension_id)] = installed[i]
            }
        }
        return byId
    }
    function freshIds() {
        var rows = copied(apiClient.marketplaceSearchResults, [])
        var fresh = {}
        for (var i = 0; i < rows.length; ++i) {
            fresh[words(rows[i].extension_id)] = true
        }
        return fresh
    }
    // The ids whose status the client holds as a set not set up yet: the server keeps a set from
    // a list in that state until someone asks for its plan and confirms it. Read from what the
    // client already holds; nothing is asked for it.
    function notSetUpIds() {
        var items = apiClient.extensionsStatusItems
        var out = {}
        if (items === undefined || items === null) {
            return out
        }
        for (var i = 0; i < items.length; ++i) {
            var item = items[i]
            if (item && words(item.statusCode) === "stack_setup_preparing" && words(item.extensionId) !== "") {
                out[words(item.extensionId)] = true
            }
        }
        return out
    }
    // A set from a list, got, whose status the client holds as not set up yet.
    function waitsForSetUp(source, id, isSet, installed, notSetUp) {
        return source === "list" && isSet === true && installed[id] !== undefined && notSetUp[id] === true
    }
    // The install's store's installing or waiting first; then installed (by the whole id), or
    // setUp for a got set from a list that is not set up yet; else install.
    function stateOf(id, installed, source, isSet, notSetUp) {
        var going = ""
        if (installs !== null && installs !== undefined) {
            var said = words(installs.rowStateOf(id))
            if (said === "installing" || said === "waiting") {
                going = said
            }
        }
        if (installed[id] !== undefined) {
            if (notSetUp !== undefined && waitsForSetUp(source, id, isSet, installed, notSetUp)) {
                // Its plan is under way in the sheet: the row follows that, never a second start.
                return going !== "" ? going : "setUp"
            }
            return "installed"
        }
        return going !== "" ? going : "install"
    }
    function canInstallOf(source, id, rowState, fresh) {
        if (rowState !== "install") {
            return false
        }
        if (source === "store") {
            return !dimmed && fresh[id] === true && state === "ready"
        }
        var facts = kept[id] || ({})
        return words(facts.downloadUrl) !== "" || words(facts.packagePath) !== ""
    }
    // The installed row says a set by its kind; an older row by the stack it carries.
    function setKind(catalogRow) {
        return catalogRow !== null && catalogRow !== undefined && words(catalogRow.kind).trim().toLowerCase() === "blueprint"
    }
    function hasStack(catalogRow) {
        var manifest = catalogRow && catalogRow.manifest_json && typeof catalogRow.manifest_json === "object"
                       ? catalogRow.manifest_json : null
        return manifest !== null && manifest.stack !== undefined && manifest.stack !== null
    }
    function matchesFilter(id) {
        var kind = filterKind()
        var capability = filterCapability()
        var lower = words(id).toLowerCase()
        if (kind === "connector" && lower.indexOf(".connectors.") < 0) {
            return false
        }
        if (kind === "blueprint" && !text.isSetId(lower)) {
            return false
        }
        if (capability === "indexer.registry") {
            var looksLikeIndexer = lower === "elixir.connectors.prowlarr_public_indexers"
                    || lower === "elixir.connectors.prowlarr_nzbgeek"
                    || (lower.indexOf("prowlarr_") >= 0 && lower.indexOf("_sonarr") < 0 && lower.indexOf("_radarr") < 0)
                    || lower.indexOf("indexer") >= 0
            if (!looksLikeIndexer) {
                return false
            }
        }
        return true
    }

    // One row of the server's own add-ons: an installed one, a list's entry, or both.
    function localRow(source, id, catalogRow, entry, installed, facts, notSetUp) {
        var isSet = text.isSetId(id) || hasStack(catalogRow) || setKind(catalogRow)
        var name = catalogRow ? words(catalogRow.name) : text.nameFromId(id)
        if (name === "") {
            name = id
        }
        var publisher = catalogRow ? words(catalogRow.publisher_name) : ""
        var version = catalogRow ? words(catalogRow.version) : entry ? words(entry.version) : ""
        facts[id] = {
            source: source, id: id, name: name, publisher: publisher, version: version,
            description: catalogRow ? text.addons.lineOf(catalogRow) : "", tags: [],
            trust: catalogRow ? words(catalogRow.trust_level) : entry ? words(entry.trust) : "",
            isSet: isSet,
            downloadUrl: entry ? words(entry.download_url) : "",
            packagePath: entry ? words(entry.package_path) : ""
        }
        var look = catalogRow ? text.addons.iconOf(catalogRow, null)
                 : isSet ? { icon: "grid", tone: "indigo" } : text.addons.iconOf(null, null)
        var rowState = stateOf(id, installed, source, isSet, notSetUp)
        return {
            id: id, name: name, by: text.byWords(publisher),
            line: catalogRow ? text.addons.lineOf(catalogRow) : text.listLine({ id: id, version: version, isSet: isSet }),
            icon: look.icon, tone: look.tone, letter: name.charAt(0).toUpperCase(),
            state: rowState, canInstall: false, canOpen: rowState === "installed", isSet: isSet, source: source
        }
    }
    function byName(a, b) {
        var left = a.name.toLowerCase(), right = b.name.toLowerCase()
        return left < right ? -1 : left > right ? 1 : (a.id < b.id ? -1 : a.id > b.id ? 1 : 0)
    }

    // "From Elixir" and "From your lists", from copies of the client's catalogue.
    function takeLocal() {
        if (released || !judged(state)) {
            return
        }
        var installedRows = copied(apiClient.extensionsInstalled, [])
        var available = copied(apiClient.extensionsAvailable, [])
        var core = copied(apiClient.extensionsCore, [])
        if (installedRows.length === 0 && available.length === 0 && core.length === 0 && elixirCount + listCount > 0) {
            // The client emptied its catalogue: not "nothing from Elixir".
            return
        }
        var installed = installedById()
        var notSetUp = notSetUpIds()
        var facts = {}
        for (var key in kept) {
            if (kept[key].source === "store") {
                facts[key] = kept[key]
            }
        }
        var elixir = [], lists = []
        for (var i = 0; i < installedRows.length; ++i) {
            var row = installedRows[i]
            var id = words(row.extension_id)
            if (id !== "" && text.addons.cameFrom(id, core, "", "") === "Elixir" && matchesFilter(id)) {
                elixir.push(localRow("elixir", id, row, null, installed, facts, notSetUp))
            }
        }
        for (var j = 0; j < available.length; ++j) {
            var entry = available[j]
            var entryId = words(entry.id)
            if (entryId === "" || !matchesFilter(entryId)) {
                continue
            }
            var came = text.addons.cameFrom(entryId, core, "", "")
            if (came === "Elixir") {
                if (installed[entryId] === undefined) {
                    elixir.push(localRow("elixir", entryId, null, entry, installed, facts, notSetUp))
                }
            } else if (came === "An add-on list") {
                lists.push(localRow("list", entryId, installed[entryId] || null, entry, installed, facts, notSetUp))
            }
        }
        elixir.sort(byName)
        lists.sort(function(a, b) {
            if (a.isSet !== b.isSet) {
                return a.isSet ? -1 : 1
            }
            return byName(a, b)
        })
        kept = facts
        for (var e = 0; e < elixir.length; ++e) {
            elixir[e].canInstall = canInstallOf("elixir", elixir[e].id, elixir[e].state, ({}))
        }
        for (var l = 0; l < lists.length; ++l) {
            lists[l].canInstall = canInstallOf("list", lists[l].id, lists[l].state, ({}))
        }
        elixirList.setItems(elixir)
        listList.setItems(lists)
        elixirCount = elixir.length
        listCount = lists.length
        rowsTold()
    }

    // "From other people": the rows in the order the client holds them, never sorted.
    function takeOthers(rows) {
        var installed = installedById()
        var facts = {}
        for (var key in kept) {
            if (kept[key].source !== "store") {
                facts[key] = kept[key]
            }
        }
        var items = [], ids = []
        for (var i = 0; i < rows.length; ++i) {
            var row = rows[i]
            var id = words(row.extension_id)
            if (id === "") {
                continue
            }
            var support = row.support !== null && typeof row.support === "object" ? row.support : ({})
            var description = words(row.description)
            var cut = description.indexOf("\n")
            var name = words(row.name) !== "" ? words(row.name) : id
            facts[id] = {
                source: "store", id: id, name: name, publisher: words(row.publisher), version: words(row.version),
                description: description, tags: copied(row.media_tags, []),
                supporters: support.verified_supporters, score: support.weighted_score, capped: support.capped === true,
                releaseId: words(row.release_id), trust: "", isSet: hasStack(installed[id])
            }
            var rowState = stateOf(id, installed)
            items.push({
                id: id, name: name, by: text.byWords(row.publisher),
                line: (cut >= 0 ? description.slice(0, cut) : description).trim(),
                icon: "", tone: "grey", letter: name.charAt(0).toUpperCase(),
                state: rowState, canInstall: false, canOpen: rowState === "installed",
                isSet: hasStack(installed[id]), source: "store"
            })
            ids.push(id)
        }
        kept = facts
        // Fresh rows: the client hands out none when its search is not fresh.
        var fresh = {}
        for (var f = 0; f < ids.length; ++f) {
            fresh[ids[f]] = true
        }
        for (var n = 0; n < items.length; ++n) {
            items[n].canInstall = canInstallOf("store", items[n].id, items[n].state, fresh)
        }
        if (lastIds.length > 0) {
            for (var a = 0; a < ids.length; ++a) {
                if (lastIds.indexOf(ids[a]) < 0) {
                    orderLink = true
                    break
                }
            }
        }
        lastIds = ids
        otherList.setItems(items)
        otherCount = items.length
        rowsTold()
    }

    // Each row's state, install and open, worked out again and changed in place.
    function patchStates() {
        patchPending = false
        if (released) {
            return
        }
        var installed = installedById()
        var notSetUp = notSetUpIds()
        var fresh = freshIds()
        var models = [elixirList, listList, otherList]
        for (var m = 0; m < models.length; ++m) {
            var model = models[m]
            for (var i = 0; i < model.count; ++i) {
                var row = model.get(i)
                var rowState = stateOf(row.id, installed, row.source, row.isSet, notSetUp)
                var changes = { state: rowState, canInstall: canInstallOf(row.source, row.id, rowState, fresh),
                                canOpen: rowState === "installed" }
                if (changes.state !== row.state || changes.canInstall !== row.canInstall || changes.canOpen !== row.canOpen) {
                    model.patch(row.id, changes)
                }
            }
        }
        rowsTold()
    }
    function patchSoon() {
        if (!patchPending) {
            patchPending = true
            Qt.callLater(root.patchStates)
        }
    }

    function modelOf(id) {
        var models = [elixirList, listList, otherList]
        for (var m = 0; m < models.length; ++m) {
            if (models[m].indexOfKey(id) >= 0) {
                return models[m]
            }
        }
        return null
    }
    // A plain copy of a row's kept facts with its state now, or null.
    function rowOf(id) {
        var key = words(id)
        var model = modelOf(key)
        if (model === null || kept[key] === undefined) {
            return null
        }
        var row = model.get(model.indexOfKey(key))
        var out = copied(kept[key], ({}))
        out.state = row.state
        out.canInstall = row.canInstall
        out.dimmed = out.source === "store" ? dimmed : false
        return out
    }
    function aboutOf(id) {
        return text.about(rowOf(id))
    }
    // The plain request the frame's install takes, for a row that can be installed or a got set
    // to set up; else null. A got set is opened at its plan: nothing is got again.
    function requestOf(id) {
        var row = rowOf(id)
        if (row !== null && row.state === "setUp") {
            return { kind: "listSet", extensionId: row.id, name: row.name, alreadyGot: true }
        }
        if (row === null || row.canInstall !== true) {
            return null
        }
        if (row.source === "store") {
            return { kind: "store", extensionId: row.id, releaseId: words(row.releaseId), name: row.name,
                     publisher: row.publisher, version: row.version, downloadUrl: "", packagePath: "", previewId: "" }
        }
        return { kind: row.source === "list" && row.isSet === true ? "listSet" : "list", extensionId: row.id, releaseId: "",
                 name: row.name, publisher: "", version: row.version, downloadUrl: words(row.downloadUrl),
                 packagePath: words(row.packagePath), previewId: "" }
    }

    // ---- the developer's file ----

    // Checked here first, each with its words, and nothing sent: empty, more than 64 KB, not a
    // JSON object. Returns whether it was sent or waits.
    function checkFile(pasted) {
        if (released || fileTicket !== 0 || fileState === "waiting" || fileState === "checking") {
            return false
        }
        var said = words(pasted)
        fileWords = ""
        filePreview = ({})
        fileSlow = false
        if (said.trim() === "") {
            return fileRefused(text.fileEmptyWords)
        }
        if (text.byteCount(said) > 65536) {
            return fileRefused(text.fileTooBigWords)
        }
        var parsed = null
        try {
            parsed = JSON.parse(said)
        } catch (error) {
            parsed = null
        }
        if (parsed === null || typeof parsed !== "object" || Object.prototype.toString.call(parsed) !== "[object Object]") {
            return fileRefused(text.fileNotFileWords)
        }
        if (directInstallUnfinished()) {
            // The client lets go of the file it holds before it checks another, and an install
            // of a developer's file is still choosing with that one.
            return fileRefused(text.oneAtATime)
        }
        if (installBusy()) {
            // The client would drop it while any install request is out: it goes when that ends.
            fileHeld = said
            fileState = "waiting"
            fileWait.restart()
            return true
        }
        sendFile(said)
        return true
    }
    function fileRefused(said) {
        fileState = "failed"
        fileWords = said
        return false
    }
    function directInstallUnfinished() {
        return installs !== null && installs !== undefined && installs.unfinished === true
               && words(installs.kind) === "direct"
    }
    function installBusy() {
        return apiClient.marketplaceInstallationLoading === true || apiClient.marketplaceDirectReferenceLoading === true
    }
    function sendFile(said) {
        fileHeld = ""
        fileState = "checking"
        var ticket = apiClient.beginRequestTicket()
        fileTicket = ticket
        apiClient.previewMarketplaceDirectReference(said)
        apiClient.endRequestTicket(ticket)
        fileSlowTimer.restart()
    }
    function sendHeldFile() {
        filePending = false
        if (released || fileState !== "waiting") {
            return
        }
        if (installBusy()) {
            return
        }
        fileWait.stop()
        sendFile(fileHeld)
    }
    function fileEnded(ok, result) {
        fileTicket = 0
        fileSlowTimer.stop()
        fileSlow = false
        var message = Plain.firstMessage(result)
        if (result.cancelled === true || (!ok && changeWords.indexOf(message) >= 0)) {
            fileRefused(text.fileNotStartedWords)
            return
        }
        if (result.notSent === true) {
            // The client's own check of the file refused it.
            fileRefused(text.fileNotFileWords)
            return
        }
        if (ok) {
            var preview = copied(apiClient.marketplaceDirectReference, ({}))
            if (isEmptyMap(preview)) {
                fileRefused(text.fileUnreadableWords)
                return
            }
            filePreview = preview
            fileState = "shown"
            return
        }
        var refused = Plain.storeRefusal(message)
        if (refused !== "") {
            refuse(refused === "owner" ? "notOwner" : "ownerNotTold")
            return
        }
        fileRefused(text.fileFailed(result))
    }
    // Any edit of the box drops the preview.
    function fileEdited() {
        if (fileState === "shown" || fileState === "expired") {
            fileState = ""
            filePreview = ({})
            apiClient.clearMarketplaceDirectReference()
        } else if (fileState === "failed") {
            fileState = ""
            fileWords = ""
        }
    }
    // "Install" handed the checked file to the frame's install: the store forgets it without
    // letting go of it in the client, where the install still chooses with it. The sheet opens
    // empty next time, and no later close, edit or start anew clears it under the install.
    function fileHanded() {
        fileTicket = 0
        fileWait.stop()
        fileSlowTimer.stop()
        fileState = ""
        fileWords = ""
        filePreview = ({})
        fileSlow = false
        fileHeld = ""
    }
    // The sheet closed without installing, "Clear", starting anew, a sign-out.
    function dropFile() {
        var held = fileState === "shown" && !isEmptyMap(copied(apiClient.marketplaceDirectReference, ({})))
        fileTicket = 0
        fileWait.stop()
        fileSlowTimer.stop()
        fileState = ""
        fileWords = ""
        filePreview = ({})
        fileSlow = false
        fileHeld = ""
        if (held) {
            apiClient.clearMarketplaceDirectReference()
        }
    }

    // ---- leaving ----

    // The page goes: every clock stops, and what this store holds in the client is let go of,
    // only its own, and not while the install sheet still works with it.
    function letGo() {
        if (released) {
            return
        }
        released = true
        searchClock.stop()
        typingPause.stop()
        fileWait.stop()
        fileSlowTimer.stop()
        if (ownQueryId !== "" && !holdSearch && words(copied(apiClient.marketplaceSearch, ({})).query_id) === ownQueryId) {
            apiClient.clearMarketplaceSearch()
        }
        if (fileState === "shown" && !directInstallUnfinished()) {
            var held = copied(apiClient.marketplaceDirectReference, ({}))
            if (!isEmptyMap(held) && words(held.reference_id) === words(filePreview.reference_id)) {
                apiClient.clearMarketplaceDirectReference()
            }
        }
    }

    // ---- what the client tells ----

    Connections {
        target: apiClient
        function onMarketplaceSettingsChanged() {
            if (!root.started || root.released || root.ownFetch || !root.judged(root.state)) {
                return
            }
            if (!root.isEmptyMap(root.copied(apiClient.marketplaceSettings, ({})))) {
                return
            }
            // Emptied by the client: in sight the store starts anew; out of sight it marks what
            // it holds as old.
            if (root.active) {
                root.startAnew()
            } else {
                root.stale = true
            }
        }
        function onMarketplaceSearchChanged() {
            root.searchTold()
        }
        function onMarketplaceSearchResultsChanged() {
            root.searchTold()
        }
        function onMarketplaceInstallationChanged() {
            if (root.released) {
                return
            }
            if (root.fileState === "waiting") {
                if (!root.installBusy() && !root.filePending) {
                    root.filePending = true
                    Qt.callLater(root.sendHeldFile)
                }
            } else if (root.fileState === "shown" && root.isEmptyMap(root.copied(apiClient.marketplaceDirectReference, ({})))) {
                // Its check ran out, or another page let it go.
                root.fileState = "expired"
            }
        }
        // The status the client holds: a got set's row says whether it is set up yet.
        function onExtensionsStatusSummaryChanged() {
            if (root.released || !root.judged(root.state)) {
                return
            }
            root.patchSoon()
        }
        function onExtensionsCatalogChanged() {
            if (root.released || !root.judged(root.state)) {
                return
            }
            root.takeLocal()
            root.patchStates()
        }
        function onSessionStateChanged() {
            if (!root.started || root.released || !root.signedIn()) {
                return
            }
            if (root.active) {
                root.startAnew()
            } else {
                root.stale = true
            }
        }
        function onAuthTokenChanged() {
            if (!root.started || root.released) {
                return
            }
            if (!root.signedIn()) {
                root.forget()
            } else if (root.state === "signedOut") {
                if (root.active) {
                    root.startAnew()
                } else {
                    root.stale = true
                }
            }
        }
        function onRequestFinished(ticket, ok, result) {
            if (root.released) {
                return
            }
            if (root.settingsTicket !== 0 && ticket === root.settingsTicket) {
                root.settingsEnded(ok, result)
            } else if (root.lostSettings.indexOf(ticket) >= 0) {
                root.lostSettings = root.lostSettings.filter(function(one) { return one !== ticket })
                if (ok && result.cancelled !== true && result.notSent !== true) {
                    root.settingsWorked()
                }
            } else if (root.searchTicket !== 0 && ticket === root.searchTicket) {
                root.searchEnded(ok, result)
            } else if (root.catalogueTicket !== 0 && ticket === root.catalogueTicket) {
                root.catalogueEnded(ok, result)
            } else if (root.fileTicket !== 0 && ticket === root.fileTicket) {
                root.fileEnded(ok, result)
            }
        }
    }
    // The install's store: a row's install state, and its refusals.
    Connections {
        target: root.installs
        ignoreUnknownSignals: true
        function onRevisionChanged() {
            root.patchSoon()
        }
        function onRefused(kind) {
            root.installRefused(kind)
        }
    }

    // ---- clocks and watches ----

    Timer {
        id: settingsClock
        objectName: "storeSettingsClock"
        interval: root.state === "loading" || root.state === "connecting" ? root.connectingEvery : root.settingsEvery
        repeat: true
        running: root.active && !root.released
                 && (root.state === "loading" || root.state === "failed" || root.judged(root.state))
        onTriggered: root.readSettings("clock")
    }
    Timer {
        id: searchClock
        objectName: "storeSearchClock"
        repeat: false
        interval: root.readyEvery
        onTriggered: {
            if (!root.active || root.released) {
                return
            }
            if (root.searchOwed && root.mayStart()) {
                root.kick()
            } else {
                root.poll()
            }
        }
    }
    Timer {
        id: typingPause
        objectName: "storeTypingPause"
        repeat: false
        interval: root.pauseMs
        onTriggered: root.wordsSettled()
    }
    Timer {
        id: fileWait
        objectName: "storeFileWait"
        repeat: false
        interval: root.fileWaitLimit
        onTriggered: {
            if (root.fileState === "waiting") {
                root.fileHeld = ""
                root.fileRefused(root.text.fileNotStartedWords)
            }
        }
    }
    Timer {
        id: fileSlowTimer
        objectName: "storeFileSlow"
        repeat: false
        interval: root.fileSlowAfter
        onTriggered: root.fileSlow = root.fileTicket !== 0
    }
    Settings.LoadWatch {
        id: settingsWatch
        objectName: "storeSettingsWatch"
        ticket: root.settingsTicket
        limit: root.readLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.settingsTicket) {
                return
            }
            root.lostSettings = root.lostSettings.concat([ticket])
            root.settingsEnded(false, { ticket: ticket, ok: false, cancelled: false, notSent: false,
                                        failures: [{ endpoint: "", message: settingsWatch.said, followUp: false }] })
        }
    }
    Settings.LoadWatch {
        id: searchWatch
        objectName: "storeSearchWatch"
        ticket: root.searchTicket
        limit: root.searchLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.searchTicket) {
                return
            }
            root.searchEnded(false, { ticket: ticket, ok: false, cancelled: false, notSent: false,
                                      failures: [{ endpoint: "", message: searchWatch.said, followUp: false }] })
        }
    }
    Settings.LoadWatch {
        objectName: "storeCatalogueWatch"
        ticket: root.catalogueTicket
        limit: root.readLimit
        onGaveUp: function(ticket) {
            if (ticket === root.catalogueTicket) {
                root.catalogueTicket = 0
            }
        }
    }
    Settings.LoadWatch {
        id: fileWatch
        objectName: "storeFileWatch"
        ticket: root.fileTicket
        limit: root.fileLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.fileTicket) {
                return
            }
            root.fileEnded(false, { ticket: ticket, ok: false, cancelled: false, notSent: false,
                                    failures: [{ endpoint: "", message: fileWatch.said, followUp: false }] })
        }
    }
}
