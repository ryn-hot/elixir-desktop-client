import QtQuick
import Elixir 1.0
import "../settings" as Settings
import "../Plain.js" as Plain

// What the sheet "Add <title>" shows for one search result, with the person's choices of how
// much of the show to get, and the plain sender of the add.
//
// The page calls open() with the result's kind, the result itself, the add-on that downloads
// and the add-ons offered, as the classic page opened its dialog. The store keeps copies of what
// it is handed: a value from a client's property reads the client's next answer. The list of
// seasons and episodes is asked for then, under the store's own ticket, and again only through
// reload() ("Try again") or setSource() ("Downloads through"), one at a time: while a list is
// out (`reloading`) neither asks. The client empties its copy of that list before every request
// and tells of a new one only when it differs, so the store never listens to it: it reads the
// client's copy when its own ticket ends. Nothing else in the new look asks for this list and
// the client drops the answers of all but its newest request, so that copy is the store's own
// list; only its kind is checked. The server writes the title's ids its own way (for anime,
// those of the season chain's root), so the ids are not compared.
//
// What the person chose (how much, the season, the ticks, the run, the dub, the add-on) is
// theirs: it is kept per title for as long as the store lives, across seasons, a reload and a
// change of add-on. Ticks are kept by the episode's key. A tick whose episode the new list no
// longer holds is dropped, and `noticeWords` says so once.
//
// The add is plain: the page runs it inside the blue button's Ask, and hands the Ask's end back.
//     Glasshouse.Ask { id: adding; failWords: store.addFailWords; onFinished: function(ok, result) { store.addEnded(ok, result) } }
//     adding.run(function() { store.add() })
// It sends exactly what the classic dialog sent for the same choice. When it worked the store
// says `added(rowKey, intentId, words)` and closes the sheet.
//
// Nothing is asked while `active` is false; what was asked meanwhile is owed until it is true.
// A sign-out or another server drops everything: the next person may be someone else.
Item {
    id: root
    visible: false

    property bool active: false
    // How long the list is waited for. A test shortens it.
    property int loadLimit: 60000

    // ---- what the sheet is opened for ----

    property bool opened: false
    property string kind: ""                   // "movie", "series" or "anime", as the page names kinds
    property var item: ({})                    // the search result, as the page holds it; never changed
    property string rowKey: ""                 // the page's key of the result's row; handed back in added()
    property var sources: []                   // { id, label }: the add-ons that can download
    property string sourceId: ""

    // ---- the list ----

    property double previewTicket: 0
    property bool owed: false                  // a load asked for while hidden or signed out
    property bool reasked: false               // the answer was another request's; asked once more
    property var preview: null                 // the list taken, or null
    property bool loadFailed: false
    property string loadFailure: ""            // the client's own message; loadReason says it
    readonly property string loadReason: loadFailed ? Plain.reason(loadFailure) : ""

    // ---- the person's choices for the title shown ----

    property string how: ""                    // "whole", "season", "some" or "run"; "" before the list
    // The season shown; noSeason before a list has chosen one. 0 is a real season (Specials).
    readonly property int noSeason: -1
    property int season: noSeason
    property var ticks: ({})                   // episode key -> true
    property string runFrom: ""
    property string runTo: ""
    property string filterText: ""             // the words the episode rows of a long season are filtered by
    property bool dub: false
    property bool touched: false               // the person chose how much: the list does not choose again
    property var kept: ({})                    // the choices of each title, by its key

    // ---- what the page shows (set by present()) ----

    // "closed", "loading", "failed", "blocked", "empty" or "ready"
    property string phase: "closed"
    property bool reloading: false             // a list is on its way, in whatever phase: nothing else is asked
    property string heading: ""
    property string subWords: ""
    property var choices: []                   // { id, title, detail }: only those the list allows
    property var seasons: []                   // { number, text, count }
    property bool showSeasons: false
    property var sourceChoices: []             // { id, text }
    property bool showSources: false           // more than one add-on: "Downloads through" can be chosen, also when blocked
    property string singleSourceWords: ""      // "Downloads through <name>." when only one add-on can download
    property bool showDub: false
    property var blockers: []                  // { code, words, action, actionWords }
    property string blockerWords: ""
    property string blockerAction: ""          // "settings", "addons", "retry" or ""
    property string blockerActionWords: ""
    property string summaryWords: ""
    property bool summaryOff: false            // the summary is the orange reason the button is off
    property string noticeWords: ""
    property string buttonWords: "Add"
    property bool canAdd: false
    property string tickedWords: "0 ticked"
    property string allInSeasonWords: ""       // "All in Season 2", or "All 14 shown" while filtered; "" when nothing is shown
    property bool filterShown: false           // the season shown is long enough to want a filter
    property string filterEmptyWords: ""       // said where the rows would be, while a filter lets none through
    property bool clearAllShown: false         // ticks lie outside the season shown
    property bool runFromBad: false            // "From" holds what cannot be read as an episode
    property bool runToBad: false

    KeyedListModel {
        id: episodeModel
        keyFields: ["key"]
        fields: ["key", "number", "title", "airWords", "ticked"]
    }
    // The episodes of the season chosen, with their ticks.
    readonly property alias episodes: episodeModel

    readonly property string loadingWords: "Loading the episodes…"
    readonly property string loadFailedWords: "Could not load the episodes."
    readonly property string tryAgainWords: "Try again"
    readonly property string emptyWords: "Elixir found no episodes of this show to add yet."
    readonly property string sourceWords: "Downloads through"
    readonly property string dubWords: "Prefer an English dub"
    readonly property string noneWords: "None"
    readonly property string fromWords: "From"
    readonly property string toWords: "To"
    readonly property string runHintWords: "Episode numbers, like 3 and 8."
    readonly property string cancelWords: "Cancel"
    readonly property string addingWords: "Adding"
    readonly property string addFailWords: "Could not add them."

    signal added(string rowKey, string intentId, string words)

    // ---- the add out ----

    property bool addOut: false
    property var caught: null                  // the add's answer, caught as the client told of it
    property var lastAnswers: ({})             // the last answer of each title's add, by its key
    property string addKey: ""
    property string addRowKey: ""
    property string addTitle: ""
    property string addMediaType: ""
    property string addWords: ""

    // ---- small helpers ----

    function text(value) {
        return value === undefined || value === null || typeof value === "object" ? "" : String(value)
    }
    // A list from the client is not a JavaScript array to the engine's own question, though it
    // works as one: `instanceof Array` holds for both. (tests/ClientListsCheck.cmake keeps it so.)
    function isObject(value) {
        return value !== null && value !== undefined && typeof value === "object" && !(value instanceof Array)
    }
    function has(from, name) {
        return isObject(from) && Object.prototype.hasOwnProperty.call(from, name)
    }
    function copy(value) {
        return value === undefined || value === null ? value : JSON.parse(JSON.stringify(value))
    }
    function signedIn() {
        return String(apiClient.authToken || "") !== ""
    }
    function plural(count, one, many) {
        return count === 1 ? one : many
    }
    function episodesWords(count) {
        return count + plural(count, " episode", " episodes")
    }
    function kindKey(value) {
        var given = text(value).trim().toLowerCase()
        return given === "series" || given === "tv" ? "series" : given === "anime" ? "anime" : "movie"
    }
    function isMovie() {
        return kindKey(kind) === "movie"
    }
    function titleOf() {
        return text(item.title || item.name).trim()
    }
    function titleKey() {
        if (rowKey !== "") {
            return rowKey
        }
        return kindKey(kind) + "|" + titleOf().toLowerCase() + "|" + text(item.year)
    }
    function seasonText(number) {
        return number > 0 ? "Season " + number : "Specials"
    }

    // ---- opening and closing ----

    // kind and item as the page holds them; sourceId the add-on that downloads ("" for the
    // first offered); sourceList [{ id, label }]; key the page's own key of the result's row.
    function open(mediaKind, result, chosenSource, sourceList, key) {
        if (opened) {
            saveChoices()
        }
        kind = text(mediaKind)
        item = isObject(result) ? copy(result) : ({})
        rowKey = text(key)
        sources = (sourceList instanceof Array) ? copy(sourceList) : []
        var wanted = text(chosenSource)
        if (wanted === "" && sources.length > 0) {
            wanted = text(sources[0].id)
        }
        sourceId = wanted
        restoreChoices()
        filterText = ""
        preview = null
        loadFailed = false
        loadFailure = ""
        noticeWords = ""
        previewTicket = 0
        owed = false
        reasked = false
        opened = true
        load(false)
        present()
        return true
    }

    // The sheet goes; the person's choices stay for the next time it opens for this title. A
    // list still out is let go.
    function close() {
        if (!opened) {
            return false
        }
        saveChoices()
        opened = false
        previewTicket = 0
        owed = false
        loadFailed = false
        loadFailure = ""
        preview = null
        noticeWords = ""
        filterText = ""
        present()
        return true
    }

    function saveChoices() {
        var all = kept
        all[titleKey()] = { how: how, season: season, ticks: copy(ticks), runFrom: runFrom, runTo: runTo,
                            dub: dub, touched: touched, sourceId: sourceId }
        kept = all
    }
    function restoreChoices() {
        var saved = kept[titleKey()]
        if (saved === undefined) {
            how = ""
            season = noSeason
            ticks = ({})
            runFrom = ""
            runTo = ""
            dub = false
            touched = false
            return
        }
        how = saved.how
        season = saved.season
        ticks = copy(saved.ticks)
        runFrom = saved.runFrom
        runTo = saved.runTo
        dub = saved.dub
        touched = saved.touched
        for (var i = 0; i < sources.length; ++i) {
            if (text(sources[i].id) === saved.sourceId && saved.sourceId !== "") {
                sourceId = saved.sourceId
            }
        }
    }

    // ---- asking for the list ----

    // One request, under the store's own ticket, and none while one is out. `again` is the
    // store's own second ask after an answer that turned out to be another request's.
    function load(again) {
        if (!opened || previewTicket !== 0) {
            return false
        }
        if (!again) {
            reasked = false
        }
        loadFailed = false
        loadFailure = ""
        if (!active || !signedIn()) {
            owed = true
            present()
            return false
        }
        owed = false
        var opening = apiClient.beginRequestTicket()
        apiClient.fetchFindMediaScopePreview(kind, item, sourceId)
        apiClient.endRequestTicket(opening)
        previewTicket = opening
        present()
        return true
    }

    // "Try again".
    function reload() {
        return load(false)
    }

    // "Downloads through": the list is asked for again for that add-on; the ticks stay. Also
    // while blocked, as the add-on chosen may be the one that cannot list the show.
    function setSource(id) {
        var wanted = text(id)
        if (!opened || wanted === sourceId || previewTicket !== 0) {
            return false
        }
        var known = false
        for (var i = 0; i < sources.length; ++i) {
            known = known || text(sources[i].id) === wanted
        }
        if (!known) {
            return false
        }
        sourceId = wanted
        return load(false)
    }

    function failLoad(message) {
        previewTicket = 0
        loadFailed = true
        loadFailure = text(message)
        present()
    }

    // The client's copy is the store's list unless another request emptied it or it is of
    // another kind.
    function answersThis(held) {
        if (!isObject(held) || Object.keys(held).length === 0) {
            return false
        }
        var media = held.media
        return !isObject(media) || text(media.kind) === "" || kindKey(media.kind) === kindKey(kind)
    }

    function takePreview(held) {
        preview = copy(held)
        var listed = allKeys()
        var left = ({})
        var dropped = 0
        for (var key in ticks) {
            if (listed[key] === true) {
                left[key] = true
            } else {
                dropped += 1
            }
        }
        ticks = left
        noticeWords = dropped === 0 ? ""
            : dropped + plural(dropped, " ticked episode is", " ticked episodes are") + " no longer listed."
        settleChoices()
        present()
    }

    // A choice the new list does not allow is chosen again, as is a season it does not hold; a
    // choice the person made and the list allows is left alone.
    function settleChoices() {
        var list = seasonList()
        if (seasonOf(list, season) === null) {
            season = defaultSeason(list)
            filterText = ""
        }
        var allowed = choicesOf(list).map(function(one) { return one.id })
        if (!touched || allowed.indexOf(how) < 0) {
            how = defaultHow(list, allowed)
        }
    }

    Settings.LoadWatch {
        id: loadWatch
        ticket: root.previewTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket === root.previewTicket) {
                root.failLoad(loadWatch.said)
            }
        }
    }

    // ---- what the list holds ----

    function capability(camel, snake) {
        var caps = preview && isObject(preview.capabilities) ? preview.capabilities : ({})
        var value = caps[camel]
        if (value === undefined || value === null) {
            value = caps[snake]
        }
        return value === undefined || value === null ? true : value === true
    }
    function keyOf(episode) {
        return text(episode.targetKey || episode.target_key)
    }
    // The first of the values given that is there: a 0 is a number.
    function firstOf(first, second, fallback) {
        return first !== undefined && first !== null ? first
             : second !== undefined && second !== null ? second : fallback
    }
    function numberOf(value) {
        var number = Number(value || 0)
        return isFinite(number) ? number : 0
    }
    // The seasons with episodes that can be asked for: { number, text, episodes, keys }.
    function seasonList() {
        var seasons = preview && (preview.seasons instanceof Array) ? preview.seasons : []
        var out = []
        for (var i = 0; i < seasons.length; ++i) {
            var number = numberOf(firstOf(seasons[i].seasonNumber, seasons[i].season_number))
            var episodes = (seasons[i].episodes instanceof Array) ? seasons[i].episodes : []
            var listed = []
            var keys = []
            for (var j = 0; j < episodes.length; ++j) {
                var key = keyOf(episodes[j])
                if (key !== "") {
                    listed.push(episodes[j])
                    keys.push(key)
                }
            }
            if (keys.length > 0) {
                out.push({ number: number, text: seasonText(number), episodes: listed, keys: keys })
            }
        }
        return out
    }
    function seasonOf(list, number) {
        for (var i = 0; i < list.length; ++i) {
            if (list[i].number === number) {
                return list[i]
            }
        }
        return null
    }
    // A season longer than this offers a filter, as a long anime season is hard to scroll.
    readonly property int filterFrom: 12
    // The rows of a season the filter lets through: { episodes, keys }, or null for no season.
    function rowsOf(shown) {
        if (shown === null) {
            return null
        }
        var needle = shown.keys.length > filterFrom ? text(filterText).trim().toLowerCase() : ""
        if (needle === "") {
            return { episodes: shown.episodes, keys: shown.keys }
        }
        var out = { episodes: [], keys: [] }
        for (var i = 0; i < shown.episodes.length; ++i) {
            var episode = shown.episodes[i]
            var number = numberOf(firstOf(episode.episodeNumber, episode.episode_number))
            var absolute = numberOf(firstOf(episode.absoluteEpisodeNumber, episode.absolute_episode_number))
            var held = (number > 0 && String(number).indexOf(needle) >= 0)
                || (absolute > 0 && String(absolute).indexOf(needle) >= 0)
                || text(episode.title).toLowerCase().indexOf(needle) >= 0
            if (held) {
                out.episodes.push(episode)
                out.keys.push(shown.keys[i])
            }
        }
        return out
    }
    function allKeys() {
        var keys = ({})
        var list = seasonList()
        for (var i = 0; i < list.length; ++i) {
            for (var j = 0; j < list[i].keys.length; ++j) {
                keys[list[i].keys[j]] = true
            }
        }
        return keys
    }
    function totalOf(list) {
        var count = 0
        for (var i = 0; i < list.length; ++i) {
            count += list[i].keys.length
        }
        return count
    }
    // The season an anime's name points to, as the classic dialog read it.
    function seasonInName() {
        if (kindKey(kind) !== "anime") {
            return 0
        }
        var name = titleOf().toLowerCase()
        var ordinal = name.match(/\b(\d+)(?:st|nd|rd|th)\s+season\b/)
        if (ordinal && ordinal.length > 1) {
            return Number(ordinal[1])
        }
        var explicit = name.match(/\bseason\s+(\d+)\b/)
        if (explicit && explicit.length > 1) {
            return Number(explicit[1])
        }
        var words = { "second": 2, "third": 3, "fourth": 4, "fifth": 5, "sixth": 6, "seventh": 7, "eighth": 8,
                      "ninth": 9, "tenth": 10 }
        for (var word in words) {
            if (name.indexOf(word + " season") >= 0) {
                return words[word]
            }
        }
        return 0
    }
    // An anime's season as the classic dialog chose it; else the first numbered season, as the list starts with the
    // specials where it has them.
    function defaultSeason(list) {
        if (list.length === 0) {
            return noSeason
        }
        if (kindKey(kind) === "anime") {
            var named = seasonInName()
            if (named > 0 && seasonOf(list, named) !== null) {
                return named
            }
            if (seasonOf(list, 1) !== null) {
                return 1
            }
        }
        for (var i = 0; i < list.length; ++i) {
            if (list[i].number > 0) {
                return list[i].number
            }
        }
        return list[0].number
    }
    // One season first when there is more than one, as the classic dialog chose; else the
    // whole show.
    function defaultHow(list, allowed) {
        if (allowed.indexOf("season") >= 0) {
            return "season"
        }
        if (allowed.indexOf("whole") >= 0) {
            return "whole"
        }
        return allowed.length > 0 ? allowed[0] : ""
    }
    // A choice is shown only when the list allows it and something can be sent with it. "One
    // season" of a show with one season is the whole show, so it is not shown twice.
    function choicesOf(list) {
        var out = []
        if (preview === null) {
            return out
        }
        var total = totalOf(list)
        if (isMovie()) {
            if (capability("entireTitle", "entire_title")) {
                out.push({ id: "whole", title: "The whole movie", detail: "Once" })
            }
            return out
        }
        if (total > 0 && capability("entireTitle", "entire_title")) {
            out.push({ id: "whole", title: "The whole show", detail: episodesWords(total) + ", once" })
        }
        if (list.length > 1 && capability("seasons", "seasons")) {
            var chosen = seasonOf(list, season)
            out.push({ id: "season", title: "One season",
                       detail: chosen === null ? "Choose a season"
                                               : chosen.text + "  ·  " + episodesWords(chosen.keys.length) })
        }
        if (total > 0 && capability("selectedEpisodes", "selected_episodes")) {
            out.push({ id: "some", title: "Some episodes", detail: "Tick the ones you want" })
        }
        if (total > 0 && capability("episodeRange", "episode_range")) {
            out.push({ id: "run", title: "A run of episodes", detail: "From one episode to another" })
        }
        return out
    }

    // ---- why it cannot be added ----

    function blockerOf(code, message, detail) {
        var known = {
            missing_metadata_credentials: ["Elixir needs its TV listings key to list episodes.", "settings", "Open Settings"],
            source_provider_unavailable: ["Nothing can download episodes yet.", "addons", "Open Add-ons"],
            missing_provider: ["Nothing can download episodes yet.", "addons", "Open Add-ons"],
            ambiguous_identity: ["Elixir could not tell which show this is.", "", ""],
            metadata_unavailable: ["The episode list could not be fetched just now.", "retry", "Try again"]
        }
        var plain = known[code]
        if (plain !== undefined) {
            return { code: code, words: plain[0], action: plain[1], actionWords: plain[2] }
        }
        // A code the app does not know: the server's own sentence, marked as its own.
        var said = [text(message).trim(), text(detail).trim()].filter(function(one) { return one !== "" }).join(" ")
        return { code: code, words: said === "" ? "Elixir cannot add this just now." : "“" + said + "”",
                 action: "", actionWords: "" }
    }
    function blockerList() {
        var given = preview && (preview.blockers instanceof Array) ? preview.blockers : []
        var out = []
        var seen = ({})
        function add(one) {
            if (seen[one.words] !== true) {
                seen[one.words] = true
                out.push(one)
            }
        }
        for (var i = 0; i < given.length; ++i) {
            if (isObject(given[i])) {
                add(blockerOf(text(given[i].code), given[i].message, given[i].detail))
            }
        }
        // Nothing can be sent without an add-on that downloads, whatever the server said.
        if (sourceId === "") {
            add(blockerOf("missing_provider"))
        }
        return out
    }

    // ---- the choices ----

    function choose(id) {
        var wanted = text(id)
        var allowed = choicesOf(seasonList()).map(function(one) { return one.id })
        if (!opened || allowed.indexOf(wanted) < 0) {
            return false
        }
        how = wanted
        touched = true
        noticeWords = ""
        present()
        return true
    }
    function chooseSeason(number) {
        var wanted = Number(number)
        if (!opened || seasonOf(seasonList(), wanted) === null) {
            return false
        }
        if (wanted !== season) {
            filterText = ""
        }
        season = wanted
        noticeWords = ""
        present()
        return true
    }
    function setTicked(key, on) {
        var which = text(key)
        if (!opened || allKeys()[which] !== true) {
            return false
        }
        var next = copy(ticks)
        if (on === true) {
            next[which] = true
        } else {
            delete next[which]
        }
        ticks = next
        noticeWords = ""
        present()
        return true
    }
    // "All in Season 2" (or "All 14 shown"): the rows shown are added to what is ticked
    // elsewhere; rows the filter hides keep what they had.
    function tickAllInSeason() {
        var rows = opened ? rowsOf(seasonOf(seasonList(), season)) : null
        if (rows === null || rows.keys.length === 0) {
            return false
        }
        var next = copy(ticks)
        for (var i = 0; i < rows.keys.length; ++i) {
            next[rows.keys[i]] = true
        }
        ticks = next
        noticeWords = ""
        present()
        return true
    }
    // "None": the rows shown are unticked; the others keep their ticks.
    function tickNone() {
        var rows = opened ? rowsOf(seasonOf(seasonList(), season)) : null
        if (rows === null) {
            return false
        }
        var next = copy(ticks)
        for (var i = 0; i < rows.keys.length; ++i) {
            delete next[rows.keys[i]]
        }
        ticks = next
        noticeWords = ""
        present()
        return true
    }
    // "Clear all": every season is unticked.
    function clearAll() {
        if (!opened) {
            return false
        }
        ticks = ({})
        noticeWords = ""
        present()
        return true
    }
    // "Filter episodes": the rows of the season shown are those whose number, absolute number or
    // name holds the words. The ticks it hides are kept.
    function setFilter(value) {
        if (!opened) {
            return false
        }
        filterText = text(value)
        present()
        return true
    }
    function setRunFrom(value) {
        runFrom = text(value)
        noticeWords = ""
        present()
    }
    function setRunTo(value) {
        runTo = text(value)
        noticeWords = ""
        present()
    }
    function setDub(on) {
        if (kindKey(kind) !== "anime") {
            return false
        }
        dub = on === true
        present()
        return true
    }

    // ---- a run of episodes, read as the classic dialog read it ----

    function parseEpisode(value) {
        var given = text(value).trim().toUpperCase()
        if (given === "") {
            return null
        }
        var seasonEpisode = given.match(/^S(\d{1,4})E(\d{1,5})$/)
        if (seasonEpisode && seasonEpisode.length >= 3) {
            return { seasonNumber: Number(seasonEpisode[1]), episodeNumber: Number(seasonEpisode[2]) }
        }
        var absolute = given.match(/^A(\d{1,6})$/)
        if (absolute && absolute.length >= 2) {
            return { absoluteEpisodeNumber: Number(absolute[1]) }
        }
        var plain = given.match(/^E?(\d{1,6})$/)
        if (plain && plain.length >= 2) {
            return { episodeNumber: Number(plain[1]) }
        }
        return null
    }
    // What a field of the run holds cannot be read as an episode (an empty one is only unsaid).
    function unreadable(value) {
        if (text(value).trim() === "") {
            return false
        }
        var episode = parseEpisode(value)
        return episode === null || Number(firstOf(episode.episodeNumber, episode.absoluteEpisodeNumber, 0)) <= 0
    }
    // { keys, words } or { off: the reason it cannot be sent }. The words are of the episodes
    // the list holds, and say so when a bound lies past the last of them.
    function runOf(list) {
        if (text(runFrom).trim() === "" || text(runTo).trim() === "") {
            return { off: "Type the first and last episode." }
        }
        var start = parseEpisode(runFrom)
        var end = parseEpisode(runTo)
        if (start === null || end === null) {
            return { off: "Type episode numbers, like 3 and 8." }
        }
        var inSeason = start.seasonNumber !== undefined ? start.seasonNumber : season
        if (end.seasonNumber !== undefined && end.seasonNumber !== inSeason) {
            return { off: "A run stays in one season." }
        }
        var absolute = start.absoluteEpisodeNumber !== undefined || end.absoluteEpisodeNumber !== undefined
        var first = absolute ? start.absoluteEpisodeNumber : start.episodeNumber
        var last = absolute ? end.absoluteEpisodeNumber : end.episodeNumber
        if (first === undefined || last === undefined || first <= 0 || last <= 0) {
            return { off: "Type episode numbers, like 3 and 8." }
        }
        var low = Math.min(first, last)
        var high = Math.max(first, last)
        var keys = []
        var lowest = 0
        var highest = 0
        var top = 0                               // the last episode's number among those counted
        var counted = 0
        for (var i = 0; i < list.length; ++i) {
            for (var j = 0; j < list[i].episodes.length; ++j) {
                var episode = list[i].episodes[j]
                var episodeSeason = numberOf(firstOf(episode.seasonNumber, episode.season_number, list[i].number))
                if (!absolute && episodeSeason !== inSeason) {
                    continue
                }
                var number = absolute ? numberOf(firstOf(episode.absoluteEpisodeNumber, episode.absolute_episode_number))
                                      : numberOf(firstOf(episode.episodeNumber, episode.episode_number))
                counted += 1
                top = Math.max(top, number)
                if (number >= low && number <= high) {
                    keys.push(list[i].keys[j])
                    lowest = lowest === 0 ? number : Math.min(lowest, number)
                    highest = Math.max(highest, number)
                }
            }
        }
        var past = ""
        if (high > top && counted > 0) {
            past = absolute ? " The last episode is number " + top + "."
                            : " " + seasonText(inSeason) + " has " + episodesWords(counted) + "."
        }
        if (keys.length === 0) {
            var typed = low === high ? String(low) : low + " to " + high
            return { off: (absolute || list.length === 1 ? "No episode is numbered " + typed + "."
                                                         : "No episode of " + seasonText(inSeason) + " is numbered " + typed + ".")
                          + past }
        }
        var span = lowest === highest ? String(lowest) : lowest + " to " + highest
        var words = episodesWords(keys.length) + ": " + span
        if (absolute) {
            words += ", counted from the first episode."
        } else if (list.length === 1) {
            words += "."
        } else {
            words += " of " + seasonText(inSeason) + "."
        }
        return { keys: keys, words: words + past, absolute: absolute, season: inSeason, lowest: lowest, highest: highest }
    }

    // ---- what would be sent ----

    function tickedKeys(list) {
        var out = []
        for (var i = 0; i < list.length; ++i) {
            for (var j = 0; j < list[i].keys.length; ++j) {
                if (ticks[list[i].keys[j]] === true) {
                    out.push(list[i].keys[j])
                }
            }
        }
        return out
    }

    // The scope the add sends for the choice now, as the classic dialog built it. The server
    // takes a run's episodes by their keys, but writes what Downloads says was asked for
    // ("S02E03-S02E06 requested") from its season and bounds: so a run sends the season it is in
    // and the lowest and highest episodes found, never the numbers typed or the season shown. A
    // run counted from the first episode is in no season, and sends none.
    function scopeNow() {
        var list = seasonList()
        if (how === "whole") {
            return { type: "entire_title" }
        }
        if (how === "season") {
            // The server takes no season of number 0: its episodes go as ticked ones.
            if (season <= 0) {
                var specials = seasonOf(list, season)
                return { type: "selected_targets", targetKeys: specials === null ? [] : specials.keys }
            }
            return { type: "season", seasonNumber: season }
        }
        if (how === "some") {
            return { type: "selected_targets", targetKeys: tickedKeys(list) }
        }
        if (how === "run") {
            var run = runOf(list)
            if (run.keys === undefined) {
                return { type: "range", targetKeys: [] }
            }
            if (run.absolute) {
                return { type: "range", targetKeys: run.keys,
                         absoluteEpisodeStart: run.lowest, absoluteEpisodeEnd: run.highest }
            }
            return { type: "range", targetKeys: run.keys, seasonNumber: run.season,
                     episodeStart: run.lowest, episodeEnd: run.highest }
        }
        return null
    }
    function audioNow() {
        return kindKey(kind) === "anime" && dub ? { mode: "prefer_dub", language: "en" } : ({})
    }

    // ---- the words ----

    // { summary, off, button, count, asked }: what the choice comes to.
    function choiceWords(list) {
        var title = titleOf()
        if (how === "whole") {
            if (isMovie()) {
                return { summary: "The movie, once.", off: false, button: "Add the movie", asked: "Asked for " + title + "." }
            }
            var total = totalOf(list)
            return { summary: (total === 1 ? "The one episode, once." : "All " + total + " episodes, once.")
                              + " New episodes are not added.",
                     off: false, button: "Add the whole show", asked: "Asked for all of " + title + "." }
        }
        if (how === "season") {
            var shown = seasonOf(list, season)
            if (shown === null) {
                return { summary: "Choose a season.", off: true, button: "Add a season", asked: "" }
            }
            return { summary: episodesWords(shown.keys.length) + ": all of " + shown.text + ".", off: false,
                     button: "Add " + shown.text, asked: "Asked for " + shown.text + " of " + title + "." }
        }
        if (how === "some") {
            var keys = tickedKeys(list)
            if (keys.length === 0) {
                return { summary: "Tick at least one episode.", off: true, button: "Add episodes", asked: "" }
            }
            var parts = []
            for (var i = 0; i < list.length; ++i) {
                var count = 0
                for (var j = 0; j < list[i].keys.length; ++j) {
                    if (ticks[list[i].keys[j]] === true) count += 1
                }
                if (count > 0) parts.push({ count: count, text: list[i].text })
            }
            var summary = episodesWords(keys.length)
            if (list.length === 1) {
                summary += "."
            } else if (parts.length === 1) {
                summary += " from " + parts[0].text + "."
            } else {
                summary += ": " + parts.map(function(one) { return one.count + " from " + one.text }).join(", ") + "."
            }
            return { summary: summary, off: false, button: "Add " + episodesWords(keys.length),
                     asked: "Asked for " + episodesWords(keys.length) + " of " + title + "." }
        }
        if (how === "run") {
            var run = runOf(list)
            if (run.off !== undefined) {
                return { summary: run.off, off: true, button: "Add episodes", asked: "" }
            }
            return { summary: run.words, off: false, button: "Add " + episodesWords(run.keys.length),
                     asked: "Asked for " + episodesWords(run.keys.length) + " of " + title + "." }
        }
        return { summary: "", off: true, button: "Add", asked: "" }
    }

    function airWords(value) {
        var parts = /^(\d{4})-(\d{2})-(\d{2})/.exec(text(value))
        if (parts === null) {
            return ""
        }
        var months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        var month = Number(parts[2])
        if (month < 1 || month > 12) {
            return ""
        }
        return months[month - 1] + " " + Number(parts[3]) + ", " + parts[1]
    }
    // An add-on's own name, without its code name in brackets.
    function sourceText(source, index) {
        var label = text(source.label).trim()
        var bare = label.replace(/\s*\([^()]*\)\s*$/, "")
        if (bare !== "") {
            label = bare
        }
        return label === "" || label === text(source.id) ? "Add-on " + (index + 1) : label
    }
    function kindWords() {
        var key = kindKey(kind)
        return key === "series" ? "TV show" : key === "anime" ? "Anime" : "Movie"
    }

    // ---- what the page shows ----

    function present() {
        var list = seasonList()
        var title = titleOf()
        heading = "Add " + (title === "" ? "this title" : title)
        var year = Number(item.year || 0)
        subWords = kindWords() + (year > 0 ? "  ·  " + year : "")

        var blocked = preview !== null ? blockerList() : []
        var shownState = "closed"
        if (opened) {
            if (loadFailed) shownState = "failed"
            else if (preview === null) shownState = "loading"
            else if (blocked.length > 0) shownState = "blocked"
            else if (!isMovie() && totalOf(list) === 0) shownState = "empty"
            else shownState = "ready"
        }
        phase = shownState
        reloading = opened && (previewTicket !== 0 || owed)
        setList("blockers", blocked)
        blockerWords = blocked.length > 0 ? blocked[0].words : ""
        blockerAction = blocked.length > 0 ? blocked[0].action : ""
        blockerActionWords = blocked.length > 0 ? blocked[0].actionWords : ""

        setList("choices", opened ? choicesOf(list) : [])
        setList("seasons", list.map(function(one) { return { number: one.number, text: one.text, count: one.keys.length } }))
        showSeasons = opened && list.length > 1 && (how === "season" || how === "some" || how === "run")
        setList("sourceChoices", sources.map(function(one, index) { return { id: text(one.id), text: sourceText(one, index) } }))
        showSources = sourceChoices.length > 1
        singleSourceWords = opened && sourceChoices.length === 1 ? "Downloads through " + sourceChoices[0].text + "." : ""
        showDub = kindKey(kind) === "anime"

        var count = Object.keys(ticks).length
        tickedWords = count + " ticked"
        var shown = seasonOf(list, season)
        var rows = rowsOf(shown)
        filterShown = opened && shown !== null && shown.keys.length > filterFrom
        var filtering = filterShown && text(filterText).trim() !== ""
        if (rows === null || rows.keys.length === 0) {
            allInSeasonWords = ""
        } else {
            allInSeasonWords = filtering ? "All " + rows.keys.length + " shown" : "All in " + shown.text
        }
        filterEmptyWords = filtering && rows.keys.length === 0
            ? "No episode matches “" + text(filterText).trim() + "”." : ""
        var inShown = 0
        for (var k = 0; shown !== null && k < shown.keys.length; ++k) {
            if (ticks[shown.keys[k]] === true) inShown += 1
        }
        clearAllShown = opened && count > inShown
        runFromBad = opened && unreadable(runFrom)
        runToBad = opened && unreadable(runTo)

        if (shownState === "ready") {
            var said = choiceWords(list)
            summaryWords = said.summary
            summaryOff = said.off
            buttonWords = said.button
            canAdd = !said.off && !reloading && sourceId !== ""
        } else {
            summaryWords = ""
            summaryOff = false
            buttonWords = "Add"
            canAdd = false
        }
        showRows(opened ? rows : null)
    }
    // A list the sheet shows is new only when what it holds is: a new one rebuilds its rows and
    // loses a press under way.
    function setList(name, value) {
        if (JSON.stringify(root[name]) !== JSON.stringify(value)) {
            root[name] = value
        }
    }

    // The rows of the season chosen that the filter lets through: updated in place, so a tick
    // changes one row.
    function showRows(shown) {
        if (shown === null) {
            if (episodeModel.count > 0) {
                episodeModel.clear()
            }
            return
        }
        var sameRows = episodeModel.count === shown.keys.length
        for (var k = 0; sameRows && k < shown.keys.length; ++k) {
            sameRows = episodeModel.keyAt(k) === shown.keys[k]
        }
        if (sameRows) {
            for (var t = 0; t < shown.keys.length; ++t) {
                var on = ticks[shown.keys[t]] === true
                if (episodeModel.get(t).ticked !== on) {
                    episodeModel.patch(shown.keys[t], { ticked: on })
                }
            }
            return
        }
        var rows = []
        for (var i = 0; i < shown.episodes.length; ++i) {
            var episode = shown.episodes[i]
            var number = numberOf(episode.episodeNumber || episode.episode_number)
            if (number <= 0) {
                number = numberOf(episode.absoluteEpisodeNumber || episode.absolute_episode_number)
            }
            var name = text(episode.title).trim()
            rows.push({ key: shown.keys[i], number: number > 0 ? String(number) : "",
                        title: name !== "" ? name : (number > 0 ? "Episode " + number : "Episode"),
                        airWords: airWords(episode.airDate || episode.air_date),
                        ticked: ticks[shown.keys[i]] === true })
        }
        episodeModel.setItems(rows)
    }

    // ---- the add ----

    // The plain sender: run it inside the blue button's Ask. Sends nothing, and says false, when
    // the button is off.
    function add() {
        if (!opened || !canAdd) {
            return false
        }
        var scope = scopeNow()
        if (scope === null) {
            return false
        }
        addOut = true
        caught = null
        addKey = titleKey()
        addRowKey = rowKey
        // The client names the answer after the result as it does (title, else name, else "Media").
        addTitle = text(has(item, "title") ? item.title : has(item, "name") ? item.name : "Media")
        addMediaType = kindKey(kind)
        addWords = choiceWords(seasonList()).asked
        apiClient.addScopedMediaFromFind(kind, item, sourceId, scope, "", audioNow())
        return true
    }

    // The add's own answer: the client's copy is checked, as another add's answer may have
    // replaced it in the same turn.
    function answersAdd(result) {
        return isObject(result) && result.scopedFindMedia === true && text(result.mediaType) === addMediaType
            && text(result.title) === addTitle
    }

    // The Ask of the add has ended. When it worked: says added() and closes the sheet; returns
    // { intentId, words }, else null.
    function addEnded(ok, result) {
        if (!addOut) {
            return null
        }
        addOut = false
        var mine = caught
        caught = null
        if (ok !== true) {
            return null
        }
        var held = apiClient.mediaAddResult
        var answer = answersAdd(held) ? copy(held) : mine
        if (answer === null) {
            // The same answer as last time tells of no change, and another add replaced it since.
            var last = lastAnswers[addKey]
            answer = last === undefined ? null : last
        }
        if (answer !== null) {
            var all = lastAnswers
            all[addKey] = answer
            lastAnswers = all
        }
        var intentId = answer === null ? "" : text(answer.intentId || answer.intent_id || answer.subscriptionId)
        var words = addWords
        added(addRowKey, intentId, words)
        if (opened && titleKey() === addKey) {
            close()
        }
        return { intentId: intentId, words: words }
    }

    // ---- what the client says ----

    Connections {
        target: apiClient
        function onRequestFinished(ticket, ok, result) {
            if (ticket === 0 || ticket !== root.previewTicket) {
                return
            }
            root.previewTicket = 0
            if (ok || Plain.onlyFollowUps(result)) {
                var held = apiClient.mediaScopePreview
                if (root.answersThis(held)) {
                    root.takePreview(held)
                } else if (!root.reasked) {
                    // Another request emptied or replaced the list after this one was answered.
                    root.reasked = true
                    root.load(true)
                } else {
                    root.failLoad("")
                }
            } else if (result && result.cancelled === true) {
                root.owed = root.opened
                root.present()
            } else {
                root.failLoad(Plain.firstMessage(result))
            }
        }
        // The add's answer as it comes: the client's copy may be replaced before the ticket ends.
        function onMediaAddResultChanged() {
            if (root.addOut && root.answersAdd(apiClient.mediaAddResult)) {
                root.caught = root.copy(apiClient.mediaAddResult)
            }
        }
        function onAuthTokenChanged() {
            if (!root.signedIn()) {
                root.dropAll()
            } else if (root.owed && root.opened && root.active) {
                root.load(true)
            }
        }
        function onBaseUrlChanged() {
            root.dropAll()
        }
    }

    onActiveChanged: {
        if (active && owed && opened) {
            load(true)
        }
    }

    // Everything goes: the next one to sign in may be another person, on another server.
    function dropAll() {
        opened = false
        previewTicket = 0
        owed = false
        reasked = false
        preview = null
        loadFailed = false
        loadFailure = ""
        how = ""
        season = noSeason
        ticks = ({})
        runFrom = ""
        runTo = ""
        filterText = ""
        dub = false
        touched = false
        kept = ({})
        noticeWords = ""
        addOut = false
        caught = null
        lastAnswers = ({})
        item = ({})
        kind = ""
        rowKey = ""
        sources = []
        sourceId = ""
        present()
    }
}
