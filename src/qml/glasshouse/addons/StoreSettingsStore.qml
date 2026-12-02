import QtQuick
import "../settings" as Settings
import "../Plain.js" as Plain

// The add-on store's settings, for Settings and for the first start. It reads the server's answer
// by a light read that never empties what other screens show, keeps its own copy of what it last
// knew (the client drops the running state half a minute after a good answer), and sends one change
// at a time, each under the ticket of the control that was pressed.
//
// What it asks the server, and when:
//   - the settings, by the light read, when `active` turns true; then, when `repeats` is true, again
//     10 seconds after the last read ended, while in sight and shown. One read at a time. A read the
//     client did not send because another screen's read or save of the store was out waits for
//     that one to end (at most as long as a read is waited for) and is then sent; it is not a
//     failure. A read the client did not send for another reason is tried once more a second
//     later; a second time it counts as a failure. A refusal stops the reading: a server that cannot
//     tell yet who runs it is asked again only by checkAgain(), a person who is not the one who runs
//     it never. After a failed first read only checkAgain() reads. Rights that arrive later for
//     the same person read again.
//   - after a failed save that was not a refusal, one read at once: the client empties its answer
//     for every screen when a save fails, and this puts it back. A refused save asks nothing more:
//     the refusal is said once.
//
// Helping others run the store is never saved as Automatic without the server's agreement: the
// server would take it, and then turn away the owner's own store work. Until the agreement is
// recorded the help row shows Off (`helpIndex` 0), and every save that is not the help row's own
// choice of Automatic sends helping off: a change of the data limit or of paid support, and the
// save made before the safe connection on a server where the choices were never saved.
// It never reads the server's list of protection profiles: that list leaves the store's own VPN
// file out, so whether a file is saved is known only from a save of this visit (`fileSaved`).
// Nothing is asked from inside a change signal of the client: a sign-out, whose emptying sends
// those signals, can never make this store ask for anything.
//
// What the client holds before this visit's own first answer is not shown: it may be another
// person's. An answer the client emptied is never taken; the copy stays.
//
// A person's change goes through the Ask of the control that was pressed:
//     store.change(ask, "help" | "limit" | "paid", value)
//     store.turnVpnOn(ask)       after the person agreed to Cloudflare's terms
//     store.turnVpnOff(ask)      after the question
//     store.retry(ask)           "Try connecting again"
//     store.saveFile(ask, field) the VPN file sheet's Save; the field is emptied at once
// Each sets the Ask's words for how it went, and returns whether it started. A change's and the
// safe connection's "Try again" goes through the same function again, from the copy as it is then.
// While one is out no
// other may start: the client keeps only the newest save's answer, and refuses the safe
// connection's press while a save is out.
Item {
    id: root
    visible: false

    // The words.
    readonly property alias text: words
    StoreText { id: words }

    // ---- handed in ----

    // Settings: the group is open and in sight. The first start: the page is in sight.
    property bool active: false
    // Settings reads again every 10 seconds; the first start reads once.
    property bool repeats: false
    // How long a read and a change are waited for (milliseconds). Tests shorten them.
    property int readLimit: 20000
    property int writeLimit: 30000

    // ---- what it knows; plain copies, never a window onto the client ----

    // "" before start(); then
    //   loading            no answer of this visit yet
    //   shown              the last read worked
    //   stale              shown; the last read did not work, or the answer is no longer fresh
    //   failed             the first read of this visit failed, and it was no refusal
    //   notOwner           the server refused: only the person who runs it
    //   ownerNotTold       the server refused: it cannot tell yet who runs it
    //   notForThisAccount  the client's own check says this person cannot be asked for
    //   signedOut
    property string phase: ""
    property string failure: ""            // the reason, in plain words, for "failed"
    property var settings: null            // { revision, preferences }
    property var agreement: null           // { version, text }: the server's sharing agreement
    property var issuer: null              // { version, text }: the server's words on paid support
    property string running: ""            // the running state from the last fresh answer
    property var runtime: null             // the running detail from the last fresh answer
    property bool applied: false           // the choices are in use, from the last fresh answer
    property var startup: null             // { configured, retry_owner_present, retry_after_seconds }
    property var vpn: null                 // the safe connection's set-up, from the last fresh answer
    property bool fresh: false             // the last answer taken was fresh
    property double readTicket: 0          // the store's read that is out
    property double writeTicket: 0         // the change, press, retry or file save that is out
    readonly property bool writing: writeTicket !== 0 || preparing
    property bool preparing: false         // the step of its own before the safe connection's press
    property bool refilling: false         // the read after a failed save is out
    // A VPN file was saved by a press of this visit that worked. It turns false when the rows
    // leave sight (`active` turns false), at a sign-out, when the store starts anew after one, and
    // for another person. Nothing else says it: the server's list of protection profiles leaves
    // the store's own file out, so a later visit cannot know that one is saved.
    property bool fileSaved: false

    // ---- worked out ----

    readonly property bool canAsk: signedInNow && personRole === "owner" && personType === "account"
                                   && hasRight(rights, "settings_manage") && hasRight(rights, "extensions_manage")
                                   && hasRight(rights, "server_admin")
    readonly property bool mayConnect: canAsk && hasRight(rights, "secrets_manage")
    readonly property bool showsChoices: phase === "shown" || phase === "stale"
    readonly property bool configured: startup === null || startup.configured === true
    readonly property bool offersFreeVpn: mayConnect && vpn !== null
    readonly property bool vpnOn: vpn !== null && vpn.enabled === true
    readonly property bool vpnAgreed: vpnOn && vpn.consent_current === true
    readonly property string contribution: settings !== null ? words.addons.words(preferences().contribution) : ""
    // The server's agreement for helping others is recorded in the saved choices.
    readonly property bool helpAgreed: settings !== null && agreement !== null
                                       && agreement.version !== undefined && agreement.version !== null
                                       && preferences().contribution_disclosure_version === agreement.version
    // Off until agreed: Automatic is shown only when it was agreed to.
    readonly property int helpIndex: contribution === "off" ? 0
                                     : contribution === "auto" || contribution === "on" ? (helpAgreed ? 1 : 0)
                                     : -1
    readonly property int limitIndex: settings === null ? -1 : meterings.indexOf(words.addons.words(preferences().metering))
    readonly property bool paidOn: settings !== null && preferences().paid_support_consent === true
    readonly property bool decisionSaved: settings !== null && agreement !== null
                                          && (contribution === "off"
                                              || preferences().contribution_disclosure_version === agreement.version)
    readonly property bool retryOffered: mayConnect && startup !== null && startup.retry_owner_present === true
                                         && running !== "running"
    readonly property bool canRetry: retryOffered && !writing && !refilling && !connectionBusy
    readonly property bool canWrite: showsChoices && canAsk && !writing && !refilling && sharedRevision() !== null

    // The client's values these read, so that the bindings follow them.
    // (A test may take its stand-in client away before this store; nothing is read then.)
    readonly property bool signedInNow: apiClient ? String(apiClient.authToken || "") !== "" : false
    readonly property string personRole: apiClient ? String(apiClient.homeRole || "") : ""
    readonly property string personType: apiClient ? String(apiClient.activeProfileType || "") : ""
    readonly property var rights: apiClient ? apiClient.capabilities : []
    // Another screen's connection press is out: the client refuses one more meanwhile.
    readonly property bool connectionBusy: apiClient ? apiClient.marketplaceConnectionSaving === true : false

    readonly property var meterings: ["unknown", "unmetered", "metered"]

    signal forgetTyped()                   // sheets close and a typed VPN file is emptied
    signal taken()                         // a copy was taken

    // ---- the store's own bookkeeping ----
    property bool started: false
    property string who: ""                // the profile and role it started for
    property bool kickPending: false
    property int notSentInARow: 0
    property bool refillAfter: false       // a refill waits for the read that is out
    property bool waitClient: false        // a read waits for another screen's read or save to end
    property string writeKind: ""          // save | vpn | retry | file; before: the last person's
    property double prepTicket: 0
    property var prepAsk: null
    property bool prepOn: false
    property string prepKind: ""           // save | read
    property var lostReads: []             // reads given up on, whose late end may still come
    property var lostWrites: []            // the same for changes

    // ---- small helpers ----

    function signedIn() {
        return String(apiClient.authToken || "") !== ""
    }
    function personNow() {
        return String(apiClient.activeProfileId || "") + "|" + String(apiClient.homeRole || "")
    }
    // A list from the client is read by its length and index.
    function hasRight(list, name) {
        if (list === undefined || list === null || typeof list.length !== "number") {
            return false
        }
        for (var i = 0; i < list.length; ++i) {
            if (String(list[i]) === name) {
                return true
            }
        }
        return false
    }
    function isObject(value) {
        return value !== null && value !== undefined && typeof value === "object"
    }
    function copied(value) {
        return value === undefined || value === null ? null : JSON.parse(JSON.stringify(value))
    }
    function preferences() {
        return settings !== null && isObject(settings.preferences) ? settings.preferences : ({})
    }
    // The revision the client will send a save against, read at once; null when it holds none.
    function sharedRevision() {
        var said = apiClient ? apiClient.marketplaceSettings : null
        var inner = isObject(said) ? said.settings : null
        return isObject(inner) && typeof inner.revision === "number" ? inner.revision : null
    }
    function refused() {
        return phase === "notOwner" || phase === "ownerNotTold"
    }
    function messageOf(result) {
        return Plain.firstMessage(result)
    }

    // ---- starting and reading ----

    function start() {
        if (started) {
            return
        }
        started = true
        who = personNow()
        if (!signedIn()) {
            phase = "signedOut"
            return
        }
        phase = "loading"
        if (active) {
            kick()
        }
    }
    // A read, a turn later, checked at its own moment.
    function kick() {
        if (kickPending) {
            return
        }
        kickPending = true
        Qt.callLater(root.kickNow)
    }
    function kickNow() {
        kickPending = false
        if (!active || !started || !signedIn()) {
            return
        }
        if (!canAsk) {
            settingsClock.stop()
            phase = "notForThisAccount"
            return
        }
        if (refused() || phase === "signedOut" || readTicket !== 0 || writing || waitClient) {
            return
        }
        if (phase === "notForThisAccount") {
            // The rights arrived for the same person: the next read decides.
            phase = settings !== null ? "stale" : "loading"
        }
        sendRead()
    }
    function sendRead() {
        settingsClock.stop()
        againTimer.stop()
        waitClient = false
        clientWait.stop()
        var opened = apiClient.beginRequestTicket()
        readTicket = opened
        apiClient.pollMarketplaceSettings()
        apiClient.endRequestTicket(opened)
    }
    // "Check again" and "Try again", and "Look again" on the first start: one read. Not for a
    // person the server refused as not the one who runs it.
    function checkAgain() {
        if (!started || phase === "notOwner" || phase === "signedOut" || !signedIn()) {
            return false
        }
        if (!canAsk) {
            phase = "notForThisAccount"
            return false
        }
        if (readTicket !== 0 || writing) {
            return false
        }
        if (phase === "notForThisAccount") {
            phase = settings !== null ? "stale" : "loading"
        }
        notSentInARow = 0
        sendRead()
        return true
    }

    // How the store's read ended.
    function readEnded(ticket, ok, result) {
        if (ticket !== readTicket) {
            return
        }
        readTicket = 0
        var wasRefilling = refilling
        refilling = false
        if (result && result.cancelled === true) {
            refillAfter = false
            return
        }
        if (result && result.notSent === true && apiClient.marketplaceSettingsLoading === true) {
            // Another screen's read or save was out: wait for its end, then read. Not a failure.
            refilling = wasRefilling
            waitClient = true
            clientWait.restart()
            return
        }
        if (result && result.notSent === true) {
            notSentInARow += 1
            if (notSentInARow < 2) {
                refilling = wasRefilling
                againTimer.restart()
                return
            }
            notSentInARow = 0
            readFailed("")
        } else {
            notSentInARow = 0
            if (ok) {
                take(true)
                if (settings === null) {
                    // The answer was an older one the client threw away: nothing to show yet.
                    readFailed("")
                } else {
                    phase = fresh ? "shown" : "stale"
                }
            } else {
                var kind = Plain.storeRefusal(messageOf(result))
                if (kind === "owner") {
                    phase = "notOwner"
                } else if (kind === "set-up") {
                    phase = "ownerNotTold"
                } else {
                    readFailed(messageOf(result))
                }
            }
        }
        afterRead()
    }
    // The read again, after the client turned one away: only while it is still wanted.
    function readAgainNow() {
        if (!started || readTicket !== 0 || writing || !signedIn() || !canAsk || refused()) {
            return
        }
        if (!active && !refilling) {
            return
        }
        sendRead()
    }
    function readFailed(message) {
        if (settings === null) {
            phase = "failed"
            failure = message === "" ? "" : words.storeFailure(message)
        } else {
            phase = "stale"
        }
    }
    // After any end of a read: a refill that waited, the clock.
    function afterRead() {
        if (refillAfter && signedIn() && canAsk && !refused()) {
            refillAfter = false
            refilling = true
            sendRead()
            return
        }
        refillAfter = false
        restartClock()
    }
    function restartClock() {
        if (active && repeats && showsChoices) {
            settingsClock.restart()
        } else {
            settingsClock.stop()
        }
    }
    // A read the client cut or a late answer of a read given up on: taken as news if it worked.
    function lateRead(ok, result) {
        if (!ok || (result && result.cancelled === true) || !started || phase === "signedOut") {
            return
        }
        take(true)
        if (settings !== null && !refused()) {
            phase = fresh ? "shown" : "stale"
            restartClock()
        }
    }

    // Copies what the client holds now. An answer without a revision is one the client emptied,
    // and is never taken.
    function take(own) {
        var said = copied(apiClient.marketplaceSettings)
        if (!isObject(said) || !isObject(said.settings) || typeof said.settings.revision !== "number") {
            return false
        }
        settings = { revision: said.settings.revision,
                     preferences: isObject(said.settings.preferences) ? said.settings.preferences : ({}) }
        agreement = said.contribution_disclosure_version === undefined && said.contribution_disclosure === undefined
                    ? null : { version: said.contribution_disclosure_version, text: words.addons.words(said.contribution_disclosure) }
        issuer = said.issuer_disclosure_version === undefined && said.issuer_disclosure === undefined
                 ? null : { version: said.issuer_disclosure_version, text: words.addons.words(said.issuer_disclosure) }
        if (said.runtime_fresh === true) {
            fresh = true
            running = words.addons.words(said.runtime_status)
            runtime = isObject(said.runtime) ? said.runtime : null
            applied = said.participation_applied === true
            if (isObject(said.startup)) {
                startup = said.startup
            }
            // A fresh answer without the safe connection's part says the server does not offer
            // it to this person; a stale one only lacks it because the client dropped it.
            vpn = isObject(said.provider_setup) && said.provider_setup.schema_version === 1 ? said.provider_setup : null
        } else {
            fresh = false
            if (phase === "shown") {
                phase = "stale"
            }
        }
        taken()
        return true
    }

    // ---- one change, one request ----

    // The plain words of a failed press, for its own row.
    function refusalWords(message) {
        var kind = Plain.storeRefusal(message)
        if (kind === "owner") {
            return words.addons.panel("notOwner").text
        }
        if (kind === "set-up") {
            return words.addons.panel("ownerNotTold").text
        }
        return ""
    }
    function withReason(lead, message) {
        var why = words.storeFailure(message)
        return why === "" ? lead : lead + " " + why
    }
    function saveWords(result) {
        if (result && result.notSent === true) {
            return words.couldNotSave + " " + words.tryInAMoment
        }
        var message = messageOf(result)
        var refusal = refusalWords(message)
        if (refusal !== "") {
            return refusal
        }
        if (words.storeFailure(message) === words.changedElsewhere) {
            return words.changedElsewhere
        }
        return withReason(words.couldNotSave, message)
    }
    function vpnWords(result) {
        if (result && result.notSent === true) {
            return words.vpnCouldNot + " " + words.tryInAMoment
        }
        var message = messageOf(result)
        var refusal = refusalWords(message)
        return refusal !== "" ? refusal : withReason(words.vpnCouldNot, message)
    }
    function retryWords(result) {
        if (result && result.notSent === true) {
            return words.retryCouldNot + " " + words.tryInAMoment
        }
        var message = messageOf(result)
        var refusal = refusalWords(message)
        return refusal !== "" ? refusal : withReason(words.retryCouldNot, message)
    }
    function fileWords(result) {
        if (result && result.notSent === true) {
            return words.fileCouldNot + " " + words.tryInAMoment
        }
        var message = messageOf(result)
        var refusal = refusalWords(message)
        return refusal !== "" ? refusal : withReason(words.fileCouldNot, message)
    }

    // The preferences as the copy holds them, with ONE change; null for a change it does not know.
    // Any change but the help row's own sends helping off while the agreement is not recorded.
    function changed(what, value) {
        var prefs = unagreedOff(copied(preferences()))
        if (what === "help") {
            if (value === "off") {
                prefs.contribution = "off"
            } else if (value === "auto") {
                if (agreement === null) {
                    return null
                }
                prefs.contribution = "auto"
                prefs.contribution_disclosure_version = agreement.version
            } else {
                return null
            }
        } else if (what === "limit") {
            var at = Number(value)
            if (!(at >= 0 && at < meterings.length) || Math.floor(at) !== at) {
                return null
            }
            prefs.metering = meterings[at]
        } else if (what === "paid") {
            if (value === true) {
                if (issuer === null) {
                    return null
                }
                prefs.paid_support_consent = true
                prefs.issuer_disclosure_version = issuer.version
            } else {
                prefs.paid_support_consent = false
            }
        } else {
            return null
        }
        return prefs
    }
    function unagreedOff(prefs) {
        if (prefs.contribution !== "off" && !helpAgreed) {
            prefs.contribution = "off"
        }
        return prefs
    }
    // One change: "help" ("off" | "auto"), "limit" (0, 1, 2) or "paid" (true | false). Returns
    // whether it was sent.
    function change(ask, what, value) {
        if (!ask || !canWrite) {
            return false
        }
        var prefs = changed(what, value)
        if (prefs === null) {
            return false
        }
        // "Try again" builds the save anew from the copy as it is then, so that a change made
        // elsewhere meanwhile is kept; a press that cannot go yet says so on its row.
        return sendSave(ask, prefs, function() {
            if (root.change(ask, what, value)) {
                return true
            }
            ask.fail(words.couldNotSave + " " + words.tryInAMoment)
            return false
        })
    }
    // The first start's Continue: its choices in one request. `choice` is { help: 0 (off) or 1
    // (automatic), limit: 0, 1 or 2 }. Automatic keeps the server's "always on" when that is what
    // it holds, and carries the agreement's version; paid support stays as it is. Returns whether
    // it was sent.
    function saveFirst(ask, choice) {
        if (!ask || !canWrite || !isObject(choice)) {
            return false
        }
        var prefs = copied(preferences())
        var help = Number(choice.help), limit = Number(choice.limit)
        if (help === 0) {
            prefs.contribution = "off"
        } else if (help === 1 && agreement !== null) {
            prefs.contribution = prefs.contribution === "on" ? "on" : "auto"
            prefs.contribution_disclosure_version = agreement.version
        } else {
            return false
        }
        if (!(limit >= 0 && limit < meterings.length) || Math.floor(limit) !== limit) {
            return false
        }
        prefs.metering = meterings[limit]
        return sendSave(ask, prefs, null)
    }
    // `again` is what "Try again" calls; null sends the same again.
    function sendSave(ask, prefs, again) {
        ask.judge = null
        ask.explain = root.saveWords
        ask.retryVia = typeof again === "function" ? again : null
        return ask.run(function() {
            if (root.writing) {
                return
            }
            root.writeKind = "save"
            root.writeTicket = ask.ticket
            apiClient.saveMarketplaceSettings(prefs)
        })
    }
    // How a change, press, retry or file save ended, by its ticket, a turn after its answer.
    function writeEnded(ticket, ok, result) {
        if (ticket !== writeTicket) {
            return
        }
        var kind = writeKind
        writeTicket = 0
        writeKind = ""
        finishWrite(kind, ok, result)
    }
    function finishWrite(kind, ok, result) {
        if (kind === "before" || (result && result.cancelled === true)) {
            // The last person's change: nothing of its answer is taken.
            return
        }
        var worked = ok || Plain.onlyFollowUps(result)
        if (worked) {
            take(true)
            if (settings !== null && showsChoices) {
                phase = fresh ? "shown" : "stale"
            }
            // Said only while the rows are in sight: a save that ends after they left is not
            // said on the next visit.
            if (kind === "file" && active && outcomeOf(apiClient.marketplaceConnectionNotice) === "fileSaved") {
                fileSaved = true
            }
        } else if (!(result && result.notSent === true) && !refusedBy(result) && kind === "save") {
            refill()
        }
        restartClock()
    }
    // A failed request the server refused: the phase says it, and nothing more is asked.
    // Returns whether it was a refusal.
    function refusedBy(result) {
        var kind = Plain.storeRefusal(messageOf(result))
        if (kind === "owner") {
            phase = "notOwner"
        } else if (kind === "set-up") {
            phase = "ownerNotTold"
        } else {
            return false
        }
        refillAfter = false
        return true
    }
    // The client emptied its answer for every screen when the save failed: one read puts it back.
    function refill() {
        if (!signedIn() || !canAsk || refused()) {
            return
        }
        if (readTicket !== 0) {
            refillAfter = true
            return
        }
        refilling = true
        sendRead()
    }

    // ---- the safe connection ----

    function sendVpn(ask, on) {
        ask.judge = function(result) {
            var outcome = root.outcomeOf(apiClient.marketplaceConnectionNotice)
            return outcome === (on ? "on" : "off") ? "" : words.vpnNotConfirmed
        }
        offerVpnAgain(ask, on)
        return ask.run(function() {
            if (root.writeTicket !== 0) {
                return
            }
            root.writeKind = "vpn"
            root.writeTicket = ask.ticket
            apiClient.saveMarketplaceProviderSetup(on, on && root.vpn !== null ? String(root.vpn.consent_version) : "")
        })
    }
    // A step of the store's own before the press: the choices saved once on a server where they
    // never were (the client refuses the press before a first save), or one read when what is
    // known is not fresh (the client refuses it then too). The press follows when it worked.
    function prepare(ask, on) {
        var kind = settings !== null && settings.revision === 0 ? "save" : "read"
        ask.clear()
        preparing = true
        prepAsk = ask
        prepOn = on
        prepKind = kind
        var opened = apiClient.beginRequestTicket()
        prepTicket = opened
        if (kind === "save") {
            apiClient.saveMarketplaceSettings(unagreedOff(copied(preferences())))
        } else {
            apiClient.pollMarketplaceSettings()
        }
        apiClient.endRequestTicket(opened)
        return true
    }
    function prepEnded(ticket, ok, result) {
        if (ticket !== prepTicket) {
            return
        }
        var ask = prepAsk, on = prepOn, kind = prepKind
        prepTicket = 0
        prepAsk = null
        preparing = false
        if (result && result.cancelled === true) {
            return
        }
        if (ok) {
            take(true)
            if (settings !== null && showsChoices) {
                phase = fresh ? "shown" : "stale"
            }
            if (ask && settings !== null && settings.revision >= 1 && fresh && (on ? offersFreeVpn : vpnOn)) {
                sendVpn(ask, on)
            } else if (ask) {
                ask.fail(words.vpnCouldNot + " " + words.tryInAMoment)
            }
        } else {
            if (ask) {
                ask.fail(vpnWords(result))
            }
            if (!(result && result.notSent === true) && !refusedBy(result) && kind === "save") {
                refill()
            }
        }
        restartClock()
    }
    function vpnFree() {
        return !writing && !refilling && !connectionBusy
    }
    // "Try again" for the safe connection: the same function again, through the same checks; a
    // press that cannot go yet says so on its row. Set before anything else, so that a step of
    // the store's own that fails, and a press turned away at once, offer it too.
    function offerVpnAgain(ask, on) {
        ask.explain = root.vpnWords
        ask.retryVia = function() {
            if (on ? root.turnVpnOn(ask) : root.turnVpnOff(ask)) {
                return true
            }
            ask.fail(words.vpnCouldNot + " " + words.tryInAMoment)
            return false
        }
    }
    // Turns the safe connection on, after the person agreed. Returns whether it started.
    function turnVpnOn(ask) {
        if (!ask) {
            return false
        }
        offerVpnAgain(ask, true)
        if (!mayConnect || !offersFreeVpn || !vpnFree() || settings === null) {
            return false
        }
        if (settings.revision >= 1 && fresh) {
            return sendVpn(ask, true)
        }
        return prepare(ask, true)
    }
    // Turns it off, after the question.
    function turnVpnOff(ask) {
        if (!ask) {
            return false
        }
        offerVpnAgain(ask, false)
        if (!mayConnect || !vpnOn || !vpnFree() || settings === null) {
            return false
        }
        if (fresh) {
            return sendVpn(ask, false)
        }
        return prepare(ask, false)
    }

    // ---- trying the connection again ----

    function retry(ask) {
        if (!ask || !canRetry || refilling) {
            return false
        }
        ask.judge = function(result) {
            var outcome = root.outcomeOf(apiClient.marketplaceConnectionNotice)
            return outcome === "retried" ? "" : outcome === "nothingToRetry" ? words.nothingToRetry : words.retryNotConfirmed
        }
        ask.explain = root.retryWords
        ask.retryVia = null
        return ask.run(function() {
            if (root.writeTicket !== 0) {
                return
            }
            root.writeKind = "retry"
            root.writeTicket = ask.ticket
            apiClient.retryMarketplaceConnection()
        })
    }

    // ---- the VPN file ----

    // UTF-8 bytes of the words; -1 when they cannot be encoded.
    function byteCount(said) {
        try {
            return unescape(encodeURIComponent(said)).length
        } catch (e) {
            return -1
        }
    }
    // Sends the sheet's VPN file once. The field is emptied at once; nothing here keeps the text.
    // A file the server could not take is not sent: the Ask says why. Returns whether it was sent.
    function saveFile(ask, field) {
        if (!ask || !field || !mayConnect || !vpnFree()) {
            return false
        }
        var said = String(field.text || "")
        field.empty()
        var trimmed = said.trim()
        var size = byteCount(trimmed)
        // The sheet's field holds at most 32767 characters and cuts a longer paste without a
        // word: a text that long may have been cut, and is refused as too large.
        var why = trimmed === "" ? words.fileEmpty
                : size < 0 || trimmed.indexOf("\u0000") >= 0 ? words.fileCannotUse
                : size > 262144 || said.length >= 32767 ? words.fileTooLarge : ""
        if (why !== "") {
            said = ""
            trimmed = ""
            ask.fail(why)
            return false
        }
        trimmed = ""
        ask.judge = function(result) {
            return root.outcomeOf(apiClient.marketplaceConnectionNotice) === "fileSaved" ? "" : words.fileNotConfirmed
        }
        ask.explain = root.fileWords
        ask.retryVia = null
        var sent = ask.run(function() {
            if (root.writeTicket !== 0 || said === "") {
                return
            }
            root.writeKind = "file"
            root.writeTicket = ask.ticket
            apiClient.saveMarketplaceWireguard(said)
        })
        said = ""
        return sent
    }

    // What the client's notice says happened, by its exact sentence: on, off, retried,
    // nothingToRetry, fileSaved, notConfirmed, precheck, or "".
    readonly property var connectionOutcomes: ({
        "VPN consent saved. The server will connect using its retained marketplace identity; wait for protected status.": "on",
        "Disconnect requested. The marketplace identity is retained for reconnecting; stopped is not confirmed yet.": "off",
        "Retry requested. Existing cleanup and protection checks must finish first.": "retried",
        "No configured connection recovery task is running. Check the server's startup configuration.": "nothingToRetry",
        "Configuration saved. Connection readiness is shown above; the server must select this saved marketplace profile. Downloader and extension-HTTP profiles are unchanged.": "fileSaved",
        "VPN choice was not confirmed. Reload status before retrying.": "notConfirmed",
        "Connection retry was not confirmed. Check live status.": "notConfirmed",
        "Connection configuration was not confirmed. Check the server before retrying.": "notConfirmed",
        "Save marketplace choices and review current VPN consent before continuing.": "precheck",
        "Paste a bounded, dedicated WireGuard configuration.": "precheck"
    })
    function outcomeOf(notice) {
        var said = String(notice === undefined || notice === null ? "" : notice)
        return Object.prototype.hasOwnProperty.call(connectionOutcomes, said) ? connectionOutcomes[said] : ""
    }

    // ---- a sign-out, a new sign-in, another person ----

    function forgetCopies() {
        settings = null
        agreement = null
        issuer = null
        running = ""
        runtime = null
        applied = false
        startup = null
        vpn = null
        fresh = false
        failure = ""
        fileSaved = false
    }
    function forget() {
        phase = "signedOut"
        forgetCopies()
        readTicket = 0
        writeTicket = 0
        writeKind = ""
        prepTicket = 0
        prepAsk = null
        preparing = false
        refilling = false
        refillAfter = false
        waitClient = false
        notSentInARow = 0
        lostReads = []
        lostWrites = []
        settingsClock.stop()
        againTimer.stop()
        clientWait.stop()
        forgetTyped()
    }
    function startAnew() {
        if (phase !== "signedOut" || !signedIn()) {
            return
        }
        forgetTyped()
        started = false
        phase = ""
        start()
    }
    function restart() {
        who = personNow()
        if (phase === "signedOut" || !signedIn()) {
            return
        }
        forgetTyped()
        forgetCopies()
        readTicket = 0
        // A change still out is the last person's: its end is waited for (the client turns a
        // read away while it is out) and then the read follows; nothing of its answer is taken.
        if (writeTicket !== 0) {
            writeKind = "before"
        }
        prepTicket = 0
        prepAsk = null
        preparing = false
        refilling = false
        refillAfter = false
        waitClient = false
        notSentInARow = 0
        settingsClock.stop()
        againTimer.stop()
        clientWait.stop()
        phase = "loading"
        kick()
    }

    // A change that ended while nothing was shown yet (another person's): the read follows now.
    onWritingChanged: if (!writing && started && phase === "loading") kick()
    // Rights that arrive for the same person: read again.
    onCanAskChanged: if (canAsk && started && active && phase === "notForThisAccount") kick()

    onActiveChanged: {
        if (!active) {
            // The rows left sight: a file saved in this visit is no longer said.
            fileSaved = false
            settingsClock.stop()
            return
        }
        if (!started) {
            return
        }
        kick()
    }

    // Every handler here only copies, sets state and schedules: no request is sent from a signal.
    Connections {
        target: apiClient
        ignoreUnknownSignals: true
        function onMarketplaceSettingsChanged() {
            if (root.showsChoices) {
                root.take(false)
            }
        }
        // Another screen's read or save ended: a read that waited for it goes now, a turn later.
        function onMarketplaceSettingsLoadingChanged() {
            if (!apiClient.marketplaceSettingsLoading && root.waitClient) {
                root.waitClient = false
                clientWait.stop()
                Qt.callLater(root.readAgainNow)
            }
        }
        function onAuthTokenChanged() {
            if (!root.started) {
                return
            }
            if (String(apiClient.authToken || "") === "") {
                if (root.phase !== "signedOut") {
                    root.forget()
                }
            } else if (root.phase === "signedOut") {
                root.startAnew()
            }
        }
        function onSessionStateChanged() {
            if (root.started && root.personNow() !== root.who && String(apiClient.homeRole || "") !== "") {
                root.restart()
            }
        }
        function onRequestFinished(ticket, ok, result) {
            if (ticket === 0) {
                return
            }
            // A turn later, so that the pressed control's own Ask has run first.
            // (The store may be gone by then: nothing is done.)
            var store = root
            if (ticket === root.readTicket || ticket === root.writeTicket || ticket === root.prepTicket) {
                Qt.callLater(function() { if (store) store.ended(ticket, ok, result) })
            } else if (root.lostReads.indexOf(ticket) >= 0) {
                root.lostReads = root.lostReads.filter(function(one) { return one !== ticket })
                Qt.callLater(function() { if (store) store.lateRead(ok, result) })
            } else if (root.lostWrites.indexOf(ticket) >= 0) {
                root.lostWrites = root.lostWrites.filter(function(one) { return one !== ticket })
                Qt.callLater(function() { if (store) store.finishWrite("lost", ok, result) })
            }
        }
    }
    function ended(ticket, ok, result) {
        if (ticket === readTicket) {
            readEnded(ticket, ok, result)
        } else if (ticket === writeTicket) {
            writeEnded(ticket, ok, result)
        } else if (ticket === prepTicket) {
            prepEnded(ticket, ok, result)
        }
    }

    // ---- clocks and limits ----

    Timer {
        id: settingsClock
        objectName: "storeSettingsTimer"
        interval: 10000
        repeat: false
        onTriggered: if (root.repeats) root.kick()
    }
    // A read the client did not send is tried once more a second later.
    Timer {
        id: againTimer
        objectName: "storeSettingsRetryTimer"
        interval: 1000
        repeat: false
        onTriggered: root.readAgainNow()
    }
    // A read waiting for another screen's read or save gives up at the read's own limit.
    Timer {
        id: clientWait
        objectName: "storeSettingsClientWait"
        interval: Math.max(1, root.readLimit)
        repeat: false
        onTriggered: {
            if (!root.waitClient) {
                return
            }
            root.waitClient = false
            var wasRefilling = root.refilling
            root.refilling = false
            if (root.refused() || root.phase === "signedOut") {
                return
            }
            if (!wasRefilling) {
                root.readFailed("")
            }
            root.afterRead()
        }
    }
    Settings.LoadWatch {
        id: readWatch
        objectName: "storeSettingsReadWatch"
        ticket: root.readTicket
        limit: root.readLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.readTicket) {
                return
            }
            root.lostReads = root.lostReads.concat([ticket])
            root.readEnded(ticket, false, { ticket: ticket, ok: false, cancelled: false, notSent: false,
                                            failures: [{ message: readWatch.said, followUp: false }] })
        }
    }
    Settings.LoadWatch {
        id: writeWatch
        objectName: "storeSettingsWriteWatch"
        ticket: root.writeTicket
        limit: root.writeLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.writeTicket) {
                return
            }
            root.lostWrites = root.lostWrites.concat([ticket])
            root.writeTicket = 0
            root.writeKind = ""
            root.restartClock()
        }
    }
    Settings.LoadWatch {
        id: prepWatch
        objectName: "storeSettingsPrepareWatch"
        ticket: root.prepTicket
        limit: root.writeLimit
        onGaveUp: function(ticket) {
            if (ticket === root.prepTicket) {
                root.prepEnded(ticket, false, { ticket: ticket, ok: false, cancelled: false, notSent: false,
                                                failures: [{ message: prepWatch.said, followUp: false }] })
            }
        }
    }

    Component.onCompleted: start()
}
