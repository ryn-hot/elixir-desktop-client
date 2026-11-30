import QtQuick
import Elixir 1.0
import "../settings" as Settings
import "../Plain.js" as Plain

// What the Add-ons page shows: one card per add-on, the summary over them, the banner about the
// add-on engine, and the presses on a card. Not visual; nothing here draws.
//
// What it asks the server, and when. Each read is one request under its own ticket, and only
// one is out at a time:
//   - the status of every add-on, when the page first comes into sight, every 5 seconds while it
//     is in sight, once each time it comes back into sight, and on "Check again";
//   - the list of installed add-ons (for each card's line and icon), once a status read has
//     ended well: a person the server refuses is asked nothing more than the one read. When
//     that ask fails, the next good read asks again: at once for a read the person caused, no
//     sooner than 30 seconds later for the clock's;
//   - after the add-on engine was reset, the status every 2 seconds until the engine is back,
//     says the computer needs a restart, or 90 seconds have passed.
// Nothing is asked while the page is out of sight or signed out. A refusal because the person is
// not the one who runs the server stops the asking for good; a server that cannot tell yet who
// runs it is asked again only by "Check again". A press never reads by itself: the client reads
// the status after every press, under the press's ticket.
//
// What the client holds before this store's own first read worked may be another person's or
// another server's, so nothing of it is shown. When the client empties its lists (at a sign-out,
// a change of server or of profile) an empty status list is not taken as "no add-ons": the store
// goes back to loading and its next read decides. A change of profile or of the person's role
// starts it anew, and so does a sign-in that comes back while the page is still there.
//
// The cards are a keyed list: an answer changes their fields in place, and no card is rebuilt.
// A press belongs to its card: busy on that card's button, then done, or the reason in red on
// that card alone; a press from More shows on the card's status word instead, with no tick. A
// removed add-on's card goes as soon as the client says it was removed. The page calls:
//     store.active = <in sight and signed in>       (the first time it is true, the store starts)
//     store.checkAgain()                            the refresh button, "Check again", "Try again"
//     store.press(id), turnOn(id), turnOff(id)      at once, no question
//     store.remove(id)                              after its question
//     store.resetEngine()                           after its question
//     store.engineSheetOpened()                     when the engine sheet opens
Item {
    id: root
    visible: false

    // The words. The page hands in its own; a store on its own makes one.
    property AddonsText text: AddonsText {}

    // In sight and signed in, set by the page.
    property bool active: false

    // "" before start(); then loading | shown | stale | failed | notOwner | ownerNotTold | signedOut.
    //   loading       the first read is out, or the client emptied its lists; nothing known
    //   shown         cards shown, the last read worked
    //   stale         cards shown, the last read did not work
    //   failed        the first read did not work, and it was no refusal; nothing shown
    //   notOwner      the server refused: only the person who runs it looks after add-ons
    //   ownerNotTold  the server refused: it cannot tell yet who runs it
    property string state: ""
    property bool started: false

    // Before the first answer, a guess of what the person will be told, from their role.
    readonly property string guess: {
        var role = apiClient ? String(apiClient.homeRole || "") : ""
        return role !== "" && role !== "owner" ? "notOwner" : ""
    }

    // One row per card, keyed by the add-on's id. Every field is ready to show:
    //   id, name, line                the add-on's id, name, and its own line from the catalogue
    //   icon, tone                    the tile's icon and the name of its colour in Tokens
    //   isSet                         it stands for a set of parts
    //   statusWords, statusTone       its status word and the word's tone
    //   sentence                      what is going on, in plain words
    //   error                         "" or why the last press on this card did not work
    //   action, actionWords           the card's button: start | turnOn | retry | openPage |
    //   actionStyle                   openLive | ""; its words; primary | secondary | quiet | ""
    //   actionEnabled, actionBusy, actionDone
    //   removing                      the client is removing it now
    //   canTurnOff, canTurnOn, canRemove, canOpen   what More and the card may do
    //   group                         ready | needs | notWorking | paused | starting | notSet |
    //                                 off | removing | other
    //   statusCode, severity          as the server sent them
    KeyedListModel {
        id: list
        keyFields: ["id"]
        fields: ["id", "name", "line", "icon", "tone", "isSet", "statusWords", "statusTone", "sentence",
                 "error", "action", "actionWords", "actionStyle", "actionEnabled", "actionBusy",
                 "actionDone", "removing", "canTurnOff", "canTurnOn", "canRemove", "canOpen",
                 "group", "statusCode", "severity"]
    }
    readonly property alias cards: list
    property int count: 0
    property var counts: emptyCounts()
    property bool onlyBuiltIns: false

    // The summary's two lines; "" until there are cards to count.
    property string headline: ""
    property string detail: ""
    // "May be out of date…" after a read that did not work; said once per run of failures.
    property string staleWords: ""
    // The client's message of a first read that did not work (for the loading notice's detail).
    property string failure: ""
    // Under "Check again" on the orange panel, when its read did not work for another reason.
    property string checkWords: ""

    // The add-on engine: a copy of the server's block about it ({} when it is well), the
    // banner's words, the sheet's lines, and the reset with its follow:
    //   follow.state  "" | resetting | following | back | reboot | gaveUp | failed
    property var engine: ({})
    property var engineWords: text.engine({}, {})
    property var engineSheet: text.engineSheet({}, {})
    property var follow: ({})

    // The requests out; 0 when none.
    property double readTicket: 0
    property double catalogTicket: 0
    property double resetTicket: 0
    // What sent the read that is out: first | clock | sight | check | follow | afterRefusal.
    property string readKind: ""
    readonly property bool checking: readTicket !== 0 && readKind === "check"

    // The press out on each card: { id: { ticket, kind, sentAt } }. The rows carry what to show.
    property var presses: ({})
    property int pressCount: 0

    // How long things are waited for. Tests shorten them or swap the clock.
    property int readLimit: 30000          // a read or the list of add-ons
    property int pressLimit: 120000        // a press
    property int removeLimit: 360000       // a removal: longer than the client's own 5 minutes
    property int resetLimit: 180000        // the engine's reset
    property int doneFor: 1200             // the tick after a press
    property int clockInterval: 5000
    property int followInterval: 2000
    property int followLimit: 90000
    property var now: function() { return Date.now() }

    // ---- what the store remembers between answers, by card ----
    property var errors: ({})              // id -> the red line
    property var dones: ({})               // id -> true while its tick shows
    property var lastAction: ({})          // id -> the words its button had (kept while it starts)
    property var lastCode: ({})            // id -> the status code its line was said for
    // Ids the client said were removed: { id: the count of status answers taken when it said so }.
    // A status answer without the id forgets it. One that still lists it may be older than the
    // removal and is not believed, unless two status answers had been taken since: then the
    // add-on is there again (installed again) and shown.
    property var gone: ({})
    property int statusTaken: 0            // status answers taken since the start
    property var lostReads: []             // reads given up on, whose answer may still come
    property bool catalogueAsked: false    // the list of add-ons was asked for since the start or an emptying
    property bool catalogueTaken: false    // and its answer, or news of it, has come
    property bool catalogueFailed: false   // its last ask failed or was given up on
    property double catalogueAskedAt: 0    // when it was last asked for
    readonly property int catalogueRetryAfter: 30000   // the clock's reads ask again no sooner
    property string resetStatus: ""        // what the reset's answer said, while it is out
    property string resetMessage: ""
    property string who: ""                // the profile and role the store started for
    property bool kickPending: false

    function emptyCounts() {
        return { ready: 0, needs: 0, notWorking: 0, paused: 0, starting: 0, notSet: 0, off: 0, removing: 0, other: 0 }
    }
    function signedIn() {
        return String(apiClient.authToken || "") !== ""
    }
    function personNow() {
        return String(apiClient.activeProfileId || "") + "|" + String(apiClient.homeRole || "")
    }
    function showing() {
        return state === "shown" || state === "stale"
    }
    // A plain copy of what the client hands out: never a window onto its next answer.
    function copied(value, fallback) {
        if (value === undefined || value === null) {
            return fallback
        }
        return JSON.parse(JSON.stringify(value))
    }
    function without(map, key) {
        var out = {}
        for (var name in map) {
            if (name !== key) {
                out[name] = map[name]
            }
        }
        return out
    }
    function withValue(map, key, value) {
        var out = without(map, key)
        out[key] = value
        return out
    }
    // A copy of one card's row, or null.
    function rowOf(id) {
        var at = list.indexOfKey(String(id))
        return at < 0 ? null : list.get(at)
    }

    // ---- starting, coming back, starting anew ----

    onActiveChanged: {
        if (!active) {
            return
        }
        if (!started) {
            start()
        } else if (state === "loading" || state === "shown" || state === "stale" || state === "failed") {
            read("sight")
        }
    }
    Component.onCompleted: if (active) start()

    // The first time the page is in sight: the status alone. The list of add-ons follows once
    // that read has ended well.
    function start() {
        if (started) {
            return
        }
        started = true
        if (!signedIn()) {
            forget()
            return
        }
        who = personNow()
        state = "loading"
        read("first")
    }

    // Another profile or role: everything known is forgotten, and the next read decides. A read
    // already out belongs to the one before and is let go.
    function restart() {
        if (!started || state === "signedOut" || !signedIn()) {
            return
        }
        who = personNow()
        lostReads = []
        readTicket = 0
        emptied()
        if (!kickPending) {
            kickPending = true
            Qt.callLater(root.kick)
        }
    }
    function kick() {
        kickPending = false
        read("first")
    }

    // ---- asking ----

    // One status read, unless one is out, the page is out of sight, signed out, or the state
    // forbids it. Returns whether it was sent.
    function read(kind) {
        if (readTicket !== 0 || !active || !signedIn() || !started) {
            return false
        }
        if (state === "" || state === "notOwner" || state === "signedOut") {
            return false
        }
        if (state === "ownerNotTold" && kind !== "check") {
            return false
        }
        readKind = kind
        var ticket = apiClient.beginRequestTicket()
        readTicket = ticket
        apiClient.fetchExtensionStatusSummary()
        apiClient.endRequestTicket(ticket)
        return true
    }

    // The list of installed add-ons, once after the first read that worked (and again after an
    // emptying); `again` asks even when it was asked before.
    function loadCatalogue(again) {
        if (catalogTicket !== 0 || !active || !signedIn() || !showing()) {
            return false
        }
        if (catalogueAsked && again !== true) {
            return false
        }
        catalogueAsked = true
        catalogueAskedAt = now()
        var ticket = apiClient.beginRequestTicket()
        catalogTicket = ticket
        apiClient.fetchExtensionsCatalog()
        apiClient.endRequestTicket(ticket)
        return true
    }

    // The refresh button, the orange panel's "Check again" and the loading notice's "Try again".
    // A read already out answers the press: it is taken as the press's own, so the button shows
    // busy until it ends, and no second read is sent.
    function checkAgain() {
        checkWords = ""
        var sent = read("check")
        if (!sent && readTicket !== 0) {
            readKind = "check"
        }
        if (showing()) {
            loadCatalogue(true)
        }
        return sent
    }

    // ---- how a read ends ----

    // The client's own words for a request it turned away while a sign-in, a profile or a
    // server changes: nothing about the add-ons.
    readonly property var changeWords: ["Sign-out is in progress.", "Profile selection is in progress.", "Signed out.",
                                        "Server changed.", "Profile changed."]

    function readEnded(ok, result) {
        var kind = readKind
        readTicket = 0
        // The clock counts from the end of the last read, so no clock read follows another
        // read by a moment.
        if (clockTimer.running) {
            clockTimer.restart()
        }
        var message = Plain.firstMessage(result)
        if (result.cancelled === true || (!ok && changeWords.indexOf(message) >= 0)) {
            // A read cut off by the client emptying its lists is asked again a turn later, when
            // it would no longer be turned away; one turned away is tried again by the clock.
            if (result.cancelled === true && state === "loading") {
                read("first")
            }
            return
        }
        if (ok) {
            readWorked(kind)
            return
        }
        var refused = Plain.refusal(message)
        if (refused === "owner" || refused === "set-up") {
            refuse(refused === "owner" ? "notOwner" : "ownerNotTold")
            return
        }
        if (state === "loading") {
            state = "failed"
            failure = message
        } else if (state === "shown") {
            state = "stale"
            if (staleWords === "") {
                staleWords = text.outOfDate(message)
            }
        } else if (state === "ownerNotTold") {
            checkWords = text.checkFailed(message)
        }
    }
    // `kind` is what sent the read (see readKind), or "late" for a read given up on whose answer
    // came after all.
    function readWorked(kind) {
        if (state === "" || state === "notOwner" || state === "signedOut") {
            return
        }
        state = "shown"
        staleWords = ""
        failure = ""
        checkWords = ""
        take(true)
        if (catalogueFailed && !catalogueTaken) {
            // The list of add-ons did not come last time: a read the person caused asks again at
            // once; the clock's asks no sooner than 30 seconds after the ask that failed, since
            // the server does real work for each.
            var byPerson = kind === "first" || kind === "sight" || kind === "check"
            if (byPerson || now() - catalogueAskedAt >= catalogueRetryAfter) {
                loadCatalogue(true)
            }
            return
        }
        loadCatalogue(false)
    }
    // The server refused: no cards, nothing out, and the asking stops.
    function refuse(next) {
        state = next
        clearCards()
        catalogTicket = 0
        resetTicket = 0
        follow = ({})
        lostReads = []
        sayEngine()
    }

    function catalogueEnded(ok, result) {
        catalogTicket = 0
        if (result.cancelled === true) {
            catalogueAsked = false
            return
        }
        if (ok) {
            catalogueTaken = true
            catalogueFailed = false
            take(false)
            return
        }
        // A failure says nothing: the cards show without their lines, the status read says what
        // matters, and a later good read asks again (readWorked).
        catalogueFailed = true
    }

    // ---- presses ----

    // The card's one button, by its action: start, turnOn or retry. Opening a page is the
    // page's own. Returns whether it was sent.
    function press(id) {
        var row = rowOf(id)
        if (row === null) {
            return false
        }
        if (row.action === "start" || row.action === "turnOn" || row.action === "retry") {
            if (row.action === "turnOn" && !row.canTurnOn) {
                return false
            }
            return send(String(id), row.action, true)
        }
        return false
    }
    // More's "Turn on" and "Turn off": the card's status word says what goes on ("Turning on",
    // "Turning off") and no tick follows, since the button is not what was pressed.
    function turnOn(id) {
        var row = rowOf(id)
        return row !== null && row.canTurnOn === true && send(String(id), "turnOn", false)
    }
    function turnOff(id) {
        var row = rowOf(id)
        return row !== null && row.canTurnOff === true && send(String(id), "turnOff", false)
    }
    // An add-on from the store is removed through the store's own call.
    function remove(id) {
        var row = rowOf(id)
        return row !== null && row.canRemove === true && send(String(id), "remove", false)
    }
    // `fromCard` is true for a press of the card's own button: only that button shows busy and
    // then the tick.
    function send(id, kind, fromCard) {
        if (!showing() || !signedIn() || presses[id] !== undefined) {
            return false
        }
        clearError(id)
        dones = without(dones, id)
        var ticket = apiClient.beginRequestTicket()
        presses = withValue(presses, id, { ticket: ticket, kind: kind, sentAt: now(), fromCard: fromCard === true })
        pressCount = Object.keys(presses).length
        if (kind === "start") {
            apiClient.createExtensionInstance(id, "default", "")
        } else if (kind === "turnOn") {
            apiClient.enableExtension(id)
        } else if (kind === "turnOff") {
            apiClient.disableExtension(id)
        } else if (kind === "retry") {
            apiClient.retryExtensionSetup(id)
        } else if (id.indexOf("elx:") === 0) {
            apiClient.uninstallMarketplaceExtension(id)
        } else {
            apiClient.uninstallExtension(id)
        }
        apiClient.endRequestTicket(ticket)
        take(false)
        return true
    }
    function clearError(id) {
        if (errors[id] !== undefined) {
            errors = without(errors, id)
            list.patch(String(id), { error: "" })
        }
    }

    function pressEnded(id, press, ok, result) {
        presses = without(presses, id)
        pressCount = Object.keys(presses).length
        if (result.cancelled === true || result.notSent === true) {
            take(false)
            return
        }
        var worked = ok || Plain.onlyFollowUps(result)
        var here = rowOf(id) !== null
        if (worked) {
            if (press.kind === "remove") {
                markGone(id)
            } else if (here && press.fromCard === true) {
                dones = withValue(dones, id, true)
                doneClock.restart()
            }
            if (!ok && state === "shown") {
                state = "stale"
                if (staleWords === "") {
                    staleWords = text.outOfDate(failedFollowUp(result))
                }
            }
            take(false)
            return
        }
        if (here) {
            errors = withValue(errors, id, text.pressFailed(press.kind, result))
        }
        take(false)
        if (Plain.refusal(Plain.firstMessage(result)) !== "" || refusedOnStoreRoute(result)) {
            read("afterRefusal")
        }
    }
    function failedFollowUp(result) {
        var failures = result.failures || []
        return failures.length > 0 ? String(failures[0].message || "") : ""
    }
    // The store's own removal answers its two refusals in its own words.
    function refusedOnStoreRoute(result) {
        var message = Plain.firstMessage(result)
        return message === "current server owner authorization is required"
            || message === "marketplace owner setup is ambiguous; trusted local setup is required"
    }

    // A press that has had no end within its limit: the card says no answer came, and a late
    // end is no longer this press's.
    function checkPresses() {
        var at = now()
        var changed = false
        for (var id in presses) {
            var press = presses[id]
            var limit = press.kind === "remove" ? removeLimit : pressLimit
            if (at - press.sentAt >= limit) {
                presses = without(presses, id)
                if (rowOf(id) !== null) {
                    errors = withValue(errors, id, text.gaveUpWords)
                }
                changed = true
            }
        }
        pressCount = Object.keys(presses).length
        if (changed) {
            take(false)
        }
    }

    // ---- the add-on engine ----

    // After its question. One reset at a time.
    function resetEngine() {
        if (resetTicket !== 0 || !showing() || !signedIn()) {
            return false
        }
        resetStatus = ""
        resetMessage = ""
        setFollow({ state: "resetting" })
        var ticket = apiClient.beginRequestTicket()
        resetTicket = ticket
        apiClient.resetExtensionsRuntime()
        apiClient.endRequestTicket(ticket)
        return true
    }
    function resetEnded(ok, result) {
        resetTicket = 0
        if (result.cancelled === true) {
            setFollow({})
            return
        }
        if (!ok && !Plain.onlyFollowUps(result)) {
            setFollow({ state: "failed", words: text.resetFailed(result) })
            return
        }
        if (resetStatus === "reboot_recommended") {
            setFollow({ state: "reboot" })
            return
        }
        setFollow({ state: "following", startedAt: now(), serverSaid: resetMessage })
        judgeFollow()
    }
    // Judged on every answer taken, whether or not it differs from the last one.
    function judgeFollow() {
        if (follow.state !== "following") {
            return
        }
        if (text.engineEmpty(engine) || String(engine.state) === "healthy") {
            setFollow({ state: "back" })
        } else if (String(engine.state) === "reboot_required" || engine.rebootRecommended === true) {
            setFollow({ state: "reboot" })
        } else if (now() - Number(follow.startedAt) >= followLimit) {
            setFollow({ state: "gaveUp", serverSaid: String(engine.description || "") })
        }
    }
    function setFollow(next) {
        follow = next
        sayEngine()
    }
    function sayEngine() {
        engineWords = text.engine(engine, follow)
        engineSheet = text.engineSheet(engine, follow)
    }
    // The sheet opens: an ended follow is forgotten once the engine is well.
    function engineSheetOpened() {
        var ended = follow.state === "back" || follow.state === "reboot" || follow.state === "gaveUp" || follow.state === "failed"
        if (ended && text.engineEmpty(engine)) {
            setFollow({})
        }
    }

    // ---- taking what the client holds ----

    // Works the rows, the counts and the words out again from what the client holds now.
    // `status` is true for a status answer: the server's word then stands over a removal that
    // seemed to have worked.
    function take(status) {
        if (!showing()) {
            return
        }
        var items = copied(apiClient.extensionsStatusItems, [])
        var block = copied(apiClient.extensionsRuntimeStatus, {})
        var installed = catalogueTaken ? copied(apiClient.extensionsInstalled, []) : []
        var marked = copied(apiClient.extensionUninstallingIds, [])

        var catalogue = {}
        for (var c = 0; c < installed.length; ++c) {
            if (installed[c] && installed[c].extension_id !== undefined) {
                catalogue[String(installed[c].extension_id)] = installed[c]
            }
        }
        var present = {}
        for (var p = 0; p < items.length; ++p) {
            present[String(items[p].extensionId)] = true
        }
        if (status === true) {
            judgeGone(present)
        }

        var rows = []
        var tally = emptyCounts()
        var anyRemovable = false
        var nextErrors = {}, nextDones = {}, nextAction = {}, nextCode = {}
        for (var i = 0; i < items.length; ++i) {
            var item = items[i]
            var id = String(item.extensionId || "")
            if (id === "") {
                continue
            }
            // A set's part is shown by its set's card, unless the set is not in the answer.
            var setId = String(item.bundleId || "")
            if (setId !== "" && present[setId] === true) {
                continue
            }
            if (gone[id] !== undefined) {
                continue
            }
            var catalogueRow = catalogue[id] !== undefined ? catalogue[id] : null
            var pressing = presses[id] !== undefined
            var pressKind = pressing ? presses[id].kind : ""
            // A removal stays "Removing" until its press ends, even once the client has dropped
            // its own mark: a removal that failed then comes back with its reason, never without.
            var removing = marked.indexOf(id) >= 0 || pressKind === "remove"
            var code = String(item.statusCode || "")
            var error = errors[id] !== undefined ? errors[id] : ""
            if (error !== "" && lastCode[id] !== undefined && lastCode[id] !== code) {
                error = ""
            }
            // A press from More shows on the status word; one from the card's button on the button.
            var turning = pressing && presses[id].fromCard !== true && (pressKind === "turnOff" || pressKind === "turnOn")
                          ? pressKind : ""
            var status_ = text.statusOf(item, { removing: removing, isLive: text.isLiveOf(catalogueRow),
                                                previousWords: lastAction[id] !== undefined ? lastAction[id] : "",
                                                turning: turning })
            var look = text.iconOf(catalogueRow, item)
            var busy = pressing && presses[id].fromCard === true
            var row = {
                id: id,
                name: String(item.name || "") !== "" ? String(item.name) : id,
                line: text.lineOf(catalogueRow),
                icon: look.icon,
                tone: look.tone,
                isSet: Number(item.bundleMemberCount) > 0,
                statusWords: status_.words,
                statusTone: status_.tone,
                sentence: text.sentenceOf(item),
                error: error,
                action: status_.action,
                actionWords: status_.actionWords,
                actionStyle: status_.actionStyle,
                actionEnabled: status_.action !== "",
                actionBusy: busy,
                actionDone: dones[id] === true && !busy,
                removing: removing,
                canTurnOff: text.canTurnOff(item, removing) && !pressing,
                canTurnOn: text.canTurnOn(item, removing) && !pressing,
                canRemove: item.canUninstall === true && !removing && !pressing,
                canOpen: !removing,
                group: status_.group,
                statusCode: code,
                severity: String(item.severity || "")
            }
            rows.push(row)
            if (item.canUninstall === true) {
                anyRemovable = true
            }
            tally[status_.group] = (tally[status_.group] || 0) + 1
            if (error !== "") {
                nextErrors[id] = error
            }
            if (row.actionDone) {
                nextDones[id] = true
            }
            if (!removing) {
                nextAction[id] = status_.actionWords
            } else if (lastAction[id] !== undefined) {
                nextAction[id] = lastAction[id]
            }
            nextCode[id] = code
        }
        rows.sort(function(a, b) {
            var left = a.name.toLowerCase(), right = b.name.toLowerCase()
            return left < right ? -1 : left > right ? 1 : (a.id < b.id ? -1 : a.id > b.id ? 1 : 0)
        })
        list.setItems(rows)

        // What the store remembers is kept only for the cards still there.
        errors = nextErrors
        dones = nextDones
        lastAction = nextAction
        lastCode = nextCode

        count = rows.length
        counts = tally
        onlyBuiltIns = rows.length > 0 && !anyRemovable
        engine = block
        var said = text.summary(tally, onlyBuiltIns, text.engineUnwell(block))
        headline = said.headline
        detail = said.detail
        judgeFollow()
        sayEngine()
    }

    // The client said the add-on was removed (from this page or any other): its card goes at once.
    function markGone(id) {
        var key = String(id)
        if (key !== "" && gone[key] === undefined) {
            gone = withValue(gone, key, statusTaken)
        }
    }
    // A status answer is taken: each removed id it does not list is forgotten; one it lists stays
    // hidden, unless two status answers had already been taken since the removal.
    function judgeGone(present) {
        var next = {}
        for (var id in gone) {
            if (present[id] === true && statusTaken - gone[id] < 2) {
                next[id] = gone[id]
            }
        }
        gone = next
        statusTaken += 1
    }

    function clearCards() {
        list.clear()
        presses = ({})
        pressCount = 0
        errors = ({})
        dones = ({})
        lastAction = ({})
        lastCode = ({})
        gone = ({})
        count = 0
        counts = emptyCounts()
        onlyBuiltIns = false
        headline = ""
        detail = ""
        staleWords = ""
        engine = ({})
    }

    // The client emptied its lists under the cards (a sign-out, a change of server or of
    // profile, before the sign-in goes): nothing known any more, and nothing is asked from
    // inside its signal. The next read decides.
    function emptied() {
        state = "loading"
        clearCards()
        failure = ""
        checkWords = ""
        catalogTicket = 0
        catalogueAsked = false
        catalogueTaken = false
        catalogueFailed = false
        resetTicket = 0
        follow = ({})
        sayEngine()
    }
    // The status list is empty under cards the store holds: the client emptied its lists.
    function emptiedUnder() {
        var items = apiClient.extensionsStatusItems
        return root.count > 0 && (items === undefined || items === null || items.length === 0)
    }

    // Signed out: everything stops, and later ends are let go.
    function forget() {
        state = "signedOut"
        readTicket = 0
        lostReads = []
        clearCards()
        failure = ""
        checkWords = ""
        catalogTicket = 0
        catalogueAsked = false
        catalogueTaken = false
        catalogueFailed = false
        resetTicket = 0
        follow = ({})
        sayEngine()
    }
    // A sign-in that comes back while the page is still there (the frame keeps its pages when
    // the same server signs in again): the store starts as on its first day.
    function startAnew() {
        if (state !== "signedOut" || !signedIn()) {
            return
        }
        started = false
        state = ""
        kickPending = false
        start()
    }

    Connections {
        target: apiClient
        function onExtensionsStatusSummaryChanged() {
            if (!root.showing()) {
                return
            }
            if (root.emptiedUnder()) {
                root.emptied()
                return
            }
            root.take(true)
        }
        // The client empties every list first and then tells each, the catalogue first: the
        // emptying is seen at whichever signal comes first.
        function onExtensionsCatalogChanged() {
            if (!root.showing()) {
                return
            }
            if (root.emptiedUnder()) {
                root.emptied()
                return
            }
            // News of the list from this sign-in: the client empties it on any change of sign-in.
            root.catalogueTaken = true
            root.take(false)
        }
        function onExtensionUninstallingChanged() {
            root.take(false)
        }
        // Said before the client's own follow-up reads: the card goes now, not when they answer.
        function onExtensionUninstalled(extensionId, name) {
            root.markGone(extensionId)
            root.take(false)
        }
        function onExtensionsRuntimeResetCompleted(status, message) {
            if (root.resetTicket !== 0) {
                root.resetStatus = String(status || "")
                root.resetMessage = String(message || "")
            }
        }
        function onAuthTokenChanged() {
            if (!root.started) {
                return
            }
            if (String(apiClient.authToken || "") === "") {
                root.forget()
            } else if (root.state === "signedOut") {
                root.startAnew()
            }
        }
        function onProfileSelected(profileId) {
            root.restart()
        }
        function onSessionStateChanged() {
            if (root.started && root.personNow() !== root.who && String(apiClient.homeRole || "") !== "") {
                root.restart()
            }
        }
        function onRequestFinished(ticket, ok, result) {
            if (root.readTicket !== 0 && ticket === root.readTicket) {
                root.readEnded(ok, result)
            } else if (root.lostReads.indexOf(ticket) >= 0) {
                root.lostReads = root.lostReads.filter(function(one) { return one !== ticket })
                if (ok && result.cancelled !== true) {
                    root.readWorked("late")
                }
            } else if (root.catalogTicket !== 0 && ticket === root.catalogTicket) {
                root.catalogueEnded(ok, result)
            } else if (root.resetTicket !== 0 && ticket === root.resetTicket) {
                root.resetEnded(ok, result)
            } else {
                for (var id in root.presses) {
                    if (root.presses[id].ticket === ticket) {
                        root.pressEnded(id, root.presses[id], ok, result)
                        return
                    }
                }
            }
        }
    }

    // ---- clocks ----

    Timer {
        id: clockTimer
        objectName: "addonsClock"
        interval: root.clockInterval
        repeat: true
        running: root.active && (root.state === "loading" || root.state === "shown" || root.state === "stale"
                                 || root.state === "failed")
        onTriggered: root.read("clock")
    }
    Timer {
        objectName: "addonsEngineFollow"
        interval: root.followInterval
        repeat: true
        running: root.active && root.follow.state === "following"
        onTriggered: {
            root.judgeFollow()
            if (root.follow.state === "following") {
                root.read("follow")
            }
        }
    }
    Timer {
        objectName: "addonsPressWatch"
        interval: 1000
        repeat: true
        running: root.pressCount > 0
        onTriggered: root.checkPresses()
    }
    Timer {
        id: doneClock
        objectName: "addonsDoneClock"
        interval: root.doneFor
        repeat: false
        onTriggered: {
            root.dones = ({})
            root.take(false)
        }
    }
    Settings.LoadWatch {
        id: readWatch
        objectName: "addonsReadWatch"
        ticket: root.readTicket
        limit: root.readLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.readTicket) {
                return
            }
            root.lostReads = root.lostReads.concat([ticket])
            root.readEnded(false, { ticket: ticket, ok: false, cancelled: false, notSent: false,
                                    failures: [{ endpoint: "", message: readWatch.said, followUp: false }] })
        }
    }
    Settings.LoadWatch {
        objectName: "addonsCatalogWatch"
        ticket: root.catalogTicket
        limit: root.readLimit
        onGaveUp: function(ticket) {
            if (ticket === root.catalogTicket) {
                root.catalogTicket = 0
                root.catalogueFailed = true
            }
        }
    }
    Settings.LoadWatch {
        objectName: "addonsResetWatch"
        ticket: root.resetTicket
        limit: root.resetLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.resetTicket) {
                return
            }
            root.resetTicket = 0
            root.setFollow({ state: "failed", words: root.text.resetGaveUpWords })
        }
    }
}
