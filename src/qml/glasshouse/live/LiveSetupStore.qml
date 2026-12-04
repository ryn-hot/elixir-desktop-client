import QtQuick
import Elixir 1.0

// What Live TV set-up shows and changes: where Live TV comes from, who can watch it, who is
// watching now, the rule for using the VPN, the allowed addresses and the security keys. Not
// visual; nothing here draws.
//
// What it asks, and when. Every request of the Live connection is the store's own by the number
// the call gave back and by the store's generation, which starts at the client's
// browseGenerationStart and goes up by one at each new start; every request of apiClient (the
// profiles, the VPN rule, turning an add-on on) goes under a ticket of its own. An answer to a
// number or ticket the store does not hold, or of another generation, is let go. One read of a
// kind at a time: a reason to read again while one is out is kept and sent when it ends.
//   - at the first time in sight: what the groups the person may use need (the add-ons, their
//     names, the playbacks, the profiles, the VPN rule); the allowed addresses and the keys only
//     when their group is first opened, except for a person who may use the keys alone, whose
//     group is open and read at once;
//   - at the person's word: Refresh (every kind shown or opened, each not already out), "Try
//     again" of a failed group, the add-on chosen for the addresses;
//   - after a change, what the change touched: the server ends playbacks when an add-on is turned
//     off, a right narrowed, an address changed or removed, or the sign-in links' key changed, so
//     the playbacks are read after those; an address change and a stop move the add-on's numbers,
//     so the add-ons are read after those. A read already out when a change answers was sent
//     before the change took effect: its answer is dropped and the kind is read once more.
// Nothing is asked out of sight (what is due waits, and is sent once when back in sight), signed
// out, for a person who may use nothing, or while Live TV is switched off (then only Refresh asks,
// one read). Nothing is read by the clock. Nothing is tried again by itself, save one thing: a stop
// refused because the playback moved on is sent once more with the playback's new number.
//
// Every change is one request, one at a time on the whole page, said where it was asked: on its
// row, in its open sheet, or in the VPN rule's group. It sends the number the last read or answer
// gave, never one reckoned here. A change cut off by a sign-out or a change of server, profile or
// rights says nothing; the page starts anew.
//
// Whatever the clients hand over is copied at once into plain values and never written into:
// their lists are not arrays, every read of them is a fresh object, and a value kept from a
// property of apiClient would read the next answer. The rows are keyed lists, changed in place.
//
// The page calls:
//     store.active = <in sight, the window shown, signed in>   (the first time true, it starts)
//     store.refresh(), store.retry(group), store.openGroup(group)
//     store.turnOff(providerId), turnOn(providerId), changeWho(profileId, providerId, choice),
//     store.stop(sessionId), store.showAllFaults()
//     store.chooseWhom(value), setMode(mode), setVpn(policyId), setFallback(on), weakens(kind, value)
//     store.chooseAddressAddon(providerId), beginAddress(ruleId), setDraft(field, value),
//     store.touchDraft(field), saveAddress(), removeAddress(ruleId)
//     store.beginKey(domain), setKeyName(text), useKey(), dropSheet()
// and hears startedAnew() (close every sheet, question and menu) and sheetSucceeded(sheet).
Item {
    id: root
    visible: false

    // In sight: the page is the top of its stack, visible, the window neither hidden nor
    // minimised, and someone is signed in. Set by the page.
    property bool active: false
    // The Settings page's keeper of Live TV set-up: it keeps the "Set just now" notes while the
    // Settings place lives, and hears what this page found of Live TV switched off. With none,
    // the store keeps the notes itself for its own life.
    property var keeper: null
    property var now: function() { return Date.now() }

    LiveText { id: liveText }
    LiveSetupText { id: setupText }
    readonly property alias text: liveText
    readonly property alias words: setupText

    property double generation: 0
    // loading | shown | off | none | signedOut
    //   loading    nothing known yet
    //   shown      the groups
    //   off        Live TV is switched off on this server: one calm panel
    //   none       the person may use no group here, or every group not hidden was refused
    //   signedOut  nobody is signed in: nothing asked, nothing shown
    property string state: "loading"

    // What the person may do here, as the server checks it (read at the start and at each change
    // of the session).
    property bool isOwner: false
    property bool mayList: false
    property bool mayTurnOff: false
    property bool mayTurnOn: false
    property bool mayChangeWho: false
    property bool mayProtect: false
    property bool mayKeys: false
    property bool mayUseAny: false
    property bool keysAlone: false

    // Each group: hidden, folded (addresses and keys, never opened), loading, shown, empty,
    // failed, notAllowed, and for the add-ons listsOff (their names cannot be read).
    property string sourcesState: "hidden"
    property string whoState: "hidden"
    property string watchingState: "hidden"
    property string protectState: "hidden"
    property string addressesState: "hidden"
    property string keysState: "hidden"
    // {} or { words, line, code, said, foldRows } for a failed or refused group.
    property var sourcesFailure: ({})
    property var whoFailure: ({})
    property var watchingFailure: ({})
    property var protectFailure: ({})
    property var addressesFailure: ({})
    property var keysFailure: ({})
    // The folds at the foot of the add-ons, the addresses and the keys: [{ label, value }].
    property var sourcesFold: []
    property var addressesFold: []
    property var keysFold: []
    // What the person cannot do here and who can: [{ key, words }].
    property var footLines: []
    property bool refreshBusy: false
    // { kind: number or ticket } of the reads out, and { kind: true } of the reads due once
    // the one out ends (or once back in sight).
    property var reading: ({})
    property var again: ({})
    // The change out: "sources:<id>", "who:<id>", "watching:<id>", "protect", "addresses:<id or
    // new>", "keys:<domain>", or "".
    property string changing: ""

    // The add-ons, in the order of the administration list.
    KeyedListModel {
        id: sourceList
        keyFields: ["providerId"]
        fields: ["providerId", "name", "title", "line", "lineTone", "word", "tone", "extensionId", "instanceId", "canOpen",
                 "canTurnOff", "canTurnOn", "providerRevision", "grantRevision", "activeSessions", "readiness",
                 "disabledReason", "busy", "note", "noteTone", "noteAction", "noteCode", "noteSaid", "turnOnHere"]
    }
    // The profiles the app can list, the person's own first.
    KeyedListModel {
        id: peopleList
        keyFields: ["profileId"]
        fields: ["profileId", "name", "initial", "own", "always", "line", "lineTone", "canChange", "busy"]
    }
    // The playbacks under way, and those that stopped with a fault, in the server's order.
    KeyedListModel {
        id: watchingList
        keyFields: ["sessionId"]
        fields: ["sessionId", "title", "known", "initial", "addonName", "line", "word", "tone", "revision", "canStop", "busy",
                 "note", "noteTone", "noteCode", "noteSaid", "foldCode", "foldNumber", "foldWay", "foldState",
                 "foldRevision", "foldFailovers", "foldRenewals"]
    }
    KeyedListModel {
        id: faultList
        keyFields: ["sessionId"]
        fields: ["sessionId", "title", "known", "initial", "addonName", "line", "word", "tone", "revision", "canStop", "busy",
                 "note", "noteTone", "noteCode", "noteSaid", "foldCode", "foldNumber", "foldWay", "foldState",
                 "foldRevision", "foldFailovers", "foldRenewals"]
    }
    // The chosen add-on's allowed addresses, in the server's order.
    KeyedListModel {
        id: addressList
        keyFields: ["ruleId"]
        fields: ["ruleId", "title", "line", "revision", "scheme", "host", "port", "path", "networkScope", "allowFetch",
                 "allowCredentials", "allowClientDisclosure", "busy", "note", "noteTone", "noteCode", "noteSaid"]
    }
    // The three keys, by what they protect.
    KeyedListModel {
        id: keyList
        keyFields: ["domain"]
        fields: ["domain", "title", "name", "line", "busy", "note", "noteTone", "noteCode", "noteSaid"]
    }
    readonly property alias sources: sourceList
    readonly property alias people: peopleList
    readonly property alias watching: watchingList
    readonly property alias faults: faultList
    readonly property alias addresses: addressList
    readonly property alias keys: keyList

    property int faultCount: 0
    property bool faultsAll: false
    // [{ value: providerId, label: title }] of the add-ons, for the who sheet and the addresses.
    property var addonChoices: []
    property string addressAddon: ""
    property string addressAddonName: ""
    // No add-on brings Live TV: "Allowed addresses" says so (its empty line is
    // addressesEmptyWords) and offers nothing to add.
    property bool addressesNoAddon: false
    property string addressesEmptyWords: ""

    // The address sheet: its draft, kept exactly as typed while the sheet is open.
    property var draft: ({})
    property var draftProblems: ({})
    property bool draftReady: false
    property bool draftChanged: false
    // The keys' one number, and the "Use another key" sheet: { domain, name, problem }.
    property int keysRevision: 0
    property var keyDraft: ({})
    // The open sheet's change: busy, its last refusal or wait ({ words, tone, field, code, said,
    // foldRows }), and the read that a refusal started, which the sheet's button waits for.
    property bool sheetBusy: false
    property var sheetNote: ({})
    property bool sheetReading: false

    // The VPN rule: a copy of what apiClient read, and what the group shows from it.
    property var egress: ({})
    property string whom: ""
    property var whomOptions: []
    property int whomIndex: 0
    property var rule: ({ mode: "off", policyId: "", allowFallback: false, revision: 0, saved: false })
    property string modeTitle: ""
    property var vpns: []
    property bool noVpn: false
    // Whether "VPN to use" can be changed now: the rule is drawn, its mode is not "Off" and the
    // server lists a VPN. False, the part greys it; a change is not sent.
    property bool vpnChoosable: false
    // Whether "play without it" can be changed now: the rule is drawn, its mode is "Use the VPN
    // when it works" and the server lists the rule's own VPN. False, the part greys it.
    property bool fallbackChoosable: false
    // Whether anything of the VPN rule is drawn: false under a refusal (and before a read), true
    // while what was read is shown, also greyed under a failed read after a good one.
    property bool ruleDrawn: false
    property string protectWord: ""
    property string protectTone: ""
    property string protectLine: ""
    property string addonRuleLine: ""
    property string vpnLine: ""
    property string vpnLineTone: ""
    property string orangeLine: ""
    property string protectBusy: ""
    // The note of the VPN rule's last change, for the "For whom" it was said for; protectNote is
    // it while that one is chosen, else {}.
    property var protectNote: ({})
    property var protectNoteFor: ({ whom: "", note: {} })
    // The rule for everyone is the stronger of the server's own default and the row saved for
    // everyone (equally strong, the saved row); everyoneFromServer: the server's own stands.
    property bool everyoneFromServer: false
    // Under "Everyone", the choices weaker than the server's own default ("off",
    // "prefer_protected"): greyed and never sent, with serverAsksLine as one grey line under the
    // choices. Both empty for a person.
    property var weakerModes: []
    property string serverAsksLine: ""

    signal startedAnew()
    signal sheetSucceeded(string sheet)

    // ---- what the store keeps between answers ----
    property bool started: false
    property bool openingDue: false     // the reads of opening wait for sight
    property var out: ({})              // request number -> { role, kind or what, ... }
    property var tickets: ({})          // ticket -> { role, kind or what, ... }
    property var codes: []              // apiClient's detailed failures, until their ticket ends
    property var opened: ({})           // "addresses" / "keys" -> true once opened
    property var openWanted: ({})       // opened by the frame's road before the start
    property var ended: ({})            // kind -> true once a read of it ended since the start
    property var kindFailures: ({})     // kind -> { state, words, line, code, said, foldRows }
    property var busyKinds: ({})        // kinds read by the opening or Refresh, still out
    property var againForce: ({})       // kinds due again even out of sight (a stop's own read)
    property var probe: null            // Refresh's one read while Live TV is switched off
    property var adminRows: []          // the administration list, plain
    property var browseNames: ({})      // providerId -> { name, extensionId, instanceId, needsAccount, disabledReason }
    property string browseState: ""     // "" | ok | failed | off
    property var sessionRows: []
    property var profileRows: []
    property bool profilesRead: false
    property var ruleRows: []
    property var keyNames: ({})         // domain -> the name of the key in use
    property bool egressRead: false
    property var rowNotes: ({})         // "<group>:<key>" -> a note on that row
    property var ownNotes: ({})         // the "Set just now" notes when no keeper is handed in
    property string changeKind: ""
    property var stopChain: null        // a stop refused because the playback moved on
    property var sheetWaitsFor: ({})    // kinds whose read the open sheet's button waits for
    // A change is over only when the reads it asked for have ended: until then it stays the
    // change out (its busy mark stays, a second press waits), so that nothing is sent with a
    // number the store knows to be old. The kinds it still waits for:
    property var changeWaits: ({})
    // A change refused with "not found" may mean Live TV was switched off meanwhile: its words
    // wait for one read of the add-ons (or the keys), which tells which. { entry, info, kind }.
    property var goneNote: null
    // The Live client can refuse or cancel a request INSIDE the call that sends it, before the
    // store holds its number (too many requests waiting for a renewed sign-in, a server address
    // it cannot use, a sign-in it cannot renew). What it tells for a number not held while a call
    // runs is kept here, and told to the store a turn later, exactly as one told later.
    property int calling: 0
    property var toldInCall: ({})

    readonly property string egressPath: "/api/v1/live/admin/egress"
    readonly property var groupKeys: ["sources", "who", "watching", "protect", "addresses", "keys"]
    // The client's own refusals of an answer's shape, which carry no code, and its own refusals
    // inside a call.
    readonly property var shapeMessages: ["Live egress status response was invalid.", "Live egress policy response was invalid.",
                                          "Unexpected profiles response.", "Update instance response was not an object."]
    readonly property var refusedMessages: ["Live egress policy selection is invalid.", "Instance id is required."]
    readonly property var emptyNote: ({ note: "", noteTone: "", noteAction: "", noteCode: "", noteSaid: "" })

    Component.onCompleted: {
        generation = firstGeneration()
        if (active) {
            start()
        }
    }
    // A page that goes lets its reads go (each number forgotten first); a change already sent
    // cannot be unsent, and its answer reaches nobody.
    Component.onDestruction: cancelReads()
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
    onKeeperChanged: present()

    // ---- small helpers ----

    function str(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    function num(value) {
        var n = Number(value)
        return isFinite(n) ? n : 0
    }
    // A list from a client, read by its length into a plain array.
    function listOf(value) {
        var list = []
        if (value === null || value === undefined || typeof value !== "object" || typeof value.length !== "number") {
            return list
        }
        for (var i = 0; i < value.length; ++i) {
            list.push(value[i])
        }
        return list
    }
    // A plain copy, all the way down, of what a client handed over.
    function deep(value) {
        if (value === null || value === undefined) {
            return null
        }
        if (typeof value !== "object") {
            return value
        }
        if (value instanceof Date) {
            return value.getTime()
        }
        if (value instanceof Array) {
            var list = []
            for (var i = 0; i < value.length; ++i) {
                list.push(deep(value[i]))
            }
            return list
        }
        var map = {}
        for (var key in value) {
            map[key] = deep(value[key])
        }
        return map
    }
    function keyed(map, key, value) {
        var next = {}
        for (var k in map) {
            next[k] = map[k]
        }
        if (value === undefined) {
            delete next[key]
        } else {
            next[key] = value
        }
        return next
    }
    function isEmpty(map) {
        return map === null || map === undefined || Object.keys(map).length === 0
    }
    function ms(value) {
        var parsed = Date.parse(str(value))
        return isNaN(parsed) ? -1 : parsed
    }
    function firstGeneration() {
        return Number(liveApiClient.browseGenerationStart)
    }
    function signedIn() {
        return apiClient ? str(apiClient.authToken) !== "" : false
    }
    function hasRight(name) {
        var rights = apiClient ? apiClient.capabilities : null
        return rights !== null && rights !== undefined && typeof rights.indexOf === "function" && rights.indexOf(name) >= 0
    }
    function activeProfile() {
        return apiClient ? str(apiClient.activeProfileId) : ""
    }

    // The rights as the server checks them, route by route.
    function readRights() {
        var signed = signedIn()
        isOwner = signed && str(apiClient.homeRole) === "owner"
        mayList = signed && hasRight("live_manage")
        mayTurnOff = mayList && hasRight("extensions_manage")
        mayTurnOn = mayList && isOwner
        mayChangeWho = mayList && hasRight("sharing_manage")
        mayProtect = signed && isOwner && hasRight("live_manage") && hasRight("settings_manage")
        mayKeys = signed && hasRight("secrets_manage")
        mayUseAny = mayList || mayProtect || mayKeys
        keysAlone = mayKeys && !mayList && !mayProtect
    }

    // ---- starting, coming back, starting anew ----

    function start() {
        if (started) {
            return
        }
        started = true
        if (!(generation >= firstGeneration())) {
            generation = firstGeneration()
        }
        begin(false)
    }
    // The rights, the state and the groups as on a first day; the reads of opening now, on the
    // next turn, or when next in sight.
    function begin(later) {
        readRights()
        if (!signedIn()) {
            state = "signedOut"
        } else if (!mayUseAny) {
            state = "none"
        } else {
            state = "loading"
            var open = {}
            if (keysAlone) {
                open.keys = true
            }
            for (var k in openWanted) {
                open[k] = true
            }
            openWanted = ({})
            opened = open
            openingDue = true
            if (active) {
                if (later) {
                    var g = generation
                    Qt.callLater(function() {
                        if (root.generation === g) {
                            root.openingReads()
                        }
                    })
                } else {
                    openingReads()
                }
            }
        }
        present()
    }
    function openingReads() {
        if (!openingDue || state !== "loading" || !active || !signedIn()) {
            return
        }
        openingDue = false
        var kinds = []
        if (mayList) {
            kinds = ["adminProviders", "browse", "sessions"]
        }
        if (mayList || mayProtect) {
            kinds.push("profiles")
        }
        if (mayProtect) {
            kinds.push("egress")
        }
        if (opened.keys === true) {
            kinds.push("keys")
        }
        for (var i = 0; i < kinds.length; ++i) {
            ask(kinds[i], { busy: true })
        }
        present()
    }
    // Back in sight: what fell due meanwhile is sent once; nothing else is read.
    function cameIntoSight() {
        if (openingDue) {
            openingReads()
        }
        var due = Object.keys(again)
        for (var i = 0; i < due.length; ++i) {
            if (reading[due[i]] === undefined) {
                again = keyed(again, due[i], undefined)
                ask(due[i], {})
            }
        }
        present()
    }

    // A change of server, account sign-in, profile or rights: everything known belongs to the
    // one before. Every request was already cancelled by the client.
    function startAnew() {
        reset()
        begin(true)
        startedAnew()
    }
    // Signed out: everything stops, and late ends are let go.
    function forget() {
        reset()
        readRights()
        state = "signedOut"
        present()
        startedAnew()
    }
    function reset() {
        out = ({})
        tickets = ({})
        codes = []
        generation += 1
        reading = ({})
        again = ({})
        againForce = ({})
        busyKinds = ({})
        probe = null
        refreshBusy = false
        opened = ({})
        openWanted = ({})
        ended = ({})
        kindFailures = ({})
        openingDue = false
        adminRows = []
        browseNames = ({})
        browseState = ""
        sessionRows = []
        profileRows = []
        profilesRead = false
        ruleRows = []
        keyNames = ({})
        keysRevision = 0
        egress = ({})
        egressRead = false
        rowNotes = ({})
        changing = ""
        changeKind = ""
        stopChain = null
        sheetWaitsFor = ({})
        changeWaits = ({})
        goneNote = null
        toldInCall = ({})
        draft = ({})
        keyDraft = ({})
        sheetNote = ({})
        sheetBusy = false
        sheetReading = false
        protectNote = ({})
        protectNoteFor = ({ whom: "", note: {} })
        protectBusy = ""
        faultsAll = false
        whom = ""
        addressAddon = ""
    }

    // ---- asking ----

    function mayRead(kind) {
        switch (kind) {
        case "adminProviders":
        case "browse":
        case "sessions":
            return mayList
        case "profiles":
            return mayList || mayProtect
        case "egress":
            return mayProtect
        case "rules":
            return mayProtect && opened.addresses === true && addressAddon !== ""
        case "keys":
            return mayKeys && opened.keys === true
        }
        return false
    }
    // One read of a kind, unless one is out (then it is due once that ends, unless `skipIfOut`),
    // the page is out of sight (due when back, unless `force`), or the page may not ask now.
    // `busy`: the toolbar's busy disc turns while it is out.
    function ask(kind, how) {
        var h = how || {}
        if (!signedIn() || (state !== "loading" && state !== "shown") || !mayRead(kind)) {
            return false
        }
        if (reading[kind] !== undefined) {
            if (h.skipIfOut === true) {
                return false
            }
            again = keyed(again, kind, true)
            if (h.force === true) {
                againForce[kind] = true
            }
            return false
        }
        if (!active && h.force !== true) {
            again = keyed(again, kind, true)
            return false
        }
        return sendRead(kind, "read", h.busy === true)
    }
    function sendRead(kind, role, busy) {
        var entry = { role: role, kind: kind, stale: false, providerId: "" }
        var sent = null
        if (kind === "profiles" || kind === "egress") {
            var ticket = apiClient.beginRequestTicket()
            entry.id = "t" + ticket
            tickets[String(ticket)] = entry
            if (kind === "profiles") {
                apiClient.fetchProfiles()
            } else {
                apiClient.fetchLiveEgressStatus()
            }
            apiClient.endRequestTicket(ticket)
        } else {
            if (kind === "rules") {
                entry.providerId = addressAddon
            }
            var g = generation, addon = addressAddon
            sent = callLive(function() {
                if (kind === "adminProviders") {
                    return liveApiClient.listAdminProviders(g)
                } else if (kind === "browse") {
                    return liveApiClient.browseProviders(g)
                } else if (kind === "sessions") {
                    return liveApiClient.listAdminSessions(g)
                } else if (kind === "keys") {
                    return liveApiClient.getAdminKeyState(g)
                } else if (kind === "rules") {
                    return liveApiClient.listAdminDestinationRules(addon, g)
                }
                return 0
            })
            if (!(sent.id > 0)) {
                return false
            }
            entry.id = sent.id
            out[String(sent.id)] = entry
        }
        if (role === "probe") {
            probe = entry
        } else {
            reading = keyed(reading, kind, entry.id)
            if (busy) {
                busyKinds[kind] = true
            }
        }
        updateBusy()
        heard(sent)
        return true
    }
    // One call into the Live client. Returns { id, told }: the number, and what the client told
    // of it inside the call (null, or { generation, error } or { generation, cancelled }).
    function callLive(send) {
        calling += 1
        var id = 0
        try {
            id = Number(send())
        } finally {
            calling -= 1
        }
        var key = String(id)
        var told = toldInCall[key]
        if (told !== undefined) {
            delete toldInCall[key]
        }
        if (calling === 0) {
            toldInCall = ({})
        }
        return { id: isFinite(id) ? id : 0, told: told === undefined ? null : told }
    }
    // After the number is held: what the client told inside the call is heard a turn later, as
    // a failure or cancel told later is heard.
    function heard(sent) {
        if (sent === null || sent === undefined || sent.told === null || !(sent.id > 0)) {
            return
        }
        var id = sent.id, told = sent.told
        Qt.callLater(function() {
            if (!root) {
                return
            }
            if (told.cancelled === true) {
                root.liveCancelled(id, told.generation)
            } else {
                root.liveFailed(id, told.generation, told.error)
            }
        })
    }
    function entryOf(id) {
        if (typeof id === "string" && id.charAt(0) === "t") {
            return tickets[id.slice(1)] || null
        }
        return out[String(id)] || null
    }
    // After a change, what it touched: a read already out was sent before the change took
    // effect, so its answer is dropped and the kind is read once more when it ends.
    function readAfter(kinds, force) {
        for (var i = 0; i < kinds.length; ++i) {
            var kind = kinds[i]
            var held = reading[kind]
            if (held !== undefined) {
                var entry = entryOf(held)
                if (entry !== null) {
                    entry.stale = true
                }
            }
            ask(kind, { force: force === true })
        }
    }
    // A read out of a kind a change has just patched was sent before the change took effect:
    // its answer would undo the patch, so it is dropped and the kind read once more.
    function staleIfOut(kinds) {
        for (var i = 0; i < kinds.length; ++i) {
            if (reading[kinds[i]] !== undefined) {
                readAfter([kinds[i]])
            }
        }
    }
    // Every read out is let go; its number is forgotten first, so its cancellation is not taken
    // for news.
    function cancelReads() {
        var numbers = Object.keys(out)
        var cancel = []
        for (var i = 0; i < numbers.length; ++i) {
            var entry = out[numbers[i]]
            if (entry.role === "read" || entry.role === "probe") {
                delete out[numbers[i]]
                cancel.push(Number(numbers[i]))
            }
        }
        var held = Object.keys(tickets)
        for (var t = 0; t < held.length; ++t) {
            if (tickets[held[t]].role === "read" || tickets[held[t]].role === "probe") {
                delete tickets[held[t]]
            }
        }
        if (typeof liveApiClient === "undefined" || liveApiClient === null || typeof liveApiClient.cancel !== "function") {
            return
        }
        for (var c = 0; c < cancel.length; ++c) {
            liveApiClient.cancel(cancel[c])
        }
    }
    function updateBusy() {
        refreshBusy = probe !== null || !isEmpty(busyKinds)
    }

    // ---- the person's own presses ----

    function refresh() {
        if (state === "off") {
            if (probe !== null || !signedIn()) {
                return
            }
            sendRead(mayList ? "adminProviders" : mayProtect ? "egress" : "keys", "probe", true)
            return
        }
        if (state !== "shown") {
            return
        }
        var kinds = ["adminProviders", "browse", "sessions", "profiles", "egress", "rules", "keys"]
        for (var i = 0; i < kinds.length; ++i) {
            ask(kinds[i], { busy: true, skipIfOut: true })
        }
        present()
    }
    function depsOf(key) {
        switch (key) {
        case "sources": return ["adminProviders", "browse"]
        case "who": return ["profiles", "adminProviders"]
        case "watching": return ["sessions", "profiles", "browse"]
        case "protect": return ["egress", "profiles"]
        case "addresses": return ["adminProviders", "rules"]
        case "keys": return ["keys"]
        }
        return []
    }
    // "Try again" of a failed or refused group: the reads of it that failed.
    function retry(key) {
        if (state !== "shown") {
            return
        }
        var deps = depsOf(key)
        var failed = deps.filter(function(kind) {
            return root.kindFailures[kind] !== undefined || (kind === "browse" && root.browseState === "failed")
        })
        var kinds = failed.length > 0 ? failed : deps
        for (var i = 0; i < kinds.length; ++i) {
            ask(kinds[i], { skipIfOut: true })
        }
        present()
    }
    function openGroup(key) {
        if (key !== "addresses" && key !== "keys") {
            return
        }
        if (!started) {
            openWanted = keyed(openWanted, key, true)
            return
        }
        if (opened[key] === true || (state !== "loading" && state !== "shown")) {
            return
        }
        if ((key === "keys" && !mayKeys) || (key === "addresses" && !mayProtect)) {
            return
        }
        opened = keyed(opened, key, true)
        ask(key === "keys" ? "keys" : "rules", {})
        present()
    }
    function chooseAddressAddon(providerId) {
        var id = str(providerId)
        if (id === addressAddon || adminRow(id) === null) {
            return
        }
        addressAddon = id
        rulesAnew()
        ask("rules", {})
        present()
    }
    // The shown addresses belong to another add-on now: cleared, and a read out for the other
    // let go.
    function rulesAnew() {
        ruleRows = []
        var e = ended
        delete e.rules
        kindFailures = keyed(kindFailures, "rules", undefined)
        var held = reading.rules
        if (held !== undefined) {
            reading = keyed(reading, "rules", undefined)
            again = keyed(again, "rules", undefined)
            delete busyKinds.rules
            delete out[String(held)]
            liveApiClient.cancel(Number(held))
            updateBusy()
        }
    }
    function showAllFaults() {
        faultsAll = true
        present()
    }

    // ---- the reads' answers ----

    function readEnded(entry) {
        var kind = entry.kind
        if (reading[kind] === entry.id) {
            reading = keyed(reading, kind, undefined)
            delete busyKinds[kind]
        }
        ended[kind] = true
        if (!entry.stale && sheetWaitsFor[kind] === true) {
            sheetWaitsFor = keyed(sheetWaitsFor, kind, undefined)
            sheetReading = !isEmpty(sheetWaitsFor)
        }
        if (again[kind] === true && reading[kind] === undefined) {
            var force = againForce[kind] === true
            if (active || force) {
                again = keyed(again, kind, undefined)
                delete againForce[kind]
                ask(kind, { force: force })
            }
        }
        if (state === "loading") {
            state = "shown"
        }
        updateBusy()
    }
    function readAnswered(entry, data) {
        if (entry.stale) {
            readEnded(entry)
            present()
            return
        }
        var kind = entry.kind
        if (kind === "rules" && entry.providerId !== addressAddon) {
            // The addresses of an add-on no longer chosen.
            present()
            return
        }
        if (kind === "adminProviders") {
            takeAdmin(data)
        } else if (kind === "browse") {
            takeBrowse(data)
        } else if (kind === "sessions") {
            sessionRows = listOf(data).map(copySession)
        } else if (kind === "keys") {
            var given = data || {}
            keyNames = { envelope: str(given.envelopePrimaryKeyId), token_hash: str(given.tokenHashPrimaryKeyId),
                         audit: str(given.auditPrimaryKeyId) }
            keysRevision = num(given.revision)
            // The keys' route answers only while Live TV is on.
            if (keeper) {
                keeper.liveFound(false)
            }
        } else if (kind === "rules") {
            ruleRows = listOf(data).map(copyRule)
        }
        kindFailures = keyed(kindFailures, kind, undefined)
        readEnded(entry)
        if (kind === "sessions") {
            stopAgain()
        }
        sayGone(kind)
        present()
    }
    function readFailed(entry, error) {
        if (entry.stale) {
            readEnded(entry)
            present()
            return
        }
        var kind = entry.kind
        if (kind === "rules" && entry.providerId !== addressAddon) {
            present()
            return
        }
        var info = liveFailure(error, kind === "rules" ? "rulesRead" : "read")
        var code = info.error.code
        readEnded(entry)
        if (kind === "sessions") {
            endStopChain()
        }
        // The routes with no add-on in their address answer this only while Live TV is off.
        if (code === "LIVE_PROVIDER_NOT_FOUND" && (kind === "adminProviders" || kind === "sessions" || kind === "keys")) {
            goOff()
            return
        }
        if (kind === "browse") {
            // The lists found switched off forget the names; any other failure keeps the names
            // last read, until a good answer or a new start replaces them.
            if (code === "LIVE_PROVIDER_NOT_FOUND") {
                browseNames = ({})
                browseState = "off"
            } else {
                browseState = "failed"
            }
        } else {
            var refused = code === "LIVE_CAPABILITY_REQUIRED"
            kindFailures = keyed(kindFailures, kind, failureOf(refused ? "notAllowed" : "failed", info))
            if (refused && kind === "adminProviders") {
                adminRows = []
            } else if (refused && kind === "sessions") {
                sessionRows = []
            } else if (refused && kind === "rules") {
                ruleRows = []
            }
            if (kind === "rules" && code === "LIVE_PROVIDER_NOT_FOUND") {
                // The add-on has gone, or Live TV is off: the add-ons' list tells which.
                ask("adminProviders", {})
            }
        }
        sayGone(kind)
        present()
    }
    function apiReadEnded(entry, ok, result) {
        if (entry.role === "probe") {
            probeEnded(entry, ok, result)
            return
        }
        if (entry.stale || (result && result.cancelled === true)) {
            readEnded(entry)
            present()
            return
        }
        var kind = entry.kind
        if (ok) {
            if (kind === "profiles") {
                profileRows = listOf(apiClient.profiles).map(copyProfile)
                profilesRead = true
            } else {
                egress = deep(apiClient.liveEgressStatus) || {}
                egressRead = true
                if (keeper) {
                    keeper.liveFound(false)
                }
            }
            kindFailures = keyed(kindFailures, kind, undefined)
            readEnded(entry)
            present()
            return
        }
        var info = apiFailure(result, kind === "profiles" ? "profiles" : "read")
        var code = info.error.code
        readEnded(entry)
        if (kind === "egress" && code === "LIVE_PROVIDER_NOT_FOUND") {
            goOff()
            return
        }
        var refusedRule = kind === "egress" && code === "LIVE_CAPABILITY_REQUIRED"
        if (refusedRule) {
            // Refused: nothing of the rule is kept, as the other groups drop their rows.
            egress = ({})
            egressRead = false
        }
        kindFailures = keyed(kindFailures, kind, failureOf(refusedRule ? "notAllowed" : "failed", info))
        present()
    }
    // Refresh's one read from the calm panel of Live TV switched off: an answer that works
    // starts the page anew; anything else leaves the panel as it is and says nothing.
    function probeEnded(entry, ok, result) {
        if (probe !== entry) {
            return
        }
        probe = null
        updateBusy()
        if (ok) {
            startAnew()
            if (keeper) {
                keeper.liveFound(false)
            }
        }
    }
    // Live TV switched off on this server: every read let go, everything cleared, one calm
    // panel. The first group to find it wins.
    function goOff() {
        cancelReads()
        reading = ({})
        again = ({})
        againForce = ({})
        busyKinds = ({})
        updateBusy()
        adminRows = []
        browseNames = ({})
        browseState = ""
        sessionRows = []
        profileRows = []
        ruleRows = []
        keyNames = ({})
        egress = ({})
        kindFailures = ({})
        rowNotes = ({})
        stopChain = null
        goneNote = null
        if (!isEmpty(sheetWaitsFor)) {
            sheetWaitsFor = ({})
            sheetReading = false
        }
        state = "off"
        if (keeper) {
            keeper.liveFound(true)
        }
        present()
    }

    function takeAdmin(data) {
        adminRows = listOf(data).map(function(one) {
            return { providerId: root.str(one.providerId), readiness: root.str(one.readiness),
                     disabledReason: root.str(one.disabledReason), providerRevision: root.num(one.providerRevision),
                     grantRevision: root.num(one.grantRevision), activeSessions: root.num(one.activeSessions) }
        })
        var before = addressAddon
        if (adminRow(addressAddon) === null) {
            addressAddon = adminRows.length > 0 ? adminRows[0].providerId : ""
        }
        if (addressAddon !== before) {
            rulesAnew()
        }
        if (keeper) {
            keeper.liveFound(false)
        }
        if (opened.addresses === true && addressAddon !== "" && ended.rules !== true && reading.rules === undefined) {
            ask("rules", {})
        }
    }
    function takeBrowse(data) {
        var names = {}
        var list = listOf(data ? data.providers : null)
        for (var i = 0; i < list.length; ++i) {
            var one = list[i]
            names[str(one.providerId)] = {
                name: str(one.name), extensionId: str(one.extensionId), instanceId: str(one.instanceId),
                needsAccount: str(one.readiness) === "needs_account" || str(one.accountState) === "needs_account",
                disabledReason: str(one.disabledReason)
            }
        }
        browseNames = names
        browseState = "ok"
    }
    function copySession(one) {
        return { sessionId: str(one.sessionId), profileId: str(one.profileId), providerId: str(one.providerId),
                 deliveryMode: str(one.deliveryMode), state: str(one.state), revision: num(one.revision),
                 failoverCount: num(one.failoverCount), refreshCount: num(one.refreshCount),
                 createdAt: ms(one.createdAt), endedAt: one.endedAt === null || one.endedAt === undefined ? -1 : ms(one.endedAt),
                 errorCode: str(one.errorCode) }
    }
    function copyRule(one) {
        return { ruleId: str(one.ruleId), providerId: str(one.providerId), revision: num(one.revision), scheme: str(one.scheme),
                 host: str(one.host), port: num(one.port), path: str(one.path), networkScope: str(one.networkScope),
                 allowFetch: one.allowFetch === true, allowCredentials: one.allowCredentials === true,
                 allowClientDisclosure: one.allowClientDisclosure === true }
    }
    function copyProfile(one) {
        return { id: str(one.id), name: str(one.display_name), type: str(one.profile_type), role: str(one.role) }
    }
    function adminRow(providerId) {
        for (var i = 0; i < adminRows.length; ++i) {
            if (adminRows[i].providerId === providerId) {
                return adminRows[i]
            }
        }
        return null
    }
    function sessionRow(sessionId) {
        for (var i = 0; i < sessionRows.length; ++i) {
            if (sessionRows[i].sessionId === sessionId) {
                return sessionRows[i]
            }
        }
        return null
    }
    function ruleRow(ruleId) {
        for (var i = 0; i < ruleRows.length; ++i) {
            if (ruleRows[i].ruleId === ruleId) {
                return ruleRows[i]
            }
        }
        return null
    }
    function underWay(session) {
        return session !== null && ["failed", "ended", "expired"].indexOf(session.state) < 0
    }

    // ---- what a failure keeps ----

    // The failure of a Live request in the app's words, with the server's own code and words
    // kept for the fold.
    function liveFailure(error, where) {
        var given = error !== null && error !== undefined && typeof error === "object" ? error : ({})
        var e = { code: str(given.code), message: str(given.message), retryable: given.retryable === true }
        var server = given.serverCode !== undefined && given.serverCode !== null
        if (server) {
            e.serverCode = str(given.serverCode)
            e.serverMessage = str(given.serverMessage)
        }
        if (typeof given.status === "number") {
            e.status = given.status
        }
        var said = server ? e.serverMessage : (e.code !== "" && e.code.indexOf("LIVE_CLIENT_") !== 0 ? e.message : "")
        return { reason: text.reasonOf(e, "setup", where), code: server && e.serverCode !== "" ? e.serverCode : e.code,
                 said: said, error: e }
    }
    // The detailed failure kept for this endpoint and sentence, taken once.
    function takeCode(endpoint, message) {
        for (var i = 0; i < codes.length; ++i) {
            if (codes[i].endpoint === endpoint && codes[i].message === message) {
                var found = codes[i]
                var left = codes.slice()
                left.splice(i, 1)
                codes = left
                return found
            }
        }
        return null
    }
    // A ticket's failure: the request's own (not a read the client made after it), with its
    // code from the detailed failure of the same endpoint and sentence. `followUpOnly`: the
    // request itself worked and only a read after it failed.
    function apiFailure(result, where) {
        var list = listOf(result ? result.failures : null)
        var own = null
        for (var i = 0; i < list.length && own === null; ++i) {
            if (list[i].followUp !== true) {
                own = list[i]
            }
        }
        var picked = own !== null ? own : (list.length > 0 ? list[0] : null)
        var message = picked !== null ? str(picked.message) : ""
        var kept = picked !== null ? takeCode(str(picked.endpoint), message) : null
        var keptCode = kept !== null ? kept.code : ""
        var code = keptCode
        if (code === "" && shapeMessages.indexOf(message) >= 0) {
            code = "LIVE_CLIENT_CONTRACT_INVALID"
        } else if (code === "" && refusedMessages.indexOf(message) >= 0) {
            code = "LIVE_CLIENT_INVALID_REQUEST"
        }
        var e = { code: code, message: message, retryable: kept !== null && kept.retryable === true }
        var said = keptCode !== "" && keptCode.indexOf("LIVE_CLIENT_") !== 0 ? message : ""
        return { reason: text.reasonOf(e, "setup", where), code: keptCode, said: said, error: e,
                 followUpOnly: own === null && list.length > 0 }
    }
    // No answer came, so nothing can be told of what the server did.
    function noAnswer(e) {
        return e.code === "" || e.code === "timed_out" || (e.code === "LIVE_CLIENT_NETWORK" && !/failed with HTTP/i.test(e.message))
    }
    function failureOf(groupState, info) {
        var said = groupState === "notAllowed" ? words.notAllowedLine : words.readFailed
        var line = info.reason.words === text.noAnswerWords || info.reason.words === said ? "" : info.reason.words
        return { state: groupState, words: said, line: line, code: info.code, said: info.said,
                 foldRows: words.failureFold(info.code, info.said) }
    }
    function noteFrom(info, sentence) {
        var w = sentence === undefined ? info.reason.words : sentence
        return { note: w, noteTone: words.noteToneOf(w, sentence === undefined ? info.reason : null),
                 noteAction: sentence === undefined && info.reason.needsAccount ? "open" : "",
                 noteCode: info.code, noteSaid: info.said }
    }
    function plainNote(sentence) {
        return { note: sentence, noteTone: words.noteToneOf(sentence, null), noteAction: "", noteCode: "", noteSaid: "" }
    }
    function sheetFrom(info, sentence, field) {
        var w = sentence === undefined ? info.reason.words : sentence
        return { words: w, tone: words.noteToneOf(w, sentence === undefined ? info.reason : null), field: field || "",
                 code: info.code, said: info.said, foldRows: words.failureFold(info.code, info.said) }
    }
    function plainSheet(sentence) {
        return { words: sentence, tone: words.noteToneOf(sentence, null), field: "", code: "", said: "", foldRows: [] }
    }
    function protectFrom(info, sentence) {
        var w = sentence === undefined ? info.reason.words : sentence
        return { words: w, tone: words.noteToneOf(w, sentence === undefined ? info.reason : null),
                 code: info.code, said: info.said, foldRows: words.failureFold(info.code, info.said) }
    }
    function setNote(group, key, note) {
        rowNotes = keyed(rowNotes, group + ":" + key, note)
    }

    // ---- the "Set just now" notes ----

    function writeNote(providerId, profileId, canBrowse, canPlay) {
        if (keeper) {
            keeper.setNote(providerId, profileId, canBrowse, canPlay)
            return
        }
        ownNotes = keyed(ownNotes, providerId + "/" + profileId, { canBrowse: canBrowse, canPlay: canPlay })
        present()
    }
    function noteOf(providerId, profileId) {
        if (keeper) {
            return str(keeper.noteOf(providerId, profileId))
        }
        var held = ownNotes[providerId + "/" + profileId]
        return held === undefined ? "" : held.canPlay ? "watch" : held.canBrowse ? "browse" : "none"
    }

    // ---- changes ----

    function beginChange(key, kind) {
        changing = key
        changeKind = kind
    }
    function endChange() {
        changing = ""
        changeKind = ""
        sheetBusy = false
        protectBusy = ""
        changeWaits = ({})
    }
    // A read of the kind is out, or due once the one out ends or the page is back in sight.
    function pending(kind) {
        return reading[kind] !== undefined || again[kind] === true
    }
    // After a change's end and the reads it asked for: while any of them is out, the change
    // stays the change out under its own key, kind and busy control.
    function holdChange(key, kind, control, kinds) {
        var waits = {}
        for (var i = 0; i < kinds.length; ++i) {
            if (pending(kinds[i])) {
                waits[kinds[i]] = true
            }
        }
        if (key === "" || isEmpty(waits)) {
            return
        }
        changing = key
        changeKind = kind
        protectBusy = control
        changeWaits = waits
    }
    // The change held for its reads is over once none of them is out any more.
    function changeReadsEnded() {
        if (isEmpty(changeWaits)) {
            return
        }
        var left = {}
        for (var kind in changeWaits) {
            if (pending(kind)) {
                left[kind] = true
            }
        }
        if (isEmpty(left)) {
            endChange()
        } else if (Object.keys(left).length !== Object.keys(changeWaits).length) {
            changeWaits = left
        }
    }
    // A change's number held, as `callLive` gave it; what the client told inside the call is
    // heard after.
    function keep(sent, entry) {
        var id = sent.id
        if (id > 0) {
            entry.id = id
            out[String(id)] = entry
            heard(sent)
        }
        return id > 0
    }

    function turnOff(providerId) {
        var id = str(providerId)
        var held = adminRow(id)
        if (held === null || !(held.providerRevision >= 1) || changing === "sources:" + id) {
            return false
        }
        if (changing !== "") {
            setNote("sources", id, plainNote(words.waitOther))
            present()
            return false
        }
        setNote("sources", id, undefined)
        beginChange("sources:" + id, "turnOff")
        var g = generation
        keep(callLive(function() { return liveApiClient.disableAdminProvider(id, held.providerRevision, g) }),
             { role: "change", what: "turnOff", where: "turnOff", group: "sources", rowKey: id })
        present()
        return true
    }
    function turnOn(providerId) {
        var id = str(providerId)
        var row = sourceRowFor(adminRow(id))
        if (row === null || !row.canTurnOn || changing === "sources:" + id) {
            return false
        }
        if (changing !== "") {
            setNote("sources", id, plainNote(words.waitOther))
            present()
            return false
        }
        setNote("sources", id, undefined)
        beginChange("sources:" + id, "turnOn")
        var ticket = apiClient.beginRequestTicket()
        tickets[String(ticket)] = { role: "turnOn", rowKey: id }
        apiClient.setExtensionInstanceEnabled(row.instanceId, true)
        apiClient.endRequestTicket(ticket)
        present()
        return true
    }
    function changeWho(profileId, providerId, choice) {
        var profile = str(profileId), provider = str(providerId), wanted = str(choice)
        if (sheetBusy || sheetReading || ["watch", "browse", "none"].indexOf(wanted) < 0) {
            return false
        }
        if (changing !== "") {
            sheetNote = plainSheet(words.waitOther)
            return false
        }
        var held = adminRow(provider)
        if (held === null || !(held.grantRevision >= 1)) {
            sheetNote = plainSheet(words.addonUnread)
            return false
        }
        var g = generation
        var sent = callLive(function() {
            return wanted === "none" ? liveApiClient.revokeAdminProviderGrant(provider, profile, held.grantRevision, g)
                                     : liveApiClient.setAdminProviderGrant(provider, profile, true, wanted === "watch",
                                                                           held.grantRevision, g)
        })
        beginChange("who:" + profile, "who")
        sheetBusy = true
        sheetNote = ({})
        keep(sent, { role: "change", what: "who", where: "who", sheet: true, rowKey: profile, providerId: provider,
                   narrows: wanted !== "watch" })
        present()
        return true
    }
    function stop(sessionId) {
        var id = str(sessionId)
        var held = sessionRow(id)
        if (!mayList || !underWay(held) || changing === "watching:" + id) {
            return false
        }
        if (changing !== "") {
            setNote("watching", id, plainNote(words.waitOther))
            present()
            return false
        }
        setNote("watching", id, undefined)
        beginChange("watching:" + id, "stop")
        var g = generation
        keep(callLive(function() { return liveApiClient.terminateAdminSession(id, held.revision, g) }),
             { role: "change", what: "stop", where: "stop", group: "watching", rowKey: id, tries: 1 })
        present()
        return true
    }
    // A stop refused because the playback moved on is sent once more when the playbacks have
    // been read, if it is still under way; if it has gone or stopped with a fault, nothing more.
    function stopAgain() {
        if (stopChain === null) {
            return
        }
        var chain = stopChain
        stopChain = null
        var held = sessionRow(chain.sessionId)
        if (!underWay(held)) {
            endChange()
            return
        }
        var g = generation
        keep(callLive(function() { return liveApiClient.terminateAdminSession(chain.sessionId, held.revision, g) }),
             { role: "change", what: "stop", where: "stop", group: "watching", rowKey: chain.sessionId, tries: 2 })
    }
    // The stop's own read of the playbacks failed: the stop is not sent again, and its row says
    // the playback changed meanwhile (with the first refusal's code in its fold), so the press
    // never ends without a word. The group shows the failed read as any failed read.
    function endStopChain() {
        if (stopChain !== null) {
            var chain = stopChain
            stopChain = null
            endChange()
            setNote("watching", chain.sessionId, { note: words.changedMeanwhile, noteTone: words.noteToneOf(words.changedMeanwhile, null),
                                                   noteAction: "", noteCode: chain.code, noteSaid: chain.said })
        }
    }

    // ---- the address sheet ----

    function usualPort(kind) {
        return kind === "http" ? "80" : kind === "https" ? "443" : kind === "rtmp" ? "1935" : ""
    }
    function beginAddress(ruleId) {
        var id = str(ruleId)
        if (id === "") {
            draft = { ruleId: "", kind: "https", place: "public", host: "", port: "443", path: "/", fetch: true, signIn: false,
                      direct: false, touched: {} }
        } else {
            var held = ruleRow(id)
            if (held === null) {
                return
            }
            draft = { ruleId: id, kind: held.scheme, place: held.networkScope, host: held.host, port: String(held.port),
                      path: held.path, fetch: held.allowFetch, signIn: held.allowCredentials, direct: held.allowClientDisclosure,
                      touched: { host: true } }
        }
        sheetNote = ({})
        draftWorked()
    }
    function setDraft(field, value) {
        if (isEmpty(draft)) {
            return
        }
        var next = deep(draft)
        if (field === "kind") {
            var kind = str(value)
            // A port that was the old kind's usual one follows to the new kind's.
            if (usualPort(next.kind) !== "" && next.port.trim() === usualPort(next.kind) && usualPort(kind) !== "") {
                next.port = usualPort(kind)
            }
            next.kind = kind
        } else if (field === "fetch" || field === "signIn" || field === "direct") {
            next[field] = value === true
        } else if (["place", "host", "port", "path"].indexOf(field) >= 0) {
            next[field] = str(value)
        } else {
            return
        }
        draft = next
        draftWorked()
    }
    function touchDraft(field) {
        if (isEmpty(draft)) {
            return
        }
        var next = deep(draft)
        next.touched[str(field)] = true
        draft = next
        draftWorked()
    }
    function draftWorked() {
        if (isEmpty(draft)) {
            draftProblems = ({})
            draftChanged = false
            draftReady = false
            return
        }
        draftProblems = words.draftProblemsOf(draft)
        var adding = draft.ruleId === ""
        var held = adding ? null : ruleRow(draft.ruleId)
        draftChanged = adding || held === null || draft.kind !== held.scheme || draft.place !== held.networkScope
            || draft.host.trim() !== held.host || draft.port.trim() !== String(held.port) || draft.path.trim() !== held.path
            || draft.fetch !== held.allowFetch || draft.signIn !== held.allowCredentials || draft.direct !== held.allowClientDisclosure
        draftReady = !words.draftBroken(draft) && draftChanged
    }
    function saveAddress() {
        if (isEmpty(draft) || sheetBusy || sheetReading) {
            return false
        }
        if (changing !== "") {
            sheetNote = plainSheet(words.waitOther)
            return false
        }
        if (!draftReady) {
            return false
        }
        var body = { scheme: draft.kind, host: draft.host.trim(), port: Math.trunc(Number(draft.port.trim())), path: draft.path.trim(),
                     networkScope: draft.place, allowFetch: draft.fetch === true, allowCredentials: draft.signIn === true,
                     allowClientDisclosure: draft.direct === true }
        // The server checks the home network before the kind.
        var where = draft.place === "private_lan" ? "addressHome"
                  : draft.kind === "rtmp" || draft.kind === "srt" ? "addressStream" : "address"
        var sent = null, what = "", g = generation, addon = addressAddon
        if (draft.ruleId !== "") {
            var held = ruleRow(draft.ruleId)
            if (held === null) {
                sheetNote = plainSheet(words.addressGone)
                return false
            }
            sent = callLive(function() { return liveApiClient.updateAdminDestinationRule(addon, held.ruleId, held.revision, body, g) })
            what = "addressEdit"
        } else {
            var provider = adminRow(addressAddon)
            if (provider === null && adminRows.length === 0 && ended.adminProviders === true && kindFailures.adminProviders === undefined) {
                sheetNote = plainSheet(words.sourcesEmpty)
                return false
            }
            if (provider === null || !(provider.providerRevision >= 1)) {
                sheetNote = plainSheet(words.addonUnread)
                return false
            }
            sent = callLive(function() { return liveApiClient.createAdminDestinationRule(addon, provider.providerRevision, body, g) })
            what = "addressAdd"
        }
        beginChange("addresses:" + (draft.ruleId !== "" ? draft.ruleId : "new"), what)
        sheetBusy = true
        sheetNote = ({})
        keep(sent, { role: "change", what: what, where: where, sheet: true, rowKey: draft.ruleId, providerId: addressAddon })
        present()
        return true
    }
    function removeAddress(ruleId) {
        var id = str(ruleId)
        var held = ruleRow(id)
        if (held === null || changing === "addresses:" + id) {
            return false
        }
        if (changing !== "") {
            setNote("addresses", id, plainNote(words.waitOther))
            present()
            return false
        }
        setNote("addresses", id, undefined)
        beginChange("addresses:" + id, "addressRemove")
        var g = generation, addon = addressAddon
        keep(callLive(function() { return liveApiClient.deleteAdminDestinationRule(addon, id, held.revision, g) }),
             { role: "change", what: "addressRemove", where: held.scheme === "rtmp" || held.scheme === "srt" ? "addressStream" : "address",
               group: "addresses", rowKey: id, providerId: addressAddon })
        present()
        return true
    }

    // ---- the key sheet ----

    function beginKey(domain) {
        var d = str(domain)
        if (["envelope", "token_hash", "audit"].indexOf(d) < 0) {
            return
        }
        keyDraft = { domain: d, name: "", problem: words.keyProblemOf("", str(keyNames[d])) }
        sheetNote = ({})
    }
    function setKeyName(value) {
        if (isEmpty(keyDraft)) {
            return
        }
        keyDraft = { domain: keyDraft.domain, name: str(value), problem: words.keyProblemOf(str(value), str(keyNames[keyDraft.domain])) }
    }
    function useKey() {
        if (isEmpty(keyDraft) || sheetBusy || sheetReading) {
            return false
        }
        if (changing !== "") {
            sheetNote = plainSheet(words.waitOther)
            return false
        }
        if (keyDraft.problem !== "" || !(keysRevision >= 1)) {
            return false
        }
        var domain = keyDraft.domain
        beginChange("keys:" + domain, "key")
        sheetBusy = true
        sheetNote = ({})
        var g = generation, name = keyDraft.name.trim(), revision = keysRevision
        keep(callLive(function() { return liveApiClient.rotateAdminKey(domain, name, revision, g) }),
             { role: "change", what: "key", where: "key", sheet: true, group: "keys", rowKey: domain })
        present()
        return true
    }
    function dropSheet() {
        draft = ({})
        keyDraft = ({})
        sheetNote = ({})
        draftWorked()
    }

    // ---- the VPN rule ----

    function chooseWhom(value) {
        var v = str(value)
        var listed = whomOptions.filter(function(one) { return one.value === v }).length > 0
        whom = listed ? v : ""
        present()
    }
    // A choice for everyone weaker than the server's own default: it cannot take effect, so it is
    // greyed and never sent. Never for a person.
    function weakerThanServer(mode) {
        return whom === "" && !isEmpty(egress) && words.weakerThanServer(str(mode), egress)
    }
    // The note of the VPN rule, said for `forWhom`; shown while that one is chosen.
    function sayProtect(note, forWhom) {
        protectNoteFor = { whom: str(forWhom), note: note }
        showProtectNote()
    }
    function showProtectNote() {
        var wanted = protectNoteFor.whom === whom ? protectNoteFor.note : ({})
        if (protectNote !== wanted) {
            protectNote = wanted
        }
    }
    function weakens(kind, value) {
        if (kind === "mode") {
            return value === "off" && rule.mode !== "off" && !weakerThanServer("off")
        }
        if (kind === "fallback") {
            return value === true
        }
        return false
    }
    // The VPN used when leaving "Off": the rule's own when the server has it, else the server
    // default's, else the first.
    function choosePolicy() {
        var ids = vpns.map(function(one) { return one.value })
        if (ids.indexOf(str(rule.policyId)) >= 0) {
            return str(rule.policyId)
        }
        var fallback = egress.defaultPolicy ? str(egress.defaultPolicy.policyId) : ""
        if (ids.indexOf(fallback) >= 0) {
            return fallback
        }
        return ids.length > 0 ? ids[0] : ""
    }
    function listsVpn(policyId) {
        return vpns.filter(function(one) { return one.value === policyId }).length > 0
    }
    function setMode(mode) {
        var m = str(mode)
        if (m === "off") {
            return sendRule("mode", "off", "", false)
        }
        if (m === "prefer_protected") {
            return sendRule("mode", m, choosePolicy(), rule.mode === "prefer_protected" ? rule.allowFallback === true : false)
        }
        if (m === "require_protected") {
            return sendRule("mode", m, choosePolicy(), false)
        }
        return false
    }
    function setVpn(policyId) {
        if (rule.mode === "off" || !vpnChoosable) {
            return false
        }
        return sendRule("vpn", rule.mode, str(policyId), rule.mode === "prefer_protected" ? rule.allowFallback === true : false)
    }
    function setFallback(on) {
        if (rule.mode !== "prefer_protected" || !fallbackChoosable) {
            return false
        }
        // Only the switch changes: the rule's own VPN is sent as it is (greyed while the server
        // does not list it).
        return sendRule("fallback", "prefer_protected", str(rule.policyId), on === true)
    }
    // One change of the rule for whom it is shown, saved at once. Never a shape the client
    // refuses: "Off" with no VPN and no playing without it, the other two with a VPN, and
    // playing without it only with "Use the VPN when it works".
    function sendRule(control, mode, policyId, fallback) {
        if (protectBusy !== "" || !mayProtect || (state !== "shown" && state !== "loading")) {
            return false
        }
        if (weakerThanServer(mode)) {
            return false
        }
        if (changing !== "") {
            sayProtect({ words: words.waitOther, tone: words.noteToneOf(words.waitOther, null), code: "", said: "", foldRows: [] }, whom)
            return false
        }
        // Every mode but "Off" names a VPN the server lists; "Off" names none.
        if (mode !== "off" && (policyId === "" || !listsVpn(policyId))) {
            return false
        }
        // The number sent is the saved row's, or 0 when the read said there is none: with the
        // rule not read, neither is known.
        if (isEmpty(egress)) {
            return false
        }
        beginChange("protect", "protect")
        protectBusy = control
        sayProtect(({}), whom)
        var ticket = apiClient.beginRequestTicket()
        tickets[String(ticket)] = { role: "protect", whom: whom }
        apiClient.updateLiveEgressPolicy(whom === "" ? "server_default" : "profile", whom, mode, mode === "off" ? "" : policyId,
                                         mode === "prefer_protected" && fallback === true, rule.revision)
        apiClient.endRequestTicket(ticket)
        present()
        return true
    }
    // `entry` is the ticket's: the note is said for the "For whom" the change was sent for.
    function protectEnded(ok, result, entry) {
        if (result && result.cancelled === true) {
            endChange()
            present()
            return
        }
        var forWhom = entry && entry.whom !== undefined ? str(entry.whom) : whom
        var key = changing, kindName = changeKind, control = protectBusy
        endChange()
        if (ok) {
            egress = deep(apiClient.liveEgressStatus) || {}
            egressRead = true
            sayProtect({ words: words.saved, tone: "good", code: "", said: "", foldRows: [] }, forWhom)
            present()
            return
        }
        var info = apiFailure(result, "protect")
        if (info.followUpOnly) {
            // The rule was saved; the read after it failed.
            sayProtect({ words: words.savedNotRead, tone: words.noteToneOf(words.savedNotRead, null), code: info.code,
                         said: info.said, foldRows: words.failureFold(info.code, info.said) }, forWhom)
            readAfter(["egress"])
            holdChange(key, kindName, control, ["egress"])
        } else if (info.error.code === "LIVE_PROVIDER_NOT_FOUND") {
            goOff()
            return
        } else if (info.error.code === "LIVE_SESSION_CONFLICT") {
            sayProtect(protectFrom(info, words.changedMeanwhile), forWhom)
            readAfter(["egress"])
            holdChange(key, kindName, control, ["egress"])
        } else if (noAnswer(info.error) || unreadable(info.error)) {
            sayProtect(protectFrom(info, words.noAnswerSaved), forWhom)
            readAfter(["egress"])
            holdChange(key, kindName, control, ["egress"])
        } else {
            sayProtect(protectFrom(info), forWhom)
        }
        present()
    }

    // ---- the changes' answers ----

    function changeAnswered(entry, data) {
        var d = data || {}
        var key = changing, kindName = changeKind
        var reads = []
        endChange()
        if (entry.what === "turnOff") {
            adminRows = adminRows.map(function(one) {
                if (one.providerId !== entry.rowKey) {
                    return one
                }
                var next = root.deep(one)
                next.providerRevision = root.num(d.revision)
                next.readiness = "disabled"
                next.disabledReason = "instance_disabled"
                next.activeSessions = 0
                return next
            })
            reads = ["adminProviders", "browse", "sessions"]
        } else if (entry.what === "who") {
            patchGrant(entry.providerId, num(d.revision))
            if (reading.adminProviders !== undefined) {
                reads = ["adminProviders"]
            }
            writeNote(entry.providerId, entry.rowKey, d.canBrowse === true, d.canPlay === true)
            sheetSucceeded("who")
            if (entry.narrows) {
                // The server ended that profile's playbacks of the add-on: the playbacks and the
                // add-on's "N watching now" are read, as after a stop.
                reads = ["sessions", "adminProviders"]
            }
        } else if (entry.what === "stop") {
            sessionRows = sessionRows.filter(function(one) { return one.sessionId !== entry.rowKey })
            reads = ["sessions", "adminProviders"]
        } else if (entry.what === "addressAdd" || entry.what === "addressEdit") {
            if (entry.providerId === addressAddon && d.rule) {
                var made = copyRule(d.rule)
                var kept = ruleRows.filter(function(one) { return one.ruleId !== made.ruleId })
                if (entry.what === "addressEdit") {
                    ruleRows = ruleRows.map(function(one) { return one.ruleId === made.ruleId ? made : one })
                } else {
                    ruleRows = kept.concat([made])
                }
            }
            sheetSucceeded("address")
            reads = entry.what === "addressAdd" ? ["rules", "adminProviders"] : ["rules", "adminProviders", "sessions"]
        } else if (entry.what === "addressRemove") {
            ruleRows = ruleRows.filter(function(one) { return one.ruleId !== entry.rowKey })
            reads = ["rules", "adminProviders", "sessions"]
        } else if (entry.what === "key") {
            var domain = entry.rowKey
            var same = str(d.primaryKeyId) === str(d.previousPrimaryKeyId)
            keyNames = keyed(keyNames, domain, str(d.primaryKeyId))
            keysRevision = num(d.revision)
            if (reading.keys !== undefined) {
                reads = ["keys"]
            }
            var stopped = num(d.terminatedSessions)
            setNote("keys", domain, plainNote(same ? words.nothingChanged
                                              : domain === "token_hash" ? words.keyChangedStopped(stopped) : words.keyChanged))
            sheetSucceeded("key")
            if (domain === "token_hash" && stopped > 0) {
                reads = reads.concat(["sessions", "adminProviders"])
            }
        }
        readAfter(reads)
        holdChange(key, kindName, "", reads)
        present()
    }
    function patchGrant(providerId, revision) {
        adminRows = adminRows.map(function(one) {
            if (one.providerId !== providerId) {
                return one
            }
            var next = root.deep(one)
            next.grantRevision = revision
            return next
        })
    }
    // What each change reads after a refusal because the state moved on, or no answer.
    function partOf(entry) {
        switch (entry.what) {
        case "turnOff": return ["adminProviders"]
        case "who": return ["adminProviders"]
        case "stop": return ["sessions"]
        case "addressAdd":
        case "addressEdit":
        case "addressRemove": return ["rules", "adminProviders"]
        case "key": return ["keys"]
        }
        return []
    }
    function changeFailed(entry, error) {
        var info = liveFailure(error, entry.where)
        var code = info.error.code
        var key = changing, kindName = changeKind
        var reads = []
        var sentence
        if (entry.what === "stop") {
            if (code === "LIVE_REVISION_CONFLICT" && entry.tries === 1) {
                // Read the playbacks, then send once more with the new number: the stop stays busy.
                stopChain = { sessionId: entry.rowKey, code: info.code, said: info.said }
                readAfter(["sessions"], true)
                present()
                return
            }
            if (code === "LIVE_SESSION_NOT_FOUND") {
                // The playback has ended: its row leaves at the read that follows.
                endChange()
                readAfter(["sessions"])
                holdChange(key, kindName, "", ["sessions"])
                present()
                return
            }
        }
        endChange()
        if (code === "LIVE_PROVIDER_NOT_FOUND") {
            // Every route here answers this first while Live TV is switched off: one read of the
            // add-ons (or, for a person who may use the keys alone, of the keys) tells whether it
            // is that or the thing has gone. The words wait for it.
            var tell = mayList ? "adminProviders" : "keys"
            readAfter([tell])
            if (pending(tell)) {
                goneNote = { entry: entry, info: info, kind: tell }
                if (entry.sheet === true) {
                    var waitsFor = {}
                    waitsFor[tell] = true
                    sheetWaitsFor = waitsFor
                    sheetReading = true
                }
                holdChange(key, kindName, "", [tell])
                present()
                return
            }
        }
        if (noAnswer(info.error) || unreadable(info.error)) {
            // No answer, or an answer the app could not read after the server made the change:
            // nobody can tell whether it was saved. Its part is read once.
            sentence = words.noAnswerSaved
            reads = partOf(entry)
        } else if (code === "LIVE_REVISION_CONFLICT" && entry.what !== "stop") {
            reads = partOf(entry)
        }
        if (entry.sheet === true) {
            sheetNote = sheetFrom(info, sentence, code === "LIVE_KEY_NOT_CONFIGURED" ? "name" : "")
            if (reads.length > 0) {
                var waits = {}
                for (var i = 0; i < reads.length; ++i) {
                    waits[reads[i]] = true
                }
                sheetWaitsFor = waits
                sheetReading = true
            }
        } else {
            setNote(entry.group, entry.rowKey, noteFrom(info, sentence))
        }
        readAfter(reads)
        holdChange(key, kindName, "", reads)
        present()
    }
    // The server answered, and the app refused what it answered (its shape, or its size): the
    // change may well have been made.
    function unreadable(e) {
        return e.code === "LIVE_CLIENT_CONTRACT_INVALID" || e.code === "LIVE_CLIENT_RESPONSE_TOO_LARGE"
    }
    // The read that tells "switched off" from "gone" ended without finding Live TV switched off:
    // the refusal is said where it was asked, as it would have been at once.
    function sayGone(kind) {
        if (goneNote === null || goneNote.kind !== kind || pending(kind)) {
            return
        }
        var held = goneNote
        goneNote = null
        if (held.entry.sheet === true) {
            sheetNote = sheetFrom(held.info, undefined, "")
        } else {
            setNote(held.entry.group, held.entry.rowKey, noteFrom(held.info))
        }
    }
    function turnOnEnded(entry, ok, result) {
        var key = changing, kindName = changeKind
        endChange()
        if (result && result.cancelled === true) {
            present()
            return
        }
        var info = ok ? null : apiFailure(result, "turnOn")
        if (ok || info.followUpOnly) {
            setNote("sources", entry.rowKey, plainNote(words.turnedOn))
            readAfter(["adminProviders", "browse"])
            holdChange(key, kindName, "", ["adminProviders", "browse"])
        } else if (noAnswer(info.error) || unreadable(info.error)) {
            setNote("sources", entry.rowKey, noteFrom(info, words.noAnswerSaved))
            readAfter(["adminProviders", "browse"])
            holdChange(key, kindName, "", ["adminProviders", "browse"])
        } else {
            setNote("sources", entry.rowKey, noteFrom(info))
        }
        present()
    }

    // ---- what the page reads, worked out again after every event ----

    function sourceRowFor(admin) {
        if (admin === null) {
            return null
        }
        var id = admin.providerId
        var b = browseState === "ok" || browseState === "failed" ? browseNames[id] : undefined
        var name = b !== undefined ? b.name : ""
        var title = name !== "" ? name : words.addonWord
        // The watching pages' list says why an add-on is off there: one the server does not trust
        // reads "Off" with its reason and is offered no "Turn on".
        var browseReason = b !== undefined ? str(b.disabledReason) : ""
        var untrusted = browseReason === "provider_untrusted"
        var line = "", lineTone = "text2"
        if (name === "") {
            line = words.nameUnknownLine(admin.activeSessions)
            lineTone = "text3"
        } else if (untrusted) {
            line = words.notTrustedLine
            lineTone = "text3"
        } else if (admin.readiness === "disabled" && admin.disabledReason === "instance_disabled") {
            line = words.offEveryone
        } else if (admin.readiness === "disabled" && admin.disabledReason === "extension_disabled") {
            line = words.offInAddons
            lineTone = "text3"
        } else if (admin.readiness === "disabled") {
            line = words.offOther
            lineTone = "text3"
        } else {
            line = words.watchingWords(admin.activeSessions)
        }
        var busy = changing === "sources:" + id
        var rowState = words.sourcesStateOf(busy ? changeKind : "", admin.readiness, b !== undefined && b.needsAccount === true,
                                            browseReason, admin.disabledReason)
        var look = words.rowWord("sources", rowState)
        // A row that reads "Off", for whatever reason, has nothing left to turn off.
        var readsOff = rowState === "off" || rowState === "untrusted"
        var extensionId = b !== undefined ? b.extensionId : ""
        var instanceId = b !== undefined ? b.instanceId : ""
        var note = rowNotes["sources:" + id] || emptyNote
        return { providerId: id, name: name, title: title, line: line, lineTone: lineTone, word: look.word, tone: look.tone,
                 extensionId: extensionId, instanceId: instanceId, canOpen: name !== "" && extensionId !== "",
                 canTurnOff: mayTurnOff && admin.readiness !== "disabled" && !readsOff,
                 canTurnOn: mayTurnOn && admin.readiness === "disabled" && admin.disabledReason === "instance_disabled" && instanceId !== ""
                            && !untrusted,
                 // Whether "Turn on" will be offered here once it is off: the owner, its copy known,
                 // and an add-on the server trusts (one it does not is never offered "Turn on").
                 turnOnHere: mayTurnOn && instanceId !== "" && !untrusted,
                 providerRevision: admin.providerRevision, grantRevision: admin.grantRevision, activeSessions: admin.activeSessions,
                 readiness: admin.readiness, disabledReason: admin.disabledReason, busy: busy, note: note.note,
                 noteTone: note.noteTone, noteAction: note.noteAction, noteCode: note.noteCode, noteSaid: note.noteSaid }
    }
    // The profiles, the person's own first, as the server listed the rest.
    function orderedProfiles() {
        var own = activeProfile()
        var mine = profileRows.filter(function(one) { return one.id === own })
        return mine.concat(profileRows.filter(function(one) { return one.id !== own }))
    }
    function personRows(sourceRows) {
        var own = activeProfile()
        var listed = adminRows.length > 0
        return orderedProfiles().map(function(one) {
            var always = one.type === "account" && (one.role === "owner" || one.role === "admin")
            var line = "", tone = "text3"
            if (always) {
                line = one.role === "owner" ? root.words.ownerAlways : root.words.adminAlways
            } else {
                var notes = []
                for (var i = 0; i < sourceRows.length; ++i) {
                    var choice = root.noteOf(sourceRows[i].providerId, one.id)
                    if (choice !== "") {
                        notes.push(root.words.setJustNow(choice, sourceRows.length >= 2 ? sourceRows[i].title : ""))
                    }
                }
                if (notes.length > 0) {
                    line = notes.join(" · ")
                    tone = "text2"
                } else {
                    line = root.words.cantShow
                }
            }
            return { profileId: one.id, name: one.name, initial: one.name === "" ? "" : one.name.charAt(0).toUpperCase(),
                     own: one.id === own, always: always, line: line, lineTone: tone,
                     canChange: !always && root.mayChangeWho && listed, busy: root.changing === "who:" + one.id }
        })
    }
    function playbackRow(one, faulted, sourceRows) {
        var person = null
        for (var i = 0; i < profileRows.length; ++i) {
            if (profileRows[i].id === one.profileId) {
                person = profileRows[i]
            }
        }
        var name = person !== null ? person.name : one.profileId === activeProfile() ? str(apiClient.activeProfileName) : ""
        var known = person !== null || one.profileId === activeProfile()
        var addon = ""
        for (var s = 0; s < sourceRows.length; ++s) {
            if (sourceRows[s].providerId === one.providerId) {
                addon = sourceRows[s].name
            }
        }
        var look = faulted ? { word: "", tone: "" } : words.rowWord("watching", words.watchingStateOf(one.state))
        var note = rowNotes["watching:" + one.sessionId] || emptyNote
        return { sessionId: one.sessionId, title: known ? name : words.someoneElse, known: known,
                 initial: known && name !== "" ? name.charAt(0).toUpperCase() : "", addonName: addon,
                 line: words.playbackLine(addon, faulted ? words.spanWords(one.createdAt, one.endedAt, now())
                                                         : words.sinceWords(one.createdAt, now())),
                 word: look.word, tone: look.tone, revision: one.revision, canStop: !faulted && mayList,
                 busy: changing === "watching:" + one.sessionId, note: note.note, noteTone: note.noteTone, noteCode: note.noteCode,
                 noteSaid: note.noteSaid, foldCode: faulted ? one.errorCode : "", foldNumber: one.sessionId, foldWay: one.deliveryMode,
                 foldState: one.state, foldRevision: one.revision, foldFailovers: one.failoverCount, foldRenewals: one.refreshCount }
    }
    function addressRow(one) {
        var note = rowNotes["addresses:" + one.ruleId] || emptyNote
        return { ruleId: one.ruleId, title: words.addressOf(one.scheme, one.host, one.port, one.path),
                 line: words.lineOf(one.scheme, one.networkScope, one.allowFetch, one.allowCredentials, one.allowClientDisclosure),
                 revision: one.revision, scheme: one.scheme, host: one.host, port: one.port, path: one.path,
                 networkScope: one.networkScope, allowFetch: one.allowFetch, allowCredentials: one.allowCredentials,
                 allowClientDisclosure: one.allowClientDisclosure, busy: changing === "addresses:" + one.ruleId, note: note.note,
                 noteTone: note.noteTone, noteCode: note.noteCode, noteSaid: note.noteSaid }
    }
    function keyRow(domain) {
        var name = str(keyNames[domain])
        var note = rowNotes["keys:" + domain] || emptyNote
        return { domain: domain, title: words.keyTitle(domain), name: name, line: words.keyInUse(name),
                 busy: changing === "keys:" + domain, note: note.note, noteTone: note.noteTone, noteCode: note.noteCode,
                 noteSaid: note.noteSaid }
    }

    function allowed(key) {
        switch (key) {
        case "sources":
        case "who":
        case "watching":
            return mayList
        case "protect":
        case "addresses":
            return mayProtect
        case "keys":
            return mayKeys
        }
        return false
    }
    function failureFor(key) {
        var admin = kindFailures.adminProviders
        var refused = admin !== undefined && admin.state === "notAllowed"
        switch (key) {
        case "sources": return admin || null
        case "who": return refused ? admin : (kindFailures.profiles || null)
        case "watching": return refused ? admin : (kindFailures.sessions || null)
        case "protect": return kindFailures.egress || null
        case "addresses": return kindFailures.rules || admin || null
        case "keys": return kindFailures.keys || null
        }
        return null
    }
    // A group's state: never "loading" once every read its rows are drawn from has ended, so a
    // row is first drawn with everything the opening reads.
    function groupNow(key, counts) {
        if ((state !== "loading" && state !== "shown" && state !== "none") || !allowed(key)) {
            return "hidden"
        }
        if ((key === "addresses" || key === "keys") && opened[key] !== true) {
            return "folded"
        }
        var failed = failureFor(key)
        if (failed !== null) {
            return failed.state
        }
        var deps = depsOf(key)
        for (var i = 0; i < deps.length; ++i) {
            if (ended[deps[i]] !== true && !(key === "addresses" && deps[i] === "rules" && adminRows.length === 0)) {
                return "loading"
            }
        }
        switch (key) {
        case "sources": return adminRows.length === 0 ? "empty" : browseState === "off" ? "listsOff" : "shown"
        case "watching": return counts.watching === 0 ? "empty" : "shown"
        case "addresses": return counts.addresses === 0 ? "empty" : "shown"
        }
        return "shown"
    }
    // The page reads a group by its key through these.
    function groupState(key) {
        var value = root[key + "State"]
        return value === undefined ? "hidden" : value
    }
    function groupFailure(key) {
        var value = root[key + "Failure"]
        return value === undefined ? ({}) : value
    }
    function groupHelp(key) {
        if (key === "sources") {
            return sourcesState === "listsOff" ? words.listsOffLine : ""
        }
        return key === "protect" ? addonRuleLine : ""
    }
    // The one line of a group with no rows.
    function groupEmptyWords(key) {
        return key === "sources" ? words.sourcesEmpty : key === "watching" ? words.watchingEmpty
             : key === "addresses" ? addressesEmptyWords : ""
    }
    function groupStatus(key) {
        return key === "protect" && protectState === "shown" && ruleDrawn ? { text: protectWord, tone: protectTone }
                                                                          : { text: "", tone: "" }
    }
    function groupFold(key) {
        return key === "sources" ? sourcesFold : key === "addresses" ? addressesFold : key === "keys" ? keysFold : []
    }
    function exposed(failure) {
        if (failure === null || (failure.state !== "failed" && failure.state !== "notAllowed")) {
            return ({})
        }
        return { words: failure.words, line: failure.line, code: failure.code, said: failure.said, foldRows: failure.foldRows }
    }
    function drawn(groupState) {
        return groupState !== "hidden" && groupState !== "folded" && groupState !== "loading" && groupState !== "notAllowed"
    }

    function present() {
        changeReadsEnded()
        var live = state === "loading" || state === "shown" || state === "none"
        var srcRows = live ? adminRows.map(sourceRowFor) : []
        // Two or more add-ons with no name read "Add-on 1", "Add-on 2", in the server's order.
        var nameless = srcRows.filter(function(one) { return one.name === "" }).length
        var numbered = 0
        for (var at = 0; at < srcRows.length; ++at) {
            if (srcRows[at].name === "") {
                numbered += 1
                srcRows[at].title = words.addonNumbered(numbered, nameless)
            }
        }
        var underWayRows = live ? sessionRows.filter(function(one) { return root.underWay(one) }) : []
        var failedRows = live ? sessionRows.filter(function(one) { return one.state === "failed" }) : []
        var ruleList = live ? ruleRows.map(addressRow) : []

        // Notes of rows that a read took away go with them.
        var notes = {}
        for (var key in rowNotes) {
            var group = key.slice(0, key.indexOf(":")), rowKey = key.slice(key.indexOf(":") + 1)
            var still = group === "sources" ? adminRow(rowKey) !== null : group === "watching" ? sessionRow(rowKey) !== null
                      : group === "addresses" ? ruleRow(rowKey) !== null : group === "keys"
            if (still) {
                notes[key] = rowNotes[key]
            }
        }
        if (Object.keys(notes).length !== Object.keys(rowNotes).length) {
            rowNotes = notes
        }

        var states = {}
        for (var g = 0; g < groupKeys.length; ++g) {
            states[groupKeys[g]] = groupNow(groupKeys[g], { watching: underWayRows.length, addresses: ruleList.length })
        }
        sourcesState = states.sources
        whoState = states.who
        watchingState = states.watching
        protectState = states.protect
        addressesState = states.addresses
        keysState = states.keys
        sourcesFailure = exposed(failureFor("sources"))
        whoFailure = exposed(states.who === "hidden" ? null : failureFor("who"))
        watchingFailure = exposed(states.watching === "hidden" ? null : failureFor("watching"))
        protectFailure = exposed(states.protect === "hidden" ? null : failureFor("protect"))
        addressesFailure = exposed(states.addresses === "hidden" || states.addresses === "folded" ? null : failureFor("addresses"))
        keysFailure = exposed(states.keys === "hidden" || states.keys === "folded" ? null : failureFor("keys"))

        var shownSources = drawn(states.sources) ? srcRows : []
        sourceList.setItems(shownSources)
        peopleList.setItems(drawn(states.who) ? personRows(srcRows) : [])
        var watchingShown = drawn(states.watching)
        watchingList.setItems(watchingShown ? underWayRows.map(function(one) { return root.playbackRow(one, false, srcRows) }) : [])
        faultCount = watchingShown ? failedRows.length : 0
        var faultsShown = faultsAll ? failedRows : failedRows.slice(0, 5)
        faultList.setItems(watchingShown ? faultsShown.map(function(one) { return root.playbackRow(one, true, srcRows) }) : [])
        addressList.setItems(drawn(states.addresses) ? ruleList : [])
        keyList.setItems(drawn(states.keys) && !isEmpty(keyNames) ? ["envelope", "token_hash", "audit"].map(keyRow) : [])

        addonChoices = srcRows.map(function(one) { return { value: one.providerId, label: one.title } })
        var chosen = null
        for (var c = 0; c < srcRows.length; ++c) {
            if (srcRows[c].providerId === addressAddon) {
                chosen = srcRows[c]
            }
        }
        // The sheet names the add-on as the choice does: "Add-on 1" among add-ons with no name; one
        // alone with no name is "this add-on".
        addressAddonName = chosen === null ? "" : chosen.name !== "" ? chosen.name : nameless > 1 ? chosen.title : ""
        addressesNoAddon = states.addresses === "empty" && adminRows.length === 0
        addressesEmptyWords = addressesNoAddon ? words.sourcesEmpty : words.addressesEmpty

        var fold = []
        for (var f = 0; f < shownSources.length; ++f) {
            var s = shownSources[f]
            fold.push({ label: words.foldAddonId(s.title), value: s.providerId })
            fold.push({ label: words.foldAddonChange(s.title), value: String(s.providerRevision) })
            fold.push({ label: words.foldSharingChange(s.title), value: String(s.grantRevision) })
            if (s.disabledReason !== "") {
                fold.push({ label: words.foldReason(s.title), value: s.disabledReason })
            }
        }
        sourcesFold = fold
        var addressFold = []
        if (drawn(states.addresses)) {
            for (var a = 0; a < ruleList.length; ++a) {
                addressFold.push({ label: words.foldAddressId(ruleList[a].title), value: ruleList[a].ruleId })
                addressFold.push({ label: words.foldAddressChange(ruleList[a].title), value: String(ruleList[a].revision) })
            }
        }
        addressesFold = addressFold
        keysFold = drawn(states.keys) && keysRevision > 0 ? [{ label: words.keyFoldChange, value: String(keysRevision) }] : []

        presentProtect(live)

        // Every group not hidden was refused (a folded group never read was not): the calm
        // panel.
        if (state === "shown") {
            var shownAny = false, allRefused = true
            for (var k = 0; k < groupKeys.length; ++k) {
                var st = states[groupKeys[k]]
                if (st !== "hidden") {
                    shownAny = true
                    if (st !== "notAllowed") {
                        allRefused = false
                    }
                }
            }
            if (shownAny && allRefused) {
                state = "none"
            }
        }
        footLines = state === "loading" || state === "shown"
            ? words.footLines({ isOwner: isOwner, mayList: mayList, mayChangeWho: mayChangeWho, mayTurnOff: mayTurnOff,
                                mayProtect: mayProtect, mayKeys: mayKeys })
            : []
        if (!isEmpty(draft)) {
            draftWorked()
        }
    }

    // ---- the VPN rule's group, worked out from the copy ----

    function strength(mode) {
        return mode === "require_protected" ? 2 : mode === "prefer_protected" ? 1 : 0
    }
    function savedRow(scopeType, scopeKey) {
        var list = egress.assignments || []
        for (var i = 0; i < list.length; ++i) {
            if (list[i].scopeType === scopeType && (scopeType === "server_default" || list[i].scopeKey === scopeKey)) {
                return list[i]
            }
        }
        return null
    }
    // The rule shown for `value`: for everyone ("") the rule in force, as the server chooses it
    // (the stronger of its own default and the saved row, equally strong the saved row), with the
    // saved row's number; for a person, the person's own row as saved.
    function ruleFor(value) {
        if (value === "") {
            var e = words.everyoneRuleOf(egress)
            return { mode: e.mode, policyId: str(e.policyId), allowFallback: e.allowFallback === true,
                     revision: num(e.revision), saved: e.saved === true }
        }
        var row = savedRow("profile", value)
        if (row !== null) {
            return { mode: str(row.mode), policyId: str(row.policyId), allowFallback: row.allowFallback === true,
                     revision: num(row.revision), saved: true }
        }
        return { mode: "off", policyId: "", allowFallback: false, revision: 0, saved: false }
    }
    function presentProtect(live) {
        var known = live && !isEmpty(egress)
        var options = [{ value: "", label: words.everyone }]
        var listed = profilesRead ? orderedProfiles() : []
        if (listed.length === 0 && activeProfile() !== "") {
            listed = [{ id: activeProfile(), name: str(apiClient.activeProfileName) }]
        }
        for (var i = 0; i < listed.length; ++i) {
            options.push({ value: listed[i].id, label: listed[i].name })
        }
        whomOptions = options
        var at = 0
        for (var w = 0; w < options.length; ++w) {
            if (options[w].value === whom) {
                at = w
            }
        }
        if (at === 0 && whom !== "") {
            whom = ""
        }
        whomIndex = at
        rule = known ? ruleFor(whom) : { mode: "off", policyId: "", allowFallback: false, revision: 0, saved: false }
        modeTitle = whom === "" ? words.modeHeading : words.modeHeadingFor(options[at].label)
        vpns = known ? listOf(egress.profiles).map(function(one) { return { value: root.str(one.id), label: root.str(one.name) } }) : []
        noVpn = known && vpns.length === 0
        ruleDrawn = known && (protectState === "shown" || protectState === "failed")
        vpnChoosable = ruleDrawn && rule.mode !== "off" && vpns.length > 0
        fallbackChoosable = ruleDrawn && rule.mode === "prefer_protected" && listsVpn(str(rule.policyId))
        var everyone = known ? ruleFor("").mode : ""
        everyoneFromServer = known && words.everyoneRuleOf(egress).fromServer === true
        var weaker = known && whom === "" ? ["off", "prefer_protected"].filter(function(m) { return root.weakerThanServer(m) }) : []
        if (weaker.join(",") !== weakerModes.join(",")) {
            weakerModes = weaker
        }
        serverAsksLine = weaker.length > 0 ? words.serverAsksLineFor(egress.defaultPolicy ? str(egress.defaultPolicy.mode) : "") : ""
        showProtectNote()
        var look = known ? words.rowWord("protect", everyone) : { word: "", tone: "" }
        protectWord = look.word
        protectTone = look.tone
        if (!known) {
            protectLine = ""
        } else if (whom === "") {
            var own = []
            for (var p = 1; p < options.length; ++p) {
                var mine = savedRow("profile", options[p].value)
                if (mine !== null && str(mine.mode) !== everyone) {
                    own.push({ name: options[p].label, mode: str(mine.mode) })
                }
            }
            protectLine = words.ownRulesLine(own)
        } else {
            protectLine = words.forEveryone(everyone)
        }
        var addonRows = listOf(egress.assignments).filter(function(one) { return one.scopeType === "provider" })
        addonRuleLine = !known || addonRows.length === 0 ? "" : addonRows.length === 1 ? words.addonRule : words.addonRules
        if (!known) {
            vpnLine = ""
            vpnLineTone = ""
        } else if (egress.ready === true) {
            vpnLine = words.vpnReady(num(egress.activeBindings), num(egress.availableCapacity))
            vpnLineTone = "quiet"
        } else {
            vpnLine = words.vpnNotReady
            vpnLineTone = "attention"
        }
        // The server refuses a programme from the internet under every rule but "Off" while it
        // says its VPN is not ready, whatever "play without it" says: the rule in force is the
        // strictest of the server's default, the saved rule for everyone and a profile's own.
        orangeLine = ""
        if (known && egress.ready === false) {
            var base = words.modeStrength(words.everyoneRuleOf(egress).mode)
            if (base > 0) {
                orangeLine = text.vpnWords
            } else {
                var names = []
                for (var n = 1; n < options.length; ++n) {
                    if (words.modeStrength(words.ruleInForceOf(egress, "", options[n].value).mode) > 0) {
                        names.push(options[n].label)
                    }
                }
                orangeLine = words.vpnLineFor(names)
            }
        }
        // While the orange line shows, the status word takes the "needs you" tone.
        if (orangeLine !== "" && protectWord !== "") {
            protectTone = "attention"
        }
    }

    // ---- what the clients say ----

    Connections {
        target: liveApiClient
        ignoreUnknownSignals: true
        function onAdminResponseReceived(requestId, answerGeneration, operation, data) {
            root.liveAnswered(Number(requestId), Number(answerGeneration), data)
        }
        function onBrowseAnswered(requestId, answerGeneration, kind, data) {
            root.liveAnswered(Number(requestId), Number(answerGeneration), data)
        }
        function onRequestFailed(requestId, answerGeneration, endpoint, error) {
            root.liveFailed(Number(requestId), Number(answerGeneration), error)
        }
        function onRequestCancelled(requestId, answerGeneration) {
            root.liveCancelled(Number(requestId), Number(answerGeneration))
        }
        function onAuthContextInvalidated() {
            if (!root.started || (root.state === "signedOut" && !root.signedIn())) {
                return
            }
            root.startAnew()
        }
    }
    function held(requestId, answerGeneration) {
        var entry = out[String(requestId)]
        if (entry === undefined || answerGeneration !== generation) {
            return null
        }
        delete out[String(requestId)]
        return entry
    }
    // Told for a number not held while a call of the store runs: the call's own request, told
    // before the call returned its number. Kept as a plain copy until the call returns.
    function keepToldInCall(requestId, answerGeneration, told) {
        if (calling > 0 && answerGeneration === generation && requestId > 0) {
            if (told.error !== undefined) {
                told.error = deep(told.error)
            }
            toldInCall[String(requestId)] = told
        }
    }
    function liveAnswered(requestId, answerGeneration, data) {
        var entry = held(requestId, answerGeneration)
        if (entry === null) {
            return
        }
        if (entry.role === "probe") {
            probeEnded(entry, true, null)
        } else if (entry.role === "read") {
            readAnswered(entry, data)
        } else {
            changeAnswered(entry, data)
        }
    }
    function liveFailed(requestId, answerGeneration, error) {
        var entry = held(requestId, answerGeneration)
        if (entry === null) {
            keepToldInCall(requestId, answerGeneration, { generation: answerGeneration, error: error })
            return
        }
        if (entry.role === "probe") {
            probeEnded(entry, false, null)
        } else if (entry.role === "read") {
            readFailed(entry, error)
        } else {
            changeFailed(entry, error)
        }
    }
    // A cancellation the store did not ask for comes only with a change of sign-in, server,
    // profile or rights, which starts the page anew: nothing is said.
    function liveCancelled(requestId, answerGeneration) {
        var entry = held(requestId, answerGeneration)
        if (entry === null) {
            keepToldInCall(requestId, answerGeneration, { generation: answerGeneration, cancelled: true })
            return
        }
        if (entry.role === "probe") {
            probe = null
            updateBusy()
        } else if (entry.role === "read") {
            if (reading[entry.kind] === entry.id) {
                reading = keyed(reading, entry.kind, undefined)
                delete busyKinds[entry.kind]
                updateBusy()
                changeReadsEnded()
            }
        } else {
            stopChain = null
            endChange()
            present()
        }
    }

    Connections {
        target: apiClient
        ignoreUnknownSignals: true
        function onRequestFinished(ticket, ok, result) {
            var key = String(ticket)
            var entry = root.tickets[key]
            if (entry === undefined) {
                return
            }
            delete root.tickets[key]
            if (entry.role === "read" || entry.role === "probe") {
                root.apiReadEnded(entry, ok === true, result)
            } else if (entry.role === "turnOn") {
                root.turnOnEnded(entry, ok === true, result)
            } else if (entry.role === "protect") {
                root.protectEnded(ok === true, result, entry)
            }
        }
        // The only place a code of apiClient's roads comes: kept until its ticket ends.
        function onRequestFailedDetailed(endpoint, error) {
            var path = root.str(endpoint)
            if (path !== root.egressPath && path !== "/api/v1/profiles" && path.indexOf("/api/v1/extensions/instances/") !== 0) {
                return
            }
            var given = error || {}
            var kept = root.codes.concat([{ endpoint: path, message: root.str(given.message), code: root.str(given.code),
                                            retryable: given.retryable === true }])
            root.codes = kept.slice(Math.max(0, kept.length - 20))
        }
        function onAuthTokenChanged() {
            if (root.started && !root.signedIn() && root.state !== "signedOut") {
                root.forget()
            }
        }
        function onSessionStateChanged() {
            if (root.started && root.state !== "signedOut") {
                root.readRights()
                root.present()
            }
        }
        function onLiveEgressChanged() {
            if (root.egressRead) {
                root.egress = root.deep(apiClient.liveEgressStatus) || {}
                root.present()
            }
        }
    }
    Connections {
        target: root.keeper
        ignoreUnknownSignals: true
        function onNotesChanged() { root.present() }
    }
}
