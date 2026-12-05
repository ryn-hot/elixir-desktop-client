import QtQuick
import Elixir 1.0
import "../settings" as Settings
import "../Plain.js" as Plain

// The search of Find & Add, and everything a result's row needs: the words typed, the kind, the
// "Search in" picks of each kind, the search's states and their words, the results as rows, who
// found each one, where it stands in Downloads, its buttons, and the plain sender of "Add".
//
// The page sets `active` (true while it is in sight) and hands in two stores it keeps: `find`, the
// Settings store of where new titles come from (its `route` says where an add goes), and
// `downloads`, a Downloads store with `active: false` (it asks for nothing and takes the lists the
// frame fetches, so a result's pill and sentence are the very ones Downloads shows).
//
// The client's ways this store is built around:
//   - The search result tells of a change only when it differs, and another search can replace
//     it before a ticket ends. So the store takes it only when its own newest search's ticket
//     ends, and only when it answers the words and the kind asked. Older searches are let go:
//     their answers and their failures are not this search's.
//   - A search is two requests; a failure of the second is a "follow-up" in the ticket, and is a
//     failure all the same.
//   - findMedia("") empties the shared result. The store calls it only to learn which add-ons
//     can search and add (when first shown, and when the kind changes with nothing typed), and
//     takes only those lists from it. The rows change only when a search of its own answers.
//   - The add result and its flag are shared by every add in the app. An add's answer is taken
//     when its own ticket ends, and only when it is that add's (its title and kind, with no other
//     add of the same title and kind out beside it); an error
//     code comes only on requestFailedDetailed, and is taken for the add whose address and
//     words it carries.
//   - Nothing the client held before this store asked is shown, and everything is dropped when
//     the sign-in goes or the server changes.
//
// Nothing is asked while `active` is false; what was asked meanwhile is asked when shown.
//
// "Add" is a plain sender: the row's part runs it inside its own Ask, handing over that Ask's
// ticket, so the store knows its answer whatever becomes of the row's part:
//     adding.run(function() { store.add(key, adding.ticket) })
//     Ask { id: adding; onFinished: function(ok, result) { store.addEnded(key, ok, result) } }
Item {
    id: root
    visible: false

    property bool active: false
    property Item find: null                    // ../settings/FindStore.qml
    property Item downloads: null               // ../downloads/DownloadsStore.qml, active false

    // How long to wait after the last letter, and how long a search and a look for add-ons are
    // waited for. A test shortens them.
    property int typingPause: 350
    property int slowAfter: 8000
    property int searchLimit: 30000
    property int loadLimit: 60000
    readonly property int fewestLetters: 2

    // ---- what the person chose, kept until they change it ----

    property string query: ""
    property string kind: "movie"               // "movie" | "series" | "anime"
    property var picks: ({ movie: [], series: [], anime: [] })   // "Search in" ids; none is everywhere

    readonly property var kinds: ["movie", "series", "anime"]
    readonly property var kindTabs: [{ id: "movie", text: "Movies" }, { id: "series", text: "TV shows" },
                                     { id: "anime", text: "Anime" }]
    readonly property var tabWords: ({ movie: "Movies", series: "TV shows", anime: "Anime" })
    readonly property var kindNames: ({ movie: "Movie", series: "TV show", anime: "Anime" })
    readonly property var pluralWords: ({ movie: "movies", series: "TV shows", anime: "anime" })
    readonly property string placeholderWords: kind === "series" ? "Search for a TV show"
                                             : kind === "anime" ? "Search for an anime" : "Search for a movie"

    // ---- words ----

    readonly property string emptyWords: "Find a movie, show or anime by name, then add it. Elixir gets it for you, and you can follow it in Downloads."
    readonly property string shortWords: "Keep typing, or press Return to search."
    readonly property string searchFailWords: "Could not search."
    readonly property string tooLongWords: "Search took too long."
    readonly property string slowLine: "This can take a while when an add-on is slow."
    readonly property string lookupWords: "Elixir's own lookup"
    readonly property string suiteWords: "Elixir's own sources"
    readonly property string addFailWords: "Could not add it."
    readonly property string addingWords: "Adding"
    readonly property string chooseWords: "Choose episodes…"
    readonly property string addedWords: "Added. See Downloads for how it goes."
    readonly property string debridWords: "Add debrid account."   // downloads/DownloadsStore.qml clean()
    readonly property string noAnswerWords:"No answer came. Check Downloads before you try again."

    // ---- the search ----

    property double searchTicket: 0             // the newest search of this store's own, out
    property string askedQuery: ""
    property string askedKind: ""
    property var askedPicks: []                 // the add-ons named in it; none is every one offered
    property bool searchOwed: false            // asked for while hidden or signed out
    property bool searchSlow: false
    property bool searchFailed: false
    property bool searchGaveUp: false
    property string searchFailure: ""           // the client's own message, or "" when unknown
    property string shownQuery: ""              // what the rows answer
    property string shownKind: ""
    readonly property bool searching: searchTicket !== 0
    readonly property int rowCount: rowModel.count

    // "empty", "short", "first" (searching, nothing shown yet), "again" (searching, rows kept),
    // "results", "nothing", "failed", "tooLong".
    readonly property string searchState: {
        var words = query.trim()
        if (words === "") return "empty"
        if (searchTicket !== 0 || pauseTimer.running || searchOwed) return rowCount > 0 ? "again" : "first"
        if (searchGaveUp) return "tooLong"
        if (searchFailed) return "failed"
        if (words === shownQuery && kind === shownKind) return rowCount > 0 ? "results" : addOnsFailed ? "failed" : "nothing"
        if (words.length < fewestLetters) return "short"
        return rowCount > 0 ? "results" : "empty"
    }
    readonly property string stateWords: {
        switch (searchState) {
        case "empty": return emptyWords
        case "short": return shortWords
        case "first": return "Searching for “" + query.trim() + "”…"
        case "nothing": return "Nothing found for “" + shownQuery + "”."
        case "failed": return searchFailWords
        case "tooLong": return tooLongWords
        }
        return ""
    }
    // Failed because every add-on asked could not search, and nothing came back.
    readonly property bool failedByAddOns: searchState === "failed" && !searchFailed
    // The second line: where else to look, or the reason in the app's words. Nothing found while
    // an add-on could not search is no sign of a wrong spelling: the note says why instead.
    readonly property string stateDetailWords: searchState === "nothing" ? (addOnErrors.length > 0 ? "" : elsewhereWords(shownKind))
                                             : failedByAddOns ? addOnsFailedWords()
                                             : searchState === "failed" ? appReason(searchFailure) : ""
    // The server's own words, for "Details", in quotation marks.
    readonly property string stateServerWords: failedByAddOns ? noteDetailWords
                                             : searchState === "failed" ? serverWords(searchFailure) : ""
    readonly property bool canRetrySearch: searchState === "failed" || searchState === "tooLong"
                                           || (searchState === "nothing" && addOnErrors.length > 0)
    readonly property string countWords: searchState === "again" ? "Searching for “" + query.trim() + "”…"
                                       : searchState === "results" ? countOf(rowCount) + " for “" + shownQuery + "”" : ""
    // The rows shown no longer answer what is typed: the page dims them.
    readonly property bool dimmed: rowCount > 0 && ["again", "failed", "tooLong", "short"].indexOf(searchState) >= 0
    readonly property string slowWords: searchSlow && searchTicket !== 0 ? slowLine : ""

    // ---- which add-ons can search and add, by kind, as the last answer for it said ----

    // kind -> { searchProviders, managerProviders, sourceProviders, defaultManagerProviderId,
    // defaultSourceProviderId }
    property var lists: ({})
    property double lookTicket: 0
    property string lookKind: ""

    readonly property var searchInOptions: {
        var offered = offeredSearch(kind)
        if (offered.length === 0) return []
        var chosen = picksToSend(kind)
        var out = [{ id: "", text: kind === "anime" ? lookupWords : "Everywhere", picked: chosen.length === 0 }]
        for (var i = 0; i < offered.length; ++i) {
            out.push({ id: offered[i].id, text: offered[i].name, picked: chosen.indexOf(offered[i].id) >= 0 })
        }
        return out
    }
    // Movies and TV shows: only when more than one add-on can search. Anime asks no add-on unless
    // one is named, so the menu is there as soon as one can.
    readonly property bool searchInShown: {
        var count = offeredSearch(kind).length
        return kind === "anime" ? count >= 1 : count > 1
    }
    readonly property string searchInWords: {
        var chosen = picksToSend(kind)
        if (chosen.length === 0) return "Search in: " + (kind === "anime" ? lookupWords : "everywhere")
        if (chosen.length === 1) return "Search in: " + nameById(kind, chosen[0])
        return "Search in: " + chosen.length + " add-ons"
    }

    // ---- the rows ----

    property var results: []                    // { key, kind, item } of the answer shown
    property var addOnErrors: []                // the answer's providerErrors
    property bool addOnsFailed: false           // the answer shown is empty and every add-on asked failed
    KeyedListModel {
        id: rowModel
        keyFields: ["key"]
        fields: ["key", "kind", "title", "year", "yearWords", "kindWords", "foundWords", "subWords", "about",
            "posterUrl", "letter", "asked", "group", "pill", "pillWords", "sentence", "sentenceTone", "percentWords",
            "progress", "standingWords", "downloadId", "releaseId", "subscriptionId", "mediaItemId", "adding",
            "addedId", "canAdd", "errorWords", "reasonWords", "detailWords", "buttons"]
    }
    readonly property alias rows: rowModel

    // One add-on, or more, could not search: said once above the rows.
    readonly property string noteWords: {
        var errors = addOnErrors
        if (errors.length === 0) return ""
        var lead = joinAnd(failedNames()) + " could not search."
        if (results.length === 0) return lead
        for (var r = 0; r < results.length; ++r) {
            if (foundNames(results[r]).length > 0) return lead + " The results below come from the others."
        }
        return lead + " The results below come from " + lookupWords + "."
    }
    // What the add-ons said, for "Details".
    readonly property string noteDetailWords: {
        var errors = addOnErrors
        var lines = []
        for (var i = 0; i < errors.length; ++i) {
            var said = quoted(Plain.text(errors[i] && errors[i].message))
            if (said !== "") lines.push(errors.length > 1 ? errorName(errors[i]) + ": " + said : said)
        }
        return lines.join("\n")
    }
    function failedNames() {
        var names = []
        for (var i = 0; i < addOnErrors.length; ++i) {
            var name = errorName(addOnErrors[i])
            if (names.indexOf(name) < 0) names.push(name)
        }
        return names
    }
    function addOnsFailedWords() {
        var names = failedNames()
        return names.length === 1 ? names[0] + " could not search." : "The add-ons could not search."
    }

    // ---- adds ----

    property var pending: ({})                  // key -> { ticket, kind, title, endpoint, shared }
    property var addedIds: ({})                 // key -> the id the row's own add returned
    property var justAdded: ({})                // key -> true until the downloads list holds it
    property var failures: ({})                 // key -> { errorWords, reasonWords, detailWords }
    property var notes: ({})                    // kind -> the code of the last add that failed for it
    property var codes: []                      // { endpoint, message, code } from requestFailedDetailed
    property var lastRoutes: ({})

    signal added(string key, string id, string title)

    // ---- where new titles come from: the quiet line under the headline ----

    readonly property bool canChange: {
        var caps = apiClient.capabilities || []
        for (var i = 0; i < caps.length; ++i) {
            if (String(caps[i]) === "settings_manage") return true
        }
        return false
    }
    readonly property var whereLine: {
        var follows = [kind, notes, lists, canChange, find ? find.loaded : false, find ? find.route : null,
                       find ? find.routeOptions : null, find ? find.offered : null]
        return follows.length > 0 ? whereOf(kind) : null
    }
    readonly property bool whereShown: whereLine.shown
    readonly property string whereWords: whereLine.words
    readonly property string whereTone: whereLine.tone          // "" or "attention" (orange)
    readonly property string whereAction: whereLine.action      // "", "change", "choose" or "addons"
    readonly property string whereActionWords: whereAction === "change" ? "Change…" : whereAction === "choose" ? "Choose…"
                                             : whereAction === "addons" ? "Open Add-ons" : ""
    readonly property var changeOptions: find && find.routeOptions ? (find.routeOptions[kind] || []) : []
    readonly property string changeValue: find && find.route ? String(find.route[kind] || "") : ""

    // ---- reading ----

    function signedIn() { return String(apiClient.authToken || "") !== "" }
    function copy(value) { return value === undefined ? undefined : JSON.parse(JSON.stringify(value)) }
    function lower(value) { return Plain.text(value).toLowerCase() }
    // A list from the client is not a JavaScript array to the engine's own question, though it
    // works as one: `instanceof Array` holds for both. (tests/ClientListsCheck.cmake keeps it so.)
    function arr(value) { return (value instanceof Array) ? value : (value && value.length !== undefined ? value : []) }
    function kindFrom(value) {
        var said = lower(value)
        if (said === "movie" || said === "movies" || said === "film") return "movie"
        if (said === "series" || said === "tv" || said === "show") return "series"
        if (said === "anime") return "anime"
        return ""
    }
    function yearOf(object) {
        var n = Number(object ? object.year : NaN)
        return isFinite(n) && n > 0 ? Math.trunc(n) : 0
    }
    function joinAnd(names) {
        if (names.length <= 1) return names.join("")
        return names.slice(0, -1).join(", ") + " and " + names[names.length - 1]
    }
    function countOf(n) { return n === 1 ? "1 result" : n + " results" }
    function quoted(message) {
        var said = Plain.text(message).replace(/[.\s]+$/, "")
        return said === "" ? "" : "“" + said + "”"
    }
    function elsewhereWords(which) {
        var others = kinds.filter(function(one) { return one !== which }).map(function(one) { return root.tabWords[one] })
        return "Check the spelling, or look under " + others[0] + " or " + others[1] + "."
    }
    // Plain.reason in the app's words only; the server's own sentence goes under "Details".
    function appReason(message) {
        var why = Plain.reason(message)
        return why.indexOf("The server said:") === 0 ? "" : why
    }
    function serverWords(message) {
        return Plain.reason(message).indexOf("The server said:") === 0 ? quoted(message) : ""
    }

    // The ids of a result or a download, under one spelling each.
    readonly property var idNames: ["imdb", "tmdb", "tvdbSeries", "tvdbMovie", "tvdb", "anilist", "anidb", "mal", "kitsu"]
    readonly property var idSpellings: ({ imdb: ["imdb"], tmdb: ["tmdb"], tvdb: ["tvdb"], tvdbSeries: ["tvdbSeries", "tvdb_series"],
                                          tvdbMovie: ["tvdbMovie", "tvdb_movie"], anilist: ["anilist"], anidb: ["anidb"],
                                          mal: ["mal"], kitsu: ["kitsu"] })
    function idsOf(object) {
        var out = {}
        var maps = object ? [object.externalIds, object.external_ids] : []
        for (var m = 0; m < maps.length; ++m) {
            var given = maps[m]
            if (!given || typeof given !== "object") continue
            for (var i = 0; i < idNames.length; ++i) {
                var spellings = idSpellings[idNames[i]]
                for (var s = 0; s < spellings.length; ++s) {
                    var value = given[spellings[s]]
                    var said = value === undefined || value === null || typeof value === "object" ? "" : String(value).trim()
                    if (said !== "" && out[idNames[i]] === undefined) out[idNames[i]] = said
                }
            }
        }
        return out
    }
    // The classic page's key, by kind and the result's ids, else its title and year.
    function keyOf(searchKind, item) {
        var which = kindFrom(item && item.type) || searchKind
        var ids = idsOf(item)
        for (var i = 0; i < idNames.length; ++i) {
            if (ids[idNames[i]] !== undefined) return which + "::" + idNames[i] + ":" + ids[idNames[i]]
        }
        var year = yearOf(item)
        return which + "::" + lower(item && item.title) + "::" + (year > 0 ? year : "")
    }
    function titleOf(item) {
        var title = Plain.text(item && item.title)
        return title !== "" ? title : Plain.text(item && item.name)
    }

    // ---- add-ons and their names ----

    function providerIdOf(provider) {
        return Plain.text(provider && (provider.providerId !== undefined ? provider.providerId : provider.provider_id))
    }
    function listOf(which, name) {
        var held = lists[which]
        return held ? arr(held[name]) : []
    }
    // The name an add-on was given, never its code name.
    function nameOf(provider) {
        if (find && typeof find.nameOf === "function") return find.nameOf(provider)
        var name = Plain.text(provider && (provider.instanceName || provider.instance_name))
        if (name === "") name = Plain.text(provider && provider.label).replace(/\s*\([^)]*\)\s*$/, "").trim()
        return name !== "" ? name : "An add-on"
    }
    function cleanLabel(label) { return Plain.text(label).replace(/\s*\([^)]*\)\s*$/, "").trim() }
    function offeredSearch(which) {
        var providers = listOf(which, "searchProviders")
        var out = [], seen = {}
        for (var i = 0; i < providers.length; ++i) {
            var id = providerIdOf(providers[i])
            if (id !== "" && seen[id] !== true) {
                seen[id] = true
                out.push({ id: id, name: nameOf(providers[i]) })
            }
        }
        return out
    }
    function providerById(which, id) {
        var names = ["searchProviders", "managerProviders", "sourceProviders"]
        for (var n = 0; n < names.length; ++n) {
            var providers = listOf(which, names[n])
            for (var i = 0; i < providers.length; ++i) {
                if (providerIdOf(providers[i]) === id) return providers[i]
            }
        }
        return null
    }
    function nameById(which, id) {
        var provider = providerById(which, id)
        return provider !== null ? nameOf(provider) : "An add-on"
    }
    function errorName(error) {
        var provider = providerById(shownKind, providerIdOf(error))
        if (provider !== null) return nameOf(provider)
        var label = cleanLabel(error && (error.providerName || error.label))
        return label !== "" ? label : "An add-on"
    }
    // The add-ons that found a result, by name; none for Elixir's own lookup.
    function foundNames(entry) {
        var item = entry.item
        var ids = arr(item.sourceProviderIds || item.source_provider_ids)
        var labels = arr(item.sourceLabels || item.source_labels)
        var names = []
        function put(name) { if (name !== "" && names.indexOf(name) < 0) names.push(name) }
        function ownLookup(label) { return /^elixir\b/i.test(Plain.text(label)) }
        for (var i = 0; i < ids.length; ++i) {
            var provider = providerById(entry.kind, Plain.text(ids[i]))
            if (provider !== null) put(nameOf(provider))
            else if (labels[i] !== undefined && !ownLookup(labels[i])) put(cleanLabel(labels[i]))
        }
        if (ids.length === 0) {
            for (var l = 0; l < labels.length; ++l) {
                if (!ownLookup(labels[l])) put(cleanLabel(labels[l]))
            }
        }
        return names
    }
    function foundWords(entry) {
        var names = foundNames(entry)
        return "found by " + (names.length === 0 ? lookupWords : joinAnd(names))
    }

    // ---- "Search in" ----

    function picksOf(which) { return arr(picks[which]).slice() }
    // The picks that the last answer for this kind still offers.
    function picksToSend(which) {
        var chosen = picksOf(which)
        if (lists[which] === undefined) return chosen
        var offered = offeredSearch(which).map(function(one) { return one.id })
        return chosen.filter(function(id) { return offered.indexOf(id) >= 0 })
    }
    function isPicked(id) {
        var chosen = picksToSend(kind)
        var which = String(id || "")
        return which === "" ? chosen.length === 0 : chosen.indexOf(which) >= 0
    }
    // "" is everywhere (or, for anime, Elixir's own lookup). A change searches again at once.
    function setPicked(id, on) {
        var which = String(id || "")
        var before = picksToSend(kind)
        var chosen = picksOf(kind)
        if (which === "") {
            if (on === false) return false
            chosen = []
        } else {
            chosen = chosen.filter(function(one) { return one !== which })
            if (on !== false) chosen.push(which)
        }
        var all = copy(picks)
        all[kind] = chosen
        picks = all
        if (JSON.stringify(picksToSend(kind)) === JSON.stringify(before)) return false
        if (query.trim().length >= fewestLetters) search()
        return true
    }

    // ---- asking ----

    function setQuery(text) {
        var said = text === undefined || text === null ? "" : String(text)
        if (said === query) return
        query = said
        typed()
    }
    function typed() {
        var words = query.trim()
        pauseTimer.stop()
        if (words === "") {
            letGo()
            dropRows()
            return
        }
        if (words.length < fewestLetters) {
            letGo()                             // one letter searches nothing by itself
            return
        }
        if (searchTicket === 0 && !searchFailed && !searchGaveUp && words === shownQuery && kind === shownKind) {
            searchOwed = false
            return
        }
        if (searchTicket !== 0 && words === askedQuery && kind === askedKind) return
        pauseTimer.restart()
    }
    // Return: at once, even one letter.
    function searchNow() {
        pauseTimer.stop()
        if (query.trim() === "") return false
        return search()
    }
    function retrySearch() { return searchNow() }

    function setKind(value) {
        var which = kindFrom(value)
        if (which === "" || which === kind) return false
        kind = which
        var words = query.trim()
        if (words.length >= fewestLetters) {
            search()
        } else if (words === "") {
            look(which)
        }
        present()
        return true
    }

    // The newest search: one ticket, two requests. A newer one lets the older one go.
    function search() {
        var words = query.trim()
        pauseTimer.stop()
        if (words === "") return false
        searchFailed = false
        searchGaveUp = false
        searchFailure = ""
        searchSlow = false
        slowTimer.stop()
        if (!active || !signedIn()) {
            searchTicket = 0
            searchOwed = true
            return false
        }
        searchOwed = false
        askedQuery = words
        askedKind = kind
        askedPicks = picksToSend(kind)
        var opened = apiClient.beginRequestTicket()
        searchTicket = opened
        apiClient.findMedia(words, kind, askedPicks)
        apiClient.endRequestTicket(opened)
        slowTimer.restart()
        return true
    }
    function letGo() {
        searchTicket = 0
        searchOwed = false
        searchSlow = false
        slowTimer.stop()
        searchFailed = false
        searchGaveUp = false
        searchFailure = ""
    }
    function dropRows() {
        results = []
        addOnErrors = []
        addOnsFailed = false
        shownQuery = ""
        shownKind = ""
        failures = ({})
        rowModel.clear()
    }

    // Which add-ons can search and add for a kind, before anything is typed. It empties the
    // shared result, so never while a search of this store is out.
    function look(which) {
        if (!active || !signedIn()) return false     // looked for when shown
        if (searchTicket !== 0 || (lookTicket !== 0 && lookKind === which)) return false
        lookKind = which
        var opened = apiClient.beginRequestTicket()
        lookTicket = opened
        apiClient.findMedia("", which, [])
        apiClient.endRequestTicket(opened)
        return true
    }

    // Each showing with nothing typed and nothing out looks again: an add-on installed meanwhile,
    // or a change made on another device, is seen when the page comes back.
    function whenShown() {
        if (!active || !signedIn()) return
        if (searchOwed) {
            search()
        } else if (query.trim() === "" && searchTicket === 0 && lookTicket === 0) {
            look(kind)
        }
    }
    onActiveChanged: if (active) whenShown()
    property bool wasSignedIn: false
    Component.onCompleted: {
        wasSignedIn = signedIn()
        whenShown()
    }

    Timer { id: pauseTimer; interval: Math.max(1, root.typingPause); repeat: false; onTriggered: root.search() }
    Timer { id: slowTimer; interval: Math.max(1, root.slowAfter); repeat: false; onTriggered: if (root.searchTicket !== 0) root.searchSlow = true }
    Settings.LoadWatch {
        id: searchWatch
        ticket: root.searchTicket
        limit: root.searchLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.searchTicket) return
            root.searchTicket = 0
            root.searchSlow = false
            slowTimer.stop()
            root.searchGaveUp = true
        }
    }
    Settings.LoadWatch {
        ticket: root.lookTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.lookTicket) return
            root.lookTicket = 0
        }
    }

    // ---- taking answers ----

    // The answer held is this search's: its words and its kind.
    function answers(answer) {
        if (!answer || !(answer.results instanceof Array)) return false
        if (lower(answer.query) !== askedQuery.toLowerCase()) return false
        var said = kindFrom(answer.mediaType || answer.media_type)
        return said === "" || said === askedKind
    }
    function takeLists(which, answer) {
        var all = copy(lists)
        all[which] = {
            searchProviders: copy(arr(answer.searchProviders || answer.search_providers)),
            managerProviders: copy(arr(answer.managerProviders || answer.manager_providers)),
            sourceProviders: copy(arr(answer.sourceProviders || answer.source_providers)),
            defaultManagerProviderId: Plain.text(answer.defaultManagerProviderId || answer.default_manager_provider_id),
            defaultSourceProviderId: Plain.text(answer.defaultSourceProviderId || answer.default_source_provider_id)
        }
        lists = all
    }
    function take(answer) {
        takeLists(askedKind, answer)
        var fresh = [], seen = {}
        var given = arr(answer.results)
        for (var i = 0; i < given.length; ++i) {
            var item = given[i]
            if (!item || typeof item !== "object") continue
            var key = keyOf(askedKind, item)
            if (seen[key] === true) continue
            seen[key] = true
            fresh.push({ key: key, kind: askedKind, item: copy(item) })
        }
        results = fresh
        addOnErrors = copy(arr(answer.providerErrors || answer.provider_errors))
        addOnsFailed = fresh.length === 0 && addOnErrors.length > 0 && everyAskedFailed()
        shownQuery = askedQuery
        shownKind = askedKind
        present()
    }
    // Every add-on the search named, or with none named every one offered for its kind, is
    // among those that could not search.
    function everyAskedFailed() {
        var asked = askedPicks.length > 0 ? askedPicks : offeredSearch(askedKind).map(function(one) { return one.id })
        var failed = addOnErrors.map(function(error) { return providerIdOf(error) })
        return asked.every(function(id) { return failed.indexOf(id) >= 0 })
    }
    function searchEnded(ok, result) {
        searchTicket = 0
        searchSlow = false
        slowTimer.stop()
        if (ok) {
            var answer = apiClient.mediaFindResult || ({})
            if (answers(answer)) {
                take(answer)
            } else {
                // Another search replaced the answer before this ticket ended: no answer to show.
                searchFailed = true
                searchFailure = ""
            }
        } else if (!(result && result.cancelled === true)) {
            // Also when only the search half failed: that is the search itself.
            searchFailed = true
            searchFailure = Plain.firstMessage(result)
        }
    }
    function lookEnded(ok) {
        lookTicket = 0
        if (!ok) return
        var answer = apiClient.mediaFindResult || ({})
        if (Plain.text(answer.query) === "" && kindFrom(answer.mediaType || answer.media_type) === lookKind) {
            takeLists(lookKind, answer)
            present()
        }
    }

    // ---- where an add goes: as the classic page worked it out, from the saved choice ----

    function loadedFind() { return find !== null && find.loaded === true }
    function savedSourceOf(which) { return loadedFind() ? Plain.text(find.savedSource(which)) : "" }
    function prefSources(which) { return loadedFind() ? arr(find.sources(which)) : [] }
    function prefManagers(which) { return loadedFind() ? arr(find.managers(which)) : [] }
    function hasId(providers, id) {
        for (var i = 0; i < providers.length; ++i) {
            if (providerIdOf(providers[i]) === id) return true
        }
        return false
    }
    function sourcesFor(which) {
        var saved = prefSources(which)
        return saved.length > 0 ? saved : listOf(which, "sourceProviders")
    }
    function managersFor(which) {
        var saved = prefManagers(which)
        return saved.length > 0 ? saved : listOf(which, "managerProviders")
    }
    function sourceExists(which, id) {
        if (id === "") return false
        var given = listOf(which, "sourceProviders")
        return hasId(given.length > 0 ? given : sourcesFor(which), id)
    }
    function managerExists(which, id) {
        if (id === "") return false
        var given = listOf(which, "managerProviders")
        return hasId(given.length > 0 ? given : managersFor(which), id)
    }
    function hasSuite(which) {
        var providers = sourcesFor(which)
        for (var i = 0; i < providers.length; ++i) {
            if (providerIdOf(providers[i]) !== "") return true
        }
        return false
    }
    function backingFor(which) {
        var saved = savedSourceOf(which)
        if (saved !== "" && sourceExists(which, saved)) return saved
        var given = lists[which] ? Plain.text(lists[which].defaultSourceProviderId) : ""
        if (given !== "" && sourceExists(which, given)) return given
        var options = sourceOptions(which)
        return options.length > 0 ? options[0].id : ""
    }
    // { via: "suite", sourceId } | { via: "manager", managerId } | { via: "", why: "nothing" | "choose" }
    function placeOf(which) {
        var chosen = loadedFind() ? String(find.route[which] || "auto") : "auto"
        if (chosen === "suite") {
            var saved = savedSourceOf(which)
            if (saved !== "" && sourceExists(which, saved) && hasSuite(which) && backingFor(which) !== "") {
                return { via: "suite", sourceId: backingFor(which) }
            }
        } else if (chosen.indexOf("manager:") === 0 && managerExists(which, chosen.substring(8))) {
            return { via: "manager", managerId: chosen.substring(8) }
        }
        if (hasSuite(which)) {
            var backing = backingFor(which)
            if (backing !== "") return { via: "suite", sourceId: backing }
        }
        var given = lists[which] ? Plain.text(lists[which].defaultManagerProviderId) : ""
        if (given !== "" && managerExists(which, given)) return { via: "manager", managerId: given }
        return { via: "", why: !hasSuite(which) && managersFor(which).length === 0 ? "nothing" : "choose" }
    }
    // Elixir's own sources for a kind, as the sheet "Add <title>" offers them: { id, label }.
    function sourceOptions(which) {
        var given = listOf(which, "sourceProviders")
        var providers = given.length > 0 ? given : sourcesFor(which)
        var out = [], seen = {}
        for (var i = 0; i < providers.length; ++i) {
            var id = providerIdOf(providers[i])
            if (id === "" || seen[id] === true) continue
            seen[id] = true
            out.push({ id: id, label: nameOf(providers[i]) })
        }
        return out
    }
    // The source the sheet "Add <title>" adds through, as the classic page chose it.
    function sourceForScope(which) {
        var place = placeOf(which)
        if (place.via === "suite") return place.sourceId
        var saved = savedSourceOf(which)
        if (saved !== "" && sourceExists(which, saved)) return saved
        var given = lists[which] ? Plain.text(lists[which].defaultSourceProviderId) : ""
        if (given !== "" && sourceExists(which, given)) return given
        var options = sourceOptions(which)
        return options.length > 0 ? options[0].id : ""
    }
    function knows(which) { return loadedFind() || lists[which] !== undefined }

    function chooseFirstWords(which) {
        return canChange ? "Choose how new " + pluralWords[which] + " are added before adding one."
                         : "The owner has to choose how new " + pluralWords[which] + " are added first."
    }
    readonly property var knownCodes: ["manager_selection_required", "missing_manager", "missing_required_secrets"]
    function codeWords(code, which) {
        if (code === "manager_selection_required") return chooseFirstWords(which)
        if (code === "missing_manager") return "Nothing can add " + pluralWords[which] + " yet."
        if (code === "missing_required_secrets") return "The add-on that adds " + pluralWords[which] + " needs its account details."
        return ""
    }
    function addWordsOf(which) { return which === "series" ? "Add show" : which === "anime" ? "Add anime" : "Add" }
    function routeName(which, value) {
        var options = find && find.routeOptions ? arr(find.routeOptions[which]) : []
        for (var i = 0; i < options.length; ++i) {
            if (String(options[i].value) === value) return Plain.text(options[i].label)
        }
        return "a download manager"
    }
    function whereOf(which) {
        var attention = function(words, action) { return { shown: true, words: words, tone: "attention", action: action } }
        var code = notes[which] || ""
        if (code !== "") {
            return attention(codeWords(code, which), code === "manager_selection_required" ? (canChange ? "choose" : "") : "addons")
        }
        if (knows(which)) {
            var place = placeOf(which)
            if (place.via === "") {
                return place.why === "nothing" ? attention("Nothing can add " + pluralWords[which] + " yet.", "addons")
                                               : attention(chooseFirstWords(which), canChange ? "choose" : "")
            }
        }
        if (!loadedFind()) {
            return { shown: false, words: "", tone: "", action: "" }
        }
        var route = String(find.route[which] || "auto")
        var plural = pluralWords[which]
        var words = ""
        if (route === "suite") {
            words = "New " + plural + " come through " + suiteWords + "."
            if (which !== "movie") {
                words += " “" + addWordsOf(which) + "” also gets new episodes as they come out; “" + chooseWords + "” gets only what you tick."
            }
        } else if (route.indexOf("manager:") === 0) {
            var name = routeName(which, route)
            words = "New " + plural + " come through " + name + "."
            words += which === "movie" ? " “Add” hands the movie to " + name + ", and cannot be taken back from here."
                                       : " “" + addWordsOf(which) + "” hands the show to " + name + ", and cannot be taken back from here."
        } else if (route === "kept") {
            words = "The add-on chosen for new " + plural + " cannot be used now, so Elixir chooses."
        } else {
            words = "Elixir chooses where new " + plural + " come from."
        }
        return { shown: true, words: words, tone: "", action: canChange ? "change" : "" }
    }

    // ---- where a result stands, from the downloads list the frame keeps fresh ----

    function idsOverlap(left, right) {
        for (var name in left) {
            if (right[name] !== undefined && right[name] === left[name]) return true
        }
        return false
    }
    // Films, and shows with anime: TMDB and TVDB number films and shows apart, so one number can
    // name a film and an unrelated show. A download of no known kind is a show, as Downloads has it.
    function familyOf(value) { return kindFrom(value) === "movie" ? "movie" : "show" }
    // By the id its own add returned, else by any equal id, else by the same title and year,
    // among the downloads of its own family.
    function downloadFor(entry) {
        if (downloads === null) return null
        var items = arr(downloads.raw)
        var own = addedIds[entry.key] || ""
        if (own !== "") {
            for (var o = 0; o < items.length; ++o) {
                if (downloads.keyOf(items[o]) === own) return items[o]
            }
            // Just added and not in the list yet: an older download of the same title is not it.
            if (justAdded[entry.key] === true) return null
        }
        var family = familyOf(kindFrom(entry.item.type) || entry.kind)
        var same = []
        for (var f = 0; f < items.length; ++f) {
            if (familyOf(items[f].mediaType || items[f].media_type) === family) same.push(items[f])
        }
        var mine = idsOf(entry.item)
        for (var i = 0; i < same.length; ++i) {
            if (idsOverlap(mine, idsOf(same[i]))) return same[i]
        }
        var title = lower(titleOf(entry.item))
        var year = yearOf(entry.item)
        for (var t = 0; title !== "" && t < same.length; ++t) {
            if (lower(same[t].title) === title && yearOf(same[t]) === year) return same[t]
        }
        return null
    }
    function standingOf(entry) {
        var item = downloadFor(entry)
        if (item !== null) {
            var id = downloads.keyOf(item)
            var at = downloads.rows.indexOfKey(id)
            if (at >= 0) {
                // The list holds it now: when it leaves, the row is a plain result again.
                delete justAdded[entry.key]
                var row = downloads.rows.get(at)
                var review = downloads.actionOf(item, "open_review")
                var subscription = review ? downloads.field(review, "subscriptionId", "subscription_id") : ""
                var standing = [row.pill === "downloading" ? row.percentWords : "", row.sentence]
                    .filter(function(one) { return Plain.text(one) !== "" }).join(" · ")
                return { group: row.group, pill: row.pill, pillWords: row.pillWords, sentence: row.sentence,
                         sentenceTone: row.sentenceTone, percentWords: row.percentWords, progress: row.progress,
                         standingWords: standing, downloadId: id, releaseId: Plain.text(row.releaseId),
                         subscriptionId: subscription !== "" ? subscription : id, mediaItemId: Plain.text(row.mediaItemId) }
            }
        }
        if (justAdded[entry.key] === true) {
            var added = addedIds[entry.key] || ""
            return { group: "progress", pill: "asked", pillWords: "Asked for", sentence: addedWords, sentenceTone: "",
                     percentWords: "", progress: -1, standingWords: addedWords, downloadId: added, releaseId: "",
                     subscriptionId: added, mediaItemId: "" }
        }
        return null
    }

    // The buttons of a row, left to right: { id, text, primary (the blue one), enabled, busy }.
    // ids: "choose" (Choose episodes…), "add", "downloads" (See in Downloads), "review", "open".
    function buttonsFor(type, adding, standing, canAdd) {
        var out = []
        if (type === "series" || type === "anime") {
            out.push({ id: "choose", text: chooseWords, primary: false, enabled: !adding, busy: false })
        }
        if (standing === null) {
            out.push({ id: "add", text: adding ? addingWords : addWordsOf(type), primary: true, enabled: canAdd, busy: adding })
            return out
        }
        out.push({ id: "downloads", text: "See in Downloads", primary: false, enabled: true, busy: false })
        if (standing.group === "needs" && standing.releaseId !== "") {
            out.push({ id: "review", text: "Review…", primary: true, enabled: true, busy: false })
        } else if (standing.group === "done" && standing.mediaItemId !== "") {
            out.push({ id: "open", text: "Open", primary: false, enabled: true, busy: false })
        }
        return out
    }

    function rowFor(entry) {
        var item = entry.item
        var key = entry.key
        var type = kindFrom(item.type) || entry.kind
        var title = titleOf(item)
        var year = yearOf(item)
        var found = foundWords(entry)
        var standing = standingOf(entry)
        var adding = pending[key] !== undefined
        var place = placeOf(entry.kind)
        var canAdd = place.via !== "" && !adding && signedIn()
        var failed = standing === null ? (failures[key] || null) : null
        var none = { group: "", pill: "", pillWords: "", sentence: "", sentenceTone: "", percentWords: "", progress: -1,
                     standingWords: "", downloadId: "", releaseId: "", subscriptionId: "", mediaItemId: "" }
        var shown = standing !== null ? standing : none
        return {
            key: key, kind: type, title: title !== "" ? title : "Untitled", year: year, yearWords: year > 0 ? String(year) : "",
            kindWords: kindNames[type], foundWords: found, subWords: kindNames[type] + " · " + found,
            about: Plain.text(item.description).replace(/<[^>]*>/g, " ").replace(/\s+/g, " ").trim(),
            posterUrl: Plain.text(item.posterUrl || item.poster_url),
            letter: title !== "" ? title.charAt(0).toUpperCase() : "",
            asked: standing !== null, group: shown.group, pill: shown.pill, pillWords: shown.pillWords,
            sentence: shown.sentence, sentenceTone: shown.sentenceTone, percentWords: shown.percentWords,
            progress: shown.progress, standingWords: shown.standingWords, downloadId: shown.downloadId,
            releaseId: shown.releaseId, subscriptionId: shown.subscriptionId, mediaItemId: shown.mediaItemId,
            adding: adding, addedId: addedIds[key] || "", canAdd: canAdd,
            errorWords: failed ? failed.errorWords : "", reasonWords: failed ? failed.reasonWords : "",
            detailWords: failed ? failed.detailWords : "",
            buttons: buttonsFor(type, adding, standing, canAdd)
        }
    }
    function present() {
        var out = []
        for (var i = 0; i < results.length; ++i) {
            out.push(rowFor(results[i]))
        }
        rowModel.setItems(out)
    }

    function entryOf(key) {
        for (var i = 0; i < results.length; ++i) {
            if (results[i].key === key) return results[i]
        }
        return null
    }
    // The result as the server gave it, for the sheet "Add <title>"; null when not shown.
    function itemOf(key) {
        var entry = entryOf(String(key || ""))
        return entry !== null ? copy(entry.item) : null
    }
    // The kind the result was searched as, which is what an add of it sends.
    function kindOfResult(key) {
        var entry = entryOf(String(key || ""))
        return entry !== null ? entry.kind : ""
    }
    function rowOf(key) {
        var at = rowModel.indexOfKey(String(key || ""))
        return at >= 0 ? rowModel.get(at) : null
    }

    // ---- adding ----

    // Sends what the classic page sent for the place an add goes. `ticket` is the row's Ask's
    // ticket (ask.ticket inside run()). Returns whether it was sent.
    function add(key, ticket) {
        var which = String(key || "")
        var entry = entryOf(which)
        if (entry === null || pending[which] !== undefined || !signedIn() || !(Number(ticket) > 0)) return false
        if (standingOf(entry) !== null) return false
        var place = placeOf(entry.kind)
        if (place.via === "") return false
        var item = copy(entry.item)
        var all = pending
        var title = titleOf(item)
        // The shared answer tells only a title and a kind: while another add of the same is out,
        // neither can know the answer is its own, even after the other has ended.
        var twin = false
        for (var other in all) {
            if (all[other].kind === entry.kind && all[other].title.toLowerCase() === title.toLowerCase()) {
                all[other].shared = true
                twin = true
            }
        }
        all[which] = { ticket: Number(ticket), kind: entry.kind, title: title, shared: twin,
                       endpoint: place.via === "suite" ? "/api/v1/find/acquisition" : "/api/v1/find/add" }
        pending = all
        var fails = failures
        delete fails[which]
        failures = fails
        if (place.via === "suite") {
            apiClient.addMediaToAcquisition(entry.kind, item, {
                sourceSelectionRoute: "suite:default",
                sourceSelectionMode: "suite",
                sourceSuiteId: "default",
                sourceProviderId: place.sourceId
            })
        } else {
            apiClient.addMediaToManager(entry.kind, item, place.managerId, {})
        }
        present()
        return true
    }
    // From the row's Ask when its press ends. The store hears its ticket itself; this matters
    // for a press given up on, which no ticket ends.
    function addEnded(key, ok, result) {
        var which = String(key || "")
        var sent = pending[which]
        if (sent === undefined) return
        if ((result && result.gaveUp === true) || (result && result.ticket === sent.ticket)) {
            settleAdd(which, ok, result)
        }
    }
    // The sheet "Add <title>" hands over the id its own add returned.
    function noteAdded(key, id) {
        var which = String(key || "")
        if (entryOf(which) === null) return
        var ids = addedIds
        if (Plain.text(id) !== "") ids[which] = Plain.text(id)
        addedIds = ids
        var just = justAdded
        just[which] = true
        justAdded = just
        present()
    }

    // The add's answer, read when its ticket ends: another add's may have replaced it by then.
    // The sheet's add writes the same answer with the same title and kind, marked as its own;
    // a row's add is never that one.
    function answersAdd(answer, sent) {
        if (answer && answer.scopedFindMedia === true) return false
        var title = lower(answer && answer.title)
        if (title === "" || title !== sent.title.toLowerCase()) return false
        var said = kindFrom(answer.mediaType || answer.media_type)
        return said === "" || said === sent.kind
    }
    function takeCode(endpoint, message) {
        for (var i = 0; i < codes.length; ++i) {
            if (codes[i].endpoint === endpoint && codes[i].message === message) {
                var code = codes[i].code
                var left = codes.slice()
                left.splice(i, 1)
                codes = left
                return code
            }
        }
        return ""
    }
    function failureOf(result, sent) {
        var list = (result && result.failures) || []
        var own = null
        for (var i = 0; i < list.length && own === null; ++i) {
            if (Plain.text(list[i].endpoint) === sent.endpoint) own = list[i]
        }
        if (own === null && list.length > 0) own = list[0]
        var message = own ? Plain.text(own.message) : ""
        var code = takeCode(own ? Plain.text(own.endpoint) : sent.endpoint, message)
        if (knownCodes.indexOf(code) >= 0) {
            var all = copy(notes)
            all[sent.kind] = code
            notes = all
            return { errorWords: addFailWords, reasonWords: codeWords(code, sent.kind), detailWords: "" }
        }
        // In the words Downloads uses for the same cause, whatever code came with it.
        if (/Real.?Debrid API token is not configured/i.test(message)) {
            return { errorWords: addFailWords, reasonWords: debridWords, detailWords: "" }
        }
        if (code !== "") {
            return { errorWords: addFailWords, reasonWords: "", detailWords: quoted(message) }
        }
        if (/title is required/i.test(message)) {
            return { errorWords: addFailWords, reasonWords: "This result has no title, so it cannot be added.", detailWords: "" }
        }
        return { errorWords: addFailWords, reasonWords: appReason(message), detailWords: serverWords(message) }
    }
    function settleAdd(key, ok, result) {
        var sent = pending[key]
        if (sent === undefined) return
        var all = pending
        delete all[key]
        pending = all
        var fails = failures
        if (result && result.gaveUp === true) {
            // No answer came: be modest about what happened.
            fails[key] = { errorWords: noAnswerWords, reasonWords: "", detailWords: "" }
            failures = fails
            present()
            return
        }
        if (ok || Plain.onlyFollowUps(result)) {
            var answer = apiClient.mediaAddResult || ({})
            // With a twin out, the row keeps no id of its own and is found by its ids, or its title
            // and year.
            var id = !sent.shared && answersAdd(answer, sent) ? Plain.text(answer.intentId || answer.intent_id) : ""
            if (id !== "") {
                var ids = addedIds
                ids[key] = id
                addedIds = ids
            }
            var just = justAdded
            just[key] = true
            justAdded = just
            delete fails[key]
            failures = fails
            if (notes[sent.kind] !== undefined) {
                var left = copy(notes)
                delete left[sent.kind]
                notes = left
            }
            present()
            added(key, id, sent.title)
            return
        }
        if (!(result && result.cancelled === true)) {
            fails[key] = failureOf(result, sent)
            failures = fails
        }
        present()
    }

    // ---- what the client says ----

    Connections {
        target: apiClient
        function onRequestFinished(ticket, ok, result) {
            if (ticket === 0) return
            if (ticket === root.searchTicket) {
                root.searchEnded(ok, result)
                return
            }
            if (ticket === root.lookTicket) {
                root.lookEnded(ok)
                return
            }
            for (var key in root.pending) {
                if (root.pending[key].ticket === ticket) {
                    root.settleAdd(key, ok, result)
                    return
                }
            }
        }
        // The only place an add's error code comes; kept until its ticket ends.
        function onRequestFailedDetailed(endpoint, error) {
            var path = Plain.text(endpoint)
            if (path !== "/api/v1/find/add" && path !== "/api/v1/find/acquisition") return
            var kept = root.codes.concat([{ endpoint: path, message: Plain.text(error && error.message),
                                            code: Plain.text(error && error.code) }])
            root.codes = kept.slice(Math.max(0, kept.length - 20))
        }
        function onAuthTokenChanged() {
            var signed = root.signedIn()
            var before = root.wasSignedIn
            root.wasSignedIn = signed
            if (!signed) {
                root.dropAll()
            } else if (!before) {
                root.whenShown()
            }
        }
        function onBaseUrlChanged() {
            root.dropAll()
            root.whenShown()
        }
    }
    Connections {
        target: root.downloads
        ignoreUnknownSignals: true
        function onRowsVersionChanged() { root.present() }
    }
    Connections {
        target: root.find
        ignoreUnknownSignals: true
        function onLoadedChanged() { root.routeMoved() }
        function onRouteChanged() { root.routeMoved() }
        function onRouteOptionsChanged() { root.present() }
        function onOfferedChanged() { root.present() }
    }
    // A note of a failed add stays until the choice for its kind changes.
    function routeMoved() {
        var now = find && find.route ? find.route : ({})
        var left = copy(notes)
        var changed = false
        for (var i = 0; i < kinds.length; ++i) {
            var one = kinds[i]
            if (lastRoutes[one] !== undefined && lastRoutes[one] !== now[one] && left[one] !== undefined) {
                delete left[one]
                changed = true
            }
        }
        lastRoutes = copy(now)
        if (changed) notes = left
        present()
    }

    // Signed out, or another server: nothing of it is kept, not even what was typed.
    function dropAll() {
        pauseTimer.stop()
        slowTimer.stop()
        searchTicket = 0
        lookTicket = 0
        lookKind = ""
        searchOwed = false
        searchSlow = false
        searchFailed = false
        searchGaveUp = false
        searchFailure = ""
        askedQuery = ""
        askedKind = ""
        askedPicks = []
        query = ""
        kind = "movie"
        picks = ({ movie: [], series: [], anime: [] })
        lists = ({})
        pending = ({})
        addedIds = ({})
        justAdded = ({})
        notes = ({})
        codes = []
        dropRows()
    }
}
