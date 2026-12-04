import QtQuick
import Elixir 1.0

// What Live TV shows: the add-ons that bring it, the chosen add-on's lists, the cards of the list
// shown, the one notice line and the calm panels, and what a card's play button reads. Not
// visual; nothing here draws.
//
// What it asks the Live client, and when. Every request is the store's own by the number the
// call gave back (a refusal or a cancellation the client tells inside the call, before that
// number is known, is held and taken on the next turn, as one told later), and by the store's
// generation, which starts at the client's
// browseGenerationStart and goes up by one at each new choice, filter or sign-in: an answer to a
// number the store did not send, or of another generation, is let go. One read at a time:
//   - a read is the add-ons and their lists together, then the pages of the list shown, one
//     after another (as many as are on show, four at most; all of them when the place for
//     "more" ran out), and only when every one of them has answered does anything change;
//   - when the page first comes into sight; when it comes back into sight, at once with nothing
//     to show (switched off, no Live TV, nothing ready) and with cards shown only more than five
//     minutes after the last ask; every five minutes while it is in sight; and, at most once a
//     minute, when the clock passes the listed start or end of a card;
//   - after an add-on's account was connected, for an add-on of the list;
//   - when the first read could not reach Live TV (or the person's own Refresh, where only a
//     panel stood): every 15 seconds for two minutes while in sight, only where trying again can
//     help; then it waits for "Try again";
//   - and at the person's word: Refresh, a choice of add-on or list, a filter, "Show more", a
//     card's play button.
// Nothing is asked out of sight or signed out; while the person may not see Live TV, only their
// own Refresh asks. A read by
// the clock that fails changes nothing and says nothing until the list is older than fifteen
// minutes; then the notice line says the list may be out of date.
//
// The server seals a programme's key and its pictures' addresses anew at every read, so nothing
// it sends stays the same from read to read. A card is therefore kept by its likeness (the
// add-on, the kind, the title, the second line and the start to the minute, with "#2", "#3"…
// for repeats in the list as held), and the newest sealed key is a field of the row, read at the
// moment of a press. The cards are a keyed list: a programme still there is changed where it is,
// a new one appears where the add-on puts it, a gone one is taken away, and no card is rebuilt.
//
// Whatever the client hands over is copied at once, field by field, and never written into:
// its lists are not arrays, every read of them is a fresh object, and a time is a Date that is
// kept here as milliseconds, -1 when there is none.
//
// The page calls:
//     store.active = <in sight, the window shown, signed in>   (the first time true, it starts)
//     store.refresh()                    the toolbar's refresh, "Refresh", the panels' "Try again"
//     store.chooseAddon(id), chooseList(id), setFilter(id, value), clearFilters()
//     store.showMore()                   "Show more" and its "Try again"
//     store.play(key)                    a card's play button; its end comes on opened()
//     store.tick()                       not needed: the store's own minute calls it
// and opens what opened(kind, what) names: "player" with the player's names (the page adds its
// stack), or "programme" with the programme's names and what the play button's read gave.
Item {
    id: root
    visible: false

    // The words. The page hands in its own; a store on its own makes one.
    property LiveText text: LiveText {}
    // Set-up's words, for the VPN rule in force, reckoned as the server reckons it.
    readonly property LiveSetupText setupWords: LiveSetupText {}

    // In sight: the page is visible, the window is neither hidden nor minimised, and someone is
    // signed in. Set by the page.
    property bool active: false
    property var now: function() { return Date.now() }

    // loading | shown | off | noLive | nothingReady | notAllowed | unreachable | signedOut
    //   loading       the first read is out; nothing known
    //   shown         cards, or an empty list, from a read that worked
    //   off           Live TV is switched off on this server
    //   noLive        no add-on brings Live TV to this person
    //   nothingReady  add-ons bring it, but none can be chosen now
    //   notAllowed    the person may not see Live TV
    //   unreachable   the first read failed otherwise
    //   signedOut     nobody is signed in; nothing is asked any more
    property string state: "loading"
    property bool started: false
    property bool isOwner: false

    // One row per add-on, in the server's order: { providerId, instanceId, extensionId, name,
    // readiness, disabledReason, accountState, greyed, reasonWords, needsAccount, reconnect }.
    property var addons: []
    property string addonId: ""
    // The lists of the add-on shown, in the server's order: { catalogId, name, filters }.
    property var lists: []
    property string listId: ""
    // The person's values for the list shown: { filterId: value }. Only what differs from a
    // filter's default is held, and so sent.
    property var filters: ({})
    // The filters inside the Filter panel that are set (the top row's search and on/off filter
    // are not counted), and whether any filter of the list is set.
    readonly property int filterCount: countFilters(lists, listId, filters, true)
    readonly property bool anyFilterSet: countFilters(lists, listId, filters, false) > 0

    // One row per card, keyed by its likeness. Every field is a plain string, number or bool
    // (badges a plain list of strings), ready to show:
    //   key                            the likeness, with "#n" for a repeat
    //   providerId, itemKey            the add-on and the newest sealed key of the programme
    //   itemType, title, subtitle, status   as sent (the title may be empty)
    //   stateWord                      "On now", "Later", "Ended", "Can't play now" or ""
    //   startsAt, endsAt               milliseconds, or -1 when not sent
    //   time, progress                 the card's line of time, and 0 to 1 for "On now" or -1
    //   picture, pictureAt             the picture's address, kept while the card stays, and
    //                                  when it was taken
    //   badges                         the add-on's badges as sent
    //   addonName                      the add-on's name when two or more bring Live TV, else ""
    //   canPlay, playBusy              the card has a play button; it is busy
    KeyedListModel {
        id: list
        keyFields: ["key"]
        fields: ["key", "providerId", "itemKey", "itemType", "title", "subtitle", "status", "stateWord",
                 "startsAt", "endsAt", "time", "progress", "picture", "pictureAt", "badges", "addonName",
                 "canPlay", "playBusy"]
    }
    readonly property alias cards: list
    property int count: 0
    // Pages of the list taken, and the place for "more" the last page gave ("" when no more).
    property int pagesShown: 0
    property string cursor: ""
    readonly property bool hasMore: cursor !== ""

    // What the read out is: "" | first | clock | sight | refresh | retry | choose | filter | more
    // | again (the list read again after its place for "more" ran out) | account.
    property string readKind: ""
    readonly property bool reading: readKind !== ""
    readonly property bool refreshBusy: ["first", "clock", "sight", "refresh", "retry", "account", "again"].indexOf(readKind) >= 0
    // A new add-on, list or filter is being read: the cards on show stay, dimmed, until the answer.
    readonly property bool dimmed: (readKind === "choose" || readKind === "filter") && count > 0
    readonly property bool moreBusy: readKind === "more" || (readKind === "again" && moreAgain)
    // {} or the reason the last "Show more" did not work: { words, canRetry, needsAccount,
    // tone, code, message }.
    property var moreFailure: ({})
    // The one notice line: { kind, tone, text, note, button, action, addonId }, kind "" for none.
    readonly property var notice: noticeNow()
    // The calm panel's words, for the states that show one and for an empty list:
    // { text, line, button, action, icon }, all "" when there is none.
    readonly property var panel: panelNow()
    // The first read's last failure (for unreachable): a reason with { code, message }.
    property var failure: ({})

    property double readAt: 0          // when the last whole read ended well
    property double lastAskedAt: 0     // when the last read of any kind started
    property double staleSince: 0      // the first failed read by the clock after readAt
    property int firstTries: 0         // tries of the first read by itself since it first failed
    property string playing: ""        // the key of the card whose play button is busy
    property double generation: 0

    readonly property int clockInterval: 300000
    readonly property int staleAfter: 900000
    readonly property int sightAfter: 300000
    readonly property int retryInterval: 15000
    readonly property int retryFor: 120000
    readonly property int pictureKeep: 72000000
    readonly property int pageLimit: 40
    readonly property int pagesAgain: 4
    readonly property int clockGap: 60000

    // ---- what the store keeps between answers ----
    property var out: ({})             // requestId -> providers | catalogs | page | more
    property var chain: null           // the read out: what it has gathered so far
    property var held: []              // the rows, in order, as plain objects
    property int headCount: 0          // rows of the first four pages, at most
    property var index: ({ errors: [], stale: false })   // the last index taken
    property var marks: ({})           // providerId -> true: a page or a programme said it needs its account
    property var listByAddon: ({})     // providerId -> the list last chosen in it
    property string lastAddon: ""
    property var filtersByList: ({})   // providerId/catalogId -> { filterId: value }
    property bool listStale: false     // the last answers taken said they were an older copy
    property bool staleSaid: false     // the clock's failures went on past fifteen minutes
    property bool checkFailed: false   // the person's own Refresh failed; until the next read ends
    property var listFailure: ({})     // the list's page could not be read (a choice or a filter)
    property double firstFailedAt: 0
    property bool retryWaiting: false  // a retry fell due out of sight
    property bool autoRetry: false     // the first read is being tried again by itself
    property double lastClockAt: 0
    property double lastTick: 0
    property bool moreAgain: false     // the read again was started by "Show more"
    property bool moreRetried: false   // "Show more" was already asked once more by itself
    property string queued: ""         // a read to send once the one out has ended
    property bool kickPending: false
    property double playRequest: 0
    property double playGeneration: 0
    property var playFrom: null
    property var playProvider: null
    property var playAddon: null
    property bool egressAsked: false
    property var egress: ({})
    // A call to the client is under way, and what it told inside the call before its number came
    // back: [{ kind: "failed" | "cancelled", requestId, generation, error }].
    property bool calling: false
    property var toldInside: []

    signal opened(string kind, var what)

    Component.onCompleted: {
        generation = firstGeneration()
        if (active) {
            start()
        }
    }
    onActiveChanged: {
        if (!active) {
            return
        }
        if (!started) {
            start()
            return
        }
        cameIntoSight()
    }

    // ---- small helpers ----

    function words(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    function signedIn() {
        return apiClient ? words(apiClient.authToken) !== "" : false
    }
    function firstGeneration() {
        return Number(liveApiClient.browseGenerationStart)
    }
    // A list from the client, read by its length into a plain array.
    function plainList(value) {
        var out = []
        if (value === null || value === undefined || typeof value !== "object" || typeof value.length !== "number") {
            return out
        }
        for (var i = 0; i < value.length; ++i) {
            out.push(value[i])
        }
        return out
    }
    function stringList(value) {
        return plainList(value).map(function(one) { return root.words(one) })
    }
    // A plain copy of what holds no dates (a list's filters, the network settings).
    function copied(value, fallback) {
        if (value === undefined || value === null) {
            return fallback
        }
        return JSON.parse(JSON.stringify(value))
    }
    function sameValue(a, b) {
        return JSON.stringify(a) === JSON.stringify(b)
    }
    function listKey(providerId, catalogId) {
        return providerId + "/" + catalogId
    }
    function errorCopy(error) {
        var given = error !== null && error !== undefined && typeof error === "object" ? error : ({})
        var out = { code: words(given.code), message: words(given.message), retryable: given.retryable === true }
        if (typeof given.retryAfterSeconds === "number") {
            out.retryAfterSeconds = given.retryAfterSeconds
        }
        if (words(given.providerId) !== "") {
            out.providerId = words(given.providerId)
        }
        return out
    }
    function reason(error, where) {
        var said = text.reasonOf(error, "browse", where)
        return { words: said.words, canRetry: said.canRetry, needsAccount: said.needsAccount, tone: said.tone,
                 code: words(error.code), message: words(error.message) }
    }
    function readPerson() {
        isOwner = apiClient ? words(apiClient.homeRole) === "owner" : false
    }
    function hasEgressRights() {
        var rights = apiClient ? apiClient.capabilities : null
        return rights !== null && rights !== undefined && rights.indexOf("live_manage") >= 0
            && rights.indexOf("settings_manage") >= 0
    }

    // ---- starting, coming back, starting anew ----

    // The first time the page is in sight: the add-ons and their lists, and the owner's one read
    // of Live's network settings.
    function start() {
        if (started) {
            return
        }
        started = true
        if (!(generation >= firstGeneration())) {
            generation = firstGeneration()
        }
        readPerson()
        if (!signedIn()) {
            forget()
            return
        }
        askEgress()
        read("first")
    }
    function cameIntoSight() {
        if (state === "loading") {
            if (!reading) {
                kickNow()
            }
            return
        }
        if (state === "unreachable") {
            // A retry that fell due out of sight is sent once now, if the two minutes of retries
            // have not ended; after them the panel waits for the press.
            if (retryWaiting) {
                retryWaiting = false
                if (now() - firstFailedAt < retryFor) {
                    retryNow()
                } else {
                    autoRetry = false
                    retryTimer.stop()
                }
            }
            return
        }
        // With nothing to show, a read goes at once, however short the absence: an add-on put in
        // or switched on elsewhere shows on coming back. Cards shown wait for the five minutes.
        if (state === "off" || state === "noLive" || state === "nothingReady") {
            read("sight")
        } else if (state === "shown" && now() - lastAskedAt > sightAfter) {
            read("sight")
        }
    }
    function kick() {
        if (!kickPending) {
            kickPending = true
            Qt.callLater(root.kickNow)
        }
    }
    function kickNow() {
        kickPending = false
        if (state !== "loading" || reading || !active || !signedIn()) {
            return
        }
        askEgress()
        read("first")
    }

    // The owner's one read of Live's network settings. The value already held is taken now, and
    // again at each change the client tells; a failure of the read says nothing.
    function askEgress() {
        if (egressAsked || !isOwner || !hasEgressRights()) {
            return
        }
        egressAsked = true
        egress = copied(apiClient.liveEgressStatus, {})
        apiClient.fetchLiveEgressStatus()
    }

    // ---- asking ----

    // One read of the add-ons, their lists and the pages on show, unless a read is out, the page
    // is out of sight, or signed out. Where the person may not see Live TV only their own Refresh
    // reads: the right may have been given since. Returns whether it was sent.
    function read(kind) {
        if (!started || reading || !active || !signedIn()) {
            return false
        }
        if (state === "signedOut" || (state === "notAllowed" && kind !== "refresh")) {
            return false
        }
        readKind = kind
        lastAskedAt = now()
        if (kind === "clock") {
            lastClockAt = now()
        }
        // A mark that an add-on needs its account lasts until the next whole read: if it still
        // needs it, its page says so again in this read and it is marked anew.
        marks = ({})
        chain = { kind: kind, withIndex: true, providers: null, catalogs: null, addons: [], lists: [],
                  providerId: "", catalogId: "", filters: ({}), want: 1, pages: [], dropped: false, noKeep: false }
        send(ask(function() { return liveApiClient.browseProviders(root.generation) }), "providers")
        send(ask(function() { return liveApiClient.browseCatalogs(root.generation) }), "catalogs")
        return true
    }
    function send(requestId, role) {
        if (Number(requestId) > 0) {
            out[String(Number(requestId))] = role
        }
    }
    // One call to the client. The client may refuse or cancel the request inside the call,
    // before its number is handed back and kept: what it tells meanwhile is held, and taken on
    // the next turn, once the number is kept, exactly as when it is told later.
    function ask(call) {
        calling = true
        var requestId = 0
        try {
            requestId = call()
        } finally {
            calling = false
        }
        if (toldInside.length > 0) {
            Qt.callLater(root.takeToldInside)
        }
        return requestId
    }
    function takeToldInside() {
        var due = toldInside
        toldInside = []
        for (var i = 0; i < due.length; ++i) {
            if (due[i].kind === "failed") {
                failed(due[i].requestId, due[i].generation, due[i].error)
            } else {
                cancelled(due[i].requestId, due[i].generation)
            }
        }
    }
    // One page of the list the read has settled on.
    function askPage(after) {
        var c = chain
        send(ask(function() {
            return liveApiClient.browseCatalogItems(c.providerId, c.catalogId, c.filters, after, root.pageLimit, root.generation)
        }), "page")
    }
    // A choice or a filter: the first page of the list shown, alone.
    function pageRead(kind) {
        readKind = kind
        lastAskedAt = now()
        chain = { kind: kind, withIndex: false, providerId: addonId, catalogId: listId, filters: copied(filters, {}),
                  want: 1, pages: [] }
        askPage("")
    }
    // Every request out is let go; its number is forgotten first, so its cancellation is not
    // taken for news.
    function cancelOut() {
        var numbers = Object.keys(out)
        out = ({})
        for (var i = 0; i < numbers.length; ++i) {
            liveApiClient.cancel(Number(numbers[i]))
        }
    }
    // A new choice, filter or sign-in: what is out belongs to the one before.
    function newContext() {
        generation += 1
        cancelOut()
        readKind = ""
        chain = null
        queued = ""
        moreAgain = false
        moreRetried = false
        moreFailure = ({})
        listFailure = ({})
    }
    function endRead() {
        var whole = chain !== null && chain.withIndex === true
        readKind = ""
        checkFailed = false
        chain = null
        if (whole && clockTimer.running) {
            // The five minutes count from the end of the last whole read, so a read by the
            // minute's passing or a Refresh is not followed seconds later by the clock's.
            clockTimer.restart()
        }
        if (queued !== "") {
            var next = queued
            queued = ""
            Qt.callLater(function() { root.read(next) })
        }
    }

    // The toolbar's refresh, the older copy's "Refresh", a panel's "Try again". From the panel
    // that could not reach Live TV it starts the two minutes of retries anew.
    function refresh() {
        if (reading) {
            return false
        }
        // The person asks again: an add-on a page said needs its account is tried again too.
        marks = ({})
        if (state === "unreachable") {
            firstFailedAt = 0
            firstTries = 0
            retryWaiting = false
            retryTimer.stop()
            return read("retry")
        }
        return read("refresh")
    }
    function retryNow() {
        if (state !== "unreachable") {
            return
        }
        if (!active) {
            retryWaiting = true
            return
        }
        if (read("retry")) {
            firstTries += 1
        }
    }

    // ---- the person's choices ----

    function chooseAddon(providerId) {
        var id = words(providerId)
        if (state !== "shown" || !signedIn() || id === addonId) {
            return false
        }
        var row = addonOf(id)
        if (row === null || row.greyed) {
            return false
        }
        var choices = listsOf(index.catalogs || [], id)
        if (choices.length === 0) {
            return false
        }
        newContext()
        addonId = id
        lastAddon = id
        lists = choices
        var remembered = words(listByAddon[id])
        listId = hasList(choices, remembered) ? remembered : choices[0].catalogId
        listByAddon[id] = listId
        filters = cleanFilters(filtersByList[listKey(addonId, listId)], definitionOf(choices, listId))
        pageRead("choose")
        return true
    }
    function chooseList(catalogId) {
        var id = words(catalogId)
        if (state !== "shown" || !signedIn() || id === listId || !hasList(lists, id)) {
            return false
        }
        newContext()
        listId = id
        listByAddon[addonId] = id
        filters = cleanFilters(filtersByList[listKey(addonId, listId)], definitionOf(lists, listId))
        pageRead("choose")
        return true
    }
    // One filter changed; undefined, null, "" and [] unset it, and so does its default. The
    // values change at once and the list is read from its start with them.
    function setFilter(filterId, value) {
        var id = words(filterId)
        if (state !== "shown" || !signedIn()) {
            return false
        }
        var definitions = definitionOf(lists, listId)
        var definition = null
        for (var i = 0; i < definitions.length; ++i) {
            if (definitions[i].id === id) {
                definition = definitions[i]
            }
        }
        if (definition === null) {
            return false
        }
        var next = copied(filters, {})
        var given = valueFor(definition, value)
        if (given === undefined) {
            delete next[id]
        } else {
            next[id] = given
        }
        if (sameValue(sorted(next), sorted(filters))) {
            return false
        }
        takeFilters(next)
        return true
    }
    function clearFilters() {
        if (state !== "shown" || !signedIn() || Object.keys(filters).length === 0) {
            return false
        }
        takeFilters({})
        return true
    }
    function takeFilters(next) {
        newContext()
        filters = next
        filtersByList[listKey(addonId, listId)] = copied(next, {})
        pageRead("filter")
    }
    function sorted(map) {
        var out = {}
        Object.keys(map).sort().forEach(function(key) { out[key] = map[key] })
        return out
    }

    // ---- filters ----

    function definitionOf(choices, catalogId) {
        for (var i = 0; i < choices.length; ++i) {
            if (choices[i].catalogId === catalogId) {
                return choices[i].filters
            }
        }
        return []
    }
    function optionValues(definition) {
        return (definition.options || []).map(function(option) { return option.value })
    }
    // The value as it is held and sent, or undefined when it is not set or is the default.
    function valueFor(definition, value) {
        if (value === undefined || value === null) {
            return undefined
        }
        var type = definition.type
        var given
        if (type === "toggle") {
            given = value === true ? true : value === false ? false : undefined
        } else if (type === "multi_select") {
            var offered = optionValues(definition)
            var picked = []
            var values = plainList(value)
            for (var i = 0; i < values.length; ++i) {
                var one = words(values[i])
                if (offered.indexOf(one) >= 0 && picked.indexOf(one) < 0) {
                    picked.push(one)
                }
            }
            given = picked.length > 0 ? picked : undefined
        } else if (type === "single_select") {
            var choice = words(value)
            given = optionValues(definition).indexOf(choice) >= 0 ? choice : undefined
        } else if (type === "search") {
            var typed = words(value).trim().substring(0, 512)
            given = typed !== "" ? typed : undefined
        } else {
            var day = words(value).trim()
            given = day !== "" ? day : undefined
        }
        if (given === undefined || isDefault(definition, given)) {
            return undefined
        }
        return given
    }
    function isDefault(definition, value) {
        var fallback = definition["default"]
        if (fallback === null || fallback === undefined) {
            return false
        }
        if (value instanceof Array) {
            return fallback instanceof Array && value.slice().sort().join("\u001f") === fallback.slice().sort().join("\u001f")
        }
        return value === fallback
    }
    // The values held for a list, less those its definition no longer has or no longer offers.
    function cleanFilters(values, definitions) {
        var out = {}
        if (values === undefined || values === null) {
            return out
        }
        for (var i = 0; i < definitions.length; ++i) {
            var id = definitions[i].id
            if (values[id] !== undefined) {
                var kept = valueFor(definitions[i], values[id])
                if (kept !== undefined) {
                    out[id] = kept
                }
            }
        }
        return out
    }
    // The top row holds the list's first search and its first on/off filter; the rest are in the
    // Filter panel.
    function topRowIds(definitions) {
        var search = "", toggle = ""
        for (var i = 0; i < definitions.length; ++i) {
            if (search === "" && definitions[i].type === "search") {
                search = definitions[i].id
            }
            if (toggle === "" && definitions[i].type === "toggle") {
                toggle = definitions[i].id
            }
        }
        return [search, toggle]
    }
    function countFilters(choices, catalogId, values, panelOnly) {
        var definitions = definitionOf(choices || [], catalogId)
        var top = topRowIds(definitions)
        var counted = 0
        for (var i = 0; i < definitions.length; ++i) {
            var id = definitions[i].id
            if (values[id] === undefined) {
                continue
            }
            if (panelOnly && top.indexOf(id) >= 0) {
                continue
            }
            counted += 1
        }
        return counted
    }

    // ---- what the client answers ----

    function answered(requestId, answerGeneration, kind, data) {
        if (playRequest !== 0 && requestId === playRequest) {
            if (answerGeneration === playGeneration && kind === "item") {
                playAnswered(data)
            }
            return
        }
        var role = out[String(requestId)]
        if (role === undefined || answerGeneration !== generation) {
            return
        }
        delete out[String(requestId)]
        if (role === "providers") {
            chain.providers = providersCopy(data)
            indexPart()
        } else if (role === "catalogs") {
            chain.catalogs = catalogsCopy(data)
            indexPart()
        } else if (role === "page") {
            pageAnswered(pageCopy(data))
        } else if (role === "more") {
            moreAnswered(pageCopy(data))
        }
    }
    function failed(requestId, answerGeneration, error) {
        if (playRequest !== 0 && requestId === playRequest) {
            if (answerGeneration === playGeneration) {
                playFailed(errorCopy(error))
            }
            return
        }
        var role = out[String(requestId)]
        if (role === undefined || answerGeneration !== generation) {
            return
        }
        delete out[String(requestId)]
        if (role === "more") {
            moreFailed(errorCopy(error))
        } else {
            chainFailed(errorCopy(error), role)
        }
    }
    // A cancellation the store did not ask for (the sign-in or the server changing): the read
    // ends, nothing taken, nothing said.
    function cancelled(requestId, answerGeneration) {
        if (playRequest !== 0 && requestId === playRequest) {
            playFrom = null
            playProvider = null
            playAddon = null
            endPlay()
            return
        }
        if (out[String(requestId)] === undefined) {
            return
        }
        delete out[String(requestId)]
        cancelOut()
        moreAgain = false
        queued = ""
        readKind = ""
        chain = null
        if (state === "loading") {
            kick()
        }
    }

    // ---- copies of the answers ----

    function providersCopy(data) {
        var providers = plainList(data.providers).map(function(one) {
            return { providerId: root.words(one.providerId), instanceId: root.words(one.instanceId),
                     extensionId: root.words(one.extensionId), name: root.words(one.name),
                     readiness: root.words(one.readiness), disabledReason: root.words(one.disabledReason),
                     accountState: root.words(one.accountState) }
        })
        return { providers: providers, errors: plainList(data.errors).map(errorCopy), stale: data.stale === true }
    }
    function catalogsCopy(data) {
        var catalogs = plainList(data.catalogs).map(function(one) {
            return { providerId: root.words(one.providerId), catalogId: root.words(one.catalogId), name: root.words(one.name),
                     filters: root.filtersCopy(one.filters) }
        })
        return { catalogs: catalogs, errors: plainList(data.errors).map(errorCopy), stale: data.stale === true,
                 partial: data.partial === true }
    }
    // A list's filters: { id, label, type, required, default, options: [{ value, label }] }. A
    // default is a bool, a string, a list of strings or null.
    function filtersCopy(value) {
        return plainList(value).map(function(one) {
            var given = one["default"]
            var fallback = given === null || given === undefined ? null
                         : typeof given === "object" ? root.stringList(given) : given
            return { id: root.words(one.id), label: root.words(one.label), type: root.words(one.type),
                     required: one.required === true, "default": fallback,
                     options: root.plainList(one.options).map(function(option) {
                         return { value: root.words(option.value), label: root.words(option.label) }
                     }) }
        })
    }
    function pageCopy(data) {
        return { providerId: words(data.providerId), catalogId: words(data.catalogId),
                 items: plainList(data.items).map(itemCopy), cursor: words(data.cursor), stale: data.stale === true }
    }
    // What a card needs of a programme. Times are read from startsAt and endsAt only.
    function itemCopy(item) {
        var background = item.background, poster = item.poster
        var url = background && words(background.url) !== "" ? words(background.url)
                : poster && words(poster.url) !== "" ? words(poster.url) : ""
        return { providerId: words(item.providerId), itemKey: words(item.itemKey), itemType: words(item.itemType),
                 title: words(item.title), subtitle: words(item.subtitle), status: words(item.status),
                 startsAt: text.instant(item, "starts"), endsAt: text.instant(item, "ends"),
                 picture: url === "" ? "" : words(apiClient.baseUrl).replace(/\/+$/, "") + url,
                 badges: stringList(item.badges) }
    }
    // A whole programme, as one programme's page reads it: its times in milliseconds, or null.
    function programmeCopy(item) {
        function art(one) {
            return one ? { artworkId: root.words(one.artworkId), url: root.words(one.url), kind: root.words(one.kind) } : null
        }
        var starts = text.instant(item, "starts"), ends = text.instant(item, "ends")
        return { providerId: words(item.providerId), itemKey: words(item.itemKey), itemType: words(item.itemType),
                 title: words(item.title), subtitle: words(item.subtitle), description: words(item.description),
                 status: words(item.status), startsAt: starts < 0 ? null : starts, endsAt: ends < 0 ? null : ends,
                 poster: art(item.poster), background: art(item.background), logo: art(item.logo),
                 categories: stringList(item.categories), badges: stringList(item.badges),
                 facts: plainList(item.facts).map(function(fact) {
                     return { label: root.words(fact.label), value: root.words(fact.value) }
                 }) }
    }
    function itemAnswerCopy(data) {
        return { item: programmeCopy(data.item || ({})),
                 streams: plainList(data.streams).map(function(one) {
                     return { streamOptionKey: root.words(one.streamOptionKey), label: root.words(one.label),
                              quality: root.words(one.quality), language: root.words(one.language),
                              protocolHint: root.words(one.protocolHint), priority: Number(one.priority) || 0 }
                 }),
                 stale: data.stale === true, errors: plainList(data.errors).map(errorCopy) }
    }

    // ---- the add-ons and the choice ----

    function listsOf(catalogs, providerId) {
        return catalogs.filter(function(one) { return one.providerId === providerId }).map(function(one) {
            return { catalogId: one.catalogId, name: one.name, filters: root.copied(one.filters, []) }
        })
    }
    function hasList(choices, catalogId) {
        for (var i = 0; i < choices.length; ++i) {
            if (choices[i].catalogId === catalogId) {
                return true
            }
        }
        return false
    }
    function errorFor(errors, providerId) {
        for (var i = 0; i < errors.length; ++i) {
            if (errors[i].providerId === providerId) {
                return errors[i]
            }
        }
        return null
    }
    function heldBack(row) {
        return ["needs_account", "disabled", "unavailable"].indexOf(row.readiness) >= 0 || marks[row.providerId] === true
    }
    // An add-on is greyed when it cannot be chosen now: its readiness, its account, or no list.
    function addonRows(providers, catalogs) {
        return providers.providers.map(function(one) {
            var choices = root.listsOf(catalogs.catalogs, one.providerId)
            var error = root.errorFor(catalogs.errors, one.providerId)
            var marked = root.marks[one.providerId] === true
            var needs = one.readiness === "needs_account" || marked || (error !== null && error.code === "LIVE_ACCOUNT_REQUIRED")
            var greyed = root.heldBack(one) || choices.length === 0
            return { providerId: one.providerId, instanceId: one.instanceId, extensionId: one.extensionId, name: one.name,
                     readiness: one.readiness, disabledReason: one.disabledReason, accountState: one.accountState,
                     greyed: greyed,
                     reasonWords: greyed ? root.text.addonReason(one, marked ? { code: "LIVE_ACCOUNT_REQUIRED" } : error) : "",
                     needsAccount: needs, reconnect: needs && one.accountState === "connected" }
        })
    }
    // The add-on and list a read shows: the one remembered if it can still be chosen, else the
    // first that can; its list remembered, else its first. An answer that is partial or an older
    // copy and lacks the list shown keeps the choice and reads its pages.
    function settleChoice(c) {
        c.addons = addonRows(c.providers, c.catalogs)
        var wanted = lastAddon !== "" ? lastAddon : addonId
        var keep = (c.catalogs.partial || c.catalogs.stale || c.providers.stale) && !c.noKeep
        if (keep && wanted !== "" && wanted === addonId && listId !== "") {
            var current = findAddon(c.addons, wanted)
            if (current !== null && !heldBack(current) && !hasList(listsOf(c.catalogs.catalogs, wanted), listId)) {
                current.greyed = false
                current.reasonWords = ""
                c.providerId = wanted
                c.catalogId = listId
                c.lists = copied(lists, [])
                return
            }
        }
        var pick = ""
        var remembered = findAddon(c.addons, wanted)
        if (remembered !== null && !remembered.greyed) {
            pick = wanted
        } else {
            for (var i = 0; i < c.addons.length; ++i) {
                if (!c.addons[i].greyed) {
                    pick = c.addons[i].providerId
                    break
                }
            }
        }
        c.providerId = pick
        c.catalogId = ""
        c.lists = []
        if (pick === "") {
            return
        }
        c.lists = listsOf(c.catalogs.catalogs, pick)
        var chosen = words(listByAddon[pick])
        c.catalogId = hasList(c.lists, chosen) ? chosen : c.lists[0].catalogId
    }
    function findAddon(rows, providerId) {
        for (var i = 0; i < rows.length; ++i) {
            if (rows[i].providerId === providerId) {
                return rows[i]
            }
        }
        return null
    }

    // ---- a read, step by step ----

    // Both halves of the index have answered: the add-on and the list are settled, then the
    // pages are read one after another.
    function indexPart() {
        var c = chain
        if (c.providers === null || c.catalogs === null) {
            return
        }
        if (c.providers.providers.length === 0) {
            finishPanel("noLive")
            return
        }
        pagesFor(c)
    }
    function pagesFor(c) {
        settleChoice(c)
        if (c.providerId === "") {
            finishPanel("nothingReady")
            return
        }
        var sameList = c.providerId === addonId && c.catalogId === listId && state === "shown"
        // A read because the place for "more" ran out reads every page on show again, so it ends
        // with a fresh place; any other read asks again for four pages at most.
        var most = c.kind === "again" ? pagesShown : Math.min(pagesShown, pagesAgain)
        c.want = sameList ? Math.max(1, most) : 1
        c.filters = cleanFilters(filtersByList[listKey(c.providerId, c.catalogId)], definitionOf(c.lists, c.catalogId))
        c.pages = []
        askPage("")
    }
    function pageAnswered(page) {
        var c = chain
        if (page.providerId !== c.providerId || page.catalogId !== c.catalogId) {
            // An answer for another list is no answer for this one.
            chainFailed({ code: "LIVE_CLIENT_CONTEXT_MISMATCH", message: "The answer was for another list.", retryable: true }, "page")
            return
        }
        c.pages.push(page)
        if (c.withIndex && c.pages.length < c.want && page.cursor !== "") {
            askPage(page.cursor)
            return
        }
        if (c.withIndex) {
            finishRead(c)
        } else {
            finishPageRead(c)
        }
    }

    // A whole read ended well: the add-ons, the lists, the notice and the cards are taken at once.
    function finishRead(c) {
        var sameList = c.providerId === addonId && c.catalogId === listId && state === "shown"
        takeIndex(c)
        var items = []
        c.pages.forEach(function(one) { items = items.concat(one.items) })
        var rows = buildRows(items, {}, rowsByKey())
        // The rows of the first four pages, which a read by the clock asks for again.
        var fresh = 0
        c.pages.slice(0, pagesAgain).forEach(function(one) { fresh += one.items.length })
        var last = c.pages[c.pages.length - 1]
        // Beyond four pages: the rows held from page five on stay after the new ones, less those
        // the new pages now hold, while the list goes on past the pages read again. The place for
        // "more" stays the one the last page taken gave. A read again after the place ran out
        // has read every page on show, and takes the fresh place.
        var beyond = sameList && c.kind !== "again" && c.pages.length === pagesAgain && last.cursor !== ""
                   && held.length > headCount ? held.slice(headCount) : []
        if (beyond.length > 0) {
            var present = {}
            rows.forEach(function(row) { present[row.key] = true })
            var counted = countLikeness(rows)
            beyond.forEach(function(row) {
                if (present[row.key] === true) {
                    return
                }
                var like = root.likenessOfKey(row.key)
                counted[like] = (counted[like] || 0) + 1
                var key = counted[like] === 1 ? like : like + "#" + counted[like]
                present[key] = true
                rows.push(root.withKey(row, key))
            })
        } else {
            pagesShown = c.pages.length
            cursor = last.cursor
        }
        headCount = fresh
        listStale = c.providers.stale || c.catalogs.stale || c.pages.some(function(one) { return one.stale })
        setRows(rows)
        settleAt("shown")
        readAt = now()
        staleSince = 0
        staleSaid = false
        var afterAgain = c.kind === "again" && moreAgain
        moreAgain = false
        endRead()
        if (afterAgain) {
            // The list was read again because its place for "more" ran out: one more "Show more"
            // by itself, with the fresh place.
            if (hasMore) {
                moreRetried = true
                sendMore()
            } else {
                moreRetried = false
            }
        }
    }
    // A choice or a filter's first page: the cards of the list as it is now.
    function finishPageRead(c) {
        var page = c.pages[0]
        var rows = buildRows(page.items, {}, rowsByKey())
        pagesShown = 1
        cursor = page.cursor
        headCount = rows.length
        listStale = (index.stale === true) || page.stale
        // These cards were just read: a whole read that failed before speaks of none of them.
        staleSaid = false
        setRows(rows)
        listFailure = ({})
        endRead()
    }
    function takeIndex(c) {
        addons = c.addons
        index = { catalogs: c.catalogs.catalogs, errors: c.providers.errors.concat(c.catalogs.errors),
                  stale: c.providers.stale || c.catalogs.stale }
        lists = c.lists
        addonId = c.providerId
        listId = c.catalogId
        if (addonId !== "") {
            lastAddon = addonId
            listByAddon[addonId] = listId
            filtersByList[listKey(addonId, listId)] = copied(c.filters, {})
        }
        filters = copied(c.filters, {})
    }
    // A whole read ended in one of its states: it is reckoned once and set once, so a read that
    // ends where it began shows no other state on the way, and what is bound to the state runs
    // only when it really changes. The state comes last, so what it wakes finds the failure gone.
    function settleAt(next) {
        failure = ({})
        listFailure = ({})
        firstFailedAt = 0
        firstTries = 0
        retryWaiting = false
        autoRetry = false
        retryTimer.stop()
        lastTick = now()
        state = next
    }
    // The read ended in one of the panels: no add-on brings Live TV, or none can be chosen.
    function finishPanel(next) {
        var c = chain
        c.lists = []
        c.providerId = ""
        c.catalogId = ""
        c.filters = ({})
        takeIndex(c)
        clearRows()
        settleAt(next)
        readAt = now()
        staleSince = 0
        staleSaid = false
        listStale = false
        moreAgain = false
        endRead()
    }

    // ---- when a read fails ----

    function chainFailed(error, role) {
        var c = chain
        var code = error.code
        if (role === "providers" || role === "catalogs") {
            // The rest of the read is let go: nothing of it is taken.
            cancelOut()
            if (code === "LIVE_PROVIDER_NOT_FOUND") {
                toPanel("off")
                return
            }
            if (code === "LIVE_CAPABILITY_REQUIRED") {
                toPanel("notAllowed")
                return
            }
            readFailed(c, error)
            return
        }
        if (c.withIndex && code === "LIVE_ACCOUNT_REQUIRED") {
            // The add-on needs its account after all: it is greyed, and the read settles anew.
            marks[c.providerId] = true
            c.noKeep = true
            pagesFor(c)
            return
        }
        if (c.withIndex && code === "LIVE_PROVIDER_NOT_FOUND" && !c.dropped) {
            // The list is gone: the next list is read instead, once.
            var gone = c.catalogId
            var owner = c.providerId
            c.dropped = true
            c.noKeep = true
            c.catalogs.catalogs = c.catalogs.catalogs.filter(function(one) {
                return !(one.providerId === owner && one.catalogId === gone)
            })
            if (words(listByAddon[owner]) === gone) {
                delete listByAddon[owner]
            }
            pagesFor(c)
            return
        }
        if (c.withIndex && code === "LIVE_PROVIDER_NOT_FOUND" && endsLikeFirst(c.kind)) {
            // The next list is gone too in the first read: Live TV was switched off meanwhile.
            cancelOut()
            toPanel("off")
            return
        }
        if (!c.withIndex) {
            pageReadFailed(c, error)
            return
        }
        readFailed(c, error)
    }
    // A read whose failure ends as a failed first read ends: the first read and its tries, and
    // the person's own Refresh where only a panel stands (switched off, no Live TV, not allowed),
    // since there is no list there to keep. A read by the clock or on coming back stays quiet.
    function endsLikeFirst(kind) {
        if (state === "loading" || state === "unreachable") {
            return true
        }
        return kind === "refresh" && (state === "off" || state === "noLive" || state === "notAllowed")
    }
    // A read of the index and pages failed (not for one of the endings above).
    function readFailed(c, error) {
        var kind = c.kind
        var startedFromMore = kind === "again" && moreAgain
        moreAgain = false
        if (error.code === "LIVE_ACCOUNT_REQUIRED") {
            marks[c.providerId] = true
        }
        endRead()
        if (endsLikeFirst(kind)) {
            if (state !== "loading" && state !== "unreachable") {
                // The tries count from this failure, as after a first read.
                firstFailedAt = 0
                firstTries = 0
            }
            unreachable(error)
            return
        }
        if (startedFromMore) {
            moreRetried = false
            moreFailure = reason(error, "list")
            return
        }
        if (kind === "refresh" && (state === "nothingReady" || state === "shown")) {
            // An add-on's account line, when it stands, keeps the notice; its note says this.
            checkFailed = true
        }
        if (state === "nothingReady" && kind === "refresh") {
            // The person's own Refresh is answered here too, with the words it has on a list.
            staleSaid = true
            return
        }
        if (state !== "shown") {
            return
        }
        if (staleSince === 0) {
            staleSince = now()
        }
        // A read by the clock says nothing until the list is older than fifteen minutes; the
        // person's own Refresh is told at once.
        if (kind === "refresh" || now() - readAt > staleAfter) {
            staleSaid = true
        }
    }
    function unreachable(error) {
        state = "unreachable"
        failure = reason(error, "index")
        clearRows()
        if (firstFailedAt === 0) {
            firstFailedAt = now()
        }
        // Never by itself after an answer Elixir could not read: the server was reached.
        autoRetry = text.triesByItself(error, "browse", "index") && now() - firstFailedAt < retryFor
        if (autoRetry) {
            var wait = retryInterval
            if (typeof error.retryAfterSeconds === "number") {
                wait = Math.max(retryInterval, error.retryAfterSeconds * 1000)
            }
            retryTimer.interval = wait
            retryTimer.restart()
        } else {
            retryTimer.stop()
        }
    }
    // Live switched off, or the person may not see it: everything shown goes.
    function toPanel(next) {
        moreAgain = false
        moreRetried = false
        endRead()
        clearRows()
        addons = []
        lists = []
        addonId = ""
        listId = ""
        filters = ({})
        index = ({ errors: [], stale: false })
        listStale = false
        staleSaid = false
        checkFailed = false
        failure = ({})
        firstFailedAt = 0
        retryWaiting = false
        autoRetry = false
        retryTimer.stop()
        state = next
    }
    // A choice or a filter could not read its list: the cards of the old one go and the list's
    // panel says why.
    function pageReadFailed(c, error) {
        if (error.code === "LIVE_ACCOUNT_REQUIRED") {
            marks[c.providerId] = true
            addons = addons.map(function(row) {
                if (row.providerId !== c.providerId) {
                    return row
                }
                var next = root.copied(row, {})
                next.needsAccount = true
                next.reconnect = next.accountState === "connected"
                return next
            })
        }
        if (error.code === "LIVE_PROVIDER_NOT_FOUND") {
            // The list vanished: the add-ons and lists are read again once this read has ended.
            queued = "refresh"
        }
        clearRows()
        listFailure = reason(error, "list")
        endRead()
    }

    // ---- "Show more" ----

    function showMore() {
        if (reading || !hasMore || state !== "shown" || !signedIn()) {
            return false
        }
        moreRetried = false
        sendMore()
        return true
    }
    function sendMore() {
        readKind = "more"
        lastAskedAt = now()
        moreFailure = ({})
        var asked = copied(filters, {})
        send(ask(function() {
            return liveApiClient.browseCatalogItems(root.addonId, root.listId, asked, root.cursor, root.pageLimit, root.generation)
        }), "more")
    }
    function moreAnswered(page) {
        if (page.providerId !== addonId || page.catalogId !== listId) {
            moreFailed({ code: "LIVE_CLIENT_CONTEXT_MISMATCH", message: "The answer was for another list.", retryable: true })
            return
        }
        var rows = held.slice()
        rows = rows.concat(buildRows(page.items, countLikeness(rows), {}))
        cursor = page.cursor
        pagesShown += 1
        if (pagesShown <= pagesAgain) {
            headCount = rows.length
        }
        if (page.stale) {
            listStale = true
        }
        setRows(rows)
        moreRetried = false
        moreFailure = ({})
        endRead()
    }
    function moreFailed(error) {
        if (error.code === "LIVE_INVALID_REQUEST" && !moreRetried) {
            // The place for "more" ran out on the server: the list is read again, and then asked
            // once more by itself.
            readKind = ""
            moreAgain = true
            if (read("again")) {
                return
            }
            moreAgain = false
        }
        if (error.code === "LIVE_ACCOUNT_REQUIRED") {
            marks[addonId] = true
        }
        if (error.code === "LIVE_PROVIDER_NOT_FOUND") {
            queued = "refresh"
        }
        moreRetried = false
        moreFailure = reason(error, "list")
        endRead()
    }

    // ---- the rows ----

    function likenessOfKey(key) {
        return key.replace(/#\d+$/, "")
    }
    function countLikeness(rows) {
        var counted = {}
        rows.forEach(function(row) {
            var like = root.likenessOfKey(row.key)
            counted[like] = (counted[like] || 0) + 1
        })
        return counted
    }
    function rowsByKey() {
        var out = {}
        held.forEach(function(row) { out[row.key] = row })
        return out
    }
    function withKey(row, key) {
        var next = copied(row, {})
        next.key = key
        next.addonName = addons.length >= 2 ? addonNameOf(next.providerId) : ""
        next.playBusy = key === playing
        return next
    }
    function addonNameOf(providerId) {
        var row = findAddon(addons, providerId)
        return text.addonName(row === null ? "" : row.name)
    }
    // Rows for programmes in the add-on's order, keyed by their likeness: the nth of the same
    // likeness (counted on from `counted`) gets "#n". A card that stays keeps its picture.
    function buildRows(items, counted, before) {
        var at = now()
        var several = addons.length >= 2
        var rows = []
        for (var i = 0; i < items.length; ++i) {
            var item = items[i]
            var like = text.likenessOf(item)
            counted[like] = (counted[like] || 0) + 1
            var key = counted[like] === 1 ? like : like + "#" + counted[like]
            var picture = item.picture, pictureAt = at
            var old = before[key]
            if (old !== undefined && !(at - old.pictureAt > pictureKeep) && !(old.picture === "" && item.picture !== "")) {
                picture = old.picture
                pictureAt = old.pictureAt
            }
            rows.push({
                key: key, providerId: item.providerId, itemKey: item.itemKey, itemType: item.itemType,
                title: item.title, subtitle: item.subtitle, status: item.status, stateWord: text.stateWord(item.status),
                startsAt: item.startsAt, endsAt: item.endsAt,
                time: text.cardTime(item.status, item.startsAt, item.endsAt, at),
                progress: text.progress(item.status, item.startsAt, item.endsAt, at),
                picture: picture, pictureAt: pictureAt, badges: item.badges.slice(),
                addonName: several ? addonNameOf(item.providerId) : "",
                canPlay: item.status === "live", playBusy: key === playing
            })
        }
        return rows
    }
    function setRows(rows) {
        held = rows
        list.setItems(rows)
        count = rows.length
    }
    function clearRows() {
        held = []
        headCount = 0
        cursor = ""
        pagesShown = 0
        if (list.count > 0) {
            list.setItems([])
        }
        count = 0
    }

    // ---- the minute ----

    // The time words and lines of progress follow the clock, without asking. When the clock has
    // passed the listed start or end of a card, the list is read again, at most once a minute;
    // a passing that must wait is kept for the next minute.
    function tick() {
        var at = now()
        var passed = false
        var next = []
        for (var i = 0; i < held.length; ++i) {
            var row = held[i]
            var time = text.cardTime(row.status, row.startsAt, row.endsAt, at)
            var progress = text.progress(row.status, row.startsAt, row.endsAt, at)
            if ((row.startsAt > lastTick && row.startsAt <= at) || (row.endsAt > lastTick && row.endsAt <= at)) {
                passed = true
            }
            if (time !== row.time || progress !== row.progress) {
                var changed = copied(row, {})
                changed.time = time
                changed.progress = progress
                list.patch(row.key, { time: time, progress: progress })
                next.push(changed)
            } else {
                next.push(row)
            }
        }
        held = next
        if (!passed) {
            lastTick = at
        } else if (at - lastClockAt > clockGap && read("clock")) {
            lastTick = at
        }
    }

    // ---- the play button ----

    // A card's play button: the programme is read under its own number, then the player opens
    // on its first picture, or, when it cannot play, the programme's page opens and says why.
    function play(key) {
        if (playing !== "" || playRequest !== 0 || !signedIn() || !active) {
            return false
        }
        var row = heldRow(words(key))
        if (row === null || row.canPlay !== true) {
            return false
        }
        // The card's copy is taken before its button shows busy, so it carries no busy mark.
        playFrom = rowOf(row.key)
        playing = row.key
        markPlay(row.key, true)
        playProvider = providerOf(row.providerId)
        playAddon = addonOf(row.providerId)
        playGeneration = generation
        playRequest = Number(ask(function() { return liveApiClient.browseItem(row.providerId, row.itemKey, root.generation) }))
        return true
    }
    function heldRow(key) {
        for (var i = 0; i < held.length; ++i) {
            if (held[i].key === key) {
                return held[i]
            }
        }
        return null
    }
    function markPlay(key, busy) {
        var row = heldRow(key)
        if (row === null) {
            return
        }
        held = held.map(function(one) {
            if (one.key !== key) {
                return one
            }
            var next = root.copied(one, {})
            next.playBusy = busy
            return next
        })
        list.patch(key, { playBusy: busy })
    }
    function endPlay() {
        var key = playing
        playing = ""
        playRequest = 0
        playGeneration = 0
        if (key !== "") {
            markPlay(key, false)
        }
    }
    function addonNeedsAccount(providerId) {
        if (marks[providerId] === true) {
            return true
        }
        var row = findAddon(addons, providerId)
        return row !== null && row.needsAccount === true
    }
    function playAnswered(data) {
        var answer = itemAnswerCopy(data)
        var from = playFrom, provider = playProvider, addon = playAddon
        var providerId = from.providerId
        playFrom = null
        playProvider = null
        playAddon = null
        endPlay()
        if (!active) {
            return
        }
        var item = answer.item
        if (item.status === "live" && answer.streams.length > 0 && !addonNeedsAccount(providerId)) {
            opened("player", {
                providerId: providerId,
                itemKey: item.itemKey,
                streamOptionKey: answer.streams[0].streamOptionKey,
                title: text.untitled(item.title),
                listedEnd: item.endsAt === null ? null : item.endsAt,
                provider: provider,
                programme: from
            })
            return
        }
        opened("programme", { providerId: providerId, itemKey: item.itemKey !== "" ? item.itemKey : from.itemKey,
                              card: from, addon: addon, given: { data: answer } })
    }
    function playFailed(error) {
        var from = playFrom, addon = playAddon
        playFrom = null
        playProvider = null
        playAddon = null
        endPlay()
        if (error.code === "LIVE_ACCOUNT_REQUIRED") {
            marks[from.providerId] = true
            addons = addons.map(function(row) {
                if (row.providerId !== from.providerId) {
                    return row
                }
                var next = root.copied(row, {})
                next.needsAccount = true
                next.reconnect = next.accountState === "connected"
                return next
            })
        }
        if (!active) {
            return
        }
        var now_ = addonOf(from.providerId)
        opened("programme", { providerId: from.providerId, itemKey: from.itemKey, card: from,
                              addon: now_ !== null ? now_ : addon, given: { error: error } })
    }

    // ---- what the pages read ----

    // A plain copy of a card's row, with its newest key; null when there is none.
    function rowOf(key) {
        var row = heldRow(words(key))
        return row === null ? null : copied(row, null)
    }
    function freshKeyOf(key) {
        var row = heldRow(words(key))
        return row === null ? null : { itemKey: row.itemKey, providerId: row.providerId }
    }
    // The add-on as the player is handed it.
    function providerOf(providerId) {
        var row = findAddon(addons, words(providerId))
        return row === null ? null : { providerId: row.providerId, name: row.name, extensionId: row.extensionId,
                                       instanceId: row.instanceId, accountState: row.accountState }
    }
    // A plain copy of the add-on's row, as one programme's page is handed it.
    function addonOf(providerId) {
        var row = findAddon(addons, words(providerId))
        return row === null ? null : copied(row, null)
    }

    // ---- the notice and the panel ----

    function vpnNeeded() {
        if (!isOwner || !egressAsked || !hasEgressRights() || egress === null || Object.keys(egress).length === 0) {
            return false
        }
        return demandsVpn(ruleMode()) && egress.ready === false
    }
    // Whether Live TV cannot play a programme from the internet while the server says its VPN is
    // not ready: the server then refuses it under every rule but "Off", whether or not "play
    // without it" is switched on.
    function demandsVpn(mode) {
        return mode !== "off"
    }
    function modeStrength(mode) {
        if (mode === "require_protected") {
            return 2
        }
        if (mode === "prefer_protected") {
            return 1
        }
        return 0
    }
    // The rule that stands for this person on any add-on Live TV shows, as the server reckons
    // it for a start: the strictest of the server's built-in default, the row saved for everyone,
    // a row for the add-on and this person's own row (set-up's ruleInForceOf). With no add-on
    // shown, the first, second and last of these. The strictest over the add-ons is given, since
    // the line speaks for this person watching any of them.
    function ruleMode() {
        var profile = apiClient ? words(apiClient.activeProfileId) : ""
        var mode = words(setupWords.ruleInForceOf(egress, "", profile).mode) || "off"
        for (var i = 0; i < addons.length; ++i) {
            var one = words(setupWords.ruleInForceOf(egress, addons[i].providerId, profile).mode) || "off"
            if (modeStrength(one) > modeStrength(mode)) {
                mode = one
            }
        }
        return mode
    }
    // At most one line: the VPN, then an add-on's account (the one shown first), then add-ons
    // that could not be reached, then an older copy.
    function noticeNow() {
        if (state !== "shown" && state !== "nothingReady") {
            return text.notice("", {})
        }
        if (vpnNeeded()) {
            return text.notice("vpn", { isOwner: isOwner })
        }
        var needing = null
        var shownRow = findAddon(addons, addonId)
        if (shownRow !== null && shownRow.needsAccount) {
            needing = shownRow
        }
        for (var i = 0; needing === null && i < addons.length; ++i) {
            if (addons[i].needsAccount) {
                needing = addons[i]
            }
        }
        if (needing !== null) {
            return text.notice("account", { isOwner: isOwner, name: needing.name, reconnect: needing.reconnect,
                                            addonId: needing.providerId, checkFailed: checkFailed })
        }
        var names = [], first = ""
        var seen = {}
        var errors = index.errors || []
        for (var e = 0; e < errors.length; ++e) {
            var error = errors[e]
            if (error.code === "LIVE_ACCOUNT_REQUIRED" || seen[words(error.providerId)] === true) {
                continue
            }
            seen[words(error.providerId)] = true
            var row = findAddon(addons, words(error.providerId))
            names.push(row === null ? "" : row.name)
            if (first === "") {
                first = words(error.providerId)
            }
        }
        if (names.length > 0) {
            return text.notice("unreached", { names: names, addonId: first })
        }
        // The older copy's line speaks of the cards on the page: a list with none (one that could
        // not be read, or an empty one) shows its panel alone. Nothing ready keeps the line after
        // the person's own Refresh failed.
        if ((state === "shown" && count > 0 && (listStale || staleSaid)) || (state === "nothingReady" && staleSaid)) {
            return text.notice("stale", {})
        }
        return text.notice("", {})
    }
    function panelNow() {
        var ctx = { isOwner: isOwner, retrying: autoRetry && (retryWaiting || retryTimer.running || readKind === "retry"),
                    failure: failure.words === undefined ? null : failure, addons: addons }
        if (state === "nothingReady") {
            // The one add-on needs its account and the notice line says so: the line alone. Else
            // the panel stays, but never with a button that repeats the line's.
            var line = noticeNow()
            if (addons.length === 1 && line.kind === "account") {
                return text.panel("", {})
            }
            var said = text.panel(state, ctx)
            if (said.button !== "" && said.button === line.button) {
                said.button = ""
                said.action = ""
            }
            return said
        }
        if (state === "off" || state === "noLive" || state === "notAllowed" || state === "unreachable") {
            return text.panel(state, ctx)
        }
        if (state === "shown" && count === 0 && readKind !== "choose" && readKind !== "filter") {
            if (listFailure.words !== undefined) {
                return text.panel("listFailed", { isOwner: isOwner, failure: listFailure })
            }
            return text.panel(anyFilterSet ? "noMatch" : "emptyList", { isOwner: isOwner })
        }
        return text.panel("", {})
    }

    // ---- the sign-in, the server and the profile changing ----

    // A change of server, account sign-in, profile or rights: everything known belongs to the
    // one before. The store starts as on its first day (on the next turn, or when next in sight).
    function startAnew() {
        reset("loading")
        readPerson()
        if (started && active) {
            kick()
        }
    }
    // Signed out: everything stops, and late ends are let go.
    function forget() {
        reset("signedOut")
    }
    function reset(next) {
        cancelOut()
        if (playRequest !== 0) {
            var number = playRequest
            playRequest = 0
            liveApiClient.cancel(number)
        }
        playing = ""
        playGeneration = 0
        playFrom = null
        playProvider = null
        playAddon = null
        generation += 1
        readKind = ""
        chain = null
        queued = ""
        list.clear()
        held = []
        count = 0
        headCount = 0
        cursor = ""
        pagesShown = 0
        addons = []
        lists = []
        addonId = ""
        listId = ""
        filters = ({})
        listByAddon = ({})
        lastAddon = ""
        filtersByList = ({})
        marks = ({})
        index = ({ errors: [], stale: false })
        readAt = 0
        lastAskedAt = 0
        staleSince = 0
        staleSaid = false
        checkFailed = false
        listStale = false
        listFailure = ({})
        moreFailure = ({})
        failure = ({})
        firstFailedAt = 0
        firstTries = 0
        retryWaiting = false
        autoRetry = false
        retryTimer.stop()
        lastClockAt = 0
        lastTick = 0
        moreAgain = false
        moreRetried = false
        egressAsked = false
        egress = ({})
        state = next
    }

    // An add-on's account was connected (on any page): its list is read again, if it is one of
    // the add-ons here (and the same copy of it, when the add-on's copy is known).
    function accountSetUp(extensionId, instanceId) {
        var row = null
        for (var i = 0; i < addons.length; ++i) {
            if (addons[i].extensionId === extensionId && (addons[i].instanceId === "" || addons[i].instanceId === instanceId)) {
                row = addons[i]
            }
        }
        if (row === null || state === "signedOut") {
            return
        }
        delete marks[row.providerId]
        if (!active) {
            lastAskedAt = 0
            return
        }
        if (reading) {
            queued = "account"
            return
        }
        read("account")
    }

    Connections {
        target: liveApiClient
        function onBrowseAnswered(requestId, answerGeneration, kind, data) {
            root.answered(Number(requestId), Number(answerGeneration), String(kind), data)
        }
        function onRequestFailed(requestId, answerGeneration, endpoint, error) {
            if (root.calling) {
                // Told inside the call, before its number is kept: copied now, taken next turn.
                root.toldInside.push({ kind: "failed", requestId: Number(requestId), generation: Number(answerGeneration),
                                       error: root.errorCopy(error) })
                return
            }
            root.failed(Number(requestId), Number(answerGeneration), error)
        }
        function onRequestCancelled(requestId, answerGeneration) {
            if (root.calling) {
                root.toldInside.push({ kind: "cancelled", requestId: Number(requestId), generation: Number(answerGeneration) })
                return
            }
            root.cancelled(Number(requestId), Number(answerGeneration))
        }
        function onAuthContextInvalidated() {
            if (root.started && root.state !== "signedOut") {
                root.startAnew()
            }
        }
    }
    Connections {
        target: apiClient
        function onAuthTokenChanged() {
            if (root.started && root.words(apiClient.authToken) === "" && root.state !== "signedOut") {
                root.forget()
            }
        }
        function onSessionStateChanged() {
            root.readPerson()
        }
        function onLiveEgressChanged() {
            if (root.egressAsked) {
                root.egress = root.copied(apiClient.liveEgressStatus, {})
            }
        }
        function onExtensionAccountSetupCompleted(extensionId, instanceId, setupId) {
            root.accountSetUp(root.words(extensionId), root.words(instanceId))
        }
    }

    // ---- clocks ----

    Timer {
        id: clockTimer
        objectName: "liveClock"
        interval: root.clockInterval
        repeat: true
        running: root.active && (root.state === "shown" || root.state === "off" || root.state === "noLive"
                                 || root.state === "nothingReady")
        onTriggered: root.read("clock")
    }
    Timer {
        objectName: "liveMinute"
        interval: 60000
        repeat: true
        running: root.active && root.state === "shown"
        onTriggered: root.tick()
    }
    Timer {
        id: retryTimer
        objectName: "liveFirstRetry"
        interval: root.retryInterval
        repeat: false
        onTriggered: root.retryNow()
    }
}
