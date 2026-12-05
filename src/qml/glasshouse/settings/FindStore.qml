import QtQuick
import ".."
import "../Plain.js" as Plain

// Where new titles come from, the language of downloads, and which files saved from streams go
// through the VPN.
//
// The server keeps all three in one record, the find preferences, though the screen shows them
// in two groups. `load()` asks for the whole record, and nothing can be changed until it is in.
//
// Movies, TV shows, Anime and the language are saved by one call that always sends all six
// add-on choices and the whole language object (the language object replaces what the server
// has). So each change sends the whole record as the server last gave it, with the one change
// made, and never anything rebuilt from what the controls show. Because of that:
//   - two such saves must never be out at once, or the second would put back what the first
//     changed. `recordBusy` is true while one is out, and a second is turned away.
//   - the store owns these saves, with one Ask for each of the four rows (movieSaving,
//     seriesSaving, animeSaving, languageSaving). A row binds to its own Ask's busy, slow,
//     done, error and retry() as to any Ask, and calls the store's sender, not run():
//         Setting { ask: store.movieSaving ... }
//         Select { busy: store.recordBusy; onPicked: function(wanted) { store.setRoute("movie", wanted) } }
//     "Saved" beside one row then means the whole record was saved. "Try again" goes through
//     the store too, so it waits its turn like any other change.
//   - the server saves the parts of the record one after another, so a failed save may have
//     saved some of it. After a failure the store asks for the record again, to show what is
//     true, and `recordProblems` holds words for the other three rows, which were sent too.
//
// The rule for files saved from streams is a field of the same record. Its own call sends that
// one field alone, but its answer is the whole record, like the others'. So it is saved by the
// store in the same way (streamsSaving) and counts in `recordBusy`: an answer that crossed
// another would otherwise put an old choice back on screen, and the next save would send it.
//
// Nor is the record asked for while a save is out: the answer could be older than the save.
// The ask waits for the save and goes after it.
Item {
    id: root
    visible: false

    // True while "Look now" (Check for new add-ons) is out; the part that owns it sets this.
    // The list of add-ons must not be asked for meanwhile: the client keeps only the newer of
    // the two answers, and the look's own would be thrown away.
    property bool lookBusy: false
    // The list of add-ons is asked for once, the first time, for the add-ons' own names, and
    // again only after it failed. A look needs no second ask: its answer is the fresh list.
    property bool catalogWanted: true

    property bool loaded: false                 // the first answer is in
    property bool failed: false                 // the first answer was a failure
    property string failure: ""
    property double loadTicket: 0
    property double catalogTicket: 0
    property bool loadAgain: false              // asked for again while a load or a save was out
    // How many saves have started, and how many had finished when the last load went out. A
    // load whose answer comes after a save that started after it may be older than that save.
    property int saveCount: 0
    property int settledCount: 0
    property int loadSentAt: 0
    // True while the record shown may be older than the last save, until a good answer to
    // asking for it again. A failed ask leaves it true, so nothing is built from the old record.
    property bool behind: false
    // That ask failed: the rows say so, with "Try again" (refresh()).
    property bool checkFailed: false
    property string checkFailure: ""
    readonly property string checkFailedWords: "Could not check what is saved, so changes are on hold."
    // Source switches that are out (SourcesStore). The server's answer to one is followed by a
    // fresh copy of this record, which the client fetches by itself, outside this store. So no
    // save of the record starts meanwhile, or that copy could be older than the save.
    property int switching: 0
    readonly property bool loading: loadTicket !== 0 && !loaded
    // How long a load of the record or of the list of add-ons is waited for. The app's requests
    // have no time limit of their own; a test shortens this.
    property int loadLimit: 60000
    // The list of add-ons was given up on: SourcesStore forgets the same ticket.
    signal catalogGaveUp(double ticket)
    // Loads, saves and source switches given up on whose answer may still come, as { ticket,
    // sentAt, save }: sentAt is how many saves had finished when it went out (a load) or was let
    // go of (a save or a switch). A late answer never asks for anything by itself; see lateAnswer().
    property var lost: []
    property var record: ({})                   // the saved choices, as the server last said them
    property var offered: ({})                  // the server's lists of add-ons, as it said them

    // ---- where new titles come from ----
    readonly property var kinds: ["movie", "series", "anime"]
    readonly property var kindWords: ({ movie: "movies", series: "TV shows", anime: "anime" })
    // Worked out on each change. For each kind: the choice in use (one of the option values) and
    // the options: "auto" (let Elixir choose), "suite" (Elixir's own sources, offered only when
    // one of them can find this kind), "manager:<id>" for each add-on, and "kept" for an add-on
    // that is chosen but cannot be offered any more, shown by name with what is wrong.
    property var route: ({ movie: "auto", series: "auto", anime: "auto" })
    property var routeOptions: ({ movie: [], series: [], anime: [] })
    property var routeNotes: ({ movie: "", series: "", anime: "" })     // a line under the row, or ""
    readonly property string autoWords: "Let Elixir choose (recommended)"
    readonly property string suiteWords: "Elixir's own sources"

    // ---- language of downloads ----
    // The server's starting choice is "off", so that is the one marked.
    readonly property var languageModeChoices: [
        { value: "off", label: "Any language (recommended)" },
        { value: "prefer", label: "Prefer these" },
        { value: "require_review", label: "Prefer these, hold back any of unknown language" }
    ]
    property string languageMode: "off"
    property var languageModeOptions: languageModeChoices
    readonly property var tickChoices: [
        { key: "movieEnglish", label: "Movies in English" },
        { key: "tvEnglish", label: "TV shows in English" },
        { key: "animeSubtitled", label: "Anime in Japanese with English subtitles" },
        { key: "animeDual", label: "Anime with Japanese and English audio" },
        { key: "animeDubbed", label: "Anime dubbed in English" }
    ]
    // Where each tick lives in the language object, and the value it stands for.
    readonly property var tickPlaces: ({
        movieEnglish: { rule: "movie", list: "audio", value: "en" },
        tvEnglish: { rule: "tv", list: "audio", value: "en" },
        animeSubtitled: { rule: "anime", list: "profiles", value: "ja_audio_en_subs" },
        animeDual: { rule: "anime", list: "profiles", value: "dual_audio" },
        animeDubbed: { rule: "anime", list: "profiles", value: "en_audio" }
    })
    // An empty list is shown as it is: unticked. (The classic screen drew it ticked.)
    property var ticks: ({ movieEnglish: false, tvEnglish: false, animeSubtitled: false, animeDual: false, animeDubbed: false })
    property int tickCount: 0
    // While either "Prefer" choice is in use, at least one box stays ticked: the one left is
    // named here and cannot be unticked.
    property string lockedTick: ""
    readonly property string keepOneWords: "Keep at least one ticked, or choose Any language."
    readonly property string tickFirstWords: "Tick at least one language first."
    function canUntick(key) { return key !== lockedTick }
    function canChooseMode(mode) { return String(mode) === "off" || tickCount > 0 }

    // ---- files saved from streams ----
    readonly property var streamChoices: [
        { value: "auto_http_only", label: "Unsecured links only (recommended)" },
        { value: "always_protected", label: "Every link" },
        { value: "direct_only", label: "None: unsecured links are refused" }
    ]
    property string streams: "auto_http_only"
    property var streamOptions: streamChoices

    // ---- saving the record ----
    readonly property string failWords: "Could not save."
    readonly property Item movieSaving: movieAsk
    readonly property Item seriesSaving: seriesAsk
    readonly property Item animeSaving: animeAsk
    readonly property Item languageSaving: languageAsk
    readonly property Item streamsSaving: streamsAsk
    readonly property bool saving: movieAsk.busy || seriesAsk.busy || animeAsk.busy || languageAsk.busy || streamsAsk.busy
    readonly property bool recordBusy: saving || behind || switching > 0
    // After a failed save of the record: for each of "movie", "series", "anime" and "language"
    // that was sent along but is not the row that was changed, words to show under it. The row
    // that was changed shows its own Ask's error. Emptied by the next save that works.
    property var recordProblems: ({ movie: "", series: "", anime: "", language: "" })
    readonly property string recordProblemWords: "The last change here or beside it was not saved. What is shown is what the server has."
    // The same after a save that got no answer: it may have been saved after all. Shown only
    // once a check sent after it has answered, since only then is the second sentence true.
    readonly property string recordUnknownWords: "No answer came for the last change here or beside it. What is shown is what the server has."
    property string unknownPart: ""             // the row whose save got no answer, until then

    // ---- reading the server ----
    function text(value) { return value === undefined || value === null ? "" : String(value) }
    function list(value) { return value && value.length !== undefined ? value : [] }
    function prefix(kind) { return kind === "movie" ? "movie" : (kind === "series" ? "series" : "anime") }
    function savedManager(kind) { return text(record[prefix(kind) + "ProviderId"]) }
    function savedSource(kind) { return text(record[prefix(kind) + "SourceProviderId"]) }
    function managers(kind) { return list(offered[prefix(kind) + "Providers"]) }
    function sources(kind) { return list(offered[prefix(kind) + "SourceProviders"]) }
    function find(items, id) {
        for (var i = 0; i < items.length; ++i) {
            if (text(items[i].providerId) === id) {
                return items[i]
            }
        }
        return null
    }
    function installedName(extensionId) {
        var installed = list(apiClient.extensionsInstalled)
        for (var i = 0; i < installed.length; ++i) {
            if (text(installed[i].extension_id) === extensionId) {
                return text(installed[i].name)
            }
        }
        return ""
    }
    // An add-on by its own name: the name it was given when set up, not the server's label,
    // which adds the program's code name in brackets.
    function nameOf(provider) {
        var name = text(provider.instanceName).trim()
        if (name === "") {
            name = text(provider.extensionName).trim()
        }
        if (name === "") {
            name = installedName(text(provider.extensionId))
        }
        if (name === "") {
            name = text(provider.label).replace(/\s*\([^)]*\)\s*$/, "").trim()
        }
        return name !== "" ? name : "An add-on"
    }

    // A choice the server still has saved but no longer offers. The server forgets a saved
    // add-on once it is removed or turned off, so what is left here is one that is installed
    // but cannot be used now (most often it still needs setting up). Each is shown by name,
    // with what is wrong, and stays chosen until the person picks something else.
    function keptOption(kind) {
        var id = savedSource(kind) !== "" ? savedSource(kind) : savedManager(kind)
        var known = find(list(offered.sourceSuiteProviders), id)
        for (var k = 0; known === null && k < kinds.length; ++k) {
            known = find(managers(kinds[k]), id)
        }
        if (known === null) {
            return { value: "kept", label: "The add-on chosen before (not installed)" }
        }
        var extensionId = text(known.extensionId)
        var catalogue = list(apiClient.extensionsInstalled)
        var why = "not working"
        if (catalogue.length > 0 && extensionId !== "" && installedName(extensionId) === "") {
            why = "not installed"
        } else if (known.enabled === false || known.extensionEnabled === false || known.instanceEnabled === false) {
            why = "turned off"
        }
        return { value: "kept", label: nameOf(known) + " (" + why + ")" }
    }

    function has(items, value) {
        for (var i = 0; i < items.length; ++i) {
            if (items[i].value === value) {
                return true
            }
        }
        return false
    }

    // Works out everything the rows show, once for each change.
    function work() {
        var nextRoute = ({}), nextOptions = ({}), nextNotes = ({})
        for (var k = 0; k < kinds.length; ++k) {
            var kind = kinds[k]
            var options = [{ value: "auto", label: autoWords }]
            if (sources(kind).length > 0) {
                options.push({ value: "suite", label: suiteWords })
            }
            var offers = managers(kind)
            for (var m = 0; m < offers.length; ++m) {
                var id = text(offers[m].providerId)
                if (id !== "") {
                    options.push({ value: "manager:" + id, label: nameOf(offers[m]) })
                }
            }
            // The same order of reading as the classic screen's: a saved source that is offered
            // first, then a saved add-on, then nothing saved.
            var source = savedSource(kind), manager = savedManager(kind), current = "auto"
            if (source !== "" && find(sources(kind), source) !== null) {
                current = "suite"
            } else if (manager !== "" && has(options, "manager:" + manager)) {
                current = "manager:" + manager
            } else if (source !== "" || manager !== "") {
                current = "kept"
                options.push(keptOption(kind))
            }
            nextRoute[kind] = current
            nextOptions[kind] = options
            nextNotes[kind] = options.length === 1 ? "No add-on can add new " + kindWords[kind] + " yet." : ""
        }
        route = nextRoute
        routeOptions = nextOptions
        routeNotes = nextNotes

        var language = record.languagePreference || ({})
        var mode = text(language.mode) !== "" ? text(language.mode) : "off"
        languageMode = mode
        languageModeOptions = has(languageModeChoices, mode) ? languageModeChoices
                            : languageModeChoices.concat([{ value: mode, label: "Set some other way" }])
        var nextTicks = ({}), count = 0, last = ""
        for (var t = 0; t < tickChoices.length; ++t) {
            var key = tickChoices[t].key
            var on = holds(language, key)
            nextTicks[key] = on
            if (on) {
                count += 1
                last = key
            }
        }
        ticks = nextTicks
        tickCount = count
        lockedTick = mode !== "off" && count === 1 ? last : ""

        var policy = text(record.streamHttpEgressPolicy) !== "" ? text(record.streamHttpEgressPolicy) : "auto_http_only"
        streams = policy
        streamOptions = has(streamChoices, policy) ? streamChoices
                      : streamChoices.concat([{ value: policy, label: "Set some other way" }])
    }
    function holds(language, key) {
        var place = tickPlaces[key]
        var rule = language[place.rule] || ({})
        var values = list(rule[place.list])
        for (var i = 0; i < values.length; ++i) {
            if (text(values[i]).toLowerCase() === place.value) {
                return true
            }
        }
        return false
    }

    function take() {
        var all = apiClient.mediaManagerPreferences || ({})
        record = all.preferences || ({})
        offered = all
        work()
    }

    // Asks for the record, and the first time for the list of installed add-ons too, whose names
    // it uses. Called whenever a part that shows the record comes back into sight. A failed list
    // of add-ons is not a failure of the load: names then come from the record alone, and the
    // list is asked for again next time.
    function load() {
        if (apiClient.authToken === "") {
            return
        }
        if (catalogWanted) {
            loadCatalogue()
        }
        loadRecord()
    }
    // The record alone: one at a time, and while a save is out, after it. The sources of
    // "Add-ons & sources" come in the same answer, so SourcesStore asks through here as well.
    function loadRecord() {
        if (apiClient.authToken === "" || loadTicket !== 0) {
            return
        }
        if (saving) {
            loadAgain = true
            return
        }
        send()
    }
    // The list of add-ons, for whoever needs it: one at a time, and never while a look is out.
    // Returns the ticket it is asked under, or 0 when it is not asked for.
    function loadCatalogue() {
        if (catalogTicket !== 0) {
            return catalogTicket
        }
        if (apiClient.authToken === "" || lookBusy) {
            return 0
        }
        catalogWanted = false
        var listed = apiClient.beginRequestTicket()
        catalogTicket = listed
        apiClient.fetchExtensionsCatalog()
        apiClient.endRequestTicket(listed)
        return listed
    }
    // Asks for the record again after a save that failed. If a load or a save is out, one more
    // follows it.
    function refresh() {
        if (loadTicket !== 0 || saving) {
            loadAgain = true
            return
        }
        send()
    }
    function send() {
        var opened = apiClient.beginRequestTicket()
        loadTicket = opened
        loadSentAt = settledCount
        apiClient.fetchManagerPreferences()
        apiClient.endRequestTicket(opened)
    }

    // ---- changes ----
    // Sends the whole record as the server last gave it, with `change` made: { kind, manager,
    // source } for one kind, or { language } for the whole language object.
    function sendRecord(change) {
        var manager = ({}), source = ({})
        for (var k = 0; k < kinds.length; ++k) {
            manager[kinds[k]] = savedManager(kinds[k])
            source[kinds[k]] = savedSource(kinds[k])
        }
        if (change.kind !== undefined) {
            manager[change.kind] = change.manager
            source[change.kind] = change.source
        }
        var language = change.language !== undefined ? change.language : copy(record.languagePreference || ({}))
        apiClient.updateManagerPreferences(manager.movie, manager.series, manager.anime,
                                           source.movie, source.series, source.anime, language)
    }
    function copy(value) { return JSON.parse(JSON.stringify(value)) }
    function askFor(part) {
        return part === "movie" ? movieAsk : part === "series" ? seriesAsk : part === "anime" ? animeAsk
             : part === "streams" ? streamsAsk : languageAsk
    }
    function save(part, send) {
        if (!loaded || recordBusy || typeof send !== "function") {
            return false
        }
        var ask = askFor(part)
        if (!ask.run(send)) {
            return false
        }
        ask.sentUnder = ask.ticket
        saveCount += 1
        return true
    }

    // What is sent for each choice is what the classic screen sent: Elixir's own sources clears the
    // add-on and names the source that is saved, or else the first one on offer; an add-on
    // clears the source; letting Elixir choose clears both. Picking the choice in use, or the
    // kept one, sends nothing. Returns whether it was sent.
    function setRoute(kind, value) {
        var wanted = String(value)
        if (kinds.indexOf(kind) < 0 || wanted === route[kind] || wanted === "kept") {
            return false
        }
        return save(kind, function() {
            if (wanted === "suite") {
                var saved = savedSource(kind)
                var offers = sources(kind)
                var backing = find(offers, saved) !== null ? saved : (offers.length > 0 ? text(offers[0].providerId) : "")
                root.sendRecord({ kind: kind, manager: "", source: backing })
            } else if (wanted.indexOf("manager:") === 0) {
                root.sendRecord({ kind: kind, manager: wanted.substring(8), source: "" })
            } else {
                root.sendRecord({ kind: kind, manager: "", source: "" })
            }
        })
    }
    // The language object goes back whole, as last given, with the one change. Holding back
    // downloads of unknown language is the server's unknownLanguage field: set with that choice,
    // and put back to the server's usual value when leaving it, as the classic screen did.
    function setLanguageMode(mode) {
        var wanted = String(mode)
        if (wanted === languageMode || !canChooseMode(wanted)) {
            return false
        }
        return save("language", function() {
            var language = root.copy(root.record.languagePreference || ({}))
            language.mode = wanted
            if (wanted === "require_review") {
                language.unknownLanguage = "require_review"
            } else if (String(language.unknownLanguage || "") === "require_review" || language.unknownLanguage === undefined) {
                language.unknownLanguage = "allow_lower_priority"
            }
            root.sendRecord({ language: language })
        })
    }
    // Adds or takes away one value; any other value the server has in that list stays.
    function setTick(key, on) {
        var place = tickPlaces[key]
        if (place === undefined || (on === true) === (ticks[key] === true) || (on !== true && !canUntick(key))) {
            return false
        }
        return save("language", function() {
            var language = root.copy(root.record.languagePreference || ({}))
            var rule = language[place.rule] || ({})
            var values = root.list(rule[place.list]).filter(function(one) { return root.text(one).toLowerCase() !== place.value })
            if (on === true) {
                values.push(place.value)
            }
            rule[place.list] = values
            language[place.rule] = rule
            root.sendRecord({ language: language })
        })
    }

    // The streams rule. It sends the one field, saved by the store like the rest of the record.
    // Picking the choice in use sends nothing. Returns whether it was sent.
    function setStreams(policy) {
        var wanted = String(policy)
        if (wanted === streams) {
            return false
        }
        return save("streams", function() { apiClient.updateStreamHttpEgressPolicy(wanted) })
    }

    // What to say about a save that failed: the server's reasons this store knows, in plain
    // words; any other reason after `fallback`, as an Ask says it. "" for a save that was
    // dropped by a sign-out or a change of server.
    function plainFailure(result, fallback) {
        var lead = fallback !== undefined ? String(fallback) : failWords
        if (result && result.cancelled === true) {
            return ""
        }
        var said = Plain.firstMessage(result)
        if (/not a valid manager/i.test(said)) {
            return lead + " That add-on cannot add titles of this kind right now."
        }
        if (/not a valid acquisition source/i.test(said)) {
            return lead + " Elixir's own sources cannot find titles of this kind right now."
        }
        if (/invalid provider id/i.test(said)) {
            return lead + " That add-on was not recognised."
        }
        if (/languagePreference/i.test(said)) {
            return lead + " The server did not accept these languages."
        }
        if (/egress policy|streamHttpEgressPolicy/i.test(said)) {
            return lead + " The server did not accept that choice."
        }
        var why = Plain.reason(said)
        return why === "" ? lead : lead + " " + why
    }

    // The streams rule is sent alone, so a failure of it touches no other row.
    function saved(part, ok, result, ticket) {
        settledCount = saveCount
        var gaveUp = !ok && result && result.gaveUp === true
        if (ok) {
            take()
            if (part !== "streams") {
                recordProblems = ({ movie: "", series: "", anime: "", language: "" })
            }
        } else if (gaveUp) {
            // It may still happen. Every row of the record holds until a check sent now answers
            // well; one that fails or gets no answer says changes are on hold, with "Try again".
            if (part !== "streams") {
                recordProblems = ({ movie: "", series: "", anime: "", language: "" })
                unknownPart = part
            }
            markBehind()
            letGo(ticket, true)
        } else if (!(result && result.cancelled === true)) {
            if (part !== "streams") {
                recordProblems = problemsBeside(part, recordProblemWords)
                loadAgain = true
            }
        }
        // A load asked for while the save was out goes now, and after a failure the record is
        // asked for again, as part of it may have been saved.
        if (loadAgain && loadTicket === 0) {
            loadAgain = false
            refresh()
        }
    }
    function problemsBeside(part, words) {
        var problems = ({})
        var parts = ["movie", "series", "anime", "language"]
        for (var i = 0; i < parts.length; ++i) {
            problems[parts[i]] = parts[i] === part ? "" : words
        }
        return problems
    }
    component RecordAsk: Ask {
        id: one
        property string part: ""
        property double sentUnder: 0            // the ticket of the save out now, kept past a give-up
        failWords: root.failWords
        explain: function(result) { return root.plainFailure(result, root.failWords) }
        // "Try again" waits its turn behind any other save, and builds the change again from
        // the record as it now is.
        canRetry: !root.recordBusy
        retryVia: function() { return one.again !== null && root.save(one.part, one.again) }
        onFinished: function(ok, result) {
            var ticket = one.sentUnder
            one.sentUnder = 0
            root.saved(one.part, ok, result, ticket)
        }
    }
    RecordAsk { id: movieAsk; part: "movie" }
    RecordAsk { id: seriesAsk; part: "series" }
    RecordAsk { id: animeAsk; part: "anime" }
    RecordAsk { id: languageAsk; part: "language" }
    RecordAsk { id: streamsAsk; part: "streams" }

    Connections {
        target: apiClient
        function onMediaManagerPreferencesChanged() {
            root.take()
        }
        function onExtensionsCatalogChanged() {
            root.work()
        }
        function onRequestFinished(ticket, ok, result) {
            if (root.catalogTicket !== 0 && ticket === root.catalogTicket) {
                root.catalogTicket = 0
                if (!ok) {
                    root.catalogWanted = true
                }
                return
            }
            if (root.lateAnswer(ticket, ok)) {
                return
            }
            if (root.loadTicket === 0 || ticket !== root.loadTicket) {
                return
            }
            var failures = result.failures || []
            root.loadEnded(ok, failures.length > 0 ? String(failures[0].message || "") : "", result.cancelled === true)
        }
    }
    // How a load of the record ended: answered, failed, dropped by a sign-out, or given up on.
    function loadEnded(ok, message, cancelled) {
        loadTicket = 0
        // A save finished after this load went out: the answer may be older than the save.
        var stale = settledCount > loadSentAt
        if (ok) {
            take()
            loaded = true
            failed = false
            failure = ""
            checkFailed = false
            checkFailure = ""
        } else if (!loaded && !cancelled) {
            failed = true
            failure = message
        }
        // Only a good answer can show the record is up to date.
        behind = ok ? stale : (behind || stale)
        if (ok && !behind && unknownPart !== "") {
            recordProblems = problemsBeside(unknownPart, recordUnknownWords)
            unknownPart = ""
        }
        if (!ok && behind && !cancelled) {
            checkFailed = true
            checkFailure = message
        }
        if (loadAgain || stale) {
            loadAgain = false
            refresh()
        }
    }
    // Remembers a request given up on whose answer may still come.
    function letGo(ticket, save) {
        if (ticket !== 0) {
            lost = lost.concat([{ ticket: ticket, sentAt: save ? settledCount : loadSentAt, save: save }])
        }
    }
    // The answer to a request given up on. The client has already shown any record it brought,
    // which is the server's own. It never asks for anything: when a save has finished since it
    // went out, or a lost save ended without bringing the record, the record is marked behind,
    // and the next look (a part coming into sight, or "Try again") asks again. Returns whether
    // the ticket was one of these.
    function lateAnswer(ticket, ok) {
        for (var i = 0; i < lost.length; ++i) {
            if (lost[i].ticket === ticket) {
                var one = lost[i]
                lost = lost.filter(function(other) { return other.ticket !== ticket })
                if (!loaded) {
                    // No save can have been made before the first answer.
                    if (ok) {
                        take()
                        loaded = true
                        failed = false
                        failure = ""
                    }
                } else if (settledCount > one.sentAt || (!ok && one.save)) {
                    heldBack()
                }
                return true
            }
        }
        return false
    }
    // The record may have changed by a way this store did not see the end of (a save or a
    // source switch given up on). Nothing is changed until it is asked for again, and a load
    // already out counts as older than that change.
    function markBehind() {
        saveCount += 1
        settledCount = saveCount
        behind = true
        refresh()
    }
    // The record shown may be older than what the server has, learnt from a late answer. Nothing
    // is asked: a load out now, or the one after a save out now, says what is true; otherwise
    // the rows say changes are on hold, with "Try again".
    function heldBack() {
        behind = true
        if (saving) {
            loadAgain = true
        } else if (loadTicket === 0) {
            checkFailed = true
            checkFailure = ""
        }
    }
    LoadWatch {
        id: loadWatch
        ticket: root.loadTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.loadTicket) {
                return
            }
            root.letGo(ticket, false)
            // A later load that gets no answer changes nothing shown: the rows keep what they
            // have, unless the record was already behind, when the rows say it could not check.
            root.loadEnded(false, loadWatch.said, false)
        }
    }
    LoadWatch {
        ticket: root.catalogTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.catalogTicket) {
                return
            }
            // Names then come from the record alone, and the list is asked for again next time.
            root.catalogTicket = 0
            root.catalogWanted = true
            root.catalogGaveUp(ticket)
        }
    }
    Component.onCompleted: take()
}
