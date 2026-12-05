import QtQuick
import Elixir 1.0
import "../settings" as Settings
import "../Plain.js" as Plain

// The downloads the server is working on, as rows ready to show, with the groups, the counts,
// the headline, which rows are open, the parts of an opened row, the search, the protection
// card's words and the plain senders of the server's actions.
//
// The page sets `active` (true while it is in sight) and `focusId`. The list is shared: the
// frame asks for it every 4 seconds and the client says so with mediaAcquisitionChanged each
// time, whether or not anything moved (the answer carries the time). The store takes each list
// into its rows in place and does nothing else on that signal. It asks for the list itself only
// through load() and refresh(), and only while the page is in sight. It never asks for the
// downloads that wait for review: asking changes data on the server, and the frame keeps that
// list fresh.
//
// What the client held before this store was made may be another person's or another server's,
// so a new store shows nothing of it: it waits for its own answer, or for a list or a protection
// status that arrives while someone is signed in.
//
// A sender is plain: the part runs it inside its own Ask.
//     stopping.run(function() { store.run(id, "cancel_acquisition_downloads") })
// The answers to the actions do not carry the download's new state; the client asks for the
// list again by itself, and the rows follow from that list.
Item {
    id: root
    visible: false

    property bool active: false
    // A page that only borrows the rows (Find & Add, to say where a result stands) turns this
    // off while it shows nothing that needs them: taking a list costs a part of a frame, and
    // the frame's look brings one every four seconds. Such a page calls take() itself when it
    // needs the rows again.
    property bool listening: true
    property string focusId: ""
    // Said once for each list taken that is not the one taken just before it. A look carries
    // the time it was made, so each look the server answers is said; the same answer taken
    // twice (the client's news of it, then the end of the store's own request) is said once.
    signal listTaken()
    property string lastListTaken: ""

    // How long a request of this store is waited for. A test shortens it.
    property int loadLimit: 60000
    // The limit of the lists the page did not ask for (the frame's look while the page is not on
    // top, and the client's own look after an action), and the page's own. While the page is on
    // top the frame asks with the page's.
    readonly property int smallLimit: 12
    readonly property int ownLimit: 50

    property bool loaded: false                 // some list is in
    property bool failed: false                 // the store's own last request did not work
    property string failure: ""                 // the client's or the server's own words about that
    property double loadTicket: 0
    property bool quietAsk: false               // the request out is a refresh
    // The client folded the store's request into the one it had out, and sent nothing under the
    // store's ticket: the next list is the answer.
    property bool loadFolded: false
    readonly property bool asking: loadTicket !== 0 || loadFolded
    readonly property bool loading: asking && !quietAsk
    readonly property string loadingWords: "Loading downloads…"
    readonly property string failedWords: "Could not load downloads."
    readonly property string failureWords: Plain.reason(failure)

    KeyedListModel {
        id: list
        keyFields: ["id"]
        fields: ["id", "title", "subWords", "kind", "posterUrl", "mediaItemId", "group", "pill", "pillWords",
            "sentence", "sentenceTone", "problemDetail", "detailWords", "progress", "indeterminate", "percentWords",
            "sizeWords", "speedWords", "action", "actionWords", "actionKind", "menu", "partCount",
            "canOpen", "releaseId", "visible"]
    }
    readonly property alias rows: list

    // The server's own items, by the order they came in, as last taken.
    property var raw: []
    // Bumped whenever the rows are worked out again, so that what reads them follows.
    property int rowsVersion: 0

    // ---- the headline, the counts and the tabs ----

    property string headlineWords: ""
    property string countsWords: ""
    property var tabs: []
    property string tab: "all"
    property string query: ""
    property int shownCount: 0
    // There are rows, but the tab or the search shows none of them. With no rows at all the
    // page says its own empty words. A search that matches under another tab says so: the tabs
    // above count what it matches.
    readonly property string emptyWords: list.count === 0 || shownCount > 0 ? ""
        : query.trim() !== "" ? (tab !== "all" && tabs.length > 0 && tabs[0].count > 0
                                 ? "No download in this tab matches your search." : "No download matches your search.")
        : tab === "needs" ? "Nothing needs you."
        : tab === "progress" ? "Nothing is in progress."
        : tab === "done" ? "Nothing is done yet." : ""

    function setTab(id) {
        var which = String(id || "all")
        if (["all", "progress", "needs", "done"].indexOf(which) < 0 || which === tab) {
            return
        }
        tab = which
        reshow()
    }
    function setQuery(text) {
        var said = String(text || "")
        if (said === query) {
            return
        }
        query = said
        reshow()
    }

    // ---- which rows are open, kept by id for as long as the store lives ----

    property var openIds: ({})
    property var detailsIds: ({})
    property var allPartsIds: ({})
    property int flagsVersion: 0

    function isOpen(id) { return flagsVersion >= 0 && openIds[String(id)] === true }
    function detailsOpen(id) { return flagsVersion >= 0 && detailsIds[String(id)] === true }
    function allPartsShown(id) { return flagsVersion >= 0 && allPartsIds[String(id)] === true }
    function setOpen(id, open) { setFlag("openIds", id, open) }
    function setDetailsOpen(id, open) { setFlag("detailsIds", id, open) }
    function setAllPartsShown(id, shown) { setFlag("allPartsIds", id, shown) }
    function setFlag(name, id, on) {
        var key = String(id || "")
        if (key === "") {
            return
        }
        var flags = root[name]
        if ((flags[key] === true) === (on === true)) {
            return
        }
        if (on === true) {
            flags[key] = true
        } else {
            delete flags[key]
        }
        root[name] = flags
        flagsVersion += 1
    }
    // Flags of downloads that have left the list go with them.
    function dropFlags(present) {
        var changed = false
        var names = ["openIds", "detailsIds", "allPartsIds"]
        for (var n = 0; n < names.length; ++n) {
            var flags = root[names[n]]
            for (var key in flags) {
                if (present[key] !== true) {
                    delete flags[key]
                    changed = true
                }
            }
            root[names[n]] = flags
        }
        if (changed) {
            flagsVersion += 1
        }
    }

    // ---- the one the page was opened for ----

    property bool focusOpened: false
    // Only a list that is the whole truth can say it is not there; a partial look cannot.
    readonly property bool focusMissing: focusId !== "" && truthTaken && rowsVersion >= 0 && list.count >= 0
        && list.indexOfKey(focusId) < 0
    onFocusIdChanged: {
        focusOpened = false
        openFocus()
    }
    function openFocus() {
        if (focusId === "" || focusOpened || list.indexOfKey(focusId) < 0) {
            return
        }
        focusOpened = true
        setOpen(focusId, true)
    }

    // ---- asking ----

    function load() { ask(false) }
    function refresh() { ask(true) }

    // One request at a time; one asked for while the page is hidden is asked for when it is
    // shown again.
    property bool owed: false
    property bool owedQuiet: true
    function ask(quiet) {
        if (!active || apiClient.authToken === "") {
            owedQuiet = owed ? (owedQuiet && quiet === true) : quiet === true
            owed = true
            return
        }
        if (asking) {
            if (quiet !== true) {
                quietAsk = false                // the one out now counts as the load
            }
            return
        }
        owed = false
        quietAsk = quiet === true
        if (!quietAsk) {
            failed = false
            failure = ""
        }
        var opened = apiClient.beginRequestTicket()
        loadTicket = opened
        apiClient.fetchMediaAcquisition(ownLimit)
        apiClient.endRequestTicket(opened)
    }

    onActiveChanged: {
        if (active) {
            whenShown()
        }
    }
    // Coming into sight asks again for what the page shows: quietly when rows are already
    // there. A protection status asked for while hidden is asked for now.
    function whenShown() {
        if (owed) {
            ask(owedQuiet)
        } else {
            ask(loaded)
        }
        if (protectionOwed) {
            askProtection()
        }
    }

    Settings.LoadWatch {
        id: loadWatch
        ticket: root.loadTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.loadTicket) {
                return
            }
            root.loadTicket = 0
            root.gaveUp()
        }
    }
    // A folded request has no ticket to watch; the list it waits for has the same limit.
    Timer {
        id: foldWatch
        interval: Math.max(1, root.loadLimit)
        repeat: false
        onTriggered: {
            if (root.loadFolded) {
                root.loadFolded = false
                root.gaveUp()
            }
        }
    }
    function gaveUp() {
        quietAsk = false
        failed = true                           // the rows it had stay
        failure = loadWatch.said
    }

    // Whether someone was signed in when the token last changed: a sign-in asks, a refresh of
    // the token does not.
    property bool wasSignedIn: false
    Component.onCompleted: {
        wasSignedIn = apiClient.authToken !== ""
        takeReviews()
        if (active) {
            whenShown()
        }
    }

    // Signed out, or moved to another server: nothing the store holds is this session's.
    function forgetAll() {
        loadTicket = 0
        quietAsk = false
        loadFolded = false
        foldWatch.stop()
        owed = false
        raw = []
        itemsByText = ({})
        lastListTaken = ""
        wentIds = ({})
        truthTaken = false
        moreThanShown = false
        loaded = false
        failed = false
        failure = ""
        rebuild()
        forgetProtection()
    }

    // ---- taking a list ----

    function phaseOf(object) {
        return String((object && (object.phase || object.stage)) || "")
    }
    function number(value) {
        var n = Number(value)
        return value !== undefined && value !== null && value !== "" && isFinite(n) ? n : NaN
    }

    // What the server's counts say of a list. They are worked out before the list is cut to its
    // limit: activeCount holds every download that is neither done nor failed,
    // recentCompletedCount every done one, and needsAttentionCount every one that needs you or
    // failed. `whole` is true only when all three are given and match what the list holds;
    // `more` when they say the server has downloads the list does not hold.
    readonly property var needsPhases: ["needs_attention", "review_required", "quarantined", "failed"]
    function countsOf(items, status) {
        var active = number(status.activeCount), done = number(status.recentCompletedCount)
        var needs = number(status.needsAttentionCount)
        var listedLive = 0, listedNeeds = 0
        for (var i = 0; i < items.length; ++i) {
            var phase = String((items[i] && items[i].phase) || "")
            if (phase !== "failed") listedLive += 1
            if (needsPhases.indexOf(phase) >= 0) listedNeeds += 1
        }
        var given = !isNaN(active) && !isNaN(done) && !isNaN(needs)
        return {
            whole: given && active + done === listedLive && needs === listedNeeds,
            more: (!isNaN(active) && !isNaN(done) && active + done > listedLive) || (!isNaN(needs) && needs > listedNeeds)
        }
    }

    // A list of exactly the small limit is a partial look unless the counts prove it whole: it
    // says nothing of the downloads it does not hold. Any other list is the whole truth.
    property bool truthTaken: false             // a list that is the whole truth has been taken
    // The page's own 50, when the server has more: the page says only the first 50 are shown.
    property bool moreThanShown: false
    readonly property string moreWords: moreThanShown ? "Only the first 50 downloads are shown." : ""
    // Downloads this page took out itself (a stop or a remove that worked), by id: a partial
    // look that does not hold one does not keep it.
    property var wentIds: ({})

    // The downloads as last read, by the text the client gave for each: one that comes again
    // with the same text is the same download unchanged, and is not read again. Nothing writes
    // into an item, so the one read before serves.
    property var itemsByText: ({})

    function take() {
        var status = apiClient.mediaAcquisitionStatus || ({})
        // The client gives each download as one line of text. Reading its list value by value
        // costs about a millisecond a download, at every look; a text is one read, and most
        // downloads have not changed since the look before. A client that has no texts (the
        // tests' simpler stand-ins), or gives none, gives its list, which is copied whole as before.
        var texts = typeof apiClient.mediaAcquisitionItemTexts === "function" ? apiClient.mediaAcquisitionItemTexts() : null
        if (texts === undefined) {
            texts = null
        }
        var items = texts !== null ? texts : (apiClient.mediaAcquisitionItems || [])
        var fresh = []
        var seen = {}
        var read = {}
        for (var i = 0; i < items.length; ++i) {
            var item
            if (texts !== null) {
                var text = String(texts[i])
                item = itemsByText[text]
                if (item === undefined) {
                    try { item = JSON.parse(text) } catch (unreadable) { item = ({}) }
                }
                read[text] = item
            } else {
                item = JSON.parse(JSON.stringify(items[i] || ({})))
            }
            var key = keyOf(item)
            if (key === "" || seen[key] !== undefined) {
                continue
            }
            seen[key] = fresh.length
            fresh.push(item)
        }
        itemsByText = read
        var went = wentIds
        for (var held in seen) {
            delete went[held]                   // there after all
        }
        var counts = countsOf(fresh, status)
        if (items.length === smallLimit && !counts.whole) {
            raw = merged(fresh, seen, went)
            wentIds = went
        } else {
            raw = fresh
            wentIds = ({})
            truthTaken = true
            moreThanShown = items.length === ownLimit && counts.more
        }
        loaded = true
        if (loadFolded) {
            loadFolded = false                  // the list the folded request waited for
            foldWatch.stop()
            quietAsk = false
            failed = false
            failure = ""
        } else if (failed && loadTicket === 0) {
            failed = false                      // a fresh list came after all
            failure = ""
        }
        rebuild()
        // Told from the look's own time and counts and from the downloads' texts (or, with no
        // texts, the copies just made). The client's status holds the whole answer, the list
        // too, and each of its values is read through the C++: writing it out again cost as
        // much as copying the list did, at every look.
        var said = [Plain.text(status.updatedAt || status.updated_at), status.activeCount, status.recentCompletedCount,
                    status.needsAttentionCount].join("|") + (texts !== null ? Array.prototype.join.call(texts, "\n") : JSON.stringify(fresh))
        if (said !== lastListTaken) {
            lastListTaken = said
            listTaken()
        }
    }
    // A partial look over the rows held: each row keeps its place, updated when the look holds
    // it; a row the look holds and the page lacks goes after the row before it in the look.
    function merged(fresh, seen, went) {
        var out = []
        var placed = {}
        for (var i = 0; i < raw.length; ++i) {
            var key = keyOf(raw[i])
            if (seen[key] !== undefined) {
                out.push(fresh[seen[key]])
                placed[key] = true
            } else if (went[key] !== true) {
                out.push(raw[i])
            }
        }
        var before = ""
        for (var f = 0; f < fresh.length; ++f) {
            var id = keyOf(fresh[f])
            if (placed[id] !== true) {
                var at = 0
                for (var o = 0; before !== "" && o < out.length; ++o) {
                    if (keyOf(out[o]) === before) {
                        at = o + 1
                        break
                    }
                }
                out.splice(at, 0, fresh[f])
                placed[id] = true
            }
            before = id
        }
        return out
    }

    // The page says so when its own stop or remove worked. The client's own look after it may
    // have come already and kept the row: it goes now, unless the list held holds it.
    function went(id, actionId) {
        var key = String(id || "")
        var which = String(actionId || "")
        if (key === "" || (which !== "remove_acquisition_request" && which !== "cancel_acquisition_downloads")) {
            return
        }
        var ids = wentIds
        ids[key] = true
        wentIds = ids
        var items = apiClient.mediaAcquisitionItems || []
        for (var i = 0; i < items.length; ++i) {
            if (keyOf(items[i]) === key) {
                return
            }
        }
        if (itemOf(key) !== null) {
            raw = raw.filter(function(one) { return root.keyOf(one) !== key })
            rebuild()
        }
    }

    function keyOf(item) {
        return String((item && (item.intentId || item.intent_id || item.id)) || "")
    }
    function itemOf(id) {
        var key = String(id || "")
        for (var i = 0; i < raw.length; ++i) {
            if (keyOf(raw[i]) === key) {
                return raw[i]
            }
        }
        return null
    }

    // ---- plain words ----

    // Keeps the first letter's case of what it replaces.
    function swap(text, pattern, plural, singular) {
        return text.replace(pattern, function(found) {
            var many = /s$/i.test(found)
            var put = many ? plural : singular
            return found.charAt(0) === found.charAt(0).toUpperCase() ? put.charAt(0).toUpperCase() + put.slice(1) : put
        })
    }
    // The server's own phrases with its inside words put plainly: what the classic page rewrote, and
    // "acquisition", "release", "candidate", "target", "imported" and the codes it leaves in its
    // sentences.
    // `kind` says what a target is: an episode of a show, a file of a film.
    function clean(value, kind) {
        var text = Plain.text(value)
        if (text === "") {
            return ""
        }
        if (text === "acquisition.http_stream.default") {
            return "HTTP stream download"
        }
        if (text === "Direct HTTPS debrid") {
            return "Direct HTTPS debrid download"
        }
        text = text.split("Real-Debrid API token is not configured").join("Add debrid account")
        text = text.split("Real Debrid API token is not configured").join("Add debrid account")
        // Codes such as "downloaders.torrent.default", and names such as "(torrentio_stremio)".
        text = text.replace(/\b[a-z0-9_-]+(?:\.[a-z0-9_-]+){2,}\b/g, "")
        text = text.replace(/\s*\([a-z0-9.-]*_[a-z0-9_.-]*\)/g, "")
        // A name followed by its own code says it twice: "Sonarr (sonarr)" is "Sonarr". A code
        // that says which ("Torrent downloader (qbittorrent)") stays.
        var squash = function(words) { return words.toLowerCase().replace(/[^a-z0-9]/g, "") }
        text = text.replace(/\s*\(([A-Za-z0-9.+-]+)\)/g, function(found, code, at, whole) {
            var before = whole.slice(0, at).split(/\s+/)
            var joined = ""
            for (var k = before.length - 1; k >= 0 && k >= before.length - 4; --k) {
                joined = squash(before[k]) + joined
                if (joined !== "" && joined === squash(code)) return ""
            }
            return found
        })
        text = text.replace(/\s+egress\b/gi, "")
        // The server's "imported" is the app's "added to your library".
        text = swap(text, /\bimported (?:library )?files\b/gi, "files already in your library", "files already in your library")
        text = swap(text, /\bimported into\b/gi, "added to", "added to")
        text = swap(text, /\bimporting into\b/gi, "being added to", "being added to")
        text = swap(text, /\bimported\b/gi, "added", "added")
        text = swap(text, /\bimporting\b/gi, "being added", "being added")
        text = swap(text, /\bacquisition (?:requests|subscriptions)\b/gi, "downloads", "downloads")
        text = swap(text, /\bacquisition (?:request|subscription)\b/gi, "download", "download")
        text = swap(text, /\bacquisitions?\b/gi, "downloads", "download")
        text = swap(text, /\breleases?\b/gi, "copies", "copy")
        text = swap(text, /\bcandidates?\b/gi, "copies", "copy")
        var film = kind === "film"
        text = swap(text, /\btargets?\b/gi, film ? "files" : "episodes", film ? "file" : "episode")
        // The server writes of the person as "the user"; the page speaks to them.
        text = text.replace(/\bthe user's\b/gi, function(found) { return found.charAt(0) === "T" ? "Your" : "your" })
        text = text.replace(/\bthe user\b/gi, function(found) { return found.charAt(0) === "T" ? "You" : "you" })
        // "1 episodes", "1 transfer need" after the swaps, and the server's own slips.
        text = text.replace(/\b1 (episode|file|copie|download|transfer|target)s\b/g, function(all, word) {
            return "1 " + (word === "copie" ? "copy" : word)
        })
        text = text.replace(/\b1 (\w+) need\b/g, "1 $1 needs")
        text = text.replace(/\s+([.,;:])/g, "$1").replace(/\s{2,}/g, " ").trim()
        return text
    }
    // A sentence written for people: words with spaces, not a code, and not the server's
    // stand-in title for any problem.
    function forPeople(value) {
        var text = Plain.text(value)
        return text !== "" && /\s/.test(text) && !/^[A-Za-z0-9_.:\/-]+$/.test(text)
            && !/^acquisition needs attention\.?$/i.test(text)
    }

    // Whether a sentence says something the others do not already say.
    function saysMore(text, others) {
        var plain = function(value) { return Plain.text(value).toLowerCase().replace(/[.\s]+$/, "") }
        var own = plain(text)
        if (own === "") return false
        for (var i = 0; i < others.length; ++i) {
            var other = plain(others[i])
            if (other !== "" && other.indexOf(own) >= 0) return false
        }
        return true
    }

    function kindOf(item) {
        var type = String((item && (item.mediaType || item.media_type)) || "").toLowerCase()
        return type === "movies" || type === "movie" || type === "film" ? "film" : "tv"
    }

    // The state words of a download or of one of its parts.
    readonly property var pillNames: ({
        asked: "Asked for", searching: "Searching", queued: "Queued", downloading: "Downloading",
        finishing: "Finishing up", done: "Done", needs: "Needs you", failed: "Failed"
    })
    function pillOf(object) {
        var phase = phaseOf(object)
        if (phase === "failed") return "failed"
        var blocker = object ? object.blocker : null
        if (blocker !== undefined && blocker !== null && typeof blocker === "object") return "needs"
        switch (phase) {
        case "requested": case "accepted_by_manager": return "asked"
        case "staged": case "finding_another_release": case "searching": return "searching"
        case "submitted": case "queued_in_downloader": case "queued": return "queued"
        case "downloading": case "materializing": return "downloading"
        case "post_processing": case "importing": return "finishing"
        case "completed": case "ready": return "done"
        case "needs_attention": case "review_required": case "quarantined": return "needs"
        }
        return "other"
    }
    function pillWordsOf(pill, object, kind) {
        if (pill !== "other") {
            return pillNames[pill]
        }
        var said = clean(object && (object.phaseLabel || object.stageLabel), kind)
        return said !== "" ? said : "In progress"
    }
    function groupOf(pill) {
        return pill === "needs" || pill === "failed" ? "needs" : pill === "done" ? "done" : "progress"
    }

    // How long, without "left": "6 min", "1 h 5 min", "More than a day". The technical lines
    // say it under the label "Time left".
    function durationWords(seconds) {
        var left = number(seconds)
        if (!(left > 0)) return ""
        if (left < 45) return "Less than a minute"
        if (left > 86400) return "More than a day"
        var minutes = Math.round(left / 60)
        if (minutes < 60) return minutes + " min"
        var rest = minutes % 60
        return Math.floor(minutes / 60) + " h" + (rest > 0 ? " " + rest + " min" : "")
    }
    // The row's sentence: "6 min left".
    function leftWords(seconds) {
        var said = durationWords(seconds)
        return said !== "" ? said + " left" : ""
    }

    // Steps of 1024, as the classic page counted and as drawn ("9.1 of 14.7 GB", "10.7 MB/s"). Each
    // figure takes the unit in which it is at least 1 and below 1024 once rounded, so that
    // 1073741823 bytes is "1.0 GB", not "1024 MB"; one decimal below 100, none from 100 (also
    // when 99.96 rounds up to it).
    readonly property var units: [{ size: 1, name: "B" }, { size: 1024, name: "KB" }, { size: 1048576, name: "MB" },
                                  { size: 1073741824, name: "GB" }, { size: 1099511627776, name: "TB" }]
    // { amount, unit } of a figure above 0.
    function scaled(bytes) {
        var at = 0
        while (at + 1 < units.length && bytes >= units[at + 1].size) at += 1
        for (;;) {
            var value = bytes / units[at].size
            var amount = at === 0 || Math.round(value * 10) / 10 >= 100 ? String(Math.round(value)) : value.toFixed(1)
            if (Number(amount) < 1024 || at + 1 >= units.length) {
                return { amount: amount, unit: units[at].name }
            }
            at += 1
        }
    }
    function bytesWords(bytes) {
        var one = scaled(bytes)
        return one.amount + " " + one.unit
    }
    // "9.1 of 14.7 GB" when both share the unit, "12.6 MB of 14.7 GB" when not, "0 of 14.7 GB"
    // before anything has come.
    function ofWords(done, size) {
        if (size > 0 && done >= 0 && done < size) {
            var whole = scaled(size)
            if (!(done > 0)) return "0 of " + whole.amount + " " + whole.unit
            var part = scaled(done)
            return part.unit === whole.unit ? part.amount + " of " + whole.amount + " " + whole.unit
                                            : part.amount + " " + part.unit + " of " + whole.amount + " " + whole.unit
        }
        if (size > 0) return bytesWords(size)
        if (done > 0) return bytesWords(done)
        return ""
    }
    function speedWords(rate) {
        return rate > 0 ? bytesWords(rate) + "/s" : ""
    }

    // ---- transfers: each counted once ----

    function transferKeyOf(child) {
        return String((child && (child.downloadId || child.download_id || child.releaseId || child.release_id || child.id)) || "")
    }
    // The parts that stand for a transfer of their own, the first of each.
    function transfersOf(item) {
        var out = []
        var seen = {}
        var children = (item && item.children) || []
        for (var i = 0; i < children.length; ++i) {
            var child = children[i] || ({})
            var key = transferKeyOf(child)
            if (key === "" || seen[key] === true) {
                continue
            }
            seen[key] = true
            out.push(child)
        }
        return out
    }
    function sizesOf(transfers) {
        var size = 0, done = 0, rate = 0, any = false
        for (var i = 0; i < transfers.length; ++i) {
            var one = transfers[i]
            var s = number(one.sizeBytes), d = number(one.downloadedBytes), r = number(one.downloadRateBps)
            if (s > 0) { size += s; any = true }
            if (d > 0) { done += d; any = true }
            if (r > 0) { rate += r }
        }
        return { any: any, size: size, done: done, rate: rate }
    }

    // The per cent of one part: the server's own figure when it gives one, else from its bytes.
    function percentOf(object) {
        var said = number(object && object.progressPercent)
        if (!isNaN(said)) {
            return Math.max(0, Math.min(100, said))
        }
        var done = number(object && object.downloadedBytes), size = number(object && object.sizeBytes)
        return size > 0 && done >= 0 ? Math.max(0, Math.min(100, done * 100 / size)) : NaN
    }
    // The per cent of a row. A row of one part shows that part's figure, so that the two never
    // differ a line apart; else the server's figure for the download, else its transfers' bytes.
    function rowPercentOf(item, sizes) {
        var children = item.children || []
        if (children.length === 1) {
            return percentOf(children[0])
        }
        var said = number(item.progressPercent)
        if (!isNaN(said)) {
            return Math.max(0, Math.min(100, said))
        }
        return sizes.size > 0 ? Math.max(0, Math.min(100, sizes.done * 100 / sizes.size)) : NaN
    }

    // Rounded as the classic page rounded it, but never "100%" before it is whole.
    function percentWords(percent) {
        var whole = Math.round(percent)
        return (whole >= 100 && percent < 100 ? 99 : whole) + "%"
    }
    // The bar of a row or a part, by its state.
    function barOf(pill, percent) {
        var known = !isNaN(percent)
        switch (pill) {
        case "downloading":
            return { progress: known ? percent / 100 : 0, indeterminate: !known,
                     words: known ? percentWords(percent) : "" }
        case "needs": case "failed": case "other":
            return known && percent > 0 ? { progress: percent / 100, indeterminate: false, words: percentWords(percent) }
                                        : { progress: -1, indeterminate: false, words: "" }
        case "finishing":
            return { progress: known ? percent / 100 : 0, indeterminate: !known, words: "" }
        case "searching":
            return { progress: 0, indeterminate: true, words: "" }
        case "queued":
            return { progress: 0, indeterminate: false, words: "" }
        }
        return { progress: -1, indeterminate: false, words: "" }
    }

    // The manager's own name; clean() takes off the code the server puts after it ("Sonarr
    // (sonarr)").
    function managerName(item) {
        return clean(field(item, "managerLabel", "manager_label"), kindOf(item))
    }

    // The one sentence of a row or a part. `owner` is the download a part belongs to. For every
    // state the store knows the words are the app's own: the server's status line ("Waiting for
    // source search.") is not written for people. Only a state the store does not know shows
    // the server's line, cleaned.
    function sentenceOf(pill, object, kind, part, owner) {
        switch (pill) {
        case "asked":
            if (phaseOf(object) === "accepted_by_manager") {
                var manager = managerName(owner || object)
                return manager !== "" ? manager + " is looking for a copy." : "The download manager is looking for a copy."
            }
            // A row with a part that is done or stuck has been looked for, in part.
            return part !== true && lookedForSome(object) ? "Waiting to look for the rest." : "Elixir has not looked for it yet."
        case "needs": case "failed":
            var blocker = object.blocker || null
            if (part === true) {
                var said = clean((blocker && blocker.detail) || object.detail || object.headline, kind)
                return said !== "" ? said : pillNames[pill]
            }
            if (blocker && forPeople(blocker.title)) return clean(blocker.title, kind)
            var own = clean(blocker ? blocker.detail : "", kind)
            if (own !== "") return own
            var headline = clean(object.headline || object.description, kind)
            return headline !== "" ? headline : pillNames[pill]
        case "downloading": return part === true ? "" : leftWords(object.etaSeconds)
        case "finishing": return "Adding to your library…"
        case "searching": return "Looking for the best copy…"
        case "queued": return "Waiting its turn"
        case "done": return part === true ? "Added to your library" : finishedWords(object)
        }
        return clean(object.headline || object.description, kind)
    }

    // "S01E05" as the app writes an episode.
    function partTitle(child, kind) {
        var title = Plain.text(child.title)
        var match = title.match(/^S(\d+)E(\d+)$/i)
        if (match) {
            return "S" + Number(match[1]) + " · E" + Number(match[2])
        }
        return title !== "" ? title : (kind === "film" ? "File" : "Episode")
    }

    // ---- the server's actions ----

    function field(object, camel, snake) {
        if (!object) return ""
        var value = object[camel]
        if (value === undefined || value === null) value = object[snake]
        return value === undefined || value === null ? "" : String(value)
    }
    readonly property var actionNames: ({
        find_another_release: "Find another copy", open_review: "Review…", retry_import: "Try adding it again",
        retry_missing: "Look for missing episodes", open_show: "Open the title",
        cancel_acquisition_downloads: "Stop downloading…", remove_acquisition_request: "Remove from downloads…",
        open: "Open"
    })
    // A film has no episodes: looking again for what is missing is looking for it again.
    function actionWordsOf(id, kind) {
        return id === "retry_missing" && kind === "film" ? "Look for it again" : actionNames[id]
    }
    readonly property var buttonOrder: ["open_review", "find_another_release", "retry_import", "retry_missing"]
    readonly property var lastOnes: ["cancel_acquisition_downloads", "remove_acquisition_request"]

    function addOnOf(action) {
        var extension = field(action, "navigateExtensionId", "navigate_extension_id")
        var view = field(action, "navigateView", "navigate_view")
        return extension !== "" && (view === "" || view === "extension_control") ? extension : ""
    }
    function showIdOf(item, action) {
        return field(action, "navigateMediaItemId", "navigate_media_item_id") || field(item, "mediaItemId", "media_item_id")
    }
    // What a known action of this download offers, or null when the page cannot use it.
    function offerOf(item, action) {
        var id = field(action, "id", "id")
        switch (id) {
        case "find_another_release":
        case "retry_missing":
        case "cancel_acquisition_downloads":
        case "remove_acquisition_request":
            return { id: id, text: actionWordsOf(id, kindOf(item)), destructive: lastOnes.indexOf(id) >= 0 }
        case "open_review":
        case "retry_import":
            return field(action, "releaseId", "release_id") !== "" ? { id: id, text: actionNames[id], destructive: false } : null
        case "open_show":
            return showIdOf(item, action) !== "" ? { id: id, text: actionNames[id], destructive: false } : null
        }
        if (field(action, "navigateView", "navigate_view") === "media_detail" && showIdOf(item, action) !== "") {
            return { id: id, text: actionNames.open_show, destructive: false }
        }
        if (addOnOf(action) !== "") {
            return { id: id, text: "Open the add-on…", destructive: false }
        }
        return null
    }
    function actionOf(item, actionId) {
        var actions = (item && item.actions) || []
        for (var i = 0; i < actions.length; ++i) {
            if (field(actions[i], "id", "id") === String(actionId)) {
                return actions[i]
            }
        }
        return null
    }
    function libraryIdOf(item) {
        var id = field(item, "mediaItemId", "media_item_id")
        if (id === "") {
            var show = actionOf(item, "open_show")
            id = show ? field(show, "navigateMediaItemId", "navigate_media_item_id") : ""
        }
        return id
    }

    // ---- the library, for the poster and "Open" ----

    readonly property var library: typeof libraryModel !== "undefined" ? libraryModel : null
    function libraryRowOf(id) {
        if (!library || id === "") return null
        var index = library.indexOfId(id)
        return index >= 0 ? library.get(index) : null
    }
    Connections {
        target: root.library
        ignoreUnknownSignals: true
        function onCountChanged() { root.libraryMoved() }
        function onDataChanged() { root.libraryMoved() }
        function onModelReset() { root.libraryMoved() }
    }
    function libraryMoved() {
        if (loaded) {
            Qt.callLater(root.rebuild)
        }
    }

    // ---- the rows ----

    // A download the server still calls asked for can have parts that are further along (a
    // part that is being looked for counts as asked for on the server): the row is then what its
    // furthest-along part is, up to finishing. A part that is done, or stuck, does not move the
    // row: the others have not been looked for yet.
    readonly property var aheadOrder: ["asked", "searching", "queued", "downloading", "finishing"]
    function rowPillOf(item) {
        var pill = pillOf(item)
        if (pill !== "asked") {
            return pill
        }
        var furthest = 0
        var children = item.children || []
        for (var i = 0; i < children.length; ++i) {
            furthest = Math.max(furthest, aheadOrder.indexOf(pillOf(children[i] || ({}))))
        }
        return aheadOrder[furthest]
    }
    // Whether a part of the download is past asked for without being on its way: done or stuck.
    function lookedForSome(item) {
        var children = (item && item.children) || []
        for (var i = 0; i < children.length; ++i) {
            var pill = pillOf(children[i] || ({}))
            if (pill === "done" || pill === "needs" || pill === "failed") return true
        }
        return false
    }

    // What the server says of the download, first in the opened row, or "". Not for a row that
    // needs you (the problem's own words are what to read), nor when the row's sentence says it
    // already (the manager is looking), nor a tally of the parts that counts none of them in
    // the state the pill shows ("1 failed out of 1" under "Downloading"), nor one that counts
    // nothing ("0 of 12 targets imported": the pill says as much).
    readonly property var tallyPills: ({
        staged: "searching", submitted: "queued", queued: "queued", downloading: "downloading",
        materializing: "downloading", downloaded: "finishing", importing: "finishing", imported: "done",
        "needing review": "needs", quarantined: "needs", failed: "failed"
    })
    function detailWordsOf(item, pill, kind, others) {
        if (groupOf(pill) === "needs" || phaseOf(item) === "accepted_by_manager") {
            return ""
        }
        var raw = Plain.text(item.detail)
        if (/^0 of \d+ targets? imported\.?$/i.test(raw)) {
            return ""
        }
        if (/ out of \d+ targets?\.?$/i.test(raw)) {
            var counted = raw.match(/\b\d+ (?:staged|submitted|queued|downloading|materializing|downloaded|importing|imported|needing review|quarantined|failed)\b/gi) || []
            var agrees = false, other = false
            for (var c = 0; c < counted.length; ++c) {
                var split = counted[c].match(/^(\d+) (.+)$/)
                if (Number(split[1]) <= 0) continue
                if (tallyPills[split[2].toLowerCase()] === pill) agrees = true
                else other = true
            }
            if (other && !agrees) {
                return ""
            }
        }
        var detail = clean(item.detail, kind)
        return forPeople(detail) && saysMore(detail, others) ? detail : ""
    }

    function rowFor(item) {
        var kind = kindOf(item)
        var pill = rowPillOf(item)
        var group = groupOf(pill)
        var children = item.children || []
        var sizes = sizesOf(transfersOf(item))
        var bar = barOf(pill, rowPercentOf(item, sizes))
        var libraryId = libraryIdOf(item)
        var inLibrary = libraryRowOf(libraryId)

        // The button: what a row that needs you asks for, "Open" for a done one in the library.
        var offers = []
        var actions = item.actions || []
        for (var i = 0; i < actions.length; ++i) {
            var offer = offerOf(item, actions[i])
            if (offer !== null) {
                offers.push(offer)
            }
        }
        var button = ""
        if (group === "needs") {
            for (var b = 0; b < buttonOrder.length && button === ""; ++b) {
                for (var o = 0; o < offers.length; ++o) {
                    if (offers[o].id === buttonOrder[b]) {
                        button = buttonOrder[b]
                        break
                    }
                }
            }
        } else if (group === "done" && inLibrary !== null) {
            button = "open"
        }
        var menu = []
        var last = []
        for (var m = 0; m < offers.length; ++m) {
            var one = offers[m]
            if (one.id === button || (button === "open" && one.id === "open_show")) {
                continue
            }
            (one.destructive ? last : menu).push(one)
        }
        last.sort(function(a, c) { return lastOnes.indexOf(a.id) - lastOnes.indexOf(c.id) })
        menu = menu.concat(last)

        var review = actionOf(item, "open_review")
        var problem = clean(item.blocker ? item.blocker.detail : "", kind)
        var sentence = sentenceOf(pill, item, kind, false)
        var detail = detailWordsOf(item, pill, kind, [sentence, problem])
        return {
            id: keyOf(item),
            title: Plain.text(item.title) !== "" ? Plain.text(item.title) : (kind === "film" ? "Film" : "Show"),
            subWords: subWordsOf(item, kind),
            kind: kind,
            posterUrl: inLibrary ? String(inLibrary.poster || "") : "",
            mediaItemId: libraryId,
            group: group,
            pill: pill,
            pillWords: pillWordsOf(pill, item, kind),
            sentence: sentence,
            sentenceTone: pill === "failed" ? "bad" : pill === "needs" ? "attention" : "",
            problemDetail: problem,
            detailWords: detail,
            progress: bar.progress,
            indeterminate: bar.indeterminate,
            percentWords: bar.words,
            sizeWords: sizes.any ? ofWords(sizes.done, sizes.size) : "",
            speedWords: pill === "done" ? "" : speedWords(sizes.rate),
            action: button,
            actionWords: button !== "" ? actionWordsOf(button, kind) : "",
            actionKind: button === "" ? "" : button === "open" ? "secondary" : "primary",
            menu: menu,
            partCount: children.length,
            canOpen: children.length > 0 || problem !== "" || detail !== "" || technicalOf(item).length > 0,
            releaseId: review ? field(review, "releaseId", "release_id") : "",
            visible: false
        }
    }

    // What the download is, under its title: "Movie · 2017"; for a show, from its parts' own
    // titles when they read as episodes: "S1 · E5" for one, "Season 1 · 8 episodes" for several
    // of one season, "8 episodes" across seasons; else "TV show · 2021" or "Anime · 2022". The
    // server's own phrase for what was asked is among the technical lines.
    function subWordsOf(item, kind) {
        var year = number(item.year)
        var said = year > 0 ? " · " + year : ""
        if (kind === "film") {
            return "Movie" + said
        }
        var children = item.children || []
        var seasons = {}
        var seasonCount = 0, readable = 0, first = null
        for (var i = 0; i < children.length; ++i) {
            var match = Plain.text((children[i] || ({})).title).match(/^S(\d+)E(\d+)$/i)
            if (!match) {
                continue
            }
            readable += 1
            if (first === null) first = match
            var season = Number(match[1])
            if (seasons[season] !== true) {
                seasons[season] = true
                seasonCount += 1
            }
        }
        if (readable > 0 && children.length === 1) {
            return "S" + Number(first[1]) + " · E" + Number(first[2])
        }
        if (readable > 0) {
            var total = number(item.targetCount)
            total = total > 0 ? total : children.length
            var count = total + (total === 1 ? " episode" : " episodes")
            return seasonCount === 1 ? "Season " + Number(first[1]) + " · " + count : count
        }
        var type = String(item.mediaType || item.media_type || "").toLowerCase()
        return (type === "anime" ? "Anime" : "TV show") + said
    }

    function matches(item, words) {
        if (words === "") return true
        if (Plain.text(item.title).toLowerCase().indexOf(words) >= 0) return true
        var kind = kindOf(item)
        var children = item.children || []
        for (var i = 0; i < children.length; ++i) {
            var child = children[i] || ({})
            if (Plain.text(child.title).toLowerCase().indexOf(words) >= 0
                    || partTitle(child, kind).toLowerCase().indexOf(words) >= 0) {
                return true
            }
        }
        return false
    }
    function inTab(group) {
        return tab === "all" || tab === group
    }
    // Whether a row is shown under the tab and the search; takes the row or its id.
    function shown(row) {
        var which = row && typeof row === "object" ? row : list.get(list.indexOfKey(String(row || "")))
        if (!which || which.id === undefined) return false
        var item = itemOf(which.id)
        return tab !== "" && inTab(which.group) && item !== null && matches(item, query.trim().toLowerCase())
    }

    function rebuild() {
        var rows = []
        var present = {}
        var words = query.trim().toLowerCase()
        for (var i = 0; i < raw.length; ++i) {
            var row = rowFor(raw[i])
            row.visible = inTab(row.group) && matches(raw[i], words)
            rows.push(row)
            present[row.id] = true
        }
        // The same rows as last time: nothing to tell anyone, only the server's counts may move.
        var print = JSON.stringify(rows)
        if (print === rowsPrint) {
            recount()
            return
        }
        rowsPrint = print
        list.setItems(rows)
        dropFlags(present)
        recount()
        rowsVersion += 1
        openFocus()
    }
    property string rowsPrint: ""
    // The tab or the search changed: only whether each row is shown.
    function reshow() {
        var words = query.trim().toLowerCase()
        for (var i = 0; i < raw.length; ++i) {
            var key = keyOf(raw[i])
            var at = list.indexOfKey(key)
            if (at < 0) continue
            var show = inTab(list.get(at).group) && matches(raw[i], words)
            if (list.get(at).visible !== show) {
                list.patch(key, { visible: show })
            }
        }
        rowsPrint = ""                          // the next list compares afresh
        recount()
        rowsVersion += 1
    }

    property var groupCounts: ({ needs: 0, progress: 0, done: 0 })
    function groupCount(group) {
        return rowsVersion >= 0 && groupCounts[group] !== undefined ? groupCounts[group] : 0
    }
    function recount() {
        var words = query.trim().toLowerCase()
        var found = { needs: 0, progress: 0, done: 0 }
        var visibleIn = { needs: 0, progress: 0, done: 0 }
        var pills = {}
        var all = 0
        var needsRows = 0
        for (var i = 0; i < list.count; ++i) {
            var row = list.get(i)
            pills[row.pill] = (pills[row.pill] || 0) + 1
            if (row.group === "needs") {
                needsRows += 1
            }
            var item = itemOf(row.id)
            if (item !== null && matches(item, words)) {
                found[row.group] += 1
                all += 1
            }
            if (row.visible) {
                visibleIn[row.group] += 1
            }
        }
        if (JSON.stringify(visibleIn) !== JSON.stringify(groupCounts)) {
            groupCounts = visibleIn
        }
        shownCount = visibleIn.needs + visibleIn.progress + visibleIn.done
        var newTabs = [
            { id: "all", label: "All", count: all },
            { id: "progress", label: "In progress", count: found.progress },
            { id: "needs", label: "Needs you", count: found.needs },
            { id: "done", label: "Done", count: found.done }
        ]
        if (JSON.stringify(newTabs) !== JSON.stringify(tabs)) {
            tabs = newTabs
        }
        var parts = []
        var order = [["finishing", "finishing up"], ["searching", "searching"], ["queued", "queued"],
                     ["asked", "asked for"], ["done", "done"]]
        for (var o = 0; o < order.length; ++o) {
            if (pills[order[o][0]] > 0) {
                parts.push(pills[order[o][0]] + " " + order[o][1])
            }
        }
        var speed = speedWords(totalRate())
        if (speed !== "") {
            parts.push(speed + " in all")
        }
        countsWords = parts.join(" · ")
        headlineWords = headlineFor(list.count, needsRows)
    }
    // The speed of everything that is downloading now, as the counts line ends with it: the
    // server's own total when it gives one (it also counts downloads past the list), else the
    // speed of every transfer of the rows held that is downloading, each counted once (the
    // episodes of a season pack share one).
    function totalRate() {
        var said = number((apiClient.mediaAcquisitionStatus || ({})).totalDownloadRateBps)
        if (!isNaN(said)) {
            return said > 0 ? said : 0
        }
        var seen = {}
        var rate = 0
        for (var i = 0; i < raw.length; ++i) {
            var children = raw[i].children || []
            for (var c = 0; c < children.length; ++c) {
                var child = children[c] || ({})
                var key = transferKeyOf(child)
                var r = number(child.downloadRateBps)
                if (key === "" || seen[key] === true || pillOf(child) !== "downloading" || !(r > 0)) {
                    continue
                }
                seen[key] = true
                rate += r
            }
        }
        return rate
    }
    // "Need you" is the larger of the server's count and the rows the page holds under "Needs
    // you" (all of them, whatever the tab and the search): the server does not count a download
    // that only has a blocker, and the page cannot count the ones past its list.
    function headlineFor(rowCount, needsRows) {
        var status = apiClient.mediaAcquisitionStatus || ({})
        var downloading = number(status.downloadingCount !== undefined ? status.downloadingCount : apiClient.mediaAcquisitionDownloadingCount)
        var needs = number(status.needsAttentionCount !== undefined ? status.needsAttentionCount : apiClient.mediaAcquisitionNeedsAttentionCount)
        downloading = downloading > 0 ? downloading : 0
        needs = Math.max(needs > 0 ? needs : 0, needsRows)
        if (rowCount === 0 && downloading === 0 && needs === 0) return ""
        if (downloading === 0 && needs === 0) return "Nothing needs you"
        var parts = []
        if (downloading > 0) parts.push(downloading + " downloading")
        if (needs > 0) parts.push(needs + (needs === 1 ? " needs you" : " need you"))
        return parts.join(", ")
    }

    // ---- an opened row ----

    // The parts of a download as ready rows. A part's size and speed are its own only when no
    // other part shares its transfer (a season pack repeats the whole pack's figures on each
    // episode); the row shows the pack's.
    function partsOf(id) {
        var item = itemOf(id)
        if (item === null) return []
        var kind = kindOf(item)
        var children = item.children || []
        var shared = {}
        for (var s = 0; s < children.length; ++s) {
            var key = transferKeyOf(children[s])
            shared[key] = (shared[key] || 0) + 1
        }
        var out = []
        for (var i = 0; i < children.length; ++i) {
            var child = children[i] || ({})
            var pill = pillOf(child)
            var bar = barOf(pill, percentOf(child))
            var alone = shared[transferKeyOf(child)] === 1
            var sizes = alone ? sizesOf([child]) : { any: false, rate: 0 }
            var sentence = sentenceOf(pill, child, kind, true, item)
            out.push({
                id: String(child.id || transferKeyOf(child) || i),
                title: partTitle(child, kind),
                pill: pill,
                pillWords: pillWordsOf(pill, child, kind),
                sentence: sentence,
                statusWords: statusOf(pill, child, kind, sentence),
                sentenceTone: pill === "failed" ? "bad" : pill === "needs" ? "attention" : "",
                progress: bar.progress,
                indeterminate: bar.indeterminate,
                percentWords: bar.words,
                sizeWords: sizes.any ? ofWords(sizes.done, sizes.size) : "",
                speedWords: pill === "done" || !alone ? "" : speedWords(sizes.rate)
            })
        }
        return out
    }

    // What the server says of a part that is only asked for, or in a state the store does not
    // know, beside its sentence: its detail, when that says more. Not its headline: for a part
    // only asked for that is a status line, and for an unknown state it is the sentence already.
    function statusOf(pill, child, kind, sentence) {
        if (pill !== "asked" && pill !== "other") return ""
        var detail = clean(child.detail, kind)
        return forPeople(detail) && saysMore(detail, [sentence]) ? detail : ""
    }

    // "8 episodes", or "12 of 20 episodes shown" when the server sent only some of them.
    function partsWords(id) {
        var item = itemOf(id)
        if (item === null) return ""
        var film = kindOf(item) === "film"
        var count = (item.children || []).length
        var total = number(item.targetCount)
        total = total > 0 ? total : count
        var hidden = number(item.hiddenChildCount)
        var unit = function(n) { return film ? (n === 1 ? "file" : "files") : (n === 1 ? "episode" : "episodes") }
        if (hidden > 0) return count + " of " + total + " " + unit(total) + " shown"
        return count > 0 ? total + " " + unit(total) : ""
    }

    // Who downloads it, in plain words.
    function downloaderWords(label) {
        var said = clean(label, "")
        if (said === "") return ""
        if (/protected torrent downloader/i.test(said)) return "the built-in torrent app"
        if (/usenet|nzb/i.test(said)) return "the Usenet app"
        if (/debrid/i.test(said)) return "the debrid service"
        if (/http stream/i.test(said)) return "a direct download"
        return said
    }
    // The one small line under the parts: "38 seeds · 12 peers · Downloaded by the built-in
    // torrent app".
    function transferWords(id) {
        var item = itemOf(id)
        if (item === null) return ""
        var transfers = transfersOf(item)
        var seeds = NaN, peers = NaN, by = ""
        for (var i = 0; i < transfers.length; ++i) {
            var one = transfers[i]
            var s = number(one.connectedSeeds !== undefined ? one.connectedSeeds : one.seeds)
            var p = number(one.connectedPeers !== undefined ? one.connectedPeers : one.peers)
            if (!isNaN(s)) seeds = (isNaN(seeds) ? 0 : seeds) + s
            if (!isNaN(p)) peers = (isNaN(peers) ? 0 : peers) + p
            if (by === "") by = downloaderWords(one.downloaderLabel)
        }
        if (by === "") by = downloaderWords(item.downloaderLabel)
        var parts = []
        if (!isNaN(seeds)) parts.push(seeds + (seeds === 1 ? " seed" : " seeds"))
        if (!isNaN(peers)) parts.push(peers + (peers === 1 ? " peer" : " peers"))
        if (by !== "") parts.push("Downloaded by " + by)
        return parts.join(" · ")
    }

    // The server's own labels for its evidence, plainly.
    function evidenceLabel(label, kind) {
        var said = Plain.text(label)
        switch (said.toLowerCase()) {
        case "source": return "Found by"
        case "targets": return kind === "film" ? "Wanted" : "Episodes wanted"
        case "imported": return "Added"
        case "importing": return "Being added"
        case "no results": return "Not found"
        case "route": return "Way"
        case "route provider": return "Downloaded through"
        case "manager": return "Handled by"
        case "request": return "Asked for"
        }
        return clean(said, kind)
    }
    function line(lines, label, value, tone) {
        if (Plain.text(value) !== "" && Plain.text(label) !== "") {
            lines.push({ label: label, value: Plain.text(value), tone: tone || "neutral" })
        }
    }
    function rate(value) {
        var r = number(value)
        return r > 0 ? speedWords(r) : ""
    }
    // A stream route has a name of its own, from the route's evidence or the stream's runtime,
    // as the classic card showed it; the fixed words only when neither gives one.
    function routeWords(child, kind) {
        if (logicalIsStream(child)) {
            var evidence = child.evidence || []
            for (var i = 0; i < evidence.length; ++i) {
                var said = clean((evidence[i] || ({})).value, kind)
                if (Plain.text(evidence[i].label).toLowerCase() === "route" && said !== "" && said !== "HTTP stream download") {
                    return said
                }
            }
            var runtime = child.streamRuntime || child.stream_runtime || ({})
            var named = clean(field(runtime.egress || ({}), "routeLabel", "route_label"), kind)
            return named !== "" ? named : "HTTP stream download"
        }
        var provider = clean(field(child, "routeProviderLabel", "route_provider_label"), kind)
        if (provider !== "") return provider
        return clean(field(child, "downloaderLabel", "downloader_label"), kind)
    }
    function availabilityWords(value) {
        var n = number(value)
        return n >= 0 ? n.toFixed(n >= 10 ? 1 : 2) + "x" : ""
    }
    // What the classic card showed as chips and diagnostics, as label and value lines. A transfer's
    // line that says again what a line of the download already says is left out (the source
    // and the route are often both); the same figure on two transfers is each one's own.
    function technicalOf(item) {
        var kind = kindOf(item)
        var lines = []
        var pill = pillOf(item)
        line(lines, "Asked for", clean(item.requestLabel, kind), item.oneShot === true ? "success" : "neutral")
        line(lines, "Handled by", clean(item.managerLabel, kind))
        var evidence = item.evidence || []
        for (var i = 0; i < evidence.length; ++i) {
            var pair = evidence[i] || ({})
            line(lines, evidenceLabel(pair.label, kind), clean(pair.value, kind), String(pair.tone || "neutral"))
        }
        var summary = resultWords(item)
        line(lines, "Result", summary)
        // Not for a finished one, nor for one that is stuck: a stalled copy's figure is no guide.
        if (pill !== "done" && pill !== "needs" && pill !== "failed") {
            line(lines, "Time left", durationWords(item.etaSeconds))
        }
        var own = lines.length
        // Parts that only wait for a search have no transfer to tell of.
        var transfers = transfersOf(item).filter(function(one) {
            return field(one, "downloadId", "download_id") !== "" || field(one, "releaseId", "release_id") !== ""
                || Plain.text(one.subtitle) !== "" || number(one.sizeBytes) > 0 || !!(one.sourceSuite || one.source_suite)
        })
        for (var t = 0; t < transfers.length; ++t) {
            var child = transfers[t]
            var block = []
            transferLines(block, child, kind, transfers.length)
            for (var b = 0; b < block.length; ++b) {
                if (!sameLine(lines, 0, own, block[b])) {
                    lines.push(block[b])
                }
            }
        }
        return lines
    }
    function sameLine(lines, from, to, one) {
        for (var i = from; i < to; ++i) {
            if (lines[i].label === one.label && lines[i].value === one.value) return true
        }
        return false
    }
    // One transfer's lines.
    function transferLines(lines, child, kind, count) {
        if (count > 1 || Plain.text(child.subtitle) !== "") {
            line(lines, "Copy", Plain.text(child.subtitle) !== "" ? Plain.text(child.subtitle) : partTitle(child, kind))
        }
        var suite = child.sourceSuite || child.source_suite || null
        if (suite) {
            line(lines, "Add-on", field(suite, "label", "label") || "Elixir Extension Suite")
            line(lines, "Main provider", field(suite, "primaryProviderLabel", "primary_provider_label")
                 || field(suite, "primaryExtensionName", "primary_extension_name")
                 || field(suite, "primaryImplementation", "primary_implementation"))
            line(lines, "Technical name", field(suite, "primaryImplementation", "primary_implementation"))
            var helpers = suite.contributors || []
            for (var c = 0; c < helpers.length; ++c) {
                var helper = helpers[c] || ({})
                if (helper.primary !== true) {
                    line(lines, "Also searched", field(helper, "providerLabel", "provider_label")
                         || field(helper, "extensionName", "extension_name") || field(helper, "implementation", "implementation"))
                }
                var warnings = helper.warnings || []
                for (var w = 0; w < warnings.length; ++w) {
                    line(lines, "Warning", clean(warnings[w], kind), "warning")
                }
            }
        } else {
            line(lines, "Found by", clean(child.sourceProviderLabel, kind))
        }
        line(lines, "Downloaded through", routeWords(child, kind), logicalIsStream(child) ? "success" : "neutral")
        var size = number(child.sizeBytes), done = number(child.downloadedBytes)
        line(lines, "Size", size > 0 ? bytesWords(size) : "")
        line(lines, "Downloaded", done > 0 ? bytesWords(done) : "")
        line(lines, "Download speed", rate(child.downloadRateBps), "success")
        line(lines, "Upload speed", rate(child.uploadRateBps))
        var state = pillOf(child)
        if (state !== "done" && state !== "needs" && state !== "failed") {
            line(lines, "Time left", durationWords(child.etaSeconds))
        }
        var seeds = number(child.connectedSeeds)
        if (!isNaN(seeds)) {
            var known = number(child.knownSeeds)
            line(lines, "Seeds", String(seeds) + (isNaN(known) ? "" : " (" + known + " known)"), seeds > 0 ? "success" : "warning")
        }
        var peers = number(child.connectedPeers)
        if (!isNaN(peers)) {
            var knownPeers = number(child.knownPeers)
            line(lines, "Peers", String(peers) + (isNaN(knownPeers) ? "" : " (" + knownPeers + " known)"))
        }
        var availability = availabilityWords(child.availability)
        line(lines, "Availability", availability, number(child.availability) >= 1 ? "success" : "warning")
        line(lines, "Category", clean(child.category, kind))
    }
    function logicalIsStream(child) {
        return field(child, "routeLogicalId", "route_logical_id") === "acquisition.http_stream.default"
    }
    function technicalLines(id) {
        var item = itemOf(id)
        return item === null ? [] : technicalOf(item)
    }

    // A finished download whose episodes all came or were not found: "7 added, 1 not found, out
    // of 8 episodes", as the classic card summed it up.
    function resultWords(item) {
        var tally = resultOf(item)
        if (tally === null) return ""
        var film = kindOf(item) === "film"
        return tally.added + " added, " + tally.notFound + " not found, out of " + tally.total + " "
            + (film ? (tally.total === 1 ? "file" : "files") : (tally.total === 1 ? "episode" : "episodes"))
    }
    // A finished row's sentence: "Added to your library" only when nothing was missed.
    function finishedWords(item) {
        var tally = resultOf(item)
        if (tally === null || tally.notFound === 0) return "Added to your library"
        return tally.added === 0 ? "Nothing could be found." : tally.added + " added, " + tally.notFound + " not found."
    }
    // { added, notFound, total } of a finished download, or null when the server does not say.
    function resultOf(item) {
        var source = String(item.source || "")
        var phase = phaseOf(item)
        var children = item.children || []
        if ((source !== "acquisition_subscription" && source !== "source_acquisition")
                || (phase !== "completed" && phase !== "ready") || children.length === 0) {
            return null
        }
        var evidenceCount = function(label) {
            var evidence = item.evidence || []
            for (var i = 0; i < evidence.length; ++i) {
                if (Plain.text(evidence[i].label).toLowerCase() === label) {
                    var found = String(evidence[i].value || "").match(/[0-9]+/)
                    if (found) return Number(found[0])
                }
            }
            return -1
        }
        var added = evidenceCount("imported"), notFound = evidenceCount("no results")
        if (added < 0 && notFound < 0) {
            added = 0
            notFound = 0
            for (var c = 0; c < children.length; ++c) {
                var p = phaseOf(children[c]), st = String(children[c].status || "").toLowerCase()
                if (p === "no_results" || st === "no_results") notFound += 1
                else if (p === "completed" || p === "ready" || p === "imported" || st === "imported"
                         || st === "completed" || st === "ready" || st === "downloaded") added += 1
            }
        }
        added = Math.max(0, added)
        notFound = Math.max(0, notFound)
        var total = evidenceCount("targets")
        if (total <= 0) total = number(item.targetCount) > 0 ? number(item.targetCount) : children.length
        if (added + notFound < total) return null
        return { added: added, notFound: notFound, total: total }
    }

    // ---- the actions: the question, the sender, the words after ----

    function question(id, actionId) {
        var item = itemOf(id)
        var action = item !== null ? actionOf(item, actionId) : null
        var none = { needed: false, title: "", message: "", confirmText: "", cancelText: "", destructive: false }
        if (action === null) return none
        var kind = kindOf(item)
        var title = Plain.text(item.title)
        var said = clean(field(action, "confirmText", "confirm_text"), kind)
        // For stop, remove and find another copy the app's own sentences win over the server's
        // confirmText, by choice: the server's speaks of requests, queues and history,
        // and the app's says plainly what happens to the files.
        switch (String(actionId)) {
        case "cancel_acquisition_downloads":
            return { needed: true, title: "Stop downloading " + title + "?",
                     message: "The downloader is told to stop and remove these downloads. Files already in your library are kept.",
                     confirmText: "Stop downloading", cancelText: "Keep downloading", destructive: true }
        case "remove_acquisition_request":
            return { needed: true, title: "Remove " + title + " from downloads?",
                     message: "It leaves this list and Elixir stops looking for it. What has downloaded is kept.",
                     confirmText: "Remove", cancelText: "Keep it", destructive: true }
        case "find_another_release":
            return { needed: true, title: "Look for another copy of " + title + "?",
                     message: "This copy is let go and Elixir looks again.",
                     confirmText: "Find another copy", cancelText: "Keep this copy", destructive: false }
        case "retry_missing":
            return said === "" ? none
                : { needed: true, message: said, cancelText: "Not now", destructive: false,
                    title: kind === "film" ? "Look for " + title + " again?" : "Look for the missing episodes of " + title + "?",
                    confirmText: actionWordsOf("retry_missing", kind) }
        case "retry_import":
            return said === "" ? none
                : { needed: true, title: "Try adding " + title + " to your library again?", message: said,
                    confirmText: "Try adding it again", cancelText: "Not now", destructive: false }
        }
        return none                             // what only opens something needs no question
    }

    // The server's own question before an action that only opens something, or null when it
    // sends none: its words as the question, under it the download's title, "Cancel", and the
    // action's own words (without the "…": this is the last step). The page asks it with
    // askQuestion() before it opens what navigation() names.
    function openQuestion(id, actionId) {
        var item = itemOf(id)
        var action = item !== null ? actionOf(item, actionId) : null
        if (action === null) {
            return null
        }
        var said = clean(field(action, "confirmText", "confirm_text"), kindOf(item))
        var offer = offerOf(item, action)
        if (said === "" || offer === null) {
            return null
        }
        var at = list.indexOfKey(String(id))
        return { icon: "info", title: said, message: at >= 0 ? String(list.get(at).title) : "",
                 cancelText: "Cancel", destructive: false, confirmText: String(offer.text).replace(/…$/, "") }
    }

    // Whether the row still offers this action: the list may have moved on while a question was
    // open. The page asks this before it asks and before it sends.
    function offers(id, actionId) {
        var item = itemOf(id)
        if (item === null) return false
        if (String(actionId) === "open") {
            var at = list.indexOfKey(String(id))
            return at >= 0 && list.get(at).action === "open" && navigation(id, "open") !== null
        }
        var action = actionOf(item, actionId)
        return action !== null && offerOf(item, action) !== null
    }

    // The plain sender, as the classic page sent each one. Returns false when nothing was sent.
    function run(id, actionId, options) {
        var item = itemOf(id)
        var action = item !== null ? actionOf(item, actionId) : null
        if (action === null) {
            return false
        }
        var intentId = field(item, "intentId", "intent_id")
        switch (String(actionId)) {
        case "remove_acquisition_request":
        case "cancel_acquisition_downloads":
            var subscriptionId = field(action, "subscriptionId", "subscription_id") || intentId
            if (subscriptionId === "") return false
            apiClient.cancelAcquisitionSubscription(subscriptionId, field(action, "cancelMode", "cancel_mode") || "dismiss",
                                                    "User requested acquisition removal from Downloads.", false)
            return true
        case "find_another_release":
            var releaseId = field(action, "releaseId", "release_id")
            if (releaseId !== "") {
                apiClient.retryAcquisitionRelease(releaseId, {
                    mode: field(action, "retryMode", "retry_mode") || "source_discovery",
                    reason: "Find another release from acquisition status."
                })
                return true
            }
            apiClient.findAnotherRelease(intentId)
            return true
        case "retry_missing":
            var requestId = field(action, "subscriptionId", "subscription_id") || intentId
            if (requestId === "") return false
            apiClient.retryAcquisitionRequest(requestId, "User retried missing targets from Downloads.")
            return true
        case "retry_import":
            var importId = field(action, "releaseId", "release_id")
            if (importId === "") return false
            apiClient.retryAcquisitionRelease(importId, {
                mode: field(action, "retryMode", "retry_mode") || "import",
                reason: "Retry import from acquisition status."
            })
            return true
        }
        return false
    }

    // What to open, for the actions that open something: { kind: "review" | "details" |
    // "addon", ... }, or null. The page does the opening.
    function navigation(id, actionId) {
        var item = itemOf(id)
        if (item === null) return null
        if (String(actionId) === "open") {
            var own = libraryIdOf(item)
            return own !== "" ? { kind: "details", mediaId: own } : null
        }
        var action = actionOf(item, actionId)
        if (action === null) return null
        if (String(actionId) === "open_review") {
            var releaseId = field(action, "releaseId", "release_id")
            return releaseId !== "" ? { kind: "review", releaseId: releaseId,
                                        subscriptionId: field(action, "subscriptionId", "subscription_id") } : null
        }
        if (String(actionId) === "open_show" || field(action, "navigateView", "navigate_view") === "media_detail") {
            var mediaId = showIdOf(item, action)
            return mediaId !== "" ? { kind: "details", mediaId: mediaId } : null
        }
        var extension = addOnOf(action)
        return extension !== "" ? { kind: "addon", extensionId: extension } : null
    }

    // The words after a press. `id` is the download's, for the words that depend on what it is.
    function filmOf(id) {
        var item = itemOf(id)
        return item !== null && kindOf(item) === "film"
    }
    function doneWords(actionId, id) {
        switch (String(actionId)) {
        case "find_another_release": return "Looking for another copy"
        case "cancel_acquisition_downloads": return "The downloader was told to stop"
        case "remove_acquisition_request": return "Removed from downloads"
        case "retry_missing": return filmOf(id) ? "Looking for it again" : "Looking again for the missing episodes"
        case "retry_import": return "Trying to add it again"
        }
        return ""
    }
    function failWords(actionId, id) {
        switch (String(actionId)) {
        case "find_another_release": return "Could not look for another copy."
        case "cancel_acquisition_downloads": return "Could not stop downloading."
        case "remove_acquisition_request": return "Could not remove it from downloads."
        case "retry_missing": return filmOf(id) ? "Could not look for it again." : "Could not look for the missing episodes."
        case "retry_import": return "Could not try adding it again."
        }
        return "Could not do that."
    }

    // ---- the downloads that wait for review ----

    property int waitingReviews: 0
    property string reviewLineWords: ""
    function takeReviews() {
        var releases = apiClient.acquisitionReviewReleases || []
        var offered = {}
        for (var i = 0; i < list.count; ++i) {
            var releaseId = String(list.get(i).releaseId || "")
            if (releaseId !== "") {
                offered[releaseId] = true
            }
        }
        var waiting = 0
        for (var r = 0; r < releases.length; ++r) {
            var release = (releases[r] && releases[r].release) || ({})
            var id = field(release, "releaseId", "release_id")
            if (offered[id] !== true) {
                waiting += 1
            }
        }
        waitingReviews = waiting
        reviewLineWords = waiting === 0 ? ""
            : releases.length === 1 ? "1 download is waiting for your review"
            : releases.length + " downloads are waiting for your review"
    }
    onRowsVersionChanged: takeReviews()

    // ---- the protection card ----

    property bool protectionKnown: false
    property string protectionTitle: ""
    property string protectionDetail: ""
    property string protectionSub: ""
    property string protectionWord: ""
    property string protectionTone: ""
    property bool protectionAsked: false
    property bool protectionOwed: false
    property double protectionTicket: 0

    function takeProtection() {
        var status = apiClient.networkProtectionStatus || ({})
        var said = Plain.text(status.state)
        var profile = status.active_profile || status.activeProfile || ({})
        var id = Plain.text(profile.id), kind = Plain.text(profile.kind), name = Plain.text(profile.name)
        var way = id.indexOf("legacy-") === 0 ? ""
                : id === "external-only" ? "own-apps"
                : id === "downloads-skipped" ? "none"
                : kind === "cloudflare_warp" ? "builtin"
                : kind === "wireguard_config" || kind === "openvpn_config" || kind === "provider_preset" ? "own-vpn" : ""
        var waiting = said === "blocked" || (status.blocker !== undefined && status.blocker !== null)
        var words
        if (said === "") {
            words = null
        } else if (said === "protected") {
            words = ["Downloads are protected",
                     way === "builtin" ? "Free built-in VPN" : way === "own-vpn" ? (name !== "" ? name : "Your own VPN") : "A VPN",
                     "Your address is hidden from other downloaders.", "On", "good"]
        } else if (waiting) {
            words = [way === "builtin" ? "The built-in VPN is not connected"
                     : way === "own-vpn" ? "Your VPN is not connected"
                     : way === "own-apps" ? "Your own download apps"
                     : way === "none" ? "Downloads are off" : "Downloads are waiting", "",
                     way === "none" ? "Downloads are off, and the server reports a problem."
                     : way === "own-apps" ? "Downloads are waiting: the server reports a problem."
                     : "Downloads are waiting until the VPN is connected.", "Needs you", "attention"]
        } else if (way === "none") {
            words = ["Downloads are off", "", "Downloads are off. Streaming still works.", "Off", "quiet"]
        } else if (way === "own-apps" || kind === "external_only" || said === "externally_managed") {
            words = ["Your own download apps", "",
                     "Elixir does not put downloads through a VPN. Protecting them is up to your own download apps.",
                     "Your setup", "quiet"]
        } else if (said === "direct" || kind === "direct") {
            words = ["Downloads are not protected", "", "Your address can be seen by other downloaders.", "Off", "attention"]
        } else {
            words = ["Protection not confirmed", "", "Elixir cannot tell right now whether downloads are protected.",
                     "Needs you", "attention"]
        }
        protectionKnown = words !== null
        protectionTitle = words ? words[0] : ""
        protectionSub = words ? words[1] : ""
        protectionDetail = words ? words[2] : ""
        protectionWord = words ? words[3] : ""
        protectionTone = words ? words[4] : ""
    }

    // Asked once when the page is first shown, whatever the client holds (it may be from before a
    // sign-out, or from another server), and never polled: the server's check is slow and does
    // real work. The card shows only an answer to this, or news of the status while signed in.
    function askProtection() {
        if (protectionAsked) {
            return
        }
        if (!active) {
            protectionOwed = true
            return
        }
        protectionOwed = false
        protectionAsked = true
        var opened = apiClient.beginRequestTicket()
        protectionTicket = opened
        apiClient.fetchNetworkProtectionStatus()
        apiClient.endRequestTicket(opened)
    }
    Settings.LoadWatch {
        id: protectionWatch
        ticket: root.protectionTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket === root.protectionTicket) {
                root.protectionTicket = 0       // the card stays away
            }
        }
    }
    function forgetProtection() {
        protectionTicket = 0
        protectionAsked = false
        protectionOwed = false
        protectionKnown = false
        protectionTitle = ""
        protectionSub = ""
        protectionDetail = ""
        protectionWord = ""
        protectionTone = ""
    }

    // ---- what the client says ----

    Connections {
        target: apiClient
        // News that arrives while nobody is signed in is not this session's.
        function onMediaAcquisitionChanged() {
            if (apiClient.authToken !== "" && root.listening) {
                root.take()
            }
        }
        function onAcquisitionReviewChanged() {
            root.takeReviews()
        }
        function onNetworkProtectionChanged() {
            if (apiClient.authToken !== "") {
                root.takeProtection()
            }
        }
        // Signing in while the page is in sight asks once; a refresh of the token is no reason
        // to ask anything.
        function onAuthTokenChanged() {
            var signedIn = apiClient.authToken !== ""
            var before = root.wasSignedIn
            root.wasSignedIn = signedIn
            if (!signedIn) {
                root.forgetAll()
            } else if (!before && root.active) {
                root.load()
            }
        }
        function onBaseUrlChanged() {
            root.forgetAll()
            if (root.active && apiClient.authToken !== "") {
                root.load()                     // the new server's list
            }
        }
        function onRequestFinished(ticket, ok, result) {
            if (ticket !== 0 && ticket === root.loadTicket) {
                root.loadTicket = 0
                // Only a look the client sent by itself behind this one failed: this one was
                // answered.
                if (ok || Plain.onlyFollowUps(result)) {
                    root.quietAsk = false
                    root.take()                 // the answer, also when it was the same as held
                    root.failed = false
                    root.failure = ""
                } else if (result.notSent === true) {
                    // Folded into the look the client had out: still waiting, for a while.
                    root.loadFolded = true
                    foldWatch.restart()
                } else {
                    root.quietAsk = false
                    if (result.cancelled !== true) {
                        root.failed = true
                        root.failure = Plain.firstMessage(result)
                    }
                }
            } else if (ticket !== 0 && ticket === root.protectionTicket) {
                root.protectionTicket = 0
                if (ok) {
                    root.takeProtection()       // the answer, also when it was the same as held
                }
            }
        }
    }
}
