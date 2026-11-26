import QtQuick
import ".."

// What the This server group shows and changes, and the two sign-in lines of People.
//
// Almost all of it is kept on this computer, not on the server: the server's address, how to
// reach it, the online account's address and whether this computer is signed in to it. Each is
// changed with a plain function that takes effect at once and sends no request, so a row calls
// it directly (not inside an Ask: an Ask whose call sends nothing reports a failure) and then
// says "Saved" itself. Signing out of this server is one of them: this computer forgets the
// sign-in, and nothing is sent.
//
// The two lists of other servers belong to serverDiscovery, which finds them and checks each
// one by itself. They are its own models and are shown as they are (`homeServers`,
// `accountServers`); `answerOf`, `whereOf` and the others turn one of their rows into words.
//
// Whether this app's own server answers is not asked for: the app has no call for the server's
// health check. It is taken from the last answer the app got from the server, whichever screen
// asked, and from serverDiscovery's own check when the server is in one of the lists.
//
// No row here sends a request to this app's server.
Item {
    id: root
    visible: false

    // ---- the server this app talks to ----
    readonly property string address: String(sessionManager.baseUrl || "")
    readonly property string addressWords: hostWords(address)
    // "yes" when the server last answered, "no" when the last try got no answer, "" while not
    // known (at the start, and again after the address changes).
    property string answers: ""
    // The group's line in the list of groups.
    readonly property string summary: addressWords === "" ? "" : addressWords
        + (answers === "yes" ? " · connected" : answers === "no" ? " · not answering" : "")

    // Checks an address a person typed. Gives { ok, address, problem }: the tidy form this app
    // will use (as the app itself would store it: scheme and host in small letters, no path),
    // or what is wrong with it in plain words. An address with no http:// gets one, as the app
    // has always done, so "192.168.1.20:44301" is fine.
    function checkAddress(text) { return tidyAddress(text, false) }
    // The check behind both addresses. With `online` (the online account's address) the words
    // speak of the online account rather than of a server, and an address with anything after
    // the name and port is refused: the app reaches the online account at fixed places from its
    // name and port, so a path or a query would be saved and never used.
    function tidyAddress(text, online) {
        var what = online ? "the online account's" : "the server's"
        var typed = String(text === undefined || text === null ? "" : text).trim()
        if (typed === "") {
            return { ok: false, address: "", problem: "Type " + what + " address." }
        }
        if (/\s/.test(typed)) {
            return { ok: false, address: "", problem: "An address has no spaces in it." }
        }
        var scheme = /^([A-Za-z][A-Za-z0-9+.-]*):\/\//.exec(typed)
        if (scheme === null) {
            if (/^[A-Za-z][A-Za-z0-9+.-]*:(?!\d)/.test(typed) || typed.indexOf("/") === 0 || typed.indexOf(":/") >= 0) {
                return { ok: false, address: "", problem: "Start with http:// or https://" }
            }
            typed = "http://" + typed
        } else if (scheme[1].toLowerCase() !== "http" && scheme[1].toLowerCase() !== "https") {
            return { ok: false, address: "", problem: "Start with http:// or https://" }
        }
        var parts = /^([A-Za-z]+):\/\/(?:[^@\/?#]*@)?(\[[0-9A-Fa-f:.]+\]|[^:\/?#\[\]@]*)(?::([^\/?#]*))?([\/?#].*)?$/.exec(typed)
        if (parts === null || parts[2] === "") {
            return { ok: false, address: "", problem: "Put " + what + " name or number after http://" }
        }
        var host = parts[2].toLowerCase()
        if (!/^\[/.test(host) && !/^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*\.?$/.test(host)) {
            return { ok: false, address: "", problem: online ? "That is not a computer's name or number."
                                                               : "That is not a server's name or number." }
        }
        var port = parts[3]
        if (port !== undefined && port !== "") {
            var number = Number(port)
            if (!/^\d+$/.test(port) || number < 1 || number > 65535) {
                return { ok: false, address: "", problem: "The number after the colon must be from 1 to 65535." }
            }
            port = ":" + number
        } else {
            port = ""
        }
        if (online && parts[4] !== undefined && !/^\/*$/.test(parts[4])) {
            return { ok: false, address: "", problem: "Elixir uses only the computer's name and port here. Leave out what comes after them." }
        }
        return { ok: true, address: parts[1].toLowerCase() + "://" + host + port, problem: "" }
    }
    // The address as a person reads it: no http://, and no port when it is the usual one.
    function hostWords(text) {
        var tidy = String(text || "").trim().replace(/^https?:\/\//i, "").replace(/\/+$/, "")
        return tidy.replace(/:44301$/, "")
    }
    function sameAddress(one, other) {
        var a = checkAddress(one), b = checkAddress(other)
        return a.ok && b.ok && a.address === b.address
    }
    // Switches this app to another server. Nothing is asked: asking first is the row's job.
    // The app forgets the sign-in in use and brings back the one it keeps for the new address,
    // if any; without one the app goes to the sign-in page by itself. Gives false, and changes
    // nothing, for an address that does not pass the check or is the one in use.
    function connectTo(text) {
        var checked = checkAddress(text)
        if (!checked.ok || sameAddress(checked.address, address)) {
            return false
        }
        sessionManager.baseUrl = checked.address
        return true
    }

    // ---- how to reach it (kept on this computer) ----
    readonly property string reach: String(sessionManager.networkType || "auto")
    // A value saved some other way is kept and shown as it is, not changed behind the person's back.
    readonly property var reachOptions: {
        var out = [
            { value: "auto", label: "Automatic (recommended)" },
            { value: "lan", label: "Only at home" },
            { value: "wan", label: "Over the internet" }
        ]
        if (reach !== "auto" && reach !== "lan" && reach !== "wan") {
            out.push({ value: reach, label: "Set some other way" })
        }
        return out
    }
    function setReach(value) { sessionManager.networkType = String(value) }

    // ---- the online account (kept on this computer) ----
    readonly property bool onlineSignedIn: String(controlPlaneClient.authToken || "") !== ""
    // No name: the app does not know which account it is signed in to, only that it is.
    readonly property string onlineWords: onlineSignedIn ? "Signed in" : "Not signed in"
    readonly property string onlineAddress: String(sessionManager.registryUrl || "")
    // As the server's address, but only its name and port may be given.
    function checkOnlineAddress(text) { return tidyAddress(text, true) }
    // Gives false, and changes nothing, for an address that does not pass the check or is the
    // one in use. The sign-in to the online account is kept.
    function setOnlineAddress(text) {
        var checked = checkOnlineAddress(text)
        var inUse = checkOnlineAddress(onlineAddress)
        if (!checked.ok || (inUse.ok && inUse.address === checked.address)) {
            return false
        }
        sessionManager.registryUrl = checked.address
        return true
    }

    // ---- signing out ----
    // Signs out of this server on this computer: it forgets the sign-in, and the app then goes
    // to the sign-in page by itself. The server is not told, so nothing is sent and nothing can
    // hang; call it directly, not inside an Ask. The sign-in stays valid on the server until it
    // runs out.
    //
    // The second call is the client's own log-out, made once the sign-in is forgotten. With no
    // sign-in left it sends nothing either; what it does is drop every request that is under
    // way. That matters for one of them: a renewal of the sign-in that was out at this moment
    // would otherwise sign the person in again, and store that sign-in, when its answer came.
    function signOut() {
        sessionManager.clearAuth()
        if (String(apiClient.authToken || "") === "") {
            apiClient.logout()
        }
    }
    // Forgets the online account's sign-in on this computer. The account has no way to be told,
    // so nothing is sent: call it directly, not inside an Ask.
    function signOutOnline() { sessionManager.clearControlPlaneAuth() }

    // ---- other servers ----
    readonly property var homeServers: serverDiscovery.mdnsModel
    readonly property var accountServers: serverDiscovery.registryModel
    readonly property int homeCount: homeServers ? homeServers.count : 0
    readonly property int accountCount: accountServers ? accountServers.count : 0
    // The page sets this while the lists are in sight. Only then are the servers checked again,
    // every half minute.
    property bool active: false
    // How long the waits below last. Plain values, so that a test can shorten them.
    property int lookingFor: 4000             // looking at home with nothing found, before saying so
    property int accountFor: 15000            // the online account's list, before giving up on it
    property int quietFor: 2000               // the least time between two checks of the servers
    property bool looked: false               // load() has run at least once
    readonly property bool homeLooking: lookingTimer.running && homeCount === 0
    property bool accountAsking: false        // the online account's list is on its way
    property string homeProblem: ""
    property string accountProblem: ""
    // What each list says when it shows no servers, or "" when it has some to show.
    readonly property string homeEmptyWords: homeCount > 0 ? ""
        : homeLooking ? "Looking for servers at home…"
        : homeProblem !== "" ? homeProblem
        : "No servers found at home."
    // Not signed in to the online account: that, and nothing else.
    readonly property string accountEmptyWords: !onlineSignedIn ? "You are not signed in to your online account."
        : accountCount > 0 ? ""
        : accountAsking ? "Getting the servers on your online account…"
        : accountProblem !== "" ? accountProblem
        : "No servers are saved to your online account."
    // A list shows its servers only while signed in to the online account; it may still hold
    // the ones from before a sign-out.
    readonly property bool accountShowsServers: onlineSignedIn && accountCount > 0

    // Looks for servers and checks them: when the group opens. Nothing while signed out.
    // Looking at home goes on by itself once started, so a second time only checks again,
    // and the list on screen stays as it is.
    function load() {
        if (apiClient.authToken === "") {
            return
        }
        looked = true
        lookHome()
        askAccount()
    }
    // "Look again": the same as opening the group.
    function lookAgain() { load() }
    function lookHome() {
        if (serverDiscovery.browsing) {
            check()
            return
        }
        homeProblem = ""
        lookingTimer.restart()
        serverDiscovery.refreshMdns()
        // A message the same as the last one sends no word of its own, so it is read here.
        take(String(serverDiscovery.statusMessage || ""), true)
    }
    function askAccount() {
        if (!onlineSignedIn || accountAsking) {
            return
        }
        if (String(serverDiscovery.registryBaseUrl || "") === "") {
            accountProblem = "The online account's address is not set. It is in Advanced."
            return
        }
        accountProblem = ""
        accountAsking = true
        accountTimer.restart()
        serverDiscovery.refreshRegistry()     // checks every server when its answer is in
    }
    // Checks each server in both lists; at most once every two seconds, since a check waits up
    // to a second and a half for each.
    function check() {
        if (apiClient.authToken === "" || quietTimer.running) {
            return
        }
        quietTimer.restart()
        serverDiscovery.probeAll()
    }

    // ---- one server in either list, as words ----
    // `row` is a row of homeServers or accountServers: a delegate's `model`, or model.get(i).
    function nameOf(row) {
        var name = row ? String(row.name || "").trim() : ""
        return name !== "" ? name : "Elixir server"
    }
    // The address it would be reached at, as a person reads it; "" when it has none.
    function addressOf(row) { return row ? hostWords(row.selectedEndpoint) : "" }
    function whereOf(row) {
        var network = row ? String(row.selectedNetwork || "") : ""
        return network === "lan" ? "At home" : network === "wan" ? "Over the internet" : ""
    }
    // Whether it answers: { words, tone }, the tone as StatusWord takes it.
    function answerOf(row) {
        if (!row || String(row.selectedEndpoint || "") === "") {
            return { words: "No address to reach it", tone: "quiet" }
        }
        if (row.selectedReachable === true) {
            return { words: "Answers", tone: "good" }
        }
        if (String(row.selectedDetail || "") === "") {
            return { words: "Checking…", tone: "busy" }
        }
        return { words: "Not answering", tone: "bad" }
    }
    // True for the server this app already uses, by any of its addresses.
    function isCurrent(row) {
        if (!row) {
            return false
        }
        var all = [row.selectedEndpoint, row.wanEndpoint]
        var lan = row.lanAddresses
        if (lan && lan.length !== undefined && typeof lan !== "string") {
            for (var i = 0; i < lan.length; ++i) {
                all.push(lan[i])
            }
        }
        for (var j = 0; j < all.length; ++j) {
            if (String(all[j] || "") !== "" && sameAddress(all[j], address)) {
                return true
            }
        }
        return false
    }
    // "Use" is offered for a server with an address that is not the one in use.
    function canUse(row) { return row !== null && row !== undefined && checkAddress(row.selectedEndpoint).ok && !isCurrent(row) }
    // Switches to it, as connectTo does. How to reach the server stays as the person set it.
    function useServer(row) { return canUse(row) && connectTo(row.selectedEndpoint) }

    // ---- what serverDiscovery says, in plain words ----
    // With `homeOnly`, only what is about looking at home is taken.
    function take(message, homeOnly) {
        var said = String(message || "")
        if (said === "") {
            return
        }
        if (homeOnly === true && /^(Registry|Found \d+ registry)/.test(said)) {
            return
        }
        if (/^Registry fetch failed/.test(said)) {
            finishAccount(/invalid or expired token|missing authorization token/.test(said)
                ? "Your sign-in to the online account has run out. Sign in again on the Connect screen."
                : "Could not get the servers on your online account.")
        } else if (/^Registry (JSON error|response was not)/.test(said)) {
            finishAccount("The online account sent an answer this app could not read.")
        } else if (/^Registry base URL is not set/.test(said)) {
            finishAccount("The online account's address is not set. It is in Advanced.")
        } else if (/^Found \d+ registry server/.test(said)) {
            finishAccount("")
        } else if (/requires a Bonjour/.test(said)) {
            homeProblem = "This computer cannot look for servers at home."
            lookingTimer.stop()
        } else if (/^mDNS browse (failed|socket)/.test(said)) {
            homeProblem = "Could not look for servers at home."
            lookingTimer.stop()
        } else if (/^mDNS browsing started/.test(said)) {
            homeProblem = ""
        }
    }
    function finishAccount(problem) {
        accountAsking = false
        accountTimer.stop()
        accountProblem = problem
    }

    // ---- whether this app's server answers ----
    // Marks it from the row of either list that is this server, once that row has been checked.
    function takeChecks() {
        var models = [homeServers, accountServers]
        for (var m = 0; m < models.length; ++m) {
            var model = models[m]
            for (var i = 0; model && i < model.count; ++i) {
                var row = model.get(i)
                if (row && String(row.selectedEndpoint || "") !== "" && sameAddress(row.selectedEndpoint, address)) {
                    if (row.selectedReachable === true) {
                        answers = "yes"
                    } else if (String(row.selectedDetail || "") !== "") {
                        answers = "no"
                    }
                }
            }
        }
    }
    // What the group's line can know: only what the last reply, or the last missing reply, says.
    // It cannot know whether the server still answers now, when nothing has been asked of it
    // for a while, so it can be out of date; it is a hint, not a check.
    // The app's own reasons for not sending (or for giving up before an answer could come) say
    // nothing about the server.
    readonly property var notSentCodes: ["base_url_missing", "auth_context_transition", "auth_queue_full", "auth_refresh_failed"]
    // A proxy in front of the server says these when the server behind it does not answer.
    readonly property var proxyNoAnswer: [502, 503, 504]
    onAddressChanged: answers = ""

    Connections {
        target: apiClient
        // Any request ticket that worked means the server answered.
        function onRequestFinished(ticket, ok, result) {
            if (ok) {
                root.answers = "yes"
            }
        }
        // A refusal is an answer too; no answer at all is not. The add-on store's calls are cut
        // off by this app after a set time, so a missing answer there says the server was slow,
        // not that it is gone: they are left out.
        // An answer that was not what the app can read (a web page put in its way, say) says
        // nothing either way. Neither do the app's own failures with no code: those are sent
        // before anything goes out, or after an answer came, and say so in their own words.
        function onRequestFailedDetailed(endpoint, error) {
            var said = error || ({})
            var path = String(endpoint || said.endpoint || "")
            var status = Number(said.status)
            var code = String(said.code || "")
            if (path.indexOf("/api/v1/marketplace/") === 0) {
                return
            }
            if (root.proxyNoAnswer.indexOf(status) >= 0) {
                root.answers = "no"
            } else if (status > 0) {
                root.answers = "yes"
            } else if (code === "invalid_json" || root.notSentCodes.indexOf(code) >= 0) {
                return
            } else if (code === "" && /^No playback request is available|response was not an object\.$/.test(String(said.message || ""))) {
                return
            } else {
                root.answers = "no"
            }
        }
    }
    Connections {
        target: serverDiscovery
        function onStatusMessageChanged() { root.take(serverDiscovery.statusMessage) }
    }
    Connections {
        target: root.accountServers
        // The online account's list arrived; serverDiscovery says how many in its message,
        // which does not change when the number is the same as last time.
        function onModelReset() { if (root.accountAsking) root.finishAccount("") }
        function onDataChanged() { root.takeChecks() }
        function onCountChanged() { root.takeChecks() }
    }
    Connections {
        target: root.homeServers
        function onDataChanged() { root.takeChecks() }
        function onCountChanged() { root.takeChecks() }
    }

    // Looking at home never ends by itself: after this long with nothing found, the list says so.
    Timer { id: lookingTimer; interval: root.lookingFor }
    // The online account's list gets no answer of its own when it fails the same way twice.
    Timer { id: accountTimer; interval: root.accountFor; onTriggered: if (root.accountAsking) root.finishAccount("Could not get the servers on your online account.") }
    Timer { id: quietTimer; interval: root.quietFor }
    Timer {
        id: checkTimer
        objectName: "checkTimer"
        interval: 30000
        repeat: true
        running: root.active && root.looked && apiClient.authToken !== "" && root.homeCount + root.accountCount > 0
        onTriggered: root.check()
    }
}
