import QtQuick
import Elixir 1.0
import "../settings" as Settings
import "../Plain.js" as Plain

// "Fix match…" on a file of a title's page: the file, what it is filed under now, the titles it
// could be as rows, the person's choice, the sentence about what applying does, and the plain
// sender that applies it.
//
// The page hands in the title (`mediaId`, `kind`, `title`, `year`, `fileCount`) and calls
// openForEntry(entry) with the file's entry of the library's review list. The store then asks
// for that entry's detail once, under a ticket of its own; "Try again" is loadDetail(). The
// client tells of a detail with no id of the request, so only a detail whose id is the entry's
// is taken. Nothing is asked while `active` is false: what was asked is sent when the page is
// shown again.
//
// The server has used more than one shape for what a file could be. All are read: its own
// `candidates.hypotheses[].candidate`, a plain list, and `candidates.candidates`. Each of the
// classifier's lookups fills the ids of its own system only, so one title found by two of them
// shares no id: rows that share an id, or the kind, title and year when no two of that name give
// one id system two values, are one row with the ids of all. Rows of one kind, title and year that
// stay apart say the id each is known by. The first row is the best guess, unless it is the title the
// file is matched to now, which is marked so. A title of another kind is shown but cannot be chosen: the server sends
// the ids onto whatever the file is filed under, so they would land on the wrong kind of title.
// A row with no id that the server writes onto a title of this kind cannot be chosen either.
//
// Applying does not move the file. For a film or a show the server writes the ids onto the
// title the file is filed under, so every file of it follows, and saves a rule for later scans:
// a film's keyed on this file's name, a show's on the show's folder. For anime it writes them
// onto the season of this file only, and keys the rule on the show's folder. The sentence says
// which. Choosing the title it is matched to now keeps it.
//
// The sender is plain: the sheet runs it inside its own Ask and hands the end back.
//     Ask { failWords: store.applyFailWords; limit: store.applyLimit
//           explain: function(result) { return store.explainApply(result) }
//           onFinished: function(ok, result) { store.applyEnded(ok, result) } }
//     using.run(function() { store.apply() })
// The page is told with applied(words) once the server has said yes, and with gone(entryId)
// once per opening when the server is found to wait no longer for a choice on the entry, each in a later
// turn than the answer, so that what the page asks for then is not tied to the answer.
//
// A sign-out or another server drops everything, the person's choices included.
Item {
    id: root
    visible: false

    property bool active: false

    // What the page hands in.
    property string mediaId: ""
    property string kind: ""                    // "movie" | "series" | "anime"
    property string title: ""
    property int year: 0
    property int fileCount: 0                   // 0 when the page does not know

    // How long the detail is waited for, and how long the sheet's press should wait. A test
    // shortens them.
    property int loadLimit: 60000
    property int applyLimit: 60000

    // ---- the entry ----

    property bool opened: false
    readonly property bool isOpen: opened
    property string entryId: ""
    property string entryPath: ""               // the file's path as the review list gave it
    property bool entryGone: false              // the server no longer waits for a choice
    property string goneToldFor: ""             // the entry the page was last told is gone

    // ---- the detail ----

    property double detailTicket: 0
    property bool detailOwed: false             // asked for while hidden or signed out
    readonly property bool detailLoading: detailTicket !== 0 || detailOwed
    property bool detailLoaded: false
    property bool detailFailed: false
    property string detailReason: ""            // in plain words
    readonly property bool canRetryDetail: opened && detailFailed && !entryGone && detailTicket === 0
    property var detailHeld: null
    property string detailAskedFor: ""
    property bool detailTaken: false            // the request out has been answered

    // "closed", "loading", "failed", "gone", "empty" or "ready".
    readonly property string stage: {
        if (!opened) return "closed"
        if (entryGone) return "gone"
        if (detailLoaded) return rowModel.count === 0 ? "empty" : "ready"
        if (detailFailed) return "failed"
        return "loading"
    }

    // What the sheet shows, all from the detail once it is in.
    property string fileName: ""
    property string sizeWords: ""
    property string fileWords: ""               // "lt.2024.2160p.mkv · 20 GB"
    property string matchedWords: ""            // "The Long Tide · 2024", or notMatchedWords
    property string matchTitle: ""
    property bool linked: false                 // the file is filed under a title now
    property string libraryType: ""             // the kind sent: the one the server files it under

    KeyedListModel {
        id: rowModel
        keyFields: ["key"]
        fields: ["key", "title", "kindWords", "bestGuess", "matchedNow", "markWords", "usable", "reasonWords", "chosen"]
    }
    readonly property alias rows: rowModel
    property var idsByKey: ({})                 // the ids each row would send, by its key

    // ---- the person's choice ----

    property var choices: ({})                  // the chosen row's key, by entry id
    property string chosenKey: ""
    property string chosenTitle: ""
    property bool chosenUsable: false
    property bool chosenMatchedNow: false       // the choice is the title it is matched to now

    // ---- applying ----

    property string sentId: ""                  // the entry an apply was sent for, until it is settled
    property string sentTitle: ""
    property string sentFrom: ""
    property bool sentKeep: false               // what was sent keeps the title it is matched to now
    property bool applyOut: false
    property string applyFailure: ""            // "it did not work", with the reason
    property string appliedWords: ""            // the notice after it worked
    property var appliedIds: ({})               // entries applied here: gone from the server's list

    readonly property bool canApply: opened && !entryGone && detailLoaded && !detailLoading && linked
        && libraryType !== "" && chosenKey !== "" && chosenUsable && !applyOut

    signal applied(string words)
    signal gone(string entryId)

    // ---- words ----

    readonly property string headWords: "Which title is this file?"
    readonly property string matchedLabel: "Matched to now"
    readonly property string notMatchedWords: "Not matched to any title yet"
    readonly property string listLabel: "What it could be"
    readonly property string loadingWords: "Loading what it could be…"
    readonly property string detailFailedWords: "Could not load what it could be."
    readonly property string emptyWords: "Elixir found no other title for this file."
    readonly property string goneWords: "This file no longer waits for a choice."
    readonly property string bestGuessWords: "Best guess"
    readonly property string otherKindWords: "A different kind of title: cannot be used here."
    readonly property string noIdsWords: "Elixir knows no id for this title that it can use here."
    readonly property string unlinkedWords: "This file is not filed under any title, so there is nothing here to change."
    readonly property string leaveWords: "Leave it"
    readonly property string useWords: "Use this title"
    readonly property string keepWords: "Keep this title"
    readonly property string buttonWords: chosenMatchedNow ? keepWords : useWords
    readonly property string tryAgainWords: "Try again"
    readonly property string applyFailWords: "Could not use this title."
    readonly property string gaveUpWords: "No answer came. Check whether it happened before you try again."
    readonly property string effectWords: {
        if (chosenMatchedNow && chosenTitle !== "") {
            // Keeping writes this row's ids onto the title and saves a rule for later scans,
            // as any other choice does: it cannot be undone from here either.
            return "Elixir will keep " + chosenTitle + " as the title of this file and stop asking about it."
                + " This cannot be undone from here."
        }
        var name = Plain.text(title) !== "" ? Plain.text(title) : matchTitle
        if (name === "") {
            name = "this title"
        }
        // Anime: the ids go onto this file's season only, and the rule is keyed on the show's
        // folder, so it reaches every file there on later scans.
        if (libraryType === "anime") {
            return "Elixir will take this season of " + name + " to be the title you choose."
                + " On later scans that goes for every file in the show's folder. This cannot be undone from here."
        }
        var count = fileCount === 1 ? "its one file"
                  : fileCount === 2 ? "both of its files"
                  : fileCount > 2 ? "all " + fileCount + " of its files"
                  : "all of its files"
        var start = "Elixir will take everything filed under " + name + " to be the title you choose: " + count
        // A show: the ids go onto the show, and the rule is keyed on the show's folder.
        if (libraryType === "series") {
            return start + ", now and on every later scan. This cannot be undone from here."
        }
        // A film: the ids go onto the film, so all its files follow now; the rule is keyed on
        // this file's own name, and keeps only some ids, so a choice without one saves a rule
        // that names no title.
        var later = chosenKey === "" || keepsAnId(idsByKey[chosenKey] || ({}))
        return start + " now" + (later ? ", and this file on every later scan" : "") + ". This cannot be undone from here."
    }

    // ---- opening ----

    function signedIn() {
        return String(apiClient.authToken || "") !== ""
    }

    // Opens on the file's entry of the review list. The same entry again keeps what is shown
    // and asks again; another entry starts afresh. The person's choice is kept per entry.
    function openForEntry(entry) {
        var id = entry && entry.id !== undefined && entry.id !== null ? Plain.text(entry.id) : ""
        if (id !== entryId) {
            forgetDetail()
        }
        entryId = id
        entryPath = entry ? Plain.text(entry.path) : ""
        opened = true
        goneToldFor = ""                        // told once per opening: the page's list may still offer it
        entryGone = id === "" || appliedIds[id] === true
        applyFailure = ""
        present()
        if (!entryGone) {
            loadDetail()
        }
    }

    function close() {
        opened = false
        detailOwed = false
        applyFailure = ""
    }

    // One request for the entry's detail: on opening, and on "Try again".
    function loadDetail() {
        if (!opened || entryId === "" || entryGone) {
            return false
        }
        if (!active || !signedIn()) {
            detailOwed = true
            return false
        }
        if (detailTicket !== 0 && detailAskedFor === entryId) {
            return false
        }
        detailOwed = false
        detailFailed = false
        detailReason = ""
        detailAskedFor = entryId
        detailTaken = false
        var id = entryId
        var opening = apiClient.beginRequestTicket()
        detailTicket = opening
        apiClient.fetchReviewQueueDetail(id)
        apiClient.endRequestTicket(opening)
        return true
    }

    function forgetDetail() {
        detailTicket = 0                        // a request for another entry is let go
        detailOwed = false
        detailAskedFor = ""
        detailTaken = false
        detailHeld = null
        detailLoaded = false
        detailFailed = false
        detailReason = ""
        rowModel.clear()
        idsByKey = ({})
    }

    onActiveChanged: {
        if (active && detailOwed) {
            loadDetail()
        }
    }
    onKindChanged: present()
    onTitleChanged: present()
    onYearChanged: present()

    // The server no longer waits for a choice on the open entry. The page is told once per
    // opening, so that it can look at the title's files again and "Fix match…" leaves this one;
    // if its look did not happen or failed, the next opening tells it again.
    function foundGone() {
        entryGone = true
        if (entryId !== "" && goneToldFor !== entryId) {
            goneToldFor = entryId
            Qt.callLater(root.tellGone, entryId)
        }
    }
    function tellGone(id) {
        if (id !== "" && id === entryId && id === goneToldFor) {
            gone(id)                            // not after a sign-out or another entry
        }
    }

    Settings.LoadWatch {
        id: detailWatch
        ticket: root.detailTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.detailTicket) {
                return
            }
            root.detailTicket = 0
            if (!root.detailTaken) {
                root.detailFailed = true
                root.detailReason = Plain.reason(detailWatch.said)
            }
        }
    }

    // ---- the detail, read ----

    function takeDetail(detail) {
        detailHeld = detail
        detailLoaded = true
        detailTaken = true
        detailFailed = false
        detailReason = ""
        if (Plain.text(detail.status) === "applied") {
            foundGone()
        }
        present()
    }

    function present() {
        var detail = detailHeld || ({})
        var file = detail.file || ({})
        var match = detail.current_match || detail.currentMatch || null
        fileName = baseName(Plain.text(file.path) !== "" ? file.path : entryPath)
        sizeWords = sizeOf(file.size_bytes !== undefined ? file.size_bytes : file.sizeBytes)
        fileWords = [fileName, sizeWords].filter(function(part) { return part !== "" }).join(" · ")
        linked = detailLoaded && match !== null && typeof match === "object"
        matchTitle = linked ? Plain.text(match.title || match.name) : ""
        // The page's year stands in when the server gives the match none.
        var matchYear = linked ? (yearOf(match.year) || yearOf(year)) : 0
        matchedWords = !detailLoaded ? "" : linked ? withYear(matchTitle, matchYear) : notMatchedWords
        libraryType = kindOf(linked ? match.kind : "") || kindOf(kind)
        var matchKeys = linked ? idKeysOf(match) : []

        var saved = choices[entryId] || ""
        if (!detailLoaded) {
            chosenKey = saved                   // checked against the rows once they are in
            chosenTitle = ""
            chosenUsable = false
            chosenMatchedNow = false
            return
        }
        // One row per title, decided with every candidate seen, so that the order they come in
        // (the classifier's score) changes nothing. First, candidates that share an id are one
        // title, and so are those of one kind, title and year known by no id. Then the groups of
        // one kind, title and year are one title only when no two of them give an id system two
        // values. When two do, there are two titles of that name, and a group that names neither's
        // id could be either: joined, it would send a mix of two titles' ids, so each stays a row
        // of its own. A row takes its place, key, title, kind and year from its first candidate;
        // for an id system two of its candidates name, the first value is kept.
        var found = candidatesOf(detail)
        var seen = []
        for (var i = 0; i < found.length; ++i) {
            var one = found[i] || ({})
            var name = Plain.text(one.title || one.name)
            if (name === "") {
                continue
            }
            var theKind = kindOf(one.kind || one.type || one.mediaType || one.media_type || one.libraryType || one.library_type)
            seen.push({
                name: name, kind: theKind, year: yearOf(one.year), its: idsOf(one), all: idKeysOf(one),
                titleKey: "title:" + theKind + "|" + name.toLowerCase() + "|" + yearOf(one.year)
            })
        }
        // Each group is led by its first candidate.
        var lead = seen.map(function(unused, at) { return at })
        function leadOf(at) {
            while (lead[at] !== at) at = lead[at]
            return at
        }
        function join(first, second) {
            var a = leadOf(first), b = leadOf(second)
            lead[Math.max(a, b)] = Math.min(a, b)
        }
        var firstWith = ({})
        for (var g = 0; g < seen.length; ++g) {
            var marks = seen[g].all.length > 0 ? seen[g].all : [seen[g].titleKey]
            for (var k = 0; k < marks.length; ++k) {
                if (firstWith[marks[k]] === undefined) {
                    firstWith[marks[k]] = g
                } else {
                    join(g, firstWith[marks[k]])
                }
            }
        }
        // A group stands under every kind, title and year its candidates carry (one id can be
        // found under two spellings). What would be joined is worked out from the groups as the
        // ids left them, and joined only where the whole of what would become one row holds no
        // two values for one id system: so nothing here depends on the order either.
        var groupKeys = ({}), leadsByTitle = ({}), titleKeys = [], heads = []
        for (var h = 0; h < seen.length; ++h) {
            var head = leadOf(h)
            if (groupKeys[head] === undefined) {
                groupKeys[head] = []
                heads.push(head)
            }
            groupKeys[head] = groupKeys[head].concat(seen[h].all)
            var under = seen[h].titleKey
            if (leadsByTitle[under] === undefined) {
                leadsByTitle[under] = []
                titleKeys.push(under)
            }
            if (leadsByTitle[under].indexOf(head) < 0) {
                leadsByTitle[under].push(head)
            }
        }
        function clash(some) {
            for (var x = 0; x < some.length; ++x) {
                for (var y = x + 1; y < some.length; ++y) {
                    if (otherValues(groupKeys[some[x]], groupKeys[some[y]])) return true
                }
            }
            return false
        }
        // What the names would join, tried on a copy of the groups.
        var would = ({})
        heads.forEach(function(one) { would[one] = one })
        function wouldLead(at) {
            while (would[at] !== at) at = would[at]
            return at
        }
        for (var q = 0; q < titleKeys.length; ++q) {
            var leads = leadsByTitle[titleKeys[q]]
            for (var z = 1; z < leads.length && !clash(leads); ++z) {
                var a = wouldLead(leads[z]), b = wouldLead(leads[0])
                would[Math.max(a, b)] = Math.min(a, b)
            }
        }
        var rowsWould = ({})
        heads.forEach(function(one) {
            var top = wouldLead(one)
            rowsWould[top] = (rowsWould[top] || []).concat([one])
        })
        for (var top in rowsWould) {
            var parts = rowsWould[top]
            for (var w2 = 1; w2 < parts.length && !clash(parts); ++w2) {
                join(parts[w2], parts[0])
            }
        }
        var items = [], ids = ({}), rowOf = ({}), kinds = [], years = [], keysOf = []
        for (var e = 0; e < seen.length; ++e) {
            var top = leadOf(e)
            if (rowOf[top] === undefined) {
                rowOf[top] = items.length          // its first candidate is the group's own first
                var key = seen[top].all.length > 0 ? seen[top].all[0] : seen[top].titleKey
                ids[key] = ({})
                kinds.push(seen[top].kind)
                years.push(seen[top].year)
                keysOf.push([])
                items.push({
                    key: key,
                    title: seen[top].name,
                    kindWords: [kindName(seen[top].kind), seen[top].year > 0 ? String(seen[top].year) : ""]
                        .filter(function(part) { return part !== "" }).join(" · "),
                    chosen: false
                })
            }
            var row = rowOf[top]
            var joined = ids[items[row].key]
            for (var n in seen[e].its) {
                if (joined[n] === undefined) {
                    joined[n] = seen[e].its[n]
                }
            }
            keysOf[row] = keysOf[row].concat(seen[e].all)
        }
        // Rows of one kind, title and year look alike: each says the id it is known by.
        var sameName = ({})
        for (var w = 0; w < items.length; ++w) {
            var nameKey = kinds[w] + "|" + items[w].title.toLowerCase() + "|" + years[w]
            sameName[nameKey] = (sameName[nameKey] || 0) + 1
        }
        for (var v = 0; v < items.length; ++v) {
            var known = sameName[kinds[v] + "|" + items[v].title.toLowerCase() + "|" + years[v]] > 1 ? idWords(ids[items[v].key]) : ""
            if (known !== "") {
                items[v].kindWords = items[v].kindWords === "" ? known : items[v].kindWords + " · " + known
            }
        }
        // The title the file is matched to now: the first row with an id in common. The server
        // gives the match no ids today; they are read if it does. Without one, the one row of the
        // same title (case aside) and year, if there is only one. Never by title for anime: the
        // match is the show, and anilist's rows are one per season, so the row of the show's own
        // title and year is its first season, not the season of this file.
        var nowAt = -1, byTitle = []
        for (var r = 0; r < items.length; ++r) {
            var otherKind = kinds[r] !== "" && libraryType !== "" && kinds[r] !== libraryType
            var noIds = !writesAnId(ids[items[r].key], libraryType || kinds[r])
            items[r].usable = !otherKind && !noIds
            items[r].reasonWords = otherKind ? otherKindWords : noIds ? noIdsWords : ""
            if (!linked || otherKind) {
                continue
            }
            if (nowAt < 0 && sharesAKey(keysOf[r], matchKeys)) {
                nowAt = r
            }
            if (items[r].title.toLowerCase() === matchTitle.toLowerCase() && matchTitle !== ""
                    && (matchYear === 0 || years[r] === matchYear)) {
                byTitle.push(r)
            }
        }
        if (nowAt < 0 && byTitle.length === 1 && libraryType !== "anime") {
            nowAt = byTitle[0]
        }
        for (var m = 0; m < items.length; ++m) {
            items[m].matchedNow = m === nowAt
            items[m].bestGuess = m === 0 && m !== nowAt
            items[m].markWords = items[m].matchedNow ? matchedLabel : items[m].bestGuess ? bestGuessWords : ""
        }
        var keep = ""
        for (var c = 0; c < items.length; ++c) {
            if (items[c].key === saved && items[c].usable) {
                keep = saved
                items[c].chosen = true
            }
        }
        if (keep === "" && saved !== "") {
            var left = choices
            delete left[entryId]                // its row is gone: so is the choice
            choices = left
        }
        idsByKey = ids
        rowModel.setItems(items)
        chosenKey = keep
        chosenUsable = keep !== ""
        chosenTitle = ""
        chosenMatchedNow = false
        for (var t = 0; t < items.length; ++t) {
            if (items[t].key === keep) {
                chosenTitle = items[t].title
                chosenMatchedNow = items[t].matchedNow
            }
        }
    }

    // Ids are kept as "system:value".
    function sharesAKey(keys, others) {
        for (var k = 0; k < keys.length; ++k) {
            if (others.indexOf(keys[k]) >= 0) {
                return true
            }
        }
        return false
    }
    // The id a row is known by, in plain words and on one line: the first it has of imdb, tvdb,
    // tmdb and anilist.
    readonly property var idLabels: [
        { label: "IMDb", names: ["imdb"] },
        { label: "TVDB", names: ["tvdbSeries", "tvdb", "tvdbMovie"] },
        { label: "TMDB", names: ["tmdb"] },
        { label: "AniList", names: ["anilist"] }
    ]
    function idWords(its) {
        for (var l = 0; l < idLabels.length; ++l) {
            for (var i = 0; i < idLabels[l].names.length; ++i) {
                var value = its[idLabels[l].names[i]]
                if (value !== undefined) {
                    return idLabels[l].label + " " + value.replace(/\s+/g, " ")
                }
            }
        }
        return ""
    }
    // Whether `keys` give an id system of `others` another value.
    function otherValues(keys, others) {
        for (var o = 0; o < others.length; ++o) {
            var system = others[o].slice(0, others[o].indexOf(":") + 1)
            for (var k = 0; k < keys.length; ++k) {
                if (keys[k].indexOf(system) === 0 && keys[k] !== others[o]) {
                    return true
                }
            }
        }
        return false
    }

    // The ids the server writes onto a title of each kind (review.rs apply_review, with
    // apply_external_ids_to_movie, _to_series and _to_season): a film's row takes imdb and
    // tmdb, a show's imdb, tvdb and anilist, an anime's season anilist alone. Any other id
    // would be stored beside the title and change nothing.
    readonly property var writtenIds: ({
        movie: ["imdb", "tmdb"],
        series: ["imdb", "tvdbSeries", "tvdb", "anilist"],
        anime: ["anilist"]
    })
    // The ids the rule for later scans keeps (review.rs OverrideIds::from_external_ids): imdb,
    // anilist, and tvdb from either of its spellings. Others are dropped from the rule.
    readonly property var keptIds: ["imdb", "anilist", "tvdbSeries", "tvdb"]
    function keepsAnId(its) {
        for (var i = 0; i < keptIds.length; ++i) {
            if (its[keptIds[i]] !== undefined) {
                return true
            }
        }
        return false
    }
    function writesAnId(its, theKind) {
        var names = writtenIds[theKind] || idNames.map(function(one) { return one.name })
        for (var i = 0; i < names.length; ++i) {
            if (its[names[i]] !== undefined) {
                return true
            }
        }
        return false
    }

    // What the file could be, from any shape the server has sent it in.
    function candidatesOf(detail) {
        var given = detail.candidates
        var out = []
        function add(list) {
            for (var i = 0; i < list.length; ++i) {
                var one = list[i]
                if (one && typeof one === "object" && one.candidate && typeof one.candidate === "object") {
                    out.push(one.candidate)
                } else if (one && typeof one === "object") {
                    out.push(one)
                }
            }
        }
        if (given instanceof Array) {
            add(given)
        } else if (given && typeof given === "object") {
            if (given.hypotheses instanceof Array) add(given.hypotheses)
            if (given.candidates instanceof Array) add(given.candidates)
        }
        return out
    }

    // The ids the server reads, in its own spelling, only those with a value.
    readonly property var idNames: [
        { name: "imdb", from: ["imdb", "imdb_id", "imdbId"] },
        { name: "tmdb", from: ["tmdb", "tmdb_id", "tmdbId"] },
        { name: "tvdb", from: ["tvdb", "tvdb_id", "tvdbId"] },
        { name: "tvdbSeries", from: ["tvdbSeries", "tvdb_series"] },
        { name: "tvdbMovie", from: ["tvdbMovie", "tvdb_movie"] },
        { name: "anilist", from: ["anilist", "anilist_id", "anilistId"] }
    ]
    // Ids the server does not take but that still tell one title from another.
    readonly property var otherIdNames: ["anidb", "mal", "kitsu"]
    function idSources(candidate) {
        var inner = candidate.ids || candidate.external_ids || candidate.externalIds
        return inner && typeof inner === "object" ? [inner, candidate] : [candidate]
    }
    function idValue(value) {
        if (value === undefined || value === null || typeof value === "object" || typeof value === "boolean") {
            return ""
        }
        return Plain.text(value)
    }
    function idsOf(candidate) {
        var sources = idSources(candidate)
        var out = ({})
        for (var i = 0; i < idNames.length; ++i) {
            for (var s = 0; s < sources.length && out[idNames[i].name] === undefined; ++s) {
                for (var f = 0; f < idNames[i].from.length; ++f) {
                    var value = idValue(sources[s][idNames[i].from[f]])
                    if (value !== "") {
                        out[idNames[i].name] = value
                        break
                    }
                }
            }
        }
        return out
    }
    function idKeysOf(candidate) {
        var its = idsOf(candidate)
        var keys = []
        for (var i = 0; i < idNames.length; ++i) {
            if (its[idNames[i].name] !== undefined) {
                keys.push(idNames[i].name + ":" + its[idNames[i].name])
            }
        }
        var sources = idSources(candidate)
        for (var o = 0; o < otherIdNames.length; ++o) {
            for (var s = 0; s < sources.length; ++s) {
                var value = idValue(sources[s][otherIdNames[o]])
                if (value !== "") {
                    keys.push(otherIdNames[o] + ":" + value)
                    break
                }
            }
        }
        return keys
    }

    function kindOf(value) {
        var given = Plain.text(value).toLowerCase()
        if (given === "movie" || given === "movies" || given === "film") return "movie"
        if (given === "series" || given === "tv" || given === "show" || given === "tv_show" || given === "tvshow") return "series"
        if (given === "anime") return "anime"
        return ""
    }
    function kindName(value) {
        return value === "movie" ? "Movie" : value === "series" ? "TV show" : value === "anime" ? "Anime" : ""
    }
    function yearOf(value) {
        var n = Number(value)
        return isFinite(n) && n > 0 ? Math.round(n) : 0
    }
    function withYear(name, year) {
        var y = yearOf(year)
        return y > 0 && name !== "" ? name + " · " + y : name
    }
    function baseName(path) {
        var given = Plain.text(path)
        return given.split(/[\\/]/).pop() || given
    }
    // Sizes in steps of 1024, as Downloads gives them, without a trailing ".0".
    function sizeOf(bytes) {
        var n = Number(bytes)
        if (bytes === null || bytes === undefined || !isFinite(n) || n <= 0) {
            return ""
        }
        var units = ["B", "KB", "MB", "GB", "TB"]
        var at = 0
        while (at + 1 < units.length && n >= Math.pow(1024, at + 1)) at += 1
        var value = n / Math.pow(1024, at)
        var amount = at === 0 || Math.round(value * 10) / 10 >= 100 ? String(Math.round(value)) : value.toFixed(1)
        return amount.replace(/\.0$/, "") + " " + units[at]
    }

    // ---- the person's choice ----

    // Chooses a row by its key. A row that cannot be used is refused, and the last choice stays.
    function choose(key) {
        var which = Plain.text(key)
        if (!opened || !detailLoaded || which === "") {
            return false
        }
        var at = rowModel.indexOfKey(which)
        if (at < 0 || rowModel.get(at).usable !== true) {
            return false
        }
        var all = choices
        all[entryId] = which
        choices = all
        present()
        return true
    }

    // ---- applying ----

    // The plain sender: the sheet runs it inside its own Ask. Sends nothing when the choice
    // cannot be used.
    function apply() {
        if (!active || !signedIn() || !canApply) {
            return false
        }
        var ids = idsByKey[chosenKey] || ({})
        sentId = entryId
        sentTitle = chosenTitle
        sentFrom = Plain.text(title) !== "" ? Plain.text(title) : matchTitle
        sentKeep = chosenMatchedNow
        applyOut = true
        applyFailure = ""
        appliedWords = ""
        apiClient.applyReviewMatch(entryId, libraryType, ids, "")
        return true
    }

    // What the sheet's Ask says when the press did not work, in plain words.
    function explainApply(result) {
        if (!result || result.cancelled === true) {
            return ""
        }
        var said = Plain.firstMessage(result)
        var plain = ""
        if (/library_type does not match/i.test(said)) {
            plain = "This file is filed under a different kind of title."
        } else if (/invalid library_type/i.test(said)) {
            plain = "Elixir does not know what kind of title this is."
        } else if (/must include at least one id/i.test(said)) {
            plain = "Elixir knows no id for this title."
        } else if (/review entry not found/i.test(said)) {
            plain = goneWords
        } else if (/media file not found/i.test(said)) {
            plain = "The file is no longer in the library."
        } else if (/not linked to a library item/i.test(said)) {
            plain = "This file is not filed under any title."
        } else {
            plain = Plain.reason(said)
        }
        return plain === "" ? applyFailWords : applyFailWords + " " + plain
    }

    // The sheet hands back how its press ended.
    function applyEnded(ok, result) {
        if (sentId === "") {
            return                              // already told, or dropped
        }
        applyOut = false
        if (ok || Plain.onlyFollowUps(result)) {
            finishApplied(sentId)
        } else if (result && result.gaveUp === true) {
            applyFailure = gaveUpWords          // a late answer is still taken as this press's
        } else if (result && result.cancelled === true) {
            sentId = ""
        } else {
            applyFailure = explainApply(result) || applyFailWords
            var refused = sentId
            sentId = ""
            if (refused === entryId && /review entry not found/i.test(Plain.firstMessage(result))) {
                foundGone()
            }
        }
    }

    function finishApplied(id) {
        if (id === "" || id !== sentId) {
            return
        }
        var words = sentKeep && sentTitle !== "" ? sentTitle + " is kept as it is."
                  : sentFrom !== "" && sentTitle !== "" ? sentFrom + " is now taken to be " + sentTitle + "." : "Done."
        var done = appliedIds
        done[id] = true
        appliedIds = done
        var all = choices
        delete all[id]
        choices = all
        sentId = ""
        applyOut = false
        applyFailure = ""
        appliedWords = words
        if (id === entryId) {
            entryGone = true
            close()
        }
        applied(words)
    }

    // ---- the client's news ----

    Connections {
        target: apiClient
        function onReviewDetailReceived(detail) {
            if (!root.opened || root.entryId === "" || !root.signedIn() || !detail || typeof detail !== "object") {
                return
            }
            if (Plain.text(detail.id) === root.entryId) {
                root.takeDetail(detail)
            }
        }
        function onReviewApplied(reviewId) {
            var id = String(reviewId || "")
            if (id !== "" && id === root.sentId) {
                // In a later turn: what the page asks for when told is not part of the press.
                Qt.callLater(root.finishApplied, id)
            }
        }
        function onRequestFinished(ticket, ok, result) {
            if (ticket === 0 || ticket !== root.detailTicket) {
                return
            }
            root.detailTicket = 0
            if (result && result.cancelled === true) {
                return
            }
            if (ok || Plain.onlyFollowUps(result)) {
                if (!root.detailTaken) {
                    root.detailFailed = true
                    root.detailReason = "The server's answer could not be read."
                }
                return
            }
            var said = Plain.firstMessage(result)
            if (/review entry not found/i.test(said)) {
                root.foundGone()
                return
            }
            root.detailFailed = true
            root.detailReason = Plain.reason(said)
        }
        // Signing out drops everything: the next one to sign in may be another person.
        function onAuthTokenChanged() {
            if (!root.signedIn()) {
                root.dropAll()
            } else if (root.active && root.detailOwed) {
                root.loadDetail()
            }
        }
        // Another server: nothing of the last one is shown.
        function onBaseUrlChanged() {
            root.dropAll()
        }
    }

    function dropAll() {
        forgetDetail()
        opened = false
        entryId = ""
        entryPath = ""
        entryGone = false
        goneToldFor = ""
        choices = ({})
        chosenKey = ""
        chosenTitle = ""
        chosenUsable = false
        chosenMatchedNow = false
        sentId = ""
        sentTitle = ""
        sentFrom = ""
        sentKeep = false
        applyOut = false
        applyFailure = ""
        appliedWords = ""
        appliedIds = ({})
        present()
    }
}
