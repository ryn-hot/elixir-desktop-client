import QtQuick

// What one programme's page shows: the programme as its add-on last told it, its pictures, what
// stands where "Watch" would be, and what "Watch" hands the player. Not visual; nothing here
// draws.
//
// What it asks the server, and when. One read of the programme at a time, under its own request
// number and this store's generation (an answer or a failure of another number or generation is
// not this read's; a refusal or a cancellation the client tells inside the call, before that
// number is known, is held and taken on the next turn, as one told later):
//   - when the page opens, unless Live TV's play button already read it and handed the answer
//     or the failure over;
//   - "Check again" and "Try again" (read("check")), and readAgain() when the player hands the
//     page back;
//   - after its add-on's account was set up (matched by the add-on's id, and by its instance
//     only when the copy holds one): at once while the page is in sight, else when it comes back
//     into sight;
//   - before "Watch" when the last read is older than 10 minutes, since a picture's key runs out
//     after 15. Never by a clock.
// While it reads again, what it shows stays as it is. The server seals the programme's key and
// its pictures' keys anew at every read, so the newest key is the one kept and handed on, and
// after a read "Watch" plays the picture at the same place in the new list if its name is the
// same, else the first.
//
// A key that has run out (the server says the request is invalid) before any answer was taken
// is not the end yet: Live TV's list may hold the same programme under a fresher key
// (listStore.freshKeyOf), which is read once. Only when there is none, or it fails the same way,
// or an answer was taken already (its key is the newest there is), does the page say "This has
// moved on.". A change of server, sign-in, profile or rights binds every key to what went before:
// the page says "This has moved on." and asks nothing more. A sign-out lets everything go.
//
// The page calls:
//     store.start(given)        once, when it is made; given is { data } or { error } from
//                               Live TV's play button, or nothing
//     store.active = <in sight>
//     store.watch(pictureKey)   "Watch" (the first picture's key) or a row of "Choose a picture"
//     store.readAgain()         "Check again", "Try again", and the player handing the page back
//     store.cancel()            when the page goes
// and opens the player on opened("player", handOver), adding its own stackView.
Item {
    id: root
    visible: false

    // The words. The page hands in its own; a store on its own makes one.
    property LiveText text: LiveText {}

    // In sight, set by the page.
    property bool active: false

    // What opened the page: the programme, the card's plain copy from Live TV's list (or the
    // player's copy of it), the add-on's copy, and Live TV's store (null when the player opened
    // the page).
    property string providerId: ""
    property string itemKey: ""
    property var card: ({})
    property var addon: ({})
    property var listStore: null

    property bool isOwner: false

    // "" before start(); then loading | shown | failed | movedOn | signedOut.
    //   loading    the first read is out; the card's fields show
    //   shown      an answer was taken; a later read that failed keeps it on show
    //   failed     the read failed and no answer was ever taken; the card's fields show
    //   movedOn    the programme's key ran out, or the sign-in, profile or server changed
    //   signedOut  nobody is signed in
    property string state: ""

    // A plain copy of the last answer's programme ({} before one): providerId, itemKey,
    // itemType, title, subtitle, description, status, startsAt, endsAt (milliseconds, -1 when
    // not there), picture (its address), categories, badges, facts.
    property var item: ({})
    // The pictures in the server's order: [{ key, label, quality, language, protocolHint }].
    property var pictures: []

    // What the page shows, from the answer once there is one, else from the card.
    property string title: ""
    property string subtitle: ""
    property string description: ""
    property string status: ""
    property string itemType: ""
    property double startsAt: -1
    property double endsAt: -1
    property string secondLine: ""       // the second line and the categories
    property var badges: []              // as sent, less "Replay" when nothing can play
    property var facts: []               // "When" first, then the add-on's own, then "From"
    // "On now · Until 7:20 PM", "Later"…; for Later and Ended with "Watch" in the slot, the when
    // in words ("Starts today at 7:00 PM", "Ended at 9:10 PM") in place of the word, so it is
    // said once and not lost.
    property string stateLine: ""
    property string whenLine: ""         // for Later and Ended, in the slot when nothing can play
    property double progress: -1         // 0 to 1 for On now, else -1
    // The picture's address. Kept while the page stays (the server seals a new address at every
    // read, and taking it would load the picture again), unless it is older than 20 hours.
    property string picture: ""
    property double pictureAt: 0

    // What stands where "Watch" would be: "watch", "when", "line" or "" (nothing: moved on,
    // signed out). "Watch" whenever the add-on sends a picture, whatever the programme's state
    // (a replay of an ended one, a coming one whose picture is up already), but for "Can't play
    // now"; with none, Later and Ended say when, and On now says nothing can play. With "line", `lineKind` is nothingToPlay | unavailable | account | failed and
    // `line` is the words' { tone, text, note, button, action } (action: check | connect).
    property string slot: ""
    property string lineKind: ""
    property var line: ({ tone: "calm", text: "", note: "", button: "", action: "" })
    readonly property bool canWatch: state === "shown" && slot === "watch" && pictures.length > 0
    // The rows of "Details for fixing problems".
    property var foldRows: []
    // The label of the row of "About this" that names the add-on.
    readonly property string fromLabelWords: "From"

    property double generation: 0
    property double readAt: 0              // when the last answer was taken
    property double readRequest: 0         // the read out; 0 when none
    property string readKind: ""           // first | check | account | watch | fresher
    readonly property bool reading: readRequest !== 0
    // A call to the client is under way, and what it told inside the call before its number came
    // back: [{ kind: "failed" | "cancelled", requestId, generation, endpoint, error }].
    property bool calling: false
    property var toldInside: []
    // The picture being started ("" when none): a read before it is out.
    property string watchBusy: ""
    // {} or the last failure's words ({ words, canRetry, needsAccount, tone }) with its code,
    // message and endpoint, for the line and the fold.
    property var failure: ({})
    // The add-on's account is wanted: Live TV's list said so, or a read did.
    property bool accountMarked: false
    property bool accountFailed: false
    readonly property bool needsAccount: accountMarked || accountFailed
    readonly property bool reconnect: needsAccount && String(addon && addon.accountState || "") === "connected"

    property int staleAfter: 600000        // "Watch" reads again first after 10 minutes
    property int pictureKeep: 72000000     // a picture's address is taken anew after 20 hours
    property var now: function() { return Date.now() }

    signal opened(string kind, var handOver)

    // ---- what the store remembers between answers ----
    property bool pageGone: false          // the page went: nothing more is asked or opened
    property bool freshTried: false        // Live TV's list was asked for a fresher key
    property bool setUpSeen: false         // the add-on's account was set up since
    property string queued: ""             // a read wanted while another was out
    property bool readOnSight: false       // a read wanted while out of sight
    property int watchAt: -1               // the place and name of the picture "Watch" waits for
    property string watchLabel: ""

    // ---- small helpers ----

    function words(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    function number(value) {
        return typeof value === "number" && isFinite(value) && value >= 0 ? value : -1
    }
    function listOf(value) {
        return value !== null && value !== undefined && typeof value === "object" && typeof value.length === "number" ? value : []
    }
    function strings(value) {
        var given = listOf(value)
        var out = []
        for (var i = 0; i < given.length; ++i) {
            out.push(words(given[i]))
        }
        return out
    }
    function same(a, b) {
        return JSON.stringify(a) === JSON.stringify(b)
    }
    function signedIn() {
        return typeof apiClient !== "undefined" && apiClient !== null && words(apiClient.authToken) !== ""
    }
    function startGeneration() {
        return Number(liveApiClient.browseGenerationStart)
    }
    function readPerson() {
        isOwner = typeof apiClient !== "undefined" && apiClient !== null && words(apiClient.homeRole) === "owner"
    }
    // A picture's address on this server: the background, else the poster; "" when neither.
    function addressOf(given) {
        var url = given && given.background && words(given.background.url) !== "" ? words(given.background.url)
                : given && given.poster && words(given.poster.url) !== "" ? words(given.poster.url) : ""
        if (url === "") {
            return ""
        }
        return words(apiClient.baseUrl).replace(/\/+$/, "") + url
    }

    // ---- what the client hands out, copied at once ----

    // The client's programme is not plain: its lists are not arrays, every read is a fresh
    // object and its times are Dates. Each field is read into a plain object here.
    function copyItem(given) {
        var it = given !== null && given !== undefined && typeof given === "object" ? given : ({})
        var facts = []
        var sent = listOf(it.facts)
        for (var i = 0; i < sent.length; ++i) {
            facts.push({ label: words(sent[i].label), value: words(sent[i].value) })
        }
        return {
            providerId: words(it.providerId), itemKey: words(it.itemKey), itemType: words(it.itemType),
            title: words(it.title), subtitle: words(it.subtitle), description: words(it.description),
            status: words(it.status), startsAt: text.instant(it, "starts"), endsAt: text.instant(it, "ends"),
            picture: addressOf(it), categories: strings(it.categories), badges: strings(it.badges), facts: facts
        }
    }
    function copyPictures(given) {
        var sent = listOf(given)
        var out = []
        for (var i = 0; i < sent.length; ++i) {
            out.push({ key: words(sent[i].streamOptionKey), label: words(sent[i].label), quality: words(sent[i].quality),
                       language: words(sent[i].language), protocolHint: words(sent[i].protocolHint) })
        }
        return out
    }
    function copyError(error, endpoint) {
        var given = error !== null && error !== undefined && typeof error === "object" ? error : ({})
        var out = { code: words(given.code), message: words(given.message), retryable: given.retryable === true,
                    endpoint: words(endpoint) }
        if (typeof given.retryAfterSeconds === "number") {
            out.retryAfterSeconds = given.retryAfterSeconds
        }
        if (words(given.providerId) !== "") {
            out.providerId = words(given.providerId)
        }
        // An answer Elixir could not read keeps the server's own code and words for the fold.
        if (typeof given.serverCode === "string") {
            out.serverCode = given.serverCode
        }
        if (typeof given.serverMessage === "string") {
            out.serverMessage = given.serverMessage
        }
        return out
    }

    // ---- starting ----

    // Once, when the page is made. `given` is { data } (the answer of Live TV's play button,
    // taken as this store's own), { error } (its failure), or nothing: then the programme is read.
    function start(given) {
        if (state !== "") {
            return
        }
        generation = startGeneration()
        readPerson()
        accountMarked = addon !== null && addon !== undefined && addon.needsAccount === true
        picture = words(card && card.picture)
        pictureAt = card && number(card.pictureAt) > 0 ? card.pictureAt : now()
        if (!signedIn()) {
            state = "signedOut"
            show()
            return
        }
        state = "loading"
        var handed = given !== null && given !== undefined && typeof given === "object" ? given : ({})
        if (handed.data !== undefined && handed.data !== null) {
            take(handed.data, false)
        } else if (handed.error !== undefined && handed.error !== null) {
            failed(copyError(handed.error, handed.endpoint))
        } else {
            read("first")
        }
        show()
    }

    // ---- asking ----

    // One read of the programme, unless one is out, the page went, has moved on, or nobody is
    // signed in. Returns whether it was sent.
    function read(kind) {
        if (pageGone || readRequest !== 0 || state === "" || state === "movedOn" || state === "signedOut" || !signedIn()) {
            return false
        }
        calling = true
        var id = 0
        try {
            id = liveApiClient.browseItem(providerId, itemKey, generation)
        } finally {
            calling = false
        }
        if (!(id > 0)) {
            toldInside = []
            return false
        }
        readRequest = id
        readKind = words(kind)
        // What the client told inside the call is taken on the next turn, as when told later.
        if (toldInside.length > 0) {
            Qt.callLater(root.takeToldInside)
        }
        return true
    }
    function takeToldInside() {
        var due = toldInside
        toldInside = []
        for (var i = 0; i < due.length; ++i) {
            if (due[i].kind === "failed") {
                heardFailed(due[i].requestId, due[i].generation, due[i].endpoint, due[i].error)
            } else {
                heardCancelled(due[i].requestId, due[i].generation)
            }
        }
    }
    function heardFailed(requestId, failureGeneration, endpoint, error) {
        if (requestId !== readRequest || failureGeneration !== generation) {
            return
        }
        readRequest = 0
        readKind = ""
        failed(copyError(error, endpoint))
        readQueued()
    }
    function heardCancelled(requestId, cancelGeneration) {
        if (requestId !== readRequest) {
            return
        }
        // Nothing is said: the client let it go for a reason of its own, told next.
        readRequest = 0
        readKind = ""
        dropWatch()
    }
    function readAgain() {
        return read("check")
    }
    // A read wanted while another was out follows when that one has ended.
    function readQueued() {
        if (queued === "" || readRequest !== 0) {
            return
        }
        var kind = queued
        queued = ""
        if (active) {
            read(kind)
        } else {
            readOnSight = true
        }
    }

    // "Watch", or a row of "Choose a picture". Plays at once when the last read is fresh; else
    // reads first, busy on the picture, and plays when the answer comes. Returns whether the
    // press was taken.
    function watch(pictureKey) {
        // Out of sight the player is never opened, as Live TV's play button never opens it.
        if (pageGone || !active || !canWatch || watchBusy !== "") {
            return false
        }
        var at = -1
        for (var i = 0; i < pictures.length; ++i) {
            if (pictures[i].key === words(pictureKey)) {
                at = i
                break
            }
        }
        if (at < 0) {
            return false
        }
        if (readRequest === 0 && now() - readAt <= staleAfter) {
            opened("player", handOver(pictures[at].key))
            return true
        }
        watchAt = at
        watchLabel = pictures[at].label
        watchBusy = pictures[at].key
        // A read already out answers the press too.
        if (readRequest === 0 && !read("watch")) {
            dropWatch()
            return false
        }
        return true
    }
    function dropWatch() {
        watchBusy = ""
        watchAt = -1
        watchLabel = ""
    }
    // After an answer: the picture at the same place if its name is the same, else the first;
    // nothing when there is none to play any more or the page left sight.
    function finishWatch() {
        if (watchBusy === "") {
            return
        }
        var at = watchAt, label = watchLabel
        dropWatch()
        if (!active || pageGone || !canWatch) {
            return
        }
        var key = at >= 0 && at < pictures.length && pictures[at].label === label ? pictures[at].key : pictures[0].key
        opened("player", handOver(key))
    }

    // What the player is handed, less the stack the page adds: the newest key, the picture, the
    // title, the listed end in milliseconds (null when none), the add-on and the card's copy. The
    // copy carries the state the page last read, which may be newer than the card's own.
    function handOver(streamOptionKey) {
        var copy = JSON.parse(JSON.stringify(card || {}))
        if (status !== "") {
            copy.status = status
        }
        return {
            providerId: providerId, itemKey: itemKey, streamOptionKey: words(streamOptionKey),
            title: text.untitled(title), listedEnd: endsAt >= 0 ? endsAt : null,
            provider: provider(), programme: copy
        }
    }
    function provider() {
        var a = addon || ({})
        return { providerId: words(a.providerId) !== "" ? words(a.providerId) : providerId, name: words(a.name),
                 extensionId: words(a.extensionId), instanceId: words(a.instanceId), accountState: words(a.accountState) }
    }

    // When the page goes: the read out is let go and nothing more is asked or opened.
    function cancel() {
        pageGone = true
        dropWatch()
        queued = ""
        readOnSight = false
        var id = readRequest
        readRequest = 0
        readKind = ""
        if (id !== 0) {
            liveApiClient.cancel(id)
        }
    }

    // ---- how a read ends ----

    // `own` is true for the answer to this store's own read, false for the answer Live TV's play
    // button handed over.
    function take(data, own) {
        var copy = copyItem(data.item)
        if (copy.itemKey !== "") {
            itemKey = copy.itemKey
        }
        item = copy
        pictures = copyPictures(data.streams)
        state = "shown"
        failure = ({})
        accountFailed = false
        // The server refuses a read of the programme while its add-on's account is wanted, so an
        // answer to this store's own read says it is not wanted now. Live TV's mark holds only
        // for the answer its play button handed over.
        if (own) {
            accountMarked = false
            setUpSeen = false
        }
        freshTried = false
        readAt = now()
        if (picture === "" && copy.picture !== "" || copy.picture !== "" && now() - pictureAt > pictureKeep) {
            picture = copy.picture
            pictureAt = now()
        }
        show()
        finishWatch()
    }
    function failed(error) {
        if (error.code === "LIVE_INVALID_REQUEST") {
            // The key ran out (or belongs to another profile): a fresher one first.
            if (tryFresher()) {
                return
            }
            failure = withReason(error)
            moveOn()
            return
        }
        failure = withReason(error)
        if (error.code === "LIVE_ACCOUNT_REQUIRED") {
            accountFailed = true
        } else if (setUpSeen) {
            // The account was set up since it was found wanting: this read failed for another
            // reason, which is said as it is, with "Try again".
            accountMarked = false
            accountFailed = false
            setUpSeen = false
        }
        if (state !== "shown") {
            state = "failed"
        }
        dropWatch()
        show()
    }
    function withReason(error) {
        var out = text.reasonOf(error, "browse", "programme")
        out.code = error.code
        out.message = error.message
        out.endpoint = error.endpoint
        if (error.serverCode !== undefined) {
            out.serverCode = error.serverCode
            out.serverMessage = error.serverMessage
        }
        return out
    }
    // Live TV's list may hold the same programme under a fresher key: read once with it. Only
    // while no answer was taken: Live TV's list reads only while its own page is in sight, so
    // after an answer the key held here is the newer one.
    function tryFresher() {
        if (item.itemKey !== undefined) {
            return false
        }
        if (freshTried || listStore === null || listStore === undefined || typeof listStore.freshKeyOf !== "function") {
            return false
        }
        var key = words(card && card.key)
        if (key === "") {
            return false
        }
        freshTried = true
        var fresh = listStore.freshKeyOf(key)
        if (fresh === null || fresh === undefined) {
            return false
        }
        var next = words(fresh.itemKey)
        if (next === "" || next === itemKey || (words(fresh.providerId) !== "" && words(fresh.providerId) !== providerId)) {
            return false
        }
        itemKey = next
        return read("fresher")
    }
    function moveOn() {
        state = "movedOn"
        dropWatch()
        queued = ""
        readOnSight = false
        show()
    }

    Connections {
        target: typeof liveApiClient !== "undefined" ? liveApiClient : null

        function onBrowseAnswered(requestId, answerGeneration, kind, data) {
            if (requestId !== root.readRequest || answerGeneration !== root.generation || kind !== "item") {
                return
            }
            root.readRequest = 0
            root.readKind = ""
            root.take(data, true)
            root.readQueued()
        }
        function onRequestFailed(requestId, failureGeneration, endpoint, error) {
            if (root.calling) {
                // Told inside the call, before its number is kept: copied now, taken next turn.
                root.toldInside.push({ kind: "failed", requestId: requestId, generation: failureGeneration,
                                       endpoint: String(endpoint), error: root.copyError(error, endpoint) })
                return
            }
            root.heardFailed(requestId, failureGeneration, endpoint, error)
        }
        function onRequestCancelled(requestId, cancelGeneration) {
            if (root.calling) {
                root.toldInside.push({ kind: "cancelled", requestId: requestId, generation: cancelGeneration })
                return
            }
            root.heardCancelled(requestId, cancelGeneration)
        }
        // Every key the page holds was bound to the sign-in, the profile and the rights before.
        function onAuthContextInvalidated() {
            root.readRequest = 0
            root.readKind = ""
            root.generation += 1
            if (root.state === "signedOut") {
                return
            }
            root.moveOn()
        }
    }

    Connections {
        target: typeof apiClient !== "undefined" ? apiClient : null

        function onSessionStateChanged() {
            root.readPerson()
            root.show()
        }
        function onAuthTokenChanged() {
            if (root.signedIn() || root.state === "") {
                return
            }
            root.readRequest = 0
            root.readKind = ""
            root.generation += 1
            root.state = "signedOut"
            root.dropWatch()
            root.queued = ""
            root.readOnSight = false
            root.show()
        }
        function onExtensionAccountSetupCompleted(extensionId, instanceId, setupId) {
            var a = root.addon || ({})
            var extension = root.words(a.extensionId)
            var instance = root.words(a.instanceId)
            if (extension === "" || extension !== root.words(extensionId) || (instance !== "" && instance !== root.words(instanceId))) {
                return
            }
            if (root.pageGone || root.state === "" || root.state === "movedOn" || root.state === "signedOut") {
                return
            }
            root.setUpSeen = true
            if (!root.active) {
                root.readOnSight = true
            } else if (!root.read("account")) {
                root.queued = "account"
            }
        }
    }

    // Live TV's add-ons changed while the page stands: "From" follows.
    Connections {
        target: root.listStore
        ignoreUnknownSignals: true
        function onAddonsChanged() {
            if (root.state !== "") {
                root.show()
            }
        }
    }

    onActiveChanged: {
        if (active && readOnSight) {
            readOnSight = false
            if (!read("account")) {
                queued = "account"
            }
        }
    }

    // The words of time follow the clock while the page is in sight; nothing is asked.
    Timer {
        objectName: "programmeMinute"
        interval: 60000
        repeat: true
        running: root.active && (root.state === "loading" || root.state === "shown" || root.state === "failed")
        onTriggered: root.show()
    }

    // ---- what is shown, worked out once per change ----

    function show() {
        var held = item.itemKey !== undefined
        var from = held ? item : (card || ({}))
        title = words(from.title)
        subtitle = words(from.subtitle)
        description = held ? item.description : ""
        status = words(from.status)
        itemType = words(from.itemType)
        startsAt = number(from.startsAt)
        endsAt = number(from.endsAt)
        var nowMs = now()
        secondLine = text.subtitleLine(subtitle, held ? item.categories : [])
        // Before an answer nobody knows whether anything can play: "Replay" waits for it.
        var nextBadges = text.programmeBadges(held ? item.badges : listOf(from.badges), pictures.length > 0)
        if (!same(nextBadges, badges)) {
            badges = nextBadges
        }
        var nextFacts = []
        var when = text.aboutWhen(startsAt, endsAt, nowMs)
        if (when !== "") {
            nextFacts.push({ label: text.whenLabelWords, value: when })
        }
        if (held) {
            nextFacts = nextFacts.concat(item.facts.map(function(fact) { return { label: fact.label, value: fact.value } }))
        }
        var fromName = addonNamed()
        if (fromName !== "") {
            nextFacts.push({ label: fromLabelWords, value: fromName })
        }
        if (!same(nextFacts, facts)) {
            facts = nextFacts
        }
        whenLine = text.whenWords(status, startsAt, endsAt, nowMs)
        progress = text.progress(status, startsAt, endsAt, nowMs)
        showSlot()
        // With "Watch" in the slot the slot no longer says when: a Later or Ended programme's
        // state line says it in place of its word, when the time it tells is listed.
        var timed = status === "scheduled" && startsAt >= 0 || status === "ended" && endsAt >= 0
        stateLine = slot === "watch" && timed && whenLine !== "" ? whenLine : text.headerTime(status, startsAt, endsAt, nowMs)
        var rows = text.foldRows({ name: addon && addon.name, itemKey: itemKey, pictures: pictures,
                                   failure: failure.code ? { code: failure.code, message: failure.message,
                                                             serverCode: failure.serverCode, serverMessage: failure.serverMessage } : null })
        if (!same(rows, foldRows)) {
            foldRows = rows
        }
    }
    // The add-on's name for "About this", when Live TV has more than one add-on, or when that
    // is not known (the player opened the page, with no list store); "" otherwise, as on a card.
    function addonNamed() {
        var name = words(addon && addon.name).trim()
        if (name === "") {
            return ""
        }
        var known = listStore !== null && listStore !== undefined ? listStore.addons : undefined
        if (known === undefined || known === null) {
            return name
        }
        return listOf(known).length >= 2 ? name : ""
    }
    function showSlot() {
        var kind = ""
        var next = ""
        if (state === "" || state === "movedOn" || state === "signedOut") {
            next = ""
        } else if (needsAccount) {
            kind = "account"
        } else if (state === "failed" || (state === "shown" && failure.code !== undefined)) {
            kind = "failed"
        } else if (status === "unavailable") {
            kind = "unavailable"
        } else if (pictures.length > 0) {
            // Something to play, whatever the programme's state.
            next = "watch"
        } else if (status === "scheduled" || status === "ended") {
            next = "when"
        } else if (state === "loading") {
            // On now, or a state the server does not name: "Watch" waits for the read.
            next = "watch"
        } else {
            kind = "nothingToPlay"
        }
        if (kind !== "") {
            next = "line"
        }
        lineKind = kind
        var nextWords = text.programmeLine(kind, { isOwner: isOwner, name: addon && addon.name, reconnect: reconnect,
                                                   failure: failure.code !== undefined ? failure : null })
        if (!same(nextWords, line)) {
            line = nextWords
        }
        slot = next
    }
}
