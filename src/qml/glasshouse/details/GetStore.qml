import QtQuick
import Elixir 1.0
import "../settings" as Settings
import "../Plain.js" as Plain

// "Get episodes" on a title's page: which episodes of the season shown can be asked for and
// why, how much to ask for, what can download them, the summary and the blue button's words,
// the plain sender, and the words after sending, read from the server's answer.
//
// The server may fold a press into an older record of the same title and scope and answer for
// that whole record (subscriptions.rs, create_or_update_acquisition_intent): its counts,
// `existing` and its other episodes are not this press's. The words are only ever of the keys
// this press sent, and of the refusals that name one of them.
//
// What the page hands in may be a window onto a property of the client, which reads the
// client's next answer: the details and the episode opened from are copied when handed in.
//
// The page hands in what it holds (mediaId, details, kind, seasons, seasonId, seasonNumber and
// the season's episodes as the server gave them) and hands the episodes in again whenever its
// list comes, with listSerial grown by one for each list it took from the server; then it calls
// openForEpisode(episode) or openForSeason() and shows the sheet.
//
// What can download is asked for once each time the sheet opens, under the store's own ticket,
// and again only through loadSources() ("Try again"). It is taken when that ticket ends, never
// because the client said the record changed: the client says nothing when the record is the
// same as before, and the record it holds may be from before a sign-out.
//
// What the person chooses (how much, the ticks, the run, the dub, the add-on) is theirs and is
// kept while the episodes are handed in again; opening the sheet starts the choice of how much
// afresh, as the classic dialog did, and another season or title forgets the ticks.
//
// The sender is plain: the page runs it inside its own Ask and hands that Ask's end back.
//     Glasshouse.Ask { id: sending; failWords: store.failWords; limit: 60000
//                      onFinished: function(ok, result) { store.answered(ok, result) } }
//     sending.run(function() { store.send() })
Item {
    id: root
    visible: false

    // ---- what the page hands in ----

    property bool active: false                 // the page is in sight
    property string mediaId: ""
    property var details: null
    property string kind: ""                    // "series" | "anime"
    property var seasons: []
    property string seasonId: ""
    property int seasonNumber: 0
    property var episodes: []
    // Grows each time the page took the season's list from the server. The episodes handed in
    // again at an opening are the same list, and say nothing new of what was just asked for.
    property int listSerial: 0
    // How long the record of what can download is waited for. A test shortens it.
    property int loadLimit: 60000

    // requested(episodeIds): the episodes the press that just went out asks for.
    signal requested(var episodeIds)
    // finished(ok, words): the press's answer, in words; not said for a press a sign-out cut off.
    // ok is false also when the server answered but refused every episode asked for: then
    // refusedWords says so, for the sheet's failure line, as the press's own Ask cannot.
    signal finished(bool ok, string words)

    // ---- what can download ----

    property double sourcesTicket: 0
    property bool sourcesOwed: false            // asked for while hidden or signed out
    property bool sourcesKnown: false           // this opening's record has come
    property string sourcesFailure: ""          // the client's own message; Plain.reason() says it
    // "loading" until this opening's record has come, "failed", "none" when nothing can
    // download, else "ready".
    readonly property string sourcesState: sourcesFailure !== "" ? "failed"
        : !sourcesKnown ? "loading"
        : sourceChoices.length === 0 ? "none" : "ready"
    readonly property string sourcesFailedWords: {
        var why = Plain.reason(sourcesFailure)
        return why === "" ? "Could not check what can download episodes." : "Could not check what can download episodes. " + why
    }
    property var sourceChoices: []              // { id, text }, the add-on by its own name
    property string savedSourceId: ""
    property string pickedSourceId: ""          // the person's own choice
    property string sourceId: ""                // what the next press uses
    property string sourceName: ""
    readonly property bool showSourceChoice: sourceChoices.length > 1
    // With one add-on there is nothing to choose, but the person is told which downloads.
    readonly property string singleSourceWords: sourcesState === "ready" && sourceChoices.length === 1
        ? "Downloads through " + sourceChoices[0].text + "." : ""

    // ---- how much ----

    // "episode" | "season" | "selected_targets" | "range", the server's own names, which are
    // what is sent. "" when nothing can be asked for.
    property string scope: ""
    property string origin: "season"            // opened from an episode or for the season
    property string openEpisodeId: ""
    property var openEpisode: null
    KeyedListModel {
        id: choiceModel
        keyFields: ["id"]
        fields: ["id", "title", "detail"]
    }
    readonly property alias choices: choiceModel
    // The episodes that can be asked for, in the season's order.
    KeyedListModel {
        id: rowModel
        keyFields: ["id"]
        fields: ["id", "number", "title", "whyWords", "ticked"]
    }
    readonly property alias rows: rowModel
    readonly property bool showRows: scope === "season" || scope === "selected_targets"
    property int gettableCount: 0
    property var picked: ({})                   // ticked episodes, by id
    property string tickedWords: "0 ticked"
    property var picks: []                      // { id, text }: the small picks over the list
    property string rangeFrom: ""
    property string rangeTo: ""
    // A field of the run holds something that is not an episode of this season.
    readonly property bool runFromBad: String(rangeFrom).trim() !== "" && runNumber(rangeFrom) === null
    readonly property bool runToBad: String(rangeTo).trim() !== "" && runNumber(rangeTo) === null
    property string runWords: ""
    property bool preferDub: false
    readonly property bool showDub: mediaType() === "anime"
    // Why the episode the sheet was opened from is not offered, or that nothing of the season
    // is; "" when it is offered. Worked out with everything else the sheet shows.
    property string noteWords: ""

    property string summaryWords: ""
    property string summaryTone: ""             // "" or "attention"
    property string buttonWords: "Look for episodes"
    property bool canSend: false
    property int sendCount: 0

    // ---- after a press ----

    property bool sendOut: false
    // Asked for and taken, by sameKey(), each { serial, lists }: the listSerial last counted and
    // how many lists from the server have come since the answer. Not offered again until a list
    // shows the server's word on it, or the second list from the server after the answer.
    property var askedKeys: ({})
    property var sent: null                     // what the press out now sent
    property string sentWords: ""               // the last answer, in words
    property string refusedWords: ""            // the last answer refused every episode asked for
    property var detailsKept: null              // a copy of details
    property string sentIntentId: ""            // the download it made, when the answer is its own

    // ---- words ----

    readonly property string titleWords: "Get episodes"
    readonly property string subtitleWords: {
        var title = showTitle()
        var season = seasonWords()
        return title !== "" ? title + " · " + season : season
    }
    readonly property string howMuchWords: "How much"
    readonly property string episodesWords: "Episodes"
    readonly property string loadingWords: "Loading…"
    readonly property string noneWords: "Nothing can download episodes yet."
    readonly property string noneActionWords: "Open Add-ons"
    readonly property string sourceLabelWords: "Downloads through"
    readonly property string runHintWords: "Episode numbers, like 3 and 8."
    readonly property string dubWords: "Prefer an English dub"
    readonly property string failWords: "Could not ask for them."
    readonly property string gaveUpWords: "No answer came. Check whether it happened before you try again."

    // ---- reading what the page holds ----

    function signedIn() {
        return String(apiClient.authToken || "") !== ""
    }
    function copied(value) {
        return value === undefined || value === null ? null : JSON.parse(JSON.stringify(value))
    }
    function showTitle() {
        return detailsKept && detailsKept.title ? Plain.text(detailsKept.title) : ""
    }
    function mediaType() {
        var type = String(detailsKept && detailsKept.type ? detailsKept.type : kind).toLowerCase()
        return type === "anime" ? "anime" : "series"
    }
    function activeSeason() {
        for (var i = 0; seasons && i < seasons.length; ++i) {
            if (seasons[i] && String(seasons[i].id) === seasonId) {
                return seasons[i]
            }
        }
        return null
    }
    // The number of the season shown, 0 for the Specials; null when nothing says. The page hands
    // in 0 both for the Specials and for a season it has no number for, so 0 is read from the
    // season or its episodes.
    function seasonShown() {
        if (seasonNumber > 0) {
            return seasonNumber
        }
        var fromSeason = numberOf(activeSeason(), "season_number", "seasonNumber")
        if (fromSeason !== null) {
            return fromSeason
        }
        return episodes && episodes.length > 0 ? numberOf(episodes[0], "season_number", "seasonNumber") : null
    }
    function seasonNumberNow() {
        var number = seasonShown()
        return number !== null && number > 0 ? number : 0
    }
    // The server refuses any episode of season 0 (subscriptions.rs, validate_target_input), and an
    // episode of the Specials known only by its number in the show would be looked for as that
    // episode of the show: nothing of the Specials is offered.
    function specialsShown() {
        var number = seasonShown()
        return number !== null && number < 1
    }
    readonly property string specialsWords: "Elixir cannot look for specials yet."
    function seasonWords() {
        var number = seasonShown()
        return number === null ? "this season" : number < 1 ? "Specials" : "Season " + number
    }

    function numberOf(episode, snake, camel) {
        if (!episode) {
            return null
        }
        var value = episode[snake]
        if (value === undefined || value === null) {
            value = episode[camel]
        }
        if (value === undefined || value === null || value === "") {
            return null
        }
        return Number(value)
    }
    function idOf(episode) {
        return String(episode && episode.id ? episode.id : "")
    }
    // The key the server knows an episode by: S01E02, else A0012, else its id.
    function keyOf(episode) {
        var season = numberOf(episode, "season_number", "seasonNumber")
        var number = numberOf(episode, "episode_number", "episodeNumber")
        var absolute = numberOf(episode, "absolute_episode_number", "absoluteEpisodeNumber")
        if (season !== null && number !== null) {
            return "S" + String(season).padStart(2, "0") + "E" + String(number).padStart(2, "0")
        }
        if (absolute !== null) {
            return "A" + String(absolute).padStart(4, "0")
        }
        return idOf(episode)
    }
    // The server upper-cases every key it is sent (normalized_target_key).
    function sameKey(key) {
        return String(key || "").trim().toUpperCase()
    }
    function asked(episode) {
        return askedKeys[sameKey(keyOf(episode))] !== undefined
    }
    function shownNumber(episode) {
        var number = numberOf(episode, "episode_number", "episodeNumber")
        return number !== null ? number : numberOf(episode, "absolute_episode_number", "absoluteEpisodeNumber")
    }
    function shortName(episode) {
        var number = shownNumber(episode)
        return number !== null ? "E" + number : "This episode"
    }
    function flag(object, snake, camel) {
        return object ? Boolean(object[snake] || object[camel]) : false
    }
    function hiddenOf(episode) {
        return flag(episode.lifecycle, "blocked_in_elixir", "blockedInElixir")
    }
    function hasFileOf(episode) {
        return episode.has_file === true || episode.hasFile === true
    }
    function stateOf(episode) {
        return String((episode.acquisition || ({})).state || "").toLowerCase()
    }
    function actionOf(episode) {
        return String((episode.acquisition || ({})).action || "").toLowerCase()
    }
    readonly property var underWay: ["review_needed", "queued", "searching", "downloading", "post_processing", "blocked"]
    // The server lets this one be asked for: its row offers Get, Search again or Try again, by
    // the same rule as the page's season list, so a press on a row never does nothing.
    function serverOffers(episode) {
        if (!episode || hiddenOf(episode)) {
            return false
        }
        var state = stateOf(episode)
        if (hasFileOf(episode) && (state === "" || state === "available")) {
            return false
        }
        var action = actionOf(episode)
        if (action !== "") {
            return action === "get_episode" || action === "search_again" || action === "try_again"
        }
        return underWay.indexOf(state) < 0
    }
    // What the server would refuse for its numbers (validate_target_input): an episode of a
    // season below 1, an episode number below 1, or, known by its number in the show alone, a
    // number below 1.
    function special(episode) {
        var season = numberOf(episode, "season_number", "seasonNumber")
        return specialsShown() || (season !== null && season < 1)
    }
    function numbersRefused(episode) {
        var season = numberOf(episode, "season_number", "seasonNumber")
        var number = numberOf(episode, "episode_number", "episodeNumber")
        if (season !== null && number !== null) {
            return number < 1
        }
        var absolute = numberOf(episode, "absolute_episode_number", "absoluteEpisodeNumber")
        return absolute !== null && absolute < 1
    }
    function canAsk(episode) {
        return serverOffers(episode) && !asked(episode) && !special(episode) && !numbersRefused(episode)
    }
    // "not_tried" | "nothing_found" | "failed"
    function groupOf(episode) {
        var state = stateOf(episode)
        var action = actionOf(episode)
        if (state === "no_results" || (state !== "failed" && action === "search_again")) return "nothing_found"
        if (state === "failed" || action === "try_again") return "failed"
        return "not_tried"
    }
    readonly property var whyNames: ({ "not_tried": "Not in your library yet", "nothing_found": "Nothing found last time",
                                       "failed": "The last search failed" })
    // The page's own copy of an episode, when the list handed in holds it.
    function current(episode) {
        var id = idOf(episode)
        for (var i = 0; id !== "" && episodes && i < episodes.length; ++i) {
            if (idOf(episodes[i]) === id) return episodes[i]
        }
        return episode
    }
    // The server refuses a press that names a key twice, so an episode the list holds twice is
    // offered once.
    function gettable() {
        var out = []
        var keys = {}
        for (var i = 0; episodes && i < episodes.length; ++i) {
            var key = sameKey(keyOf(episodes[i]))
            if (canAsk(episodes[i]) && keys[key] !== true) {
                keys[key] = true
                out.push(episodes[i])
            }
        }
        return out
    }

    // ---- opening ----

    function openForEpisode(episode) {
        if (!episode) {
            return false
        }
        var one = current(episode)
        origin = "episode"
        openEpisodeId = idOf(one)
        openEpisode = copied(one)
        picked = ({})
        refusedWords = ""
        var number = shownNumber(one)
        if (canAsk(one)) {
            scope = "episode"
            var only = {}
            only[openEpisodeId] = true
            picked = only
        } else {
            scope = "season"
            pickAll()
        }
        rangeFrom = number !== null ? String(number) : ""
        rangeTo = rangeFrom
        opening()
        return true
    }
    function openForSeason() {
        origin = "season"
        openEpisodeId = ""
        openEpisode = null
        scope = "season"
        refusedWords = ""
        pickAll()
        rangeFrom = ""
        rangeTo = ""
        opening()
        return true
    }
    function notOfferedWords(episode) {
        var name = shortName(episode)
        if (special(episode)) return specialsWords
        if (asked(episode)) return name + " is already being looked for."
        if (hiddenOf(episode)) return name + " is hidden, so it is not looked for."
        var state = stateOf(episode)
        if (state === "review_needed") return name + " is waiting for you in Downloads."
        if (underWay.indexOf(state) >= 0) return "Elixir is already getting " + name + "."
        if (hasFileOf(episode)) return name + " is already in your library."
        return name + " cannot be asked for here."
    }
    function pickAll() {
        var all = {}
        var list = gettable()
        for (var i = 0; i < list.length; ++i) {
            all[idOf(list[i])] = true
        }
        picked = all
    }
    // An earlier record may be out of date: it counts again only once this opening's request
    // has been answered.
    function opening() {
        if (sourcesTicket === 0) {
            sourcesKnown = false
            sourcesFailure = ""
        }
        present()
        loadSources()
    }

    // ---- asking what can download ----

    function loadSources() {
        if (!active || !signedIn()) {
            sourcesOwed = true
            return false
        }
        if (sourcesTicket !== 0) {
            return false
        }
        sourcesOwed = false
        sourcesFailure = ""
        var opened = apiClient.beginRequestTicket()
        sourcesTicket = opened
        apiClient.fetchManagerPreferences()
        apiClient.endRequestTicket(opened)
        return true
    }
    Settings.LoadWatch {
        id: sourcesWatch
        ticket: root.sourcesTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.sourcesTicket) {
                return
            }
            root.sourcesTicket = 0
            root.sourcesFailure = sourcesWatch.said
            root.present()
        }
    }
    function listOf(object, names) {
        for (var i = 0; object && i < names.length; ++i) {
            var value = object[names[i]]
            if (value instanceof Array && value.length > 0) return value
        }
        return []
    }
    // The add-on's own name: the server's label ends with its code name in brackets.
    function nameOf(provider) {
        var label = Plain.text(provider.displayLabel || provider.display_label || provider.label || provider.name
                               || provider.implementation)
        var plain = label.replace(/\s*\([^()]*\)\s*$/, "")
        return plain !== "" ? plain : (label !== "" ? label : "An add-on")
    }
    function takeSources(record) {
        var all = JSON.parse(JSON.stringify(record || ({})))
        var providers = mediaType() === "anime"
            ? listOf(all, ["animeSourceProviders", "anime_source_providers", "animeSourceCandidates", "anime_source_candidates"])
            : listOf(all, ["seriesSourceProviders", "series_source_providers", "tvSourceProviders", "tv_source_providers",
                           "seriesSourceCandidates", "series_source_candidates", "tvSourceCandidates", "tv_source_candidates"])
        var out = []
        for (var i = 0; i < providers.length; ++i) {
            var one = providers[i] || ({})
            var id = String(one.providerId || one.provider_id || one.id || "")
            if (id !== "") out.push({ id: id, text: nameOf(one) })
        }
        var pref = all.preferences || all.preferencesState || ({})
        savedSourceId = mediaType() === "anime"
            ? String(pref.animeSourceProviderId || pref.anime_source_provider_id || "")
            : String(pref.seriesSourceProviderId || pref.series_source_provider_id || "")
        sourceChoices = out
        sourcesKnown = true
        sourcesFailure = ""
        present()
    }
    function offered(id) {
        for (var i = 0; i < sourceChoices.length; ++i) {
            if (sourceChoices[i].id === id) return true
        }
        return false
    }
    function chooseSource(id) {
        var which = String(id || "")
        if (!offered(which)) {
            return false
        }
        pickedSourceId = which
        refusedWords = ""
        present()
        return true
    }

    // ---- the person's choices ----

    function choose(id) {
        var which = String(id || "")
        if (choiceModel.indexOfKey(which) < 0) {
            return false
        }
        scope = which
        refusedWords = ""
        present()
        return true
    }
    // A tick changed while the whole season or a run is chosen starts from what was chosen.
    function setTicked(id, on) {
        var which = String(id || "")
        var episode = null
        for (var i = 0; episodes && i < episodes.length; ++i) {
            if (idOf(episodes[i]) === which) episode = episodes[i]
        }
        if (episode === null || !canAsk(episode)) {
            return false
        }
        // With one episode to ask for, "Some episodes" is not offered: its tick stays as it is.
        if (choiceModel.indexOfKey("selected_targets") < 0) {
            return false
        }
        var next = {}
        if (scope !== "selected_targets") {
            var now = itemsFor(scope)
            for (var n = 0; n < now.length; ++n) next[idOf(now[n])] = true
            scope = "selected_targets"
        } else {
            for (var key in picked) {
                if (picked[key] === true) next[key] = true
            }
        }
        if (on === true) next[which] = true
        else delete next[which]
        picked = next
        refusedWords = ""
        present()
        return true
    }
    function pick(id) {
        var which = String(id || "")
        var known = picks.some(function(one) { return one.id === which })
        if (!known) {
            return false
        }
        var list = gettable()
        var next = {}
        for (var i = 0; i < list.length; ++i) {
            if (which === "all" || groupOf(list[i]) === which) next[idOf(list[i])] = true
        }
        picked = next
        scope = "selected_targets"
        refusedWords = ""
        present()
        return true
    }
    function setRun(from, to) {
        rangeFrom = String(from === undefined || from === null ? "" : from)
        rangeTo = String(to === undefined || to === null ? "" : to)
        refusedWords = ""
        present()
    }
    function setPreferDub(on) {
        preferDub = on === true
        refusedWords = ""
    }

    // An episode number: 5, E5, or S02E05 of the season shown.
    function runNumber(value) {
        var text = String(value || "").trim().toUpperCase()
        var full = text.match(/^S(\d{1,3})\s*E(\d{1,4})$/)
        if (full) {
            var season = seasonNumberNow()
            return season > 0 && Number(full[1]) !== season ? null : Number(full[2])
        }
        var plain = text.match(/^E?(\d{1,4})$/)
        return plain ? Number(plain[1]) : null
    }
    function runBounds() {
        var start = runNumber(rangeFrom)
        var end = runNumber(rangeTo)
        if (start === null || end === null) {
            return null
        }
        return start <= end ? { low: start, high: end } : { low: end, high: start }
    }
    function inRun(bounds) {
        var out = []
        if (bounds === null) return out
        var list = gettable()
        for (var i = 0; i < list.length; ++i) {
            // An anime episode may carry only its number in the show.
            var number = shownNumber(list[i])
            if (number !== null && number >= bounds.low && number <= bounds.high) out.push(list[i])
        }
        return out
    }

    // The episodes a choice asks for, in the season's order.
    function itemsFor(which) {
        if (which === "episode") {
            var one = openEpisode !== null ? current(openEpisode) : null
            return one !== null && canAsk(one) ? [one] : []
        }
        if (which === "season") {
            return gettable()
        }
        if (which === "range") {
            return inRun(runBounds())
        }
        if (which === "selected_targets") {
            return gettable().filter(function(one) { return picked[idOf(one)] === true })
        }
        return []
    }

    // ---- words ----

    function plural(count) {
        return count + (count === 1 ? " episode" : " episodes")
    }
    // "E7 and E8", "E3 to E8", "E2, E5 to E7 and E9": runs of three or more are joined.
    function numbersWords(list) {
        var numbers = []
        for (var i = 0; i < list.length; ++i) {
            var n = shownNumber(list[i])
            if (n !== null && numbers.indexOf(n) < 0) numbers.push(n)
        }
        numbers.sort(function(a, b) { return a - b })
        var parts = []
        for (var at = 0; at < numbers.length;) {
            var end = at
            while (end + 1 < numbers.length && numbers[end + 1] === numbers[end] + 1) end += 1
            if (end - at >= 2) {
                parts.push("E" + numbers[at] + " to E" + numbers[end])
            } else {
                for (var k = at; k <= end; ++k) parts.push("E" + numbers[k])
            }
            at = end + 1
        }
        if (parts.length <= 1) return parts.join("")
        return parts.slice(0, parts.length - 1).join(", ") + " and " + parts[parts.length - 1]
    }
    function episodeDetail(episode) {
        var season = numberOf(episode, "season_number", "seasonNumber")
        var head = shortName(episode)
        if (season !== null && season > 0) head = "S" + season + " · " + head
        var title = Plain.text(episode.title)
        return title !== "" ? head + "  " + title : head
    }

    // Puts everything the sheet shows into the properties and the two lists.
    function present() {
        var list = gettable()
        gettableCount = list.length
        var count = list.length
        var season = seasonWords()

        var episodeOffered = origin === "episode" && openEpisode !== null && canAsk(current(openEpisode))
        if (origin === "episode") {
            noteWords = openEpisode === null || episodeOffered ? "" : notOfferedWords(current(openEpisode))
        } else {
            noteWords = count > 0 ? ""
                : specialsShown() ? specialsWords
                : "Every episode of " + season + " is in your library or already being looked for."
        }
        var offers = []
        if (episodeOffered) {
            offers.push({ id: "episode", title: "This episode", detail: episodeDetail(current(openEpisode)) })
        }
        if (count >= (episodeOffered ? 2 : 1)) {
            offers.push({ id: "season", title: "Every missing episode in " + season, detail: plural(count) })
        }
        if (count > 1) {
            offers.push({ id: "selected_targets", title: "Some episodes", detail: "Tick the ones you want" })
            offers.push({ id: "range", title: "A run of episodes", detail: "From one episode to another" })
        }
        choiceModel.setItems(offers)
        if (choiceModel.indexOfKey(scope) < 0) {
            scope = offers.length > 0 ? offers[0].id : ""
        }

        var chosen = itemsFor(scope)
        var chosenIds = {}
        for (var c = 0; c < chosen.length; ++c) chosenIds[idOf(chosen[c])] = true
        var rows = []
        var groups = []
        for (var i = 0; i < list.length; ++i) {
            var one = list[i]
            var id = idOf(one)
            var number = shownNumber(one)
            var title = Plain.text(one.title)
            var group = groupOf(one)
            if (groups.indexOf(group) < 0) groups.push(group)
            rows.push({ id: id, number: number !== null ? number : "",
                        title: title !== "" ? title : (number !== null ? "Episode " + number : "Episode"),
                        whyWords: whyNames[group],
                        ticked: scope === "selected_targets" ? picked[id] === true : chosenIds[id] === true })
        }
        rowModel.setItems(rows)
        tickedWords = itemsFor("selected_targets").length + " ticked"

        var choicesOfPick = []
        if (count > 1) {
            choicesOfPick.push({ id: "all", text: seasonNumberNow() > 0 ? "All in " + season : "All" })
            choicesOfPick.push({ id: "none", text: "None" })
            if (groups.length > 1) {
                var names = { "not_tried": "Never looked for", "nothing_found": "Found nothing", "failed": "Failed" }
                var order = ["not_tried", "nothing_found", "failed"]
                for (var g = 0; g < order.length; ++g) {
                    if (groups.indexOf(order[g]) >= 0) choicesOfPick.push({ id: order[g], text: names[order[g]] })
                }
            }
        }
        if (JSON.stringify(choicesOfPick) !== JSON.stringify(picks)) {
            picks = choicesOfPick
        }

        var bounds = runBounds()
        var run = inRun(bounds)
        if (bounds === null) {
            runWords = ""
        } else {
            var span = bounds.high - bounds.low + 1
            var bit = bounds.low === bounds.high ? String(bounds.low) : bounds.low + " to " + bounds.high
            runWords = run.length === span
                ? plural(span) + ": " + bit + (seasonNumberNow() > 0 ? " of " + season : "") + "."
                : run.length === 0 ? "" : "Only " + run.length + " of episodes " + bit + " can be asked for."
        }

        var summary = ""
        var tone = ""
        if (scope === "range" && bounds === null) {
            summary = "Type a first and last episode, like 3 and 8."
            tone = "attention"
        } else if (scope === "range" && run.length === 0) {
            summary = "None of episodes " + bounds.low + (bounds.low === bounds.high ? "" : " to " + bounds.high)
                + " can be asked for."
            tone = "attention"
        } else if (scope === "selected_targets" && chosen.length === 0) {
            summary = "Tick at least one episode."
            tone = "attention"
        } else if (chosen.length > 0) {
            summary = plural(chosen.length) + (seasonNumberNow() > 0 ? " of " + season : "") + ": "
                + numbersWords(chosen) + "."
        }
        summaryWords = summary
        summaryTone = tone
        sendCount = chosen.length
        buttonWords = scope === "episode" ? "Look for this episode"
            : chosen.length > 0 ? "Look for " + plural(chosen.length) : "Look for episodes"

        var chosenSource = ""
        if (offered(pickedSourceId)) chosenSource = pickedSourceId
        else if (offered(savedSourceId)) chosenSource = savedSourceId
        else if (sourceChoices.length > 0) chosenSource = sourceChoices[0].id
        sourceId = chosenSource
        var name = ""
        for (var s = 0; s < sourceChoices.length; ++s) {
            if (sourceChoices[s].id === chosenSource) name = sourceChoices[s].text
        }
        sourceName = name

        canSend = sourcesState === "ready" && sourceId !== "" && chosen.length > 0
            && showTitle() !== "" && mediaId !== ""
    }

    // ---- the sender ----

    function hashOf(value) {
        var hash = 5381
        var text = String(value || "")
        for (var i = 0; i < text.length; ++i) {
            hash = ((hash << 5) + hash + text.charCodeAt(i)) | 0
        }
        return (hash >>> 0).toString(16)
    }
    function targetOf(episode) {
        var key = keyOf(episode)
        var target = {
            targetKey: key,
            mediaType: mediaType(),
            title: episode && episode.title ? episode.title : key,
            state: "pending",
            metadata: { mediaItemId: mediaId, libraryEpisodeId: episode && episode.id ? episode.id : "" }
        }
        var season = numberOf(episode, "season_number", "seasonNumber")
        var number = numberOf(episode, "episode_number", "episodeNumber")
        var absolute = numberOf(episode, "absolute_episode_number", "absoluteEpisodeNumber")
        // The server takes a season number only with an episode number.
        if (season !== null && number !== null) {
            target.seasonNumber = season
            target.episodeNumber = number
        }
        // A count in the show below 1 beside a good season and episode is refused by the server
        // and says nothing the two do not: it is left out.
        if (absolute !== null && absolute > 0) target.absoluteEpisodeNumber = absolute
        return target
    }
    function itemToSend() {
        var item = { title: showTitle() }
        var kept = detailsKept
        var year = kept && kept.year ? String(kept.year) : ""
        if (year !== "") {
            item.year = Number(year)
        }
        if (kept && kept.external_ids) {
            item.externalIds = kept.external_ids
        } else if (kept && kept.externalIds) {
            item.externalIds = kept.externalIds
        }
        return item
    }

    // Sends what the classic dialog sent for the same choice. Returns false, sending nothing,
    // when the choice cannot be sent.
    function send() {
        present()
        if (!active || !canSend) {
            return false
        }
        var which = scope
        var items = itemsFor(which)
        var targets = []
        var keys = []
        var ids = []
        for (var i = 0; i < items.length; ++i) {
            var target = targetOf(items[i])
            if (target.targetKey !== "") {
                targets.push(target)
                keys.push(target.targetKey)
                ids.push(idOf(items[i]))
            }
        }
        if (targets.length === 0) {
            return false
        }
        var number = seasonNumberNow()
        var requestTarget
        // The server joins `targets` with what `target` expands to (its targetKey, its
        // targetKeys, season with episode, its absolute number) and refuses a key named twice
        // (subscriptions.rs, intent_explicit_targets and validate_new_targets). Every key goes
        // once, in `targets`; the keys in `target.metadata` are not expanded.
        if (which === "episode") {
            requestTarget = { kind: "episode", title: targets[0].title, metadata: targets[0].metadata }
        } else {
            requestTarget = { kind: which, metadata: { mediaItemId: mediaId, seasonId: seasonId, targetKeys: keys } }
            if (number > 0) {
                requestTarget.seasonNumber = number
            }
        }
        var suffix = which + ":" + seasonId + ":" + keys.length + ":" + keys[0] + ":" + keys[keys.length - 1]
            + ":" + hashOf(keys.join("|"))
        var options = {
            sourceProviderId: sourceId,
            routePolicy: "debrid_first",
            requestMode: "one_shot",
            requestScope: which,
            metadataPolicy: "initial_only",
            completionPolicy: "terminal_selected_targets",
            monitorPolicy: "selected_targets",
            idempotencyKey: "one-shot:" + mediaId + ":" + suffix + ":" + sourceId,
            target: requestTarget,
            targets: targets,
            scope: { requestedFrom: "media_detail", mediaItemId: mediaId, requestScope: which, targetCount: targets.length }
        }
        if (mediaType() === "anime" && preferDub) {
            options.animeAudioPreference = { mode: "prefer_dub", language: "en" }
        }
        var item = itemToSend()
        var type = mediaType()
        var same = []
        for (var k = 0; k < keys.length; ++k) {
            same.push(sameKey(keys[k]))
        }
        sent = { keys: same, title: item.title, mediaType: type, mediaId: mediaId, count: keys.length, scope: which }
        sendOut = true
        sentWords = ""
        refusedWords = ""
        sentIntentId = ""
        apiClient.addMediaToAcquisition(type, item, options)
        requested(ids)
        return true
    }

    // The page's Ask has ended: ok when the press worked (a list the client fetched afterwards
    // may have failed), with the ticket's result.
    function answered(ok, result) {
        if (!sendOut || sent === null) {
            return                              // dropped by a sign-out, or not this store's
        }
        var was = sent
        sendOut = false
        if (ok) {
            var answer = copied(apiClient.mediaAddResult) || ({})
            var ours = answersOurs(answer, was)
            var refused = ours ? refusalsOf(answer, was) : []
            var keep = {}
            for (var key in askedKeys) {
                if (askedKeys[key] !== undefined) keep[key] = askedKeys[key]
            }
            for (var i = 0; i < was.keys.length; ++i) {
                if (!refused.some(function(one) { return one.key === was.keys[i] })) {
                    keep[was.keys[i]] = { serial: listSerial, lists: 0 }
                }
            }
            askedKeys = keep
            if (refused.length === was.count) {
                // The server took nothing: the press did not do what it said.
                var said = refusedWordsOf(refused)
                sentIntentId = ""
                sentWords = ""
                refusedWords = said
                present()
                finished(false, said)
                return
            }
            var words = ours ? wordsOf(refused.length, was) : leadOf("Asked for " + plural(was.count), was)
            sentIntentId = ours ? Plain.text(answer.intentId) : ""
            sentWords = words
            present()
            finished(true, words)
            return
        }
        present()
        if (result && result.cancelled === true) {
            return                              // cut off by a sign-out: nothing to tell
        }
        var failed = result && result.gaveUp === true ? gaveUpWords : failedWords(result)
        finished(false, failed)
    }
    function failedWords(result) {
        var why = Plain.reason(Plain.firstMessage(result))
        return why === "" ? failWords : failWords + " " + why
    }

    // By the time the ticket ends another add may have answered: the answer held is this press's
    // only when it names the same title and kind and holds every episode asked for.
    function answersOurs(answer, was) {
        if (Plain.text(answer.title) !== was.title || Plain.text(answer.mediaType) !== was.mediaType) {
            return false
        }
        var targets = ((answer.detail || ({})).targets) || []
        if (!(targets instanceof Array) || targets.length === 0) {
            return false
        }
        var held = {}
        for (var i = 0; i < targets.length; ++i) {
            held[sameKey((targets[i] || ({})).targetKey)] = true
        }
        return was.keys.every(function(key) { return held[key] === true })
    }
    // The refusals that name a key this press sent, one each: { key, reason }. A refusal of
    // another episode of the same record is not this press's.
    function refusalsOf(answer, was) {
        var out = []
        var blockers = (answer.blockers instanceof Array) ? answer.blockers : []
        for (var i = 0; i < blockers.length; ++i) {
            var one = blockers[i] || ({})
            var key = sameKey(one.targetKey)
            if (was.keys.indexOf(key) >= 0 && !out.some(function(seen) { return seen.key === key })) {
                out.push({ key: key, reason: Plain.text(one.reason) })
            }
        }
        return out
    }
    // The server's reason, unless it is put in the server's own codes.
    function refusedWordsOf(refused) {
        var reason = refused.length > 0 ? refused[0].reason : ""
        if (reason === "" || /acquisition|target|provider|source|route|candidate|scope|request/i.test(reason)) {
            return failWords
        }
        var why = Plain.reason(reason)
        return why === "" ? failWords : failWords + " " + why
    }
    // The title is named when the page shows another title by now.
    function leadOf(sentence, was) {
        return was.mediaId !== mediaId && was.title !== "" ? sentence + " of " + was.title + "." : sentence + "."
    }
    // "Looking for this episode.", "Looking for 2 episodes.", "Looking for 1 episode. 1 could
    // not be asked for.": of this press's own keys alone, named as its button named them.
    function wordsOf(refusedCount, was) {
        var looking = was.count - refusedCount
        var words = leadOf("Looking for " + (was.scope === "episode" ? "this episode" : plural(looking)), was)
        return refusedCount > 0 ? words + " " + refusedCount + " could not be asked for." : words
    }

    // ---- what the client says ----

    // After a press worked, an episode asked for stays out of the sheet until a list shows the
    // server's own word on it. The first list from the server after the answer may have been
    // asked for before the press and still show it missing; a search that ended at once leaves
    // it offered in every later list, so it is offered again at the second. Only a new
    // listSerial is a list from the server, whichever of the two the page gives first.
    function reconcile() {
        var keep = {}
        var any = false
        for (var key in askedKeys) {
            var was = askedKeys[key]
            if (was === undefined) continue
            any = true
            var stillMissing = true
            for (var i = 0; episodes && i < episodes.length; ++i) {
                if (sameKey(keyOf(episodes[i])) === key && !serverOffers(episodes[i])) stillMissing = false
            }
            var lists = was.serial !== listSerial ? was.lists + 1 : was.lists
            if (stillMissing && lists < 2) keep[key] = { serial: listSerial, lists: lists }
        }
        if (any) askedKeys = keep
    }
    onEpisodesChanged: {
        reconcile()
        present()
    }
    onListSerialChanged: {
        reconcile()
        present()
    }
    onSeasonIdChanged: forgetChoices()
    onMediaIdChanged: forgetChoices()
    onDetailsChanged: {
        detailsKept = copied(details)
        present()
    }
    onKindChanged: present()
    onSeasonsChanged: present()
    onSeasonNumberChanged: present()
    onActiveChanged: {
        if (active && sourcesOwed) {
            loadSources()
        }
    }
    // Another season or title: its ticks, its run and what was asked for are not this one's.
    function forgetChoices() {
        picked = ({})
        askedKeys = ({})
        rangeFrom = ""
        rangeTo = ""
        refusedWords = ""
        openEpisode = null
        openEpisodeId = ""
        present()
    }

    Connections {
        target: apiClient
        function onRequestFinished(ticket, ok, result) {
            if (ticket === 0 || ticket !== root.sourcesTicket) {
                return
            }
            root.sourcesTicket = 0
            // A record whose only failure is a list a page's slot fetched afterwards still came.
            if (ok || Plain.onlyFollowUps(result)) {
                root.takeSources(apiClient.mediaManagerPreferences)
            } else if (result && result.cancelled === true) {
                root.present()
            } else {
                var message = Plain.firstMessage(result)
                root.sourcesFailure = message !== "" ? message : "Request failed."
                root.present()
            }
        }
        // Signing out or another server: the next person, or the next server, may differ.
        function onAuthTokenChanged() {
            if (!root.signedIn()) {
                root.dropAll()
            } else if (root.sourcesOwed) {
                root.loadSources()
            }
        }
        function onBaseUrlChanged() { root.dropAll() }
    }

    function dropAll() {
        sourcesTicket = 0
        sourcesOwed = false
        sourcesKnown = false
        sourcesFailure = ""
        sourceChoices = []
        savedSourceId = ""
        pickedSourceId = ""
        sendOut = false
        sent = null
        askedKeys = ({})
        picked = ({})
        sentWords = ""
        refusedWords = ""
        sentIntentId = ""
        rangeFrom = ""
        rangeTo = ""
        openEpisode = null
        openEpisodeId = ""
        present()
    }

    Component.onCompleted: {
        detailsKept = copied(details)
        present()
    }
}
