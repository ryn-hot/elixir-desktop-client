import QtQuick
import Elixir 1.0
import ".."
import "../Plain.js" as Plain

// What "Where each download goes" shows: for each kind of download (torrents, Usenet, debrid and
// streams), and for each add-on that downloads, which app takes it, which folder it goes to and
// anything that stops it.
//
// `load()` asks for the list in the background. Changing one kind is a person's action, so it
// belongs to the row's own Ask:
//     saving.run(function() { store.setApp(kind.key, "external") })
//     saving.run(function() { store.putBackDebrid(kind.key) })
// The server answers a change with the list fetched again under the same ticket, so when the
// row's Ask is done the list already shows what is now true.
//
// "Default app for torrents and Usenet" changes two kinds, one after the other, so that it can
// say which of the two did not change. The store owns that action: see `defaultSaving`.
//
// What went wrong is said with `plainRefusal()`: the server's refusals of a change are written
// for programmers, so the ones the app knows are put in plain words.
//
// Every change is a full replace on the server: whatever is left out is cleared. So a change
// sends back the kind's own folder, category, VPN and pinned app from what the server last
// said (see `keepFor()`), never anything worked out from what is on screen.
Item {
    id: root
    visible: false

    property bool loaded: false                 // the first answer is in
    property bool failed: false                 // the first answer was a failure
    property string failure: ""                 // the server's own words about that failure
    property double loadTicket: 0
    readonly property bool loading: loadTicket !== 0 && !loaded
    // How long a request for the list is waited for; a test shortens it.
    property int loadLimit: 60000
    // Each request for the list is counted, so that a row can tell a list asked for after its
    // change from one that was already on its way. `caughtUp` says which one has arrived.
    property int loadsSent: 0
    property int loadSerial: 0                  // the count of the request now out
    property bool catchUpWanted: false          // ask once more when the one now out ends, or once in sight
    // Set by the part: true while it is in sight and for someone who may see the rows. A list a
    // change still wants is asked for only then; otherwise it waits until the part is back.
    property bool inSight: false
    onInSightChanged: if (inSight && catchUpWanted) load()
    signal caughtUp(int serial)

    readonly property string loadingWords: "Checking where each kind of download goes…"
    readonly property string failedWords: "Could not check where each kind of download goes."
    readonly property string saveFailWords: "Could not change the app."
    // A change whose answer could not be read: it may have been made, so this says only that.
    readonly property string unreadableWords: "The server's answer could not be read, so it is not known whether the app changed."

    property var routes: []                     // what the server last said, as it said it

    // One row per kind, the four kinds of the whole server first, then each add-on's by its
    // name. Fields, all ready to show:
    //   key        stays the same for a kind as long as it exists
    //   logicalId, ownerId, role   what the server calls it; for the senders, never for words
    //   addOn      true for an add-on's own row
    //   name       "Torrents", "Usenet", "Debrid", "Streams", or the add-on's name
    //   kind       the kind in a word: "Torrents" ... (for an add-on's row, which of its kinds)
    //   title      "Torrents", or "Torrentio: torrents"
    //   app        the app in use, in plain words ("Elixir's downloader, through the VPN")
    //   folder     the folder downloads go to, a path; "" when the download app picks
    //   own        true when this kind has a choice of its own on the server
    //   follows    true when an add-on's kind has none and follows the default
    //   settingWords  "Follows the default", "Its own choice", or ""
    //   choices    what can be chosen, [{ value, label, phrase }]; empty when nothing can (debrid,
    //              streams). `phrase` is the choice as it reads inside a sentence.
    //   choice     the value of the choice in effect, one of choices' values
    //   putBack    true on a debrid row when "Use the debrid service again" would change what is
    //              used: the debrid service is not in use now, and the change would pick one
    //   onDebrid   true when a debrid row already uses the debrid service
    //   throughVpn true when Elixir's downloader takes this kind through the VPN: a change to
    //              "My own download apps" stops that, which the row's question should say
    //   problems   [{ words, tone }], tone "fail" or "warn"; worst first
    //   problem    the problems' words in one line, "" when there are none
    //   blocked    true when downloads of this kind cannot start at all
    KeyedListModel {
        id: list
        keyFields: ["key"]
        fields: ["key", "logicalId", "ownerId", "role", "addOn", "name", "kind", "title", "app",
            "folder", "own", "follows", "settingWords", "choices", "choice", "putBack", "onDebrid",
            "throughVpn", "problems", "problem", "blocked"]
    }
    readonly property alias kinds: list
    property int count: 0
    readonly property bool isEmpty: loaded && count === 0
    readonly property string emptyWords: "The server has no kinds of download to show."

    // ---- the default app for torrents and Usenet ----
    // What the two kinds of the whole server use now: "managed_protected" (Elixir's downloader),
    // "external" (My own download apps), the stored value as it is when it is neither, or
    // "mixed" when the two differ. defaultOptions always holds it, so a Select can show it.
    property string defaultApp: ""
    property var defaultOptions: []
    property string defaultWords: ""            // "Torrents: Elixir's downloader · Usenet: …" when mixed, else ""
    property bool defaultThroughVpn: false      // true while either of the two goes through the VPN
    // The kinds the last default change could not change, in words ("Usenet"); empty when all did.
    property var defaultUnchanged: []

    // The default change, owned by the store because it is two requests one after the other.
    // A row binds to it as to its own Ask: busy, slow, done, error and retry(). Its error says
    // which kind did not change, then why. The change asks the person first, so "Try again" does
    // not send by itself: it gives `retryWanted`, the row asks again, and then calls
    // retryDefault(), which sends only what did not change.
    readonly property Item defaultSaving: defaultAsk
    signal retryWanted(string binding)

    readonly property var choiceOptions: [
        { value: "managed_protected", label: "Elixir's downloader", phrase: "Elixir's downloader" },
        { value: "external", label: "My own download apps", phrase: "your own download apps" }
    ]
    readonly property var roleOrder: ["torrent", "usenet", "debrid_resolver", "http_stream"]
    readonly property var kindNames: ({ torrent: "Torrents", usenet: "Usenet", debrid_resolver: "Debrid", http_stream: "Streams" })

    // What each stored choice is called, for one that is not on offer too: it is shown as it is
    // and left alone until the person changes it.
    function choiceLabel(binding) {
        switch (String(binding)) {
        case "managed_protected": return "Elixir's downloader"
        case "external": return "My own download apps"
        case "managed_direct": return "Elixir's downloader, without the VPN"
        case "debrid": return "The debrid service"
        case "auto": return "Picked by Elixir"
        }
        return "Something else"
    }
    // The same, as it reads inside a sentence: "Torrents will use your own download apps."
    function choicePhrase(binding) {
        switch (String(binding)) {
        case "managed_protected": return "Elixir's downloader"
        case "external": return "your own download apps"
        case "managed_direct": return "Elixir's downloader without the VPN"
        case "debrid": return "the debrid service"
        case "auto": return "whatever Elixir picks"
        }
        return "another app"
    }

    // Why the server would not make a change, in plain words, for the refusals the app knows;
    // "" for the rest. Every refusal of a change names the server's own terms, so none is shown
    // as it is. One that says the server could not be reached, or that the person is signed
    // out, is left to Ask, which says those already.
    function refusalWords(message) {
        var said = Plain.text(message)
        if (said === "" || Plain.noAnswer(said) || Plain.signedOut(said)) {
            return ""
        }
        if (/unknown downloader logical id/i.test(said)) {
            return "This kind of download is no longer on the server."
        }
        if (/download path/i.test(said)) {
            return "The server does not accept the folder these downloads go to."
        }
        if (/category/i.test(said)) {
            return "The server does not accept the name these downloads are filed under."
        }
        if (/candidate|does not match|not allowed for|another role|binding kind|provider '/i.test(said)) {
            return "That app cannot be used for this kind of download any more."
        }
        // The client's own words for an answer it could not read: the change may well have been
        // stored, so this must not say that it was not. See plainRefusal().
        if (Plain.unreadable(said)) {
            return ""
        }
        if (/binding|provider|route/i.test(said)) {
            return "The server could not store the change."
        }
        return ""
    }
    // For a change's Ask: `failWords` and the plain reason, or "" to leave the usual words.
    function plainRefusal(result, failWords) {
        var said = Plain.firstMessage(result)
        if (Plain.unreadable(said)) {
            return unreadableWords
        }
        var why = refusalWords(said)
        return why === "" ? "" : String(failWords || saveFailWords) + " " + why
    }

    // Known apps by the server's name for them. One not listed is not named.
    readonly property var appNames: ({
        qbittorrent: "qBittorrent", nzbget: "NZBGet", sabnzbd: "SABnzbd", transmission: "Transmission",
        deluge: "Deluge", realdebrid: "Real-Debrid", real_debrid: "Real-Debrid", alldebrid: "AllDebrid",
        all_debrid: "AllDebrid", premiumize: "Premiumize", torbox: "TorBox", debridlink: "Debrid-Link"
    })

    function text(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    function keyOf(route) {
        return text(route.logicalId) + "|" + (text(route.ownerId) || "default")
    }
    function recordFor(key) {
        for (var i = 0; i < routes.length; ++i) {
            if (keyOf(routes[i]) === key) {
                return routes[i]
            }
        }
        return null
    }
    function candidateFor(route, providerId) {
        var all = route.candidates || []
        for (var i = 0; i < all.length; ++i) {
            if (text(all[i].providerId) === providerId) {
                return all[i]
            }
        }
        return null
    }

    // True when this kind has a choice stored of its own. An add-on's row that follows the
    // default says so; a row with nothing stored says "auto" as its status.
    function ownSetting(route) {
        if (route.inherited === true) {
            return false
        }
        return text(route.status) !== "auto" || text(route.providerId) !== "" || text(route.profileId) !== ""
    }

    // The category the server makes up for an add-on's row that has none stored, by the same
    // rule as the server (download_broker.rs, default_route_category). The default rows get none.
    function madeUpCategory(route) {
        var owner = text(route.ownerId).trim()
        if (owner === "" || owner === "default") {
            return ""
        }
        var slug = ""
        for (var i = 0; i < owner.length; ++i) {
            var ch = owner.charAt(i)
            if (/[A-Za-z0-9]/.test(ch)) {
                slug += ch.toLowerCase()
            } else if ((ch === "." || ch === "_" || ch === "-" || ch === " ") && slug.charAt(slug.length - 1) !== "-") {
                slug += "-"
            }
        }
        slug = slug.replace(/^-+|-+$/g, "")
        if (slug === "") {
            slug = "extension"
        }
        var ends = { torrent: "torrent", usenet: "usenet", debrid_resolver: "debrid", http_stream: "http-stream" }
        return slug + "-" + (ends[text(route.role)] || "")
    }

    // What a change to `binding` must send back so the server keeps what this kind has.
    //  - A row with no choice of its own keeps no app and no VPN: those are the default's.
    //  - An add-on's row that follows the default uses the default's category and folder when
    //    the default has them stored. They are sent back, so the folder stays the same once the
    //    row has a choice of its own; the made-up pair is left out by the rule below.
    //  - A category the server made up, and a folder it worked out as /downloads/<category>,
    //    are left out: the server works out the same again, so nothing is lost by leaving them.
    //  - The pinned app is kept only when the new choice can use it; the server refuses one
    //    that does not fit the choice, or that is no longer on offer.
    //  - status is never sent.
    function keepFor(route, binding) {
        var keep = ({})
        if (route === null) {
            return keep
        }
        if (ownSetting(route)) {
            var provider = text(route.providerId)
            if (provider !== "") {
                var candidate = candidateFor(route, provider)
                if (candidate !== null && accepts(binding, text(candidate.providerKind))) {
                    keep.providerId = provider
                }
            }
            if (text(route.profileId) !== "") {
                keep.profileId = text(route.profileId)
            }
        }
        var category = text(route.category)
        if (category !== "" && category !== madeUpCategory(route)) {
            keep.category = category
        }
        var folder = text(route.downloadPath)
        if (folder !== "" && (category === "" || folder !== "/downloads/" + category)) {
            keep.downloadPath = folder
        }
        if (route.allowSharedPath === true) {
            keep.allowSharedPath = true
        }
        return keep
    }
    function accepts(binding, providerKind) {
        if (binding === "managed_protected" || binding === "managed_direct") {
            return providerKind === "managed"
        }
        if (binding === "external" || binding === "debrid") {
            return providerKind === binding
        }
        return binding === "auto"
    }
    // What each kind may be set to from here; the server refuses the rest.
    function allowedFor(role) {
        if (role === "torrent" || role === "usenet") {
            return ["managed_protected", "external"]
        }
        return role === "debrid_resolver" ? ["debrid"] : []
    }

    function appWords(route) {
        if (text(route.selectedProviderId) === "") {
            return "None available"
        }
        var kind = text(route.selectedProviderKind)
        var candidate = candidateFor(route, text(route.selectedProviderId))
        var named = candidate !== null ? (appNames[text(candidate.implementation).toLowerCase()] || "") : ""
        var binding = text(route.bindingKind)
        if (kind === "managed") {
            if (binding === "managed_protected") {
                return "Elixir's downloader, through the VPN"
            }
            return binding === "managed_direct" ? "Elixir's downloader, without the VPN" : "Elixir's downloader"
        }
        if (kind === "external") {
            return named !== "" ? "Your own download app: " + named : "Your own download app"
        }
        if (kind === "debrid") {
            return named !== "" ? "Your debrid service: " + named : "Your debrid service"
        }
        return "Another app"
    }

    // How many debrid services a debrid row could use.
    function debridServices(route) {
        var all = route.candidates || []
        var found = 0
        for (var i = 0; i < all.length; ++i) {
            if (text(all[i].providerKind || all[i].provider_kind) === "debrid") {
                found += 1
            }
        }
        return found
    }
    // True when "Use the debrid service again" would change what a debrid row uses: it does not
    // use the debrid service now, and the change would pick one. It sends "debrid" with the
    // pinned service kept when it is still a debrid one; without one, the server picks only when
    // there is exactly one (download_broker.rs, select_provider_for_binding). With more than one
    // and none chosen, the change could not pick, so it is not offered.
    function putBackHelps(route) {
        if (text(route.role) !== "debrid_resolver" || text(route.selectedProviderKind) === "debrid") {
            return false
        }
        return keepFor(route, "debrid").providerId !== undefined || debridServices(route) === 1
    }
    // True when a debrid row reports that no debrid service is set up at all. That is not a
    // fault: many people never use one.
    function noDebridService(route, code) {
        return text(route.role) === "debrid_resolver" && debridServices(route) === 0
            && (code === "download_route_provider_missing" || code === "download_route_provider_binding_unmatched")
    }

    // The other add-ons whose downloads of the same kind share this one's app and the same
    // category or folder, by name: the server's own sentence names them only in its words.
    function sharers(route, sameFolder) {
        var names = []
        for (var i = 0; i < routes.length; ++i) {
            var other = routes[i]
            if (other === route || text(other.ownerId) === "default" || text(other.ownerId) === text(route.ownerId)
                    || text(other.selectedProviderId) !== text(route.selectedProviderId)) {
                continue
            }
            var same = sameFolder
                ? text(other.downloadPath).replace(/\/+$/, "").toLowerCase() === text(route.downloadPath).replace(/\/+$/, "").toLowerCase()
                : text(other.category).toLowerCase() === text(route.category).toLowerCase()
            var name = text(other.ownerLabel) || "another add-on"
            if (same && names.indexOf(name) < 0) {
                names.push(name)
            }
        }
        return names.length > 0 ? names.join(" and ") : "another add-on"
    }

    // The server's checks, in plain words. A check the app does not know gets a neutral line.
    function checkWords(route, check) {
        var role = text(route.role)
        switch (text(check.code)) {
        case "download_route_provider_missing":
            return role === "debrid_resolver" ? "No debrid service is set up yet." : "No download app is installed for this kind."
        case "download_route_debrid_service_unavailable":
            return "The debrid service is not answering right now."
        case "download_route_debrid_default_ambiguous":
            return "More than one debrid service is set up, and none is chosen."
        case "download_route_provider_binding_unmatched":
            if (role === "debrid_resolver") {
                // With one set up, it is the one chosen here that has gone.
                return debridServices(route) > 0 ? "The debrid service chosen here is no longer set up." : "No debrid service is set up yet."
            }
            switch (text(route.bindingKind)) {
            case "external": return "None of your own download apps is set up for this kind."
            case "managed_protected":
            case "managed_direct": return "Elixir's downloader for this kind is not installed."
            }
            return "No download app is installed for this kind."
        case "download_route_category_collision":
            return "Its downloads are filed under the same name as " + sharers(route, false) + "'s, in the same app."
        case "download_route_path_collision":
            return "Its downloads go to the same folder as " + sharers(route, true) + "'s."
        }
        return text(check.status) === "fail" ? "Something is wrong with this kind of download." : "Something about this kind of download may need a look."
    }
    function problemsOf(route) {
        var fails = [], warns = [], seen = []
        var checks = route.checks || []
        var notSetUp = false
        for (var i = 0; i < checks.length; ++i) {
            var status = text(checks[i].status)
            // Following the default is said by `settingWords`, not as a problem; no debrid
            // service at all is said in the app's words (see rowFor()).
            if ((status !== "fail" && status !== "warn") || text(checks[i].code) === "download_route_inherits_default") {
                continue
            }
            if (noDebridService(route, text(checks[i].code))) {
                notSetUp = true
                continue
            }
            var words = checkWords(route, checks[i])
            if (seen.indexOf(words) >= 0) {
                continue
            }
            seen.push(words)
            if (status === "fail") {
                fails.push({ words: words, tone: status })
            } else {
                warns.push({ words: words, tone: status })
            }
        }
        if (fails.length === 0 && !notSetUp && text(route.blocker) !== "") {
            fails.push({ words: "Downloads of this kind cannot start right now.", tone: "fail" })
        }
        if (fails.length === 0 && text(route.selectedProviderId) !== "") {
            var candidate = candidateFor(route, text(route.selectedProviderId))
            var health = candidate !== null ? text(candidate.healthState) : ""
            if (health === "unhealthy") {
                warns.push({ words: "The app did not answer when last checked.", tone: "warn" })
            } else if (health === "degraded") {
                warns.push({ words: "The app was having trouble when last checked.", tone: "warn" })
            }
        }
        return fails.concat(warns)
    }

    function rowFor(route) {
        var role = text(route.role)
        var addOn = (text(route.ownerId) || "default") !== "default"
        var kind = kindNames[role] || "Other downloads"
        var label = text(route.ownerLabel) || "An add-on"
        var own = ownSetting(route)
        var follows = route.inherited === true
        var binding = text(route.bindingKind) || "auto"
        var allowed = allowedFor(role)
        // An add-on's stream downloads always go the way of the whole server's.
        if (addOn && role === "http_stream") {
            allowed = []
        }
        var choices = []
        if (allowed.length === 2) {
            choices = choiceOptions.slice()
            if (allowed.indexOf(binding) < 0) {
                choices.push({ value: binding, label: choiceLabel(binding), phrase: choicePhrase(binding) })
            }
        }
        var problems = problemsOf(route)
        var words = []
        for (var i = 0; i < problems.length; ++i) {
            words.push(problems[i].words)
        }
        // A kind with nothing chosen says so in its app: "Elixir's downloader (picked by Elixir)".
        // With no app at all there is nothing picked to say.
        var app = appWords(route)
        if (!own && !follows && app !== "None available") {
            app += " (picked by Elixir)"
        }
        if (role === "debrid_resolver" && app === "None available" && debridServices(route) === 0) {
            app = "None set up yet"
        }
        return {
            key: keyOf(route), logicalId: text(route.logicalId), ownerId: text(route.ownerId) || "default", role: role,
            addOn: addOn, name: addOn ? label : kind, kind: kind,
            title: addOn ? label + ": " + kind.toLowerCase() : kind,
            app: app, folder: text(route.downloadPath),
            own: own, follows: follows,
            settingWords: follows ? "Follows the default" : (own && addOn ? "Its own choice" : ""),
            choices: choices, choice: binding,
            putBack: putBackHelps(route), onDebrid: role === "debrid_resolver" && binding === "debrid",
            throughVpn: binding === "managed_protected" && text(route.selectedProviderKind) === "managed",
            problems: problems, problem: words.join(" "), blocked: text(route.blocker) !== ""
        }
    }

    function defaultRecord(role) {
        for (var i = 0; i < routes.length; ++i) {
            if ((text(routes[i].ownerId) || "default") === "default" && text(routes[i].role) === role) {
                return routes[i]
            }
        }
        return null
    }

    property string seen: ""                    // the list last worked out, to skip a repeat
    function take() {
        var reply = apiClient.downloadBrokerRoutes || ({})
        var all = reply.routes || []
        var said = JSON.stringify(all)
        if (said === seen) {
            return
        }
        seen = said
        routes = all
        var defaults = [], addOns = []
        for (var i = 0; i < all.length; ++i) {
            ((text(all[i].ownerId) || "default") === "default" ? defaults : addOns).push(all[i])
        }
        var order = function(a, b) { return roleOrder.indexOf(text(a.role)) - roleOrder.indexOf(text(b.role)) }
        defaults.sort(order)
        addOns.sort(function(a, b) {
            var byName = text(a.ownerLabel).localeCompare(text(b.ownerLabel))
            if (byName !== 0) {
                return byName
            }
            var byOwner = text(a.ownerId).localeCompare(text(b.ownerId))
            return byOwner !== 0 ? byOwner : order(a, b)
        })
        var rows = []
        var sorted = defaults.concat(addOns)
        for (var r = 0; r < sorted.length; ++r) {
            rows.push(rowFor(sorted[r]))
        }
        list.setItems(rows)
        count = rows.length

        var torrent = defaultRecord("torrent"), usenet = defaultRecord("usenet")
        var t = torrent !== null ? text(torrent.bindingKind) || "auto" : ""
        var u = usenet !== null ? text(usenet.bindingKind) || "auto" : ""
        var options = choiceOptions.slice()
        if (t === u) {
            defaultApp = t
            defaultWords = ""
            if (t !== "" && t !== "managed_protected" && t !== "external") {
                options.push({ value: t, label: choiceLabel(t), phrase: choicePhrase(t) })
            }
        } else {
            defaultApp = "mixed"
            defaultWords = "Torrents: " + (t !== "" ? choiceLabel(t) : "none") + " · Usenet: " + (u !== "" ? choiceLabel(u) : "none")
            options.push({ value: "mixed", label: "Torrents and Usenet differ" })
        }
        defaultOptions = options
        defaultThroughVpn = t === "managed_protected" || u === "managed_protected"
        settleDefault()
    }

    // Asks for the list. The first time, and again whenever the part comes back into sight;
    // one request at a time.
    function load() {
        if (loadTicket !== 0 || apiClient.authToken === "") {
            return
        }
        catchUpWanted = false                   // any list sent from now on is the one a change wants
        var opened = apiClient.beginRequestTicket()
        loadsSent += 1
        loadSerial = loadsSent
        loadTicket = opened
        apiClient.fetchDownloadBrokerRoutes()
        apiClient.endRequestTicket(opened)
    }
    // Asks for a list that is sent from now on, for a row whose change left what is shown
    // behind. Gives the count that list will have: when `caughtUp` gives that count or a later
    // one, the row has caught up. Gives 0 when nothing can be asked (signed out).
    // While the part is out of sight nothing is sent: the list is asked for when it is back.
    function catchUp() {
        if (apiClient.authToken === "") {
            return 0
        }
        if (loadTicket !== 0 || !inSight) {
            catchUpWanted = true                // the one now out was sent before the change
            return loadsSent + 1
        }
        load()
        return loadTicket !== 0 ? loadSerial : 0
    }
    // The request for the list has ended, one way or another.
    function loadEnded() {
        loadTicket = 0
        if (catchUpWanted && inSight) {
            load()
        }
    }
    // A good list settles what a change could not say: a row's own "may be out of date", and
    // for the default change, every kind the list now shows changed. A put-back is shown only
    // once the debrid service is the one in use.
    function shows(key, binding) {
        var route = recordFor(key)
        return route !== null && text(route.bindingKind) === binding && ownSetting(route)
            && (binding !== "debrid" || text(route.selectedProviderKind) === "debrid")
    }
    // What a kind looks like as far as a change goes, to tell later whether a list shows
    // anything new. "" for a kind not in the list.
    function lookOf(key) {
        var route = recordFor(key)
        if (route === null) {
            return ""
        }
        return JSON.stringify([text(route.bindingKind), text(route.providerId), text(route.status), route.inherited === true,
                               text(route.selectedProviderId), text(route.selectedProviderKind)])
    }

    // Sets one kind to `binding`, keeping what it has. Sends nothing for a kind that is not in
    // the list or a choice that kind does not offer.
    function setApp(key, binding) {
        var route = recordFor(key)
        if (route === null || allowedFor(text(route.role)).indexOf(binding) < 0) {
            return
        }
        apiClient.updateDownloadBrokerRouteKeeping(text(route.logicalId), binding, text(route.ownerId) || "default", keepFor(route, binding))
    }
    function putBackDebrid(key) { setApp(key, "debrid") }

    // ---- the default change, step by step ----
    property string defaultWanted: ""
    property var defaultSent: []                // the logical ids this change set out to change
    property var defaultPlan: []                // the logical ids of this round, in order
    property int defaultStep: 0
    property var defaultFailures: ({})          // logical id -> why, in plain words, for those that failed
    property var defaultUnread: ({})            // logical id -> true: its answer could not be read, so it may have changed
    property bool defaultStale: false           // a step worked but the list after it did not arrive
    property string defaultNoAnswer: ""         // the logical id whose step got no answer; "" when none
    property int defaultBehind: 0               // the list that will settle the row's "may be out of date"; 0 when none

    // Sets both torrents and Usenet to `binding` ("managed_protected" or "external"): torrents
    // first, then Usenet, whatever the first did. A kind already set to it is left alone.
    // Returns false when nothing was sent. Asking the person first is the row's job.
    function setDefaultApp(binding) {
        if (defaultAsk.busy || apiClient.authToken === "" || allowedFor("torrent").indexOf(binding) < 0) {
            return false
        }
        var plan = []
        var roles = ["torrent", "usenet"]
        for (var i = 0; i < roles.length; ++i) {
            var route = defaultRecord(roles[i])
            if (route !== null && !(text(route.bindingKind) === binding && ownSetting(route))) {
                plan.push(text(route.logicalId))
            }
        }
        if (plan.length === 0) {
            return false
        }
        defaultWanted = binding
        defaultSent = plan
        defaultFailures = ({})
        defaultUnread = ({})
        defaultUnchanged = []
        defaultStale = false
        defaultNoAnswer = ""
        defaultBehind = 0
        defaultPlan = plan
        defaultStep = 0
        return defaultAsk.run(sendDefault(plan[0], binding))
    }
    // Sends again what the last default change did not change, once the person has said yes
    // again. Returns false when nothing was sent.
    function retryDefault() {
        if (defaultAsk.busy || apiClient.authToken === "" || defaultPlan.length === 0 || defaultWanted === "") {
            return false
        }
        defaultStep = 0
        defaultStale = false
        defaultNoAnswer = ""
        defaultBehind = 0
        return defaultAsk.run(sendDefault(defaultPlan[0], defaultWanted))
    }
    // The sender of one step. It finds the kind's record when it runs, so a step that follows
    // another keeps what the server said after the first.
    function sendDefault(logicalId, binding) {
        return function() {
            var route = null
            for (var i = 0; i < root.routes.length; ++i) {
                var one = root.routes[i]
                if (root.text(one.logicalId) === logicalId && (root.text(one.ownerId) || "default") === "default") {
                    route = one
                }
            }
            apiClient.updateDownloadBrokerRouteKeeping(logicalId, binding, "default", root.keepFor(route, binding))
        }
    }
    function kindWord(logicalId, first) {
        var word = logicalId === "downloaders.usenet.default" ? "Usenet" : "torrents"
        return first ? word.charAt(0).toUpperCase() + word.slice(1) : word
    }
    function stepFinished(ok, result) {
        if (result && result.cancelled === true) {
            defaultPlan = []                    // signed out or changed server: stop, say nothing
            return
        }
        if (result && result.gaveUp === true) {
            // No answer came: whether it changed is not known, so nothing more is sent. "Try
            // again" asks again for every kind not known to have changed: the one with no answer,
            // those after it (never sent, so not changed), and any that failed before it. The
            // list is asked for, and a kind it shows changed is not sent again.
            var waited = defaultPlan.slice(defaultStep)
            var left = Object.assign({}, defaultFailures)
            var notRead = Object.assign({}, defaultUnread)
            delete notRead[waited[0]]
            for (var w = 0; w < waited.length; ++w) {
                if (w === 0 || left[waited[w]] === undefined) {
                    left[waited[w]] = ""
                }
            }
            defaultFailures = left
            defaultUnread = notRead
            defaultNoAnswer = waited[0]
            defaultPlan = defaultSent.filter(function(id) { return left[id] !== undefined })
            defaultStep = 0
            defaultUnchanged = defaultPlan.map(function(id) { return root.kindWord(id, true) })
            catchUp()
            defaultAsk.fail(defaultProblem())
            settleDefault()
            return
        }
        var logicalId = defaultPlan[defaultStep]
        var failures = Object.assign({}, defaultFailures)
        var unread = Object.assign({}, defaultUnread)
        // `ok` is the Ask's: a step whose change worked and only the list after it failed is ok.
        delete unread[logicalId]
        if (ok) {
            delete failures[logicalId]
            if (defaultAsk.stale) {
                defaultStale = true
            }
        } else {
            var said = Plain.firstMessage(result)
            failures[logicalId] = refusalWords(said) || Plain.reason(said)
            if (Plain.unreadable(said)) {
                unread[logicalId] = true
            }
        }
        defaultFailures = failures
        defaultUnread = unread
        if (defaultStep + 1 < defaultPlan.length) {
            defaultStep += 1
            defaultAsk.run(sendDefault(defaultPlan[defaultStep], defaultWanted))
            return
        }
        // All sent. Say what did not change, and make retry() send only that.
        var left = defaultSent.filter(function(id) { return failures[id] !== undefined })
        defaultUnchanged = left.map(function(id) { return root.kindWord(id, true) })
        // A step worked but the list after it did not come, or an answer could not be read: ask
        // for the list again in the background, so that what is shown catches up and says how
        // it stands.
        var unknown = left.filter(function(id) { return unread[id] === true })
        var behind = defaultStale || unknown.length > 0 ? catchUp() : 0
        if (left.length === 0) {
            defaultPlan = []
            defaultAsk.stale = defaultStale
            defaultBehind = defaultStale ? behind : 0
            return
        }
        defaultPlan = left
        defaultStep = 0
        defaultAsk.fail(defaultProblem())
        settleDefault()
    }

    // What the last default change did not change, in words, from defaultSent, defaultFailures,
    // defaultUnread and defaultNoAnswer: which kind did not change, then why.
    function defaultProblem() {
        var failures = defaultFailures, unread = defaultUnread, noAnswer = defaultNoAnswer
        var left = defaultSent.filter(function(id) { return failures[id] !== undefined })
        var changed = defaultSent.filter(function(id) { return failures[id] === undefined })
        if (noAnswer !== "" && left.indexOf(noAnswer) >= 0) {
            // A step got no answer: say what is known of the others, then that no answer came.
            // A kind after it was never sent; "Try again" sends it, these words need not say so.
            var said = []
            for (var c = 0; c < changed.length; ++c) {
                said.push(kindWord(changed[c], true) + " changed.")
            }
            for (var n = 0; n < left.length; ++n) {
                if (left[n] === noAnswer) {
                    continue
                }
                if (unread[left[n]] === true) {
                    said.push("It is not known whether " + kindWord(left[n], false) + " changed: the server's answer could not be read.")
                } else if (failures[left[n]] !== "") {
                    said.push(kindWord(left[n], true) + " did not change. " + failures[left[n]])
                }
            }
            if (said.length === 0) {
                return defaultAsk.gaveUpWords
            }
            said.push("No answer came about " + kindWord(noAnswer, false) + ". Check whether it changed before you try again.")
            return said.join(" ")
        }
        var unknown = left.filter(function(id) { return unread[id] === true })
        if (unknown.length > 0) {
            // An answer that could not be read: the change may have been made, so this does not
            // say that it was not. Each kind is said by itself.
            var parts = []
            for (var k = 0; k < left.length; ++k) {
                if (unread[left[k]] === true) {
                    parts.push("It is not known whether " + kindWord(left[k], false) + " changed: the server's answer could not be read.")
                } else {
                    parts.push((kindWord(left[k], true) + " did not change. " + failures[left[k]]).trim())
                }
            }
            if (changed.length > 0) {
                parts.unshift(kindWord(changed[0], true) + " changed.")
            }
            return parts.join(" ")
        }
        var words
        if (left.length === 2) {
            words = "Neither torrents nor Usenet changed."
        } else if (changed.length > 0) {
            words = kindWord(changed[0], true) + " changed, but " + kindWord(left[0], false) + " did not."
        } else {
            words = kindWord(left[0], true) + " did not change."
        }
        var detail = failures[left[0]]
        if (detail !== "") {
            words += " " + detail
        }
        return words
    }

    // The list settles what the last default change could not: every kind it shows set to what
    // was asked for is no longer "not known" or "did not change", and "Try again" no longer
    // sends it. When nothing is left, the row's problem goes.
    function settleDefault() {
        if (defaultAsk.busy || defaultPlan.length === 0 || defaultWanted === "" || defaultAsk.error === "") {
            return
        }
        var wanted = defaultWanted
        var settled = defaultPlan.filter(function(id) {
            var route = null
            for (var i = 0; i < root.routes.length; ++i) {
                var one = root.routes[i]
                if (root.text(one.logicalId) === id && (root.text(one.ownerId) || "default") === "default") {
                    route = one
                }
            }
            return route !== null && root.text(route.bindingKind) === wanted && root.ownSetting(route)
        })
        if (settled.length === 0) {
            return
        }
        var failures = Object.assign({}, defaultFailures)
        var unread = Object.assign({}, defaultUnread)
        for (var s = 0; s < settled.length; ++s) {
            delete failures[settled[s]]
            delete unread[settled[s]]
        }
        defaultFailures = failures
        defaultUnread = unread
        defaultPlan = defaultPlan.filter(function(id) { return settled.indexOf(id) < 0 })
        if (settled.indexOf(defaultNoAnswer) >= 0) {
            defaultNoAnswer = ""                // the list has shown what happened
        }
        defaultUnchanged = defaultSent.filter(function(id) { return failures[id] !== undefined }).map(function(id) { return root.kindWord(id, true) })
        if (defaultPlan.length === 0) {
            defaultUnchanged = []
            defaultNoAnswer = ""
            defaultAsk.clear()
            return
        }
        defaultAsk.fail(defaultProblem())
    }

    Ask {
        id: defaultAsk
        failWords: "Could not change the default app."
        explain: function(result) { return root.plainRefusal(result, defaultAsk.failWords) }
        // The change asked first, so asking again is the row's to do.
        retryVia: function() {
            if (root.defaultPlan.length === 0 || root.defaultWanted === "") {
                return false
            }
            root.retryWanted(root.defaultWanted)
            return true
        }
    }
    Connections {
        target: defaultAsk
        function onFinished(ok, result) { root.stepFinished(ok, result) }
    }

    Connections {
        target: apiClient
        function onNetworkProtectionChanged() {
            root.take()
        }
        function onRequestFinished(ticket, ok, result) {
            if (root.loadTicket === 0 || ticket !== root.loadTicket) {
                return
            }
            var serial = root.loadSerial
            if (result.cancelled === true) {
                root.catchUpWanted = false      // signed out or another server: nothing to catch up
            }
            if (ok) {
                root.loadTicket = 0
                root.take()
                root.loaded = true
                root.failed = false
                root.failure = ""
                root.listCaughtUp(serial)
            } else if (!root.loaded && result.cancelled !== true) {
                root.failed = true
                var failures = result.failures || []
                root.failure = failures.length > 0 ? String(failures[0].message || "") : ""
            }
            root.loadEnded()
        }
    }
    // A list asked for after a change has arrived: what it shows is current again.
    function listCaughtUp(serial) {
        if (defaultBehind > 0 && serial >= defaultBehind && !defaultAsk.busy) {
            defaultAsk.stale = false
            defaultBehind = 0
        }
        caughtUp(serial)
    }

    // A request for the list that never answers is let go: the next look can be sent, a first
    // look says the server did not answer, and a list already shown stays as it is. An answer
    // that still comes is no longer this request's (see onRequestFinished), and only its list
    // is taken, as any other news from the client is.
    LoadWatch {
        id: loadWatch
        ticket: root.loadTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.loadTicket) {
                return
            }
            if (!root.loaded) {
                root.failed = true
                root.failure = loadWatch.said
            }
            root.loadEnded()
        }
    }
    Component.onCompleted: take()
}
