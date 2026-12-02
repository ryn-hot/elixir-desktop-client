import QtQuick
import Elixir 1.0
import ".."
import "../Plain.js" as Plain

// What the "Add-ons & sources" group shows about the places the person's add-ons look for
// movies and shows. An add-on is a thing you install; a source is a place inside it that finds
// titles.
//
// Two things are asked for, each with its own load:
//   load()          the sources and how each is doing. The server keeps this list with the
//                   choices of "Where new titles come from" (GET /api/v1/find/preferences, the
//                   same answer FindStore reads), not in the add-on catalogue. One cheap request:
//                   the page asks for it when Settings opens, for the group's own line.
//   loadLastLook()  when Elixir last looked for new add-ons (the add-on catalogue). The group
//                   asks for it when it is opened; the catalogue is heavier for the server.
// When the page hands over `find` (the FindStore), both are asked through it, so that one
// request of each kind goes out however many parts want it; `loaded` and `failed` then follow
// the record's. Without it (a test of this store alone) the store asks by itself.
//
// A person's actions belong to the row's own Ask:
//     switching.run(function() { store.setSourceOn(source.instanceId, wanted, switching.ticket) })
//     looking.run(function() { store.lookForAddOns() })
// The row tells the store when its switch's Ask finishes (switchFinished), so that a switch the
// Ask gave up on is counted down too, and tells it of the look's answer (lookAnswered).
//
// Nothing here polls. The time words ("Last looked 5 minutes ago") are worked out again each
// time `active` turns true, and on every answer.
Item {
    id: root
    visible: false

    // The store that owns the record the sources come in (where new titles come from), handed
    // over by the page, so that the record is asked for by one of the two and not by both.
    property Item find: null

    // The page sets this while the group is in sight.
    property bool active: false
    onActiveChanged: if (active) take()

    // ---- the sources ----
    property bool loaded: false                 // the first answer is in
    property bool failed: false                 // the first answer was a failure
    property string failure: ""                 // the server's own words about that failure
    property double loadTicket: 0
    readonly property bool loading: find !== null ? find.loading === true : loadTicket !== 0 && !loaded

    readonly property string loadingWords: "Loading your sources…"
    readonly property string failedWords: "Could not load your sources."
    readonly property string emptyWords: "No sources yet. Add-ons you install can add some."
    readonly property string switchOnFailWords: "Could not turn this source on."
    readonly property string switchOffFailWords: "Could not turn this source off."
    // The line under the list for anyone but the person who runs the server, whose switches
    // only show how each source is.
    readonly property string ownerOnlyWords: "Only the person who runs this server can change this."

    // One row per source, by name. Every field is ready to show:
    //   id          the server's id for the source; the row's key
    //   instanceId  what setSourceOn() takes
    //   name        the source's name
    //   addOn       the add-on it is part of, or "" when that is the same as the name
    //   finds       what it finds: "Finds downloads of movies, TV shows and anime"
    //   parts       its parts, when it has any: "4 of 5 parts working"; "" otherwise
    //   isOn        whether it is on
    //   working     on, and the server says it works
    //   condition   "working" | "off" | "problem" | "unchecked"
    //   tone        for a status word: good | quiet | attention
    //   stateWords  a few words for that state: "Working", "Off", "Needs an account", ...
    //   problem     what is wrong in a plain sentence; "" when nothing is
    //   detail      the server's own words, when they say more than `problem` does; else "".
    //               Not for the line's main words: at most a small grey line under it.
    //   canSwitch   whether the switch can change it (see `switchWhy` when it cannot)
    //   switchWhy   why the switch cannot change it; "" when it can
    KeyedListModel {
        id: list
        keyFields: ["id"]
        fields: ["id", "instanceId", "extensionId", "name", "addOn", "finds", "parts", "isOn", "working",
            "condition", "tone", "stateWords", "problem", "detail", "canSwitch", "switchWhy"]
    }
    readonly property alias sources: list
    property int count: 0                       // every source, on or off
    property int switchedOnCount: 0     
    property int workingCount: 0
    property int problemCount: 0                // on, and not working for a known reason
    readonly property bool isEmpty: loaded && count === 0

    // The group's line in the list of groups, and the word beside it. Both are "" until the
    // first answer, so the page shows the group's own summary meanwhile.
    property string summaryWords: ""            // "3 sources working", "No sources yet", ...
    property var status: ({ word: "", tone: "good" })

    property var providers: []                  // what the server last said, as it said it

    // ---- when Elixir last looked for new add-ons ----
    property bool lookLoaded: false
    property bool lookFailed: false
    property string lookFailure: ""
    property double lookTicket: 0
    readonly property bool lookLoading: lookTicket !== 0 && !lookLoaded

    readonly property string lookFailWords: "Could not look for new add-ons."
    readonly property string lookUnknownWords: "Could not find out when Elixir last looked."
    // The server refused to say: the person is not the one who runs it, or it needs setting up.
    readonly property bool lookRefused: lookFailed && Plain.refusal(lookFailure) !== ""
    // The line for a failed first ask: the refusal itself, or the "Could not" words. "" when
    // that ask did not fail.
    readonly property string lookFailedLine: !lookFailed ? "" : lookRefused ? Plain.reason(lookFailure) : lookUnknownWords
    // A look can take a while: the server waits up to 10 seconds for each add-on list.
    readonly property int lookPatience: 45000
    readonly property string lookStillGoing: "Still looking. This can take a minute."

    property bool hasLists: true                // false: the server has no add-on lists to look in
    property string lastLookWords: ""           // "Last looked 5 minutes ago", "Never looked", ...
    property bool lastLookFailed: false         // the most recent look did not reach the lists
    property string lastLookProblem: ""         // that, in a plain sentence
    property string lastLookDetail: ""          // the server's own words about it (an address and a time)

    // Swapped by tests; the time now, in milliseconds.
    property var clock: function() { return Date.now() }

    // ---- asking ----

    // Asks for the sources: when Settings opens, and again whenever the group comes back into
    // sight. One request at a time, and nothing when signed out.
    function load() {
        if (find !== null) {
            find.loadRecord()
            return
        }
        if (loadTicket !== 0 || apiClient.authToken === "") {
            return
        }
        var opened = apiClient.beginRequestTicket()
        loadTicket = opened
        apiClient.fetchManagerPreferences()
        apiClient.endRequestTicket(opened)
    }

    // Asks when Elixir last looked for new add-ons: when the group is opened. One at a time.
    // Do not ask while the row's own look is out: the client keeps only the newest of the two
    // answers, and this one would show the list from before the look.
    function loadLastLook() {
        if (lookTicket !== 0 || apiClient.authToken === "") {
            return
        }
        if (find !== null) {
            // One list of add-ons at a time, shared with the find store, and none during a look.
            lookTicket = find.loadCatalogue()
            return
        }
        var opened = apiClient.beginRequestTicket()
        lookTicket = opened
        apiClient.fetchExtensionsCatalog()
        apiClient.endRequestTicket(opened)
    }

    // Turns one source on or off: that source only, never the rest of its add-on. The answer
    // names the source but not how it is doing now, so the client asks for the sources again
    // by itself once it is in (ApiClient::setExtensionInstanceEnabled), under the same ticket:
    // when the row's Ask is done the list already shows the truth.
    // Turning a source on can be refused when it needs an account or a key; see plainRefusal().
    //
    // That fresh copy is the whole record FindStore saves. So a switch takes its turn with the
    // record's saves: none is sent while a save is out (`switchHeld`), and while one is out,
    // under `ticket` (the row's Ask's), the find store starts no save. Returns whether it was sent.
    function setSourceOn(instanceId, on, ticket) {
        if (switchHeld) {
            return false
        }
        var held = Number(ticket || 0)
        if (held !== 0 && switchTickets.indexOf(held) < 0) {
            switchTickets = switchTickets.concat([held])
            if (find !== null) {
                find.switching += 1
            }
        }
        apiClient.setExtensionInstanceEnabled(String(instanceId), on === true)
        return true
    }
    // True while a save of the record is out: no switch may start.
    readonly property bool switchHeld: find !== null && find.saving === true
    property var switchTickets: []              // the tickets of switches that are out
    // A switch is over: its ticket was answered, or its row's Ask gave up waiting (`gaveUp`).
    // Either way may come first; the switch is counted down once.
    function switchFinished(ticket, gaveUp) {
        var at = switchTickets.indexOf(ticket)
        if (at < 0) {
            return false
        }
        switchTickets = switchTickets.filter(function(one) { return one !== ticket })
        if (find !== null) {
            find.switching = Math.max(0, find.switching - 1)
            if (gaveUp === true) {
                // The switch may still happen, and its fresh copy of the record still come:
                // nothing is built from the record shown until it is asked for again. Its late
                // answer is the find store's to take, and asks for nothing.
                find.markBehind()
                find.letGo(ticket, true)
            } else if (find.loadTicket !== 0) {
                // A load of the record that went out during the switch may be older than its
                // fresh copy; the record is asked for again after it.
                find.loadAgain = true
            }
        }
        return true
    }
    // Looks again for new and updated add-ons. The answer is the fresh catalogue, with the
    // times of the look; it is a success even when every list failed, so after it the row shows
    // `lastLookProblem` rather than a plain "Done" when `lastLookFailed` is true.
    function lookForAddOns() {
        apiClient.refreshExtensionsCatalog()
    }

    // ---- turning what the server says into words ----

    function field(item, camel, snake) {
        if (!item) {
            return undefined
        }
        var found = item[camel]
        return found === undefined || found === null ? item[snake] : found
    }
    function text(item, camel, snake) {
        var found = field(item, camel, snake)
        return found === undefined || found === null ? "" : String(found).trim()
    }
    function plural(count, one, many) { return count + " " + (count === 1 ? one : many) }
    function joinWords(words) {
        if (words.length <= 1) {
            return words.join("")
        }
        return words.slice(0, -1).join(", ") + " and " + words[words.length - 1]
    }

    // What a source finds. A capability of acquisition.stream_candidate_provider finds streams;
    // acquisition.candidate_provider finds downloads.
    function findsWords(provider) {
        var streams = text(provider, "capability", "capability") === "acquisition.stream_candidate_provider"
        var kinds = field(provider, "mediaTypes", "media_types") || []
        var names = { movie: "movies", series: "TV shows", anime: "anime" }
        var words = []
        var order = ["movie", "series", "anime"]
        for (var i = 0; i < order.length; ++i) {
            if (kinds.indexOf(order[i]) >= 0) {
                words.push(names[order[i]])
            }
        }
        var what = streams ? "Finds streams" : "Finds downloads"
        return words.length > 0 ? what + " of " + joinWords(words) : what
    }

    // A part's own state, as the server reports it (discovery.rs source_suite_module_health_state):
    // healthy, degraded, missing_account, unsupported, unhealthy, unknown, disabled.
    readonly property var partWords: ({
        "healthy": "Working",
        "degraded": "Having trouble",
        "missing_account": "Needs an account",
        "unsupported": "Not supported",
        "unhealthy": "Not working",
        "unknown": "Not checked yet",
        "disabled": "Off"
    })
    function partState(module) {
        var code = text(module, "healthState", "health_state").toLowerCase()
        return partWords[code] !== undefined ? partWords[code] : "Not known"
    }
    // "4 of 5 parts working", and what the others need when it is the same for all of them.
    // Parts that are off are left out of the count.
    function partsWords(provider) {
        var modules = field(provider, "sourceModules", "source_modules") || []
        var used = 0, working = 0
        var needs = ({})
        var needKinds = []
        for (var i = 0; i < modules.length; ++i) {
            var state = text(modules[i], "healthState", "health_state").toLowerCase()
            if (field(modules[i], "enabled", "enabled") !== true) {
                continue
            }
            used += 1
            if (state === "healthy") {
                working += 1
            } else {
                var words = partState(modules[i])
                if (needs[words] === undefined) {
                    needs[words] = true
                    needKinds.push(words)
                }
            }
        }
        if (used === 0) {
            return ""
        }
        if (working === used) {
            return used === 1 ? "1 part, working" : "All " + used + " parts working"
        }
        var line = working + " of " + plural(used, "part", "parts") + " working"
        return needKinds.length === 1 ? line + "; the others: " + needKinds[0].toLowerCase() : line
    }

    // Why a source is not working, in plain words. The server says it in lastError, in its own
    // English (discovery.rs source_suite_provider_last_error), and in healthState, one of
    // healthy, degraded, unhealthy, unknown. Every message it can send is matched here:
    //   "Extension disabled."                             its add-on is off
    //   "Instance disabled."                              the source itself is off
    //   "Provider does not expose the search action."     it cannot search
    //   "Provider endpoint is not configured."            not set up
    //   "Missing required secrets: <names>."              needs an account or a key
    //   "Provider health is unhealthy." / "...degraded."  by health
    //   anything else is the server's last check, said by health, with its words as detail.
    // Returns { state, tone, stateWords, problem, detail }.
    function judge(provider, on, addOnOn) {
        var health = text(provider, "healthState", "health_state").toLowerCase()
        var said = text(provider, "lastError", "last_error")
        var lower = said.toLowerCase()
        function verdict(state, tone, stateWords, problem, detail) {
            return { state: state, tone: tone, stateWords: stateWords, problem: problem, detail: detail || "" }
        }
        if (!addOnOn) {
            return verdict("off", "quiet", "Off", "Its add-on is turned off.", "")
        }
        if (!on) {
            return verdict("off", "quiet", "Off", "", "")
        }
        if (lower.indexOf("missing required secrets") === 0) {
            return verdict("problem", "attention", "Needs an account",
                           "It needs an account or a key before it can look for anything.", "")
        }
        if (lower.indexOf("provider endpoint is not configured") === 0) {
            return verdict("problem", "attention", "Not set up", "It is not set up yet.", "")
        }
        if (lower.indexOf("provider does not expose the search action") === 0) {
            return verdict("problem", "attention", "Cannot search", "This source cannot search for titles.", "")
        }
        var generic = lower.indexOf("provider health is ") === 0
        var detail = generic ? "" : said
        if (health === "healthy" && said === "") {
            return verdict("working", "good", "Working", "", "")
        }
        if (health === "degraded") {
            return verdict("problem", "attention", "Having trouble", "It is having trouble finding titles.", detail)
        }
        if (health === "unhealthy") {
            return verdict("problem", "attention", "Not working", "It is not working right now.", detail)
        }
        // The server's words here are about something else (an account saved but not checked),
        // and would read as if they contradict "not checked yet".
        if (health === "unknown" || health === "") {
            return verdict("unchecked", "quiet", "Not checked yet", "Elixir has not checked it yet.", "")
        }
        // A health the server did not have when this was written.
        return verdict("problem", "attention", "Not known", "Elixir cannot tell whether it is working.", said)
    }

    function nameOf(provider) {
        var instance = text(provider, "instanceName", "instance_name")
        var addOn = text(provider, "extensionName", "extension_name")
        if (instance !== "" && instance.toLowerCase() !== "default") {
            return instance
        }
        return addOn !== "" ? addOn : "Source"
    }

    function rowFor(provider) {
        var addOnOn = field(provider, "extensionEnabled", "extension_enabled") !== false
        var on = field(provider, "enabled", "enabled") === true
        var verdict = judge(provider, on, addOnOn)
        var name = nameOf(provider)
        var addOn = text(provider, "extensionName", "extension_name")
        var instanceId = text(provider, "instanceId", "instance_id")
        var why = ""
        if (!addOnOn) {
            // Turning the add-on on would turn on every source in it, and a store add-on can
            // only be turned on through the store, so the switch leaves it to "Manage add-ons…".
            why = "Turn its add-on on in Manage add-ons first."
        } else if (instanceId === "") {
            why = "This source cannot be turned off here."
        }
        return {
            id: text(provider, "providerId", "provider_id") || instanceId || name,
            instanceId: instanceId,
            extensionId: text(provider, "extensionId", "extension_id"),
            name: name,
            addOn: addOn.toLowerCase() === name.toLowerCase() ? "" : addOn,
            finds: findsWords(provider),
            parts: partsWords(provider),
            isOn: on,
            working: verdict.state === "working",
            condition: verdict.state,
            tone: verdict.tone,
            stateWords: verdict.stateWords,
            problem: verdict.problem,
            detail: verdict.detail,
            canSwitch: why === "",
            switchWhy: why
        }
    }

    // Plain words for a refused switch, from the server's message, for the row to show after
    // its Ask's own when it is not "". The server answers "missing required secrets:
    // instance:<id>:<key>" (400), "instance not found" (404), or a database error.
    function plainRefusal(result) {
        var failures = result && result.failures ? result.failures : []
        var said = failures.length > 0 ? String(failures[0].message || "").toLowerCase() : ""
        if (said.indexOf("missing required secrets") >= 0) {
            return "It needs an account or a key first. Add it in Manage add-ons."
        }
        if (said.indexOf("instance not found") >= 0) {
            return "This source is no longer there."
        }
        return ""
    }

    // "5 minutes ago", from a time the server sent.
    function agoWords(iso) {
        var then = Date.parse(iso)
        if (isNaN(then)) {
            return ""
        }
        var seconds = Math.max(0, (root.clock() - then) / 1000)
        var minutes = Math.floor(seconds / 60)
        var hours = Math.floor(minutes / 60)
        var days = Math.floor(hours / 24)
        if (minutes < 1) {
            return "just now"
        }
        if (minutes < 60) {
            return plural(minutes, "minute", "minutes") + " ago"
        }
        if (hours < 24) {
            return plural(hours, "hour", "hours") + " ago"
        }
        if (days < 2) {
            return "yesterday"
        }
        if (days < 30) {
            return days + " days ago"
        }
        return "on " + Qt.formatDate(new Date(then), "d MMMM yyyy")
    }

    // Works out every word from what the server last said. Once per change.
    function take() {
        var said = (apiClient.mediaManagerPreferences || ({}))
        providers = field(said, "sourceSuiteProviders", "source_suite_providers") || []
        var rows = []
        var on = 0, working = 0, problems = 0
        for (var i = 0; i < providers.length; ++i) {
            var row = rowFor(providers[i])
            rows.push(row)
            on += row.isOn ? 1 : 0
            working += row.working ? 1 : 0
            problems += row.condition === "problem" ? 1 : 0
        }
        rows.sort(function(a, b) {
            var left = a.name.toLowerCase(), right = b.name.toLowerCase()
            return left < right ? -1 : left > right ? 1 : (a.id < b.id ? -1 : a.id > b.id ? 1 : 0)
        })
        list.setItems(rows)
        count = rows.length
        switchedOnCount = on
        workingCount = working
        problemCount = problems
        // Nothing is said before this visit's own first answer: what the client holds may be
        // from before a sign-out or from another server.
        if (!loaded) {
            summaryWords = ""
            status = ({ word: "", tone: "good" })
        } else if (rows.length === 0) {
            summaryWords = "No sources yet"
            status = ({ word: "", tone: "good" })
        } else if (on === 0) {
            summaryWords = rows.length === 1 ? "Your source is off" : "All sources are off"
            status = ({ word: "Off", tone: "quiet" })
        } else {
            summaryWords = working === 0 ? "No sources working" : plural(working, "source", "sources") + " working"
            status = problems > 0 ? ({ word: "Needs you", tone: "attention" }) : ({ word: "", tone: "good" })
        }
        takeLook()
    }

    // The times of the last look. last_refreshed_at is the last try, last_refresh_success_at
    // the last one that reached at least one list; the server keeps its last failure across
    // later good looks, so a failure counts only when no good look came after the last try.
    // With no lists set up the server sends no times at all and does not look.
    function takeLook() {
        if (!lookLoaded) {
            return
        }
        var tried = String(apiClient.extensionsLastRefreshedAt || "")
        var worked = String(apiClient.extensionsLastRefreshSuccessAt || "")
        hasLists = tried !== ""
        if (!hasLists) {
            lastLookWords = "This server has no add-on lists to look in."
            lastLookFailed = false
        } else {
            lastLookWords = worked !== "" ? "Last looked " + agoWords(worked) : "Never looked"
            var triedAt = Date.parse(tried), workedAt = Date.parse(worked)
            lastLookFailed = worked === "" || (!isNaN(triedAt) && !isNaN(workedAt) && triedAt > workedAt)
        }
        lastLookProblem = lastLookFailed ? "The last look " + agoWords(tried) + " could not reach the add-on list." : ""
        lastLookDetail = lastLookFailed ? String(apiClient.extensionsLastRefreshError || "") : ""
    }

    // With `find`, the first answer and a failed first answer are the record's.
    function follow() {
        if (find === null) {
            return
        }
        if (find.loaded) {
            failed = false
            failure = ""
            if (!loaded) {
                loaded = true
                take()
            }
        } else if (find.failed && !loaded) {
            failed = true
            failure = String(find.failure || "")
        }
    }
    onFindChanged: follow()
    Connections {
        target: root.find
        ignoreUnknownSignals: true
        function onLoadedChanged() { root.follow() }
        function onFailedChanged() { root.follow() }
        function onFailureChanged() { root.follow() }
    }

    Connections {
        target: apiClient
        function onMediaManagerPreferencesChanged() { root.take() }
        // A catalogue answer, ours or the row's look: either says what is true now.
        function onExtensionsLastRefreshedAtChanged() { root.lookAnswered() }
        function onExtensionsLastRefreshSuccessAtChanged() { root.lookAnswered() }
        function onExtensionsLastRefreshErrorChanged() { root.lookAnswered() }
        function onRequestFinished(ticket, ok, result) {
            root.switchFinished(ticket, false)
            var failures = result.failures || []
            var message = failures.length > 0 ? String(failures[0].message || "") : ""
            if (root.loadTicket !== 0 && ticket === root.loadTicket) {
                root.loadEnded(ok, message, result.cancelled === true)
            } else if (root.lookTicket !== 0 && ticket === root.lookTicket) {
                root.lookEnded(ok, message, result.cancelled === true)
            } else if (root.lostLoads.indexOf(ticket) >= 0) {
                // A load given up on answered after all: the client has shown what it brought.
                root.lostLoads = root.lostLoads.filter(function(one) { return one !== ticket })
                if (ok) {
                    root.loadEnded(true, "", false)
                }
            } else if (root.lostLooks.indexOf(ticket) >= 0) {
                root.lostLooks = root.lostLooks.filter(function(one) { return one !== ticket })
                if (ok) {
                    root.lookAnswered()
                }
            }
        }
    }
    // How the store's own load ended (without `find`).
    function loadEnded(ok, message, cancelled) {
        loadTicket = 0
        if (ok) {
            loaded = true
            failed = false
            failure = ""
            take()
        } else if (!loaded && !cancelled) {
            failed = true
            failure = message
        }
    }
    // How the ask for when Elixir last looked ended. A failure counts only when nothing was
    // known: otherwise the row keeps what it had.
    function lookEnded(ok, message, cancelled) {
        lookTicket = 0
        if (ok) {
            lookAnswered()
        } else if (!lookLoaded && !cancelled) {
            lookFailed = true
            lookFailure = message
        }
    }
    // A catalogue answer this store knows of, its own or the row's look: the times the client
    // holds are what the server said, even when none of them changed.
    function lookAnswered() {
        lookLoaded = true
        lookFailed = false
        lookFailure = ""
        takeLook()
    }

    // How long the sources and the times of the last look are waited for. The app's requests
    // have no time limit of their own; a test shortens this. With `find`, its watches are used.
    property int loadLimit: 60000
    property var lostLoads: []                  // own loads given up on, whose answer may still come
    property var lostLooks: []                  // the same for the times of the last look
    function lookGaveUp(ticket, said) {
        lostLooks = lostLooks.concat([ticket])
        lookEnded(false, said, false)
    }
    LoadWatch {
        id: loadWatch
        ticket: root.find === null ? root.loadTicket : 0
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.loadTicket) {
                return
            }
            root.lostLoads = root.lostLoads.concat([ticket])
            root.loadEnded(false, loadWatch.said, false)
        }
    }
    // The times come with the list of add-ons. An answer after a give-up is still taken: the
    // client tells of the times by itself.
    LoadWatch {
        id: lookWatch
        ticket: root.find === null ? root.lookTicket : 0
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket === root.lookTicket) {
                root.lookGaveUp(ticket, lookWatch.said)
            }
        }
    }
    Connections {
        target: root.find
        ignoreUnknownSignals: true
        function onCatalogGaveUp(ticket) {
            if (root.lookTicket !== 0 && ticket === root.lookTicket) {
                root.lookGaveUp(ticket, lookWatch.said)
            }
        }
    }
    Component.onCompleted: take()
}
