import QtQuick
import Elixir 1.0
import "../settings" as Settings
import "../Plain.js" as Plain

// The downloads that wait for the person, and the one chosen, as rows and words ready to show,
// with what the person chose for each and the plain senders of the four decisions.
//
// The page sets `active` (true while it is in sight) and `wantedId` (the download its opener
// named). The waiting list is the one the frame keeps fresh; this store asks for it once each
// time the page is shown (and once on signing in), never because the client said it changed: on
// the server, asking for the list or for one download tidies the queue and can let a download
// go. It shows a list only once its own ask has been answered or the client has told of news
// while signed in; the client tells of nothing when the list is the same as before.
// For the same reason a download's detail is asked for once when it is chosen, and again only
// through loadDetail() ("Check again").
//
// A decision this page sent is tracked until its answer: if the download leaves the list
// meanwhile, the answer says what comes next. The part calls forgetSent(id) when its press ends
// without an answer.
//
// A download this page took out of the list with a decision stays in "decided just now", with the
// decision's answer, so that what was decided can be seen again; it is shown read-only and nothing
// is asked of the server for it.
//
// What a person chose (the ticks, which file each episode gets, the way, the reason and the note
// of "Wrong download…") is theirs until sent, and is kept per download for as long as the store
// lives. The server's suggestions fill in only what the person has not touched.
//
// A sender is plain: the part runs it inside its own Ask.
//     using.run(function() { store.approve() })
Item {
    id: root
    visible: false

    property bool active: false
    property string wantedId: ""

    // How long the list and a detail are waited for, and how long an answer to a decision is
    // still taken as this store's own. A test shortens them.
    property int loadLimit: 60000
    property int decideLimit: 600000

    // ---- the waiting list ----

    property bool listLoaded: false
    property bool listFailed: false
    property string listFailure: ""             // the client's own message; Plain.reason() says it
    property double listTicket: 0
    // One load of the list, from the first ask to its answer, however many asks it takes; 0 when
    // none is out. Its watch bounds the whole wait.
    property double listRound: 0
    property bool listFolded: false             // the client folded the ask into a look already out
    // How long the client's loading flag must stay down before a folded ask is made again.
    property int quietWait: 300
    readonly property bool listLoading: listRound !== 0

    KeyedListModel {
        id: waitingModel
        keyFields: ["id"]
        fields: ["id", "subscriptionId", "title", "kind", "whatWords", "whyWord", "whyLabel", "whyTone"]
    }
    readonly property alias waiting: waitingModel
    readonly property int count: waitingModel.count

    // ---- decided just now ----

    // The downloads this page took out of the list with a decision in this session, newest
    // first, as rows like the waiting ones plus what was said. One that has not left the list
    // yet is not shown here; one seen waiting again leaves.
    KeyedListModel {
        id: decidedModel
        keyFields: ["id"]
        fields: ["id", "subscriptionId", "title", "kind", "whatWords", "decidedWords"]
    }
    readonly property alias decidedNow: decidedModel
    readonly property int decidedMost: 20
    // { id, words, detail (the decision's answer), row (its waiting row then), updatedAt }
    property var decidedEntries: []

    // ---- the chosen download ----

    property string chosenId: ""
    property bool chosenGone: false             // it left the list by itself; its detail stays shown
    // The chosen one is one this page decided just now: shown read-only from the decision's
    // answer, with nothing asked of the server and no decision offered.
    property bool chosenDecided: false
    property string decidedWords: ""            // what was said when it was decided

    property bool detailLoaded: false           // a detail of the chosen one is shown
    property bool detailFailed: false
    property string detailFailure: ""
    property double detailTicket: 0
    readonly property bool detailLoading: detailTicket !== 0

    property string title: ""
    property string kind: ""                    // "film" | "tv"
    property string whatWords: ""
    property string foundAs: ""                 // the copy's own name
    property string factsWords: ""
    property string whyWords: ""                // the server's own sentence
    property real whyProgress: -1
    property bool stalled: false
    property bool editable: false               // still waits for a decision
    // Its detail says it no longer waits for a decision (the look itself can let it go), and
    // not because of a decision of this page's own: the record of that decision outlasts a
    // look that was already out, which empties decidedIds.
    readonly property bool notWaiting: chosenId !== "" && detailLoaded && !editable && !chosenDecided
        && decidedIds[chosenId] !== true && decidedEntry(chosenId) === null
    // A decision can be sent: the detail is in, no newer one is on its way, and its detail is
    // still open to a decision.
    readonly property bool canDecide: chosenId !== "" && detailLoaded && !detailLoading && !chosenGone && !notWaiting
        && !chosenDecided && editable
    property bool canInspect: false             // there is a way to look inside it

    KeyedListModel {
        id: fileModel
        keyFields: ["id"]
        fields: ["id", "name", "metaWords", "selectable", "use", "unsure", "targetId", "targetWords",
            "moreTargets", "moreWords", "suggested", "refusedWords"]
    }
    readonly property alias files: fileModel
    KeyedListModel {
        id: addModel
        keyFields: ["id"]
        fields: ["id", "title", "fileId", "fileName", "fileWords", "suggested", "refusedWords"]
    }
    readonly property alias adds: addModel

    property var ways: []                       // { id, text }, only when there is a choice
    // Under the way's picker; "" when there is no choice.
    readonly property string wayHelpWords: ways.length > 1 ? "Elixir picked the one that suits this copy. You can choose another." : ""
    property string wayId: ""
    property string mainWords: "Use these files"
    property bool canUse: false
    property string missingWords: ""
    property string usedWords: ""
    property var technical: []                  // { label, value }
    // Under the technical lines: what the server noted of each file ("The files") and of each
    // episode, or the movie ("The episodes" / "The movie"). Each group is { title, entries },
    // each entry { heading, lines: [{ label, value }] }. Only what has notes; [] when nothing has.
    property var technicalGroups: []
    property bool canRetryImport: false
    property bool canRetryVerification: false
    property bool hasFiles: false
    // A file the server has listed, not only its placeholder for the copy (shown as a file too).
    property bool hasRealFiles: false
    // The pane's "…": { id, text, enabled }. Only "Check again" once it no longer waits.
    readonly property var menuItems: {
        if (chosenId === "" || !detailLoaded) {
            return []
        }
        if (chosenDecided) {
            return []                           // read-only: nothing is asked of the server
        }
        var check = { id: "check", text: "Check again", enabled: !detailLoading }
        if (chosenGone || notWaiting) {
            return [check]
        }
        var out = []
        if (hasFiles) out.push({ id: "inspect", text: hasRealFiles ? "Look inside the download again" : "Look inside the download",
                                 enabled: canDecide && canInspect })
        out.push({ id: "same_release", text: "Try this download again", enabled: canDecide })
        if (canRetryImport) out.push({ id: "import", text: "Try adding it to the library again", enabled: canDecide })
        if (canRetryVerification) out.push({ id: "verification", text: "Check the files again", enabled: canDecide })
        out.push(check)
        return out
    }
    // What the person wrote in "Wrong download…" and ticked in "Find another copy".
    property string wrongReason: ""
    property string wrongNote: ""
    property bool alsoTurnedDown: false

    // The words of the page's own states, so that a part only binds.
    readonly property string listLoadingWords: "Loading…"
    readonly property string listFailedWords: "Could not load the downloads waiting for you."
    readonly property string emptyWords: "Nothing is waiting for you."
    readonly property string emptyDetailWords: "When Elixir cannot tell what a download is, or one stops, it waits here for you."
    readonly property string detailLoadingWords: "Loading this download…"
    readonly property string detailFailedWords: "Could not load this download."
    readonly property string goneWords: "This download is no longer waiting."
    readonly property string notWaitingWords: "This download is no longer waiting."
    readonly property string unsureWords: "Elixir could not tell"
    readonly property string noFilesWords: "Elixir has not looked inside this download yet."
    readonly property string noFileWords: "No file chosen"
    // In place of noFilesWords (or under the placeholder) once this page's "Look inside" was
    // answered and no real file is listed yet: the files come later, and nothing asks again by
    // itself.
    readonly property bool lookingInside: chosenId !== "" && !chosenDecided && !hasRealFiles && inspectedIds[chosenId] === true
    readonly property string lookingWords: "Elixir is looking inside this download. Press “Check again” in a moment to see its files."

    signal decided(string id, string kind, string words)

    // ---- what the store keeps ----

    property var kept: []                       // the waiting list as the client last gave it
    property var details: ({})                  // the detail of each download chosen, by id
    property var choices: ({})                  // what the person chose, by download id
    property var sentDecisions: ({})            // decisions sent and not yet answered, by id
    // Downloads a decision of this store's took out of the list, answered and not yet seen gone
    // or waiting again in a list.
    property var decidedIds: ({})
    // In what order a detail was asked for and a decision answered, by id: a detail asked for
    // before a decision's answer that comes after it is older news.
    property int order: 0
    property var askedAt: ({})
    property var answeredAt: ({})
    property var usedById: ({})                 // the words after an approval, by id
    property var inspectedIds: ({})             // this page's "Look inside" was answered, by id
    property bool detailOwed: false             // a detail to ask for when the page is in sight
    property string detailAskedFor: ""
    property bool detailTaken: false            // the answer to the request out has come
    property int goneIndex: -1                  // where the chosen one stood when it left
    property bool wasSignedIn: false

    // ---- asking ----

    function signedIn() {
        return String(apiClient.authToken || "") !== ""
    }

    // One load of the list, under its own ticket.
    function loadList() {
        if (!active || !signedIn() || listRound !== 0) {
            return false
        }
        roundsMade += 1
        listRound = roundsMade
        listFailed = false
        listFailure = ""
        return askList()
    }
    property int roundsMade: 0
    function askList() {
        if (!active || !signedIn()) {
            endRound()                          // asked again when the page is shown
            return false
        }
        listFolded = false
        quietWatch.stop()
        var opened = apiClient.beginRequestTicket()
        listTicket = opened
        apiClient.fetchAcquisitionReleases("review_required", "", 50)
        apiClient.endRequestTicket(opened)
        return true
    }
    function endRound() {
        listRound = 0
        listTicket = 0
        listFolded = false
        quietWatch.stop()
    }
    function failList(words) {
        endRound()
        listFailed = true
        listFailure = words
    }
    // The ask went into a look that was already out, and nothing tells the page when that look
    // has answered, or what: news of a changed list ends the round. Else the page asks once more
    // under a ticket of its own when the client's loading flag has stayed down a while. The flag
    // is one for lists, details and decisions, so its going down alone proves nothing. The
    // list watch bounds the whole round.
    function folded() {
        listFolded = true
        quietWatch.restart()
    }
    Timer {
        id: quietWatch
        interval: Math.max(1, root.quietWait)
        repeat: false
        onTriggered: {
            if (!root.listFolded) {
                return
            }
            if (apiClient.acquisitionReviewLoading) {
                restart()                       // still busy: the quiet while starts again
                return
            }
            root.askList()
        }
    }

    // One request for the chosen download's detail: when it is chosen, and on "Check again".
    function loadDetail() {
        if (chosenId === "" || chosenDecided) {
            return false
        }
        if (!active || !signedIn()) {
            detailOwed = true
            return false
        }
        if (detailTicket !== 0 && detailAskedFor === chosenId) {
            return false
        }
        detailOwed = false
        detailFailed = false
        detailFailure = ""
        detailAskedFor = chosenId
        detailTaken = false
        order += 1
        var asked = askedAt
        asked[chosenId] = order
        askedAt = asked
        var opened = apiClient.beginRequestTicket()
        detailTicket = opened
        apiClient.fetchAcquisitionRelease(chosenId)
        apiClient.endRequestTicket(opened)
        return true
    }

    function choose(id) {
        var which = String(id || "")
        if (which === chosenId) {
            return
        }
        chosenId = which
        chosenGone = false
        goneIndex = -1
        detailFailed = false
        detailFailure = ""
        detailTicket = 0                        // a request for the one left is let go
        detailAskedFor = ""
        detailOwed = false
        chosenDecided = which !== "" && decidedEntry(which) !== null && waitingModel.indexOfKey(which) < 0
        detailLoaded = which !== "" && (chosenDecided || details[which] !== undefined)
        present()
        if (which !== "") {
            loadDetail()                        // refused for one decided just now
        }
    }

    onWantedIdChanged: {
        if (wantedId !== "") {
            choose(wantedId)
        }
    }
    onActiveChanged: {
        if (active) {
            loadList()
            if (detailOwed) {
                loadDetail()
            }
        } else if (listFolded) {
            endRound()                          // nothing is asked while hidden: owed until shown
        }
    }
    // The list the client holds now may be another person's or another server's: it is not
    // shown until this store's own answer, or news from the client, comes.
    Component.onCompleted: {
        wasSignedIn = signedIn()
        if (wantedId !== "") {
            choose(wantedId)
        }
        loadList()
    }

    Settings.LoadWatch {
        id: listWatch
        ticket: root.listRound
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.listRound) {
                return
            }
            root.failList(listWatch.said)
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
            root.detailFailed = true
            root.detailFailure = detailWatch.said
        }
    }

    // ---- the waiting list ----

    function releaseOf(summary) {
        return (summary && summary.release) ? summary.release : ({})
    }
    function idOf(release) {
        return String((release && (release.releaseId || release.release_id)) || "")
    }

    // A list that came as the answer to this store's ask, or as news from the client while
    // signed in: it says what waits now, so it can also say the chosen one has left.
    function takeList(list) {
        var given = list || []
        if (listFolded) {
            endRound()                          // the look the ask was folded into has brought news
        }
        var oldIds = []
        for (var o = 0; o < waitingModel.count; ++o) {
            oldIds.push(waitingModel.keyAt(o))
        }
        kept = given
        var again = keepDecided(given)          // first: a row is not made from a dropped detail
        var rows = []
        var present_ = {}
        for (var i = 0; i < given.length; ++i) {
            var row = waitingRowFor(given[i])
            if (row.id === "" || present_[row.id] === true) {
                continue
            }
            present_[row.id] = true
            rows.push(row)
        }
        waitingModel.setItems(rows)
        listLoaded = true
        listFailed = false
        listFailure = ""
        if (chosenId !== "") {
            if (present_[chosenId] === true) {
                var wasGone = chosenGone
                // shown as decided, or decided and still chosen from the list: it waits again
                var wasDecided = (chosenDecided && decidedEntry(chosenId) === null) || again.indexOf(chosenId) >= 0
                chosenGone = false
                goneIndex = -1
                if (wasDecided) {
                    // Decided here, and now it waits again: it shows as loading, with its row's
                    // words, until its detail as it is now comes.
                    chosenDecided = false
                    var held = details
                    delete held[chosenId]
                    details = held
                    detailLoaded = false
                    present()
                    loadDetail()
                } else if (wasGone || details[chosenId] === undefined) {
                    present()                   // its row's words stand in until the detail comes
                }
            } else if (chosenDecided) {
                // Decided here and shown as such: it is meant to be out of the list.
            } else {
                var at = oldIds.indexOf(chosenId)
                if (at >= 0) {
                    goneIndex = at
                }
                if (decidedIds[chosenId] === true || decidedEntry(chosenId) !== null) {
                    chooseNext(goneIndex)
                } else if (sentFor(chosenId) !== undefined) {
                    // It may have left because of the person's own press: its answer says
                    // what comes next.
                } else if (!chosenGone) {
                    chosenGone = true
                    present()
                }
            }
        } else if (rows.length > 0) {
            choose(rows[0].id)
        }
        // A decided download is now either gone from the list or seen waiting again: either
        // way a later leaving is its own.
        decidedIds = ({})
        showDecided()
    }

    // ---- decided just now ----

    function decidedEntry(id) {
        for (var i = 0; i < decidedEntries.length; ++i) {
            if (decidedEntries[i].id === id) return decidedEntries[i]
        }
        return null
    }
    function timeOf(value) {
        var t = Date.parse(String(value || ""))
        return isFinite(t) ? t : NaN
    }
    // A decision of this page's took the download out: keep its answer to show it again. An
    // answer that carries no detail is shown from the last detail seen of it, else its row.
    function rememberDecided(id, words, detail) {
        var at = waitingModel.indexOfKey(id)
        var copy = JSON.parse(JSON.stringify(detail || ({})))
        var updatedAt = timeOf((copy.release || ({})).updatedAt)
        if (idOf(copy.release) === "" && details[id] !== undefined) {
            copy = JSON.parse(JSON.stringify(details[id]))
        }
        var entry = { id: id, words: words, detail: copy, row: at >= 0 ? waitingModel.get(at) : null,
                      updatedAt: updatedAt }
        decidedEntries = [entry].concat(decidedEntries.filter(function(one) { return one.id !== id }))
            .slice(0, decidedMost)
        showDecided()
    }
    // A list that holds a decided download says it waits again, unless the server changed it
    // last before the decision's answer: that is a look that was already out. Listed as the
    // decision left it (the same time), it is still waiting after the decision.
    function keepDecided(list) {
        var dropped = []
        var kept_ = decidedEntries.filter(function(entry) {
            for (var i = 0; i < list.length; ++i) {
                var release = releaseOf(list[i])
                if (idOf(release) !== entry.id) continue
                var listed = timeOf(release.updatedAt)
                var older = isFinite(listed) && isFinite(entry.updatedAt) && listed < entry.updatedAt
                if (!older) dropped.push(entry.id)
                return older
            }
            return true
        })
        if (kept_.length !== decidedEntries.length) {
            decidedEntries = kept_
        }
        // What an approval said no longer stands for one that waits again, nor does the detail
        // the decision left: chosen later, it loads until its detail as it is now comes. The
        // chosen one's is dropped where it is taken up again (takeList). Returns the ids of
        // the ones that wait again.
        if (dropped.length > 0) {
            var used = usedById
            var held = details
            for (var d = 0; d < dropped.length; ++d) {
                delete used[dropped[d]]
                if (dropped[d] !== chosenId) delete held[dropped[d]]
            }
            usedById = used
            details = held
        }
        return dropped
    }
    // The list last taken already shows this download as a decision of this page's left it,
    // or later: it was seen waiting after the decision, before the answer came.
    function seenWaitingSince(id, updatedAt) {
        if (!isFinite(updatedAt)) return false
        for (var i = 0; i < kept.length; ++i) {
            var release = releaseOf(kept[i])
            if (idOf(release) !== id) continue
            var listed = timeOf(release.updatedAt)
            return isFinite(listed) && listed >= updatedAt
        }
        return false
    }
    function decidedRowFor(entry) {
        var detail = entry.detail
        var release = detail.release || ({})
        var row = entry.row
        if (idOf(release) === "") {
            return { id: entry.id, subscriptionId: row ? row.subscriptionId : "", title: row ? row.title : "A download",
                     kind: row ? row.kind : "tv", whatWords: row ? row.whatWords : "", decidedWords: entry.words }
        }
        return {
            id: entry.id,
            subscriptionId: String(release.subscriptionId || (detail.subscription || ({})).subscriptionId || ""),
            title: titleOf(release, detail),
            kind: kindOf(release.mediaType || (detail.subscription || ({})).mediaType),
            whatWords: whatOfDetail(detail),
            decidedWords: entry.words
        }
    }
    function showDecided() {
        var rows = []
        for (var i = 0; i < decidedEntries.length; ++i) {
            if (waitingModel.indexOfKey(decidedEntries[i].id) < 0) {
                rows.push(decidedRowFor(decidedEntries[i]))
            }
        }
        decidedModel.setItems(rows)
    }

    // The next one after a download this page decided on: the one that took its place, else
    // the one before it, else none.
    function chooseNext(at) {
        var count = waitingModel.count
        if (count === 0) {
            choose("")
            return
        }
        var index = at < 0 ? 0 : Math.min(at, count - 1)
        choose(waitingModel.keyAt(index))
    }

    function waitingRowFor(summary) {
        var release = releaseOf(summary)
        var id = idOf(release)
        var detail = details[id]
        var codes = codesOf(summary)
        if (detail !== undefined) {
            codes = codes.concat(codesOf(detail))
        }
        var word = whyWordOf(codes, detail)
        return {
            id: id,
            subscriptionId: String(release.subscriptionId || release.subscription_id || ""),
            title: titleOf(release, detail),
            kind: kindOf(release.mediaType),
            whatWords: detail !== undefined ? whatOfDetail(detail) : whatOfSummary(summary),
            whyWord: word,
            whyLabel: word !== "" ? word : "Needs you",
            whyTone: "attention"
        }
    }

    // The codes the server gives about why a download waits. Its sentences are never read.
    function codesOf(source) {
        var out = []
        if (!source) {
            return out
        }
        var release = source.release || ({})
        var evidence = source.evidence || ({})
        var plans = [release.coveragePlan || ({}), evidence.coveragePlan || ({}), evidence]
        for (var p = 0; p < plans.length; ++p) {
            var plan = plans[p]
            addCodes(out, plan.diagnostics)
            var resolver = plan.resolverEvidence || ({})
            addCodes(out, (resolver.parsedRelease || ({})).diagnostics)
        }
        // The downloader's own state ("stalledDL") comes and goes by the minute: it is shown in
        // the technical details, never read as the reason the copy waits.
        return out
    }
    function addCodes(out, list) {
        var given = list || []
        for (var i = 0; i < given.length; ++i) {
            out.push(String(given[i]))
        }
    }
    function stalledIn(codes) {
        for (var i = 0; i < codes.length; ++i) {
            var code = codes[i]
            if (code === "download_stalled" || /^no_seeders_for_/.test(code)) {
                return true
            }
        }
        return false
    }
    function noEpisodeIn(codes, detail) {
        if (codes.indexOf("no_episode_marker") >= 0) {
            return true
        }
        return false
    }
    function whyWordOf(codes, detail) {
        if (stalledIn(codes)) return "Stalled"
        if (noEpisodeIn(codes, detail)) return "Which episode?"
        return ""
    }

    // ---- plain words ----

    function kindOf(mediaType) {
        return String(mediaType || "").toLowerCase() === "movie" ? "film" : "tv"
    }
    function typeWords(mediaType) {
        var type = String(mediaType || "").toLowerCase()
        if (type === "movie") return "Movie"
        if (type === "anime") return "Anime"
        return "TV show"
    }
    function titleOf(release, detail) {
        var subscription = detail ? (detail.subscription || ({})) : ({})
        var said = Plain.text(release.title) || Plain.text(subscription.title) || Plain.text(release.releaseTitle)
        return said !== "" ? said : "A download"
    }
    function seasonWords(numbers) {
        if (numbers.length === 0) return ""
        if (numbers.length === 1) return "Season " + numbers[0]
        var head = numbers.slice(0, numbers.length - 1).join(", ")
        return "Seasons " + head + " and " + numbers[numbers.length - 1]
    }
    function parsedOfSummary(summary) {
        var evidence = summary.evidence || ({})
        var release = releaseOf(summary)
        var plan = release.coveragePlan || ({})
        return ((evidence.resolverEvidence || plan.resolverEvidence || ({})).parsedRelease)
            || ((plan.movieCoveragePlan || ({})).parsedRelease) || ({})
    }
    function whatOfSummary(summary) {
        var release = releaseOf(summary)
        var parsed = parsedOfSummary(summary)
        var head = typeWords(release.mediaType)
        if (kindOf(release.mediaType) === "film") {
            return parsed.year ? head + " · " + parsed.year : head
        }
        var seasons = []
        addNumbers(seasons, parsed.seasonNumbers)
        var scope = (summary.evidence || ({})).targetScope || ({})
        if (seasons.length === 0 && scope.seasonNumber !== undefined && scope.seasonNumber !== null) {
            seasons.push(Number(scope.seasonNumber))
        }
        var words = seasonWords(seasons)
        return words !== "" ? head + " · " + words : head
    }
    function addNumbers(out, list) {
        var given = list || []
        for (var i = 0; i < given.length; ++i) {
            var n = Number(given[i])
            if (isFinite(n) && out.indexOf(n) < 0) {
                out.push(n)
            }
        }
        out.sort(function(a, b) { return a - b })
    }
    function whatOfDetail(detail) {
        var release = detail.release || ({})
        var subscription = detail.subscription || ({})
        var head = typeWords(release.mediaType || subscription.mediaType)
        if (kindOf(release.mediaType || subscription.mediaType) === "film") {
            var year = subscription.year || parsedOfSummary(detail).year
            return year ? head + " · " + year : head
        }
        var seasons = []
        var targets = targetsOf(detail)
        for (var i = 0; i < targets.length; ++i) {
            var season = targets[i].target.seasonNumber
            if (season !== undefined && season !== null) {
                addNumbers(seasons, [season])
            }
        }
        var scope = subscription.scope || ({})
        if (seasons.length === 0 && scope.seasonNumber !== undefined && scope.seasonNumber !== null) {
            seasons.push(Number(scope.seasonNumber))
        }
        var words = seasonWords(seasons)
        return words !== "" ? head + " · " + words : head
    }

    // Sizes as Downloads gives them (DownloadsStore's scaled, bytesWords and ofWords), so that
    // one download has one size: steps of 1024, each figure in the unit in which it is at least
    // 1 and below 1024 once rounded; one decimal below 100, none from 100.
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
    function sizeWords(bytes) {
        var n = Number(bytes)
        if (!isFinite(n) || n <= 0) return ""
        var one = scaled(n)
        return one.amount + " " + one.unit
    }
    // "2.2 of 5.9 GB" when both share the unit, "12.6 MB of 14.7 GB" when not.
    function ofWords(done, size) {
        if (size > 0 && done > 0 && done < size) {
            var whole = scaled(size)
            var part = scaled(done)
            return part.unit === whole.unit ? part.amount + " of " + whole.amount + " " + whole.unit
                                            : part.amount + " " + part.unit + " of " + whole.amount + " " + whole.unit
        }
        return sizeWords(size)
    }
    function capitalised(value) {
        var text = Plain.text(value).replace(/[_-]+/g, " ")
        return text === "" ? "" : text.charAt(0).toUpperCase() + text.slice(1)
    }
    readonly property var languageNames: ({
        "en": "English", "eng": "English", "ja": "Japanese", "jpn": "Japanese", "fr": "French",
        "de": "German", "es": "Spanish", "it": "Italian", "ko": "Korean", "zh": "Chinese",
        "pt": "Portuguese", "ru": "Russian", "multi": "Several languages"
    })
    function languageWords(code) {
        var key = Plain.text(code).toLowerCase()
        if (key === "") return ""
        return languageNames[key] !== undefined ? languageNames[key] : capitalised(code)
    }
    function wayWords(route) {
        var value = String(route || "")
        if (value.indexOf("debrid") >= 0) return "Debrid service"
        if (value.indexOf("torrent") >= 0) return "Torrent"
        if (value.indexOf("usenet") >= 0) return "Usenet"
        return "Another way"
    }
    function shortEpisode(season, episode) {
        var s = Number(season)
        var head = isFinite(s) && season !== null && season !== undefined ? (s > 0 ? "S" + s : "Special") : ""
        return head + (head !== "" ? " · " : "") + "E" + episode
    }

    // ---- one download's detail ----

    function sourceOf(detail) {
        var evidence = detail.evidence || ({})
        var release = detail.release || ({})
        return evidence.sourceCandidate || evidence.selectedCandidate || release.selectedCandidate || ({})
    }
    function filesOf(detail) {
        return detail.files || []
    }
    // The row the server makes for the copy itself before it has listed the copy's files.
    function isPlaceholder(file) {
        return String(((file && file.raw) || ({})).source || "") === "manual_review_source_candidate"
            || ((file && file.providerMetadata) || ({})).sourceCandidateFile === true
    }
    function realFilesOf(detail) {
        return filesOf(detail).filter(function(file) { return !isPlaceholder(file) })
    }
    function fileById(detail, fileId) {
        var files = filesOf(detail)
        for (var i = 0; i < files.length; ++i) {
            if (String(files[i].releaseFileId || "") === fileId) {
                return files[i]
            }
        }
        return null
    }
    // A film, by what the server says it is, also before it lists the movie as a row.
    function isFilm(detail, targets) {
        var release = detail.release || ({})
        if (kindOf(release.mediaType || (detail.subscription || ({})).mediaType) === "film") return true
        return targets.length > 0 && targets.every(function(one) { return isMovieTarget(one.target, detail) })
    }
    function isMovieTarget(target, detail) {
        var type = String(target.mediaType || (detail.release || ({})).mediaType || "").toLowerCase()
        return type === "movie" || String(target.targetKey || "").toUpperCase() === "MOVIE"
    }
    function targetTitle(target, detail) {
        if (isMovieTarget(target, detail)) {
            return "The movie"
        }
        var name = Plain.text(target.title)
        var season = target.seasonNumber
        var episode = target.episodeNumber
        var head = ""
        if (episode !== undefined && episode !== null) {
            head = shortEpisode(season, episode)
        } else if (target.absoluteEpisodeNumber !== undefined && target.absoluteEpisodeNumber !== null) {
            head = "E" + target.absoluteEpisodeNumber
        }
        if (head === "") {
            return name !== "" ? name : "An episode"
        }
        return name !== "" ? head + "  " + name : head
    }
    function numberOr(value, fallback) {
        var n = Number(value)
        return value === undefined || value === null || !isFinite(n) ? fallback : n
    }

    // The episodes (or the movie) this download is meant for: one row per episode, the
    // strongest of the server's rows winning, the rows it turned down left out, in order.
    function targetsOf(detail) {
        var rows = detail.coverage || []
        var best = {}
        var order = []
        function rank(state) {
            switch (String(state || "").toLowerCase()) {
            case "imported": return 6
            case "selected": return 5
            case "planned": return 4
            case "review_required": return 3
            case "pending": return 2
            default: return 1
            }
        }
        for (var i = 0; i < rows.length; ++i) {
            var coverage = rows[i].coverage || ({})
            if (String(coverage.state || "").toLowerCase() === "rejected") {
                continue
            }
            var target = rows[i].target || ({})
            var key = String(target.targetId || coverage.targetId || rows[i].targetId || "")
            if (key === "") {
                continue
            }
            if (best[key] === undefined) {
                order.push(key)
                best[key] = rows[i]
            } else if (rank(coverage.state) >= rank((best[key].coverage || ({})).state)) {
                best[key] = rows[i]
            }
        }
        var out = []
        for (var j = 0; j < order.length; ++j) {
            var row = best[order[j]]
            var cov = row.coverage || ({})
            var t = row.target || ({})
            if (String(t.targetId || "") === "") {
                t = JSON.parse(JSON.stringify(t))
                t.targetId = order[j]
            }
            out.push({
                id: order[j],
                target: t,
                suggestedFile: String(cov.releaseFileId || row.releaseFileId || ""),
                coverage: cov,
                at: j
            })
        }
        // The server sends them in no useful order: by season, then episode.
        out.sort(function(a, b) {
            var sa = numberOr(a.target.seasonNumber, 0), sb = numberOr(b.target.seasonNumber, 0)
            if (sa !== sb) return sa - sb
            var ea = numberOr(a.target.episodeNumber, numberOr(a.target.absoluteEpisodeNumber, 0))
            var eb = numberOr(b.target.episodeNumber, numberOr(b.target.absoluteEpisodeNumber, 0))
            if (ea !== eb) return ea - eb
            return a.at - b.at
        })
        return out
    }
    function coveredFiles(detail) {
        var ids = {}
        var rows = detail.coverage || []
        for (var i = 0; i < rows.length; ++i) {
            var coverage = rows[i].coverage || ({})
            var id = String(rows[i].releaseFileId || coverage.releaseFileId || "")
            if (id !== "" && String(coverage.state || "").toLowerCase() !== "rejected") {
                ids[id] = true
            }
        }
        return ids
    }

    // The classic screen's rule for a file and an episode: a file whose own name says another episode
    // cannot be given to this one.
    function hasEvidence(parsed) {
        return (parsed.seasonNumber !== undefined && parsed.seasonNumber !== null)
            || (parsed.episodeNumber !== undefined && parsed.episodeNumber !== null)
            || (parsed.absoluteEpisodeNumber !== undefined && parsed.absoluteEpisodeNumber !== null)
            || (parsed.airDate !== undefined && parsed.airDate !== null && String(parsed.airDate).trim() !== "")
    }
    function inRange(value, start, end) {
        if (!isFinite(value) || !isFinite(start) || !isFinite(end)) return true
        if (start <= end) return value >= start && value <= end
        return value >= end && value <= start
    }
    function given(value) {
        return value !== undefined && value !== null
    }
    function fileFits(file, target) {
        var parsed = (file && file.parsed) || ({})
        if (!target || String(target.targetId || "") === "") return true
        if (given(parsed.seasonNumber) && given(target.seasonNumber)
                && Number(parsed.seasonNumber) !== Number(target.seasonNumber)
                && !given(parsed.absoluteEpisodeNumber)) {
            return false
        }
        if (given(parsed.episodeNumber) && given(target.episodeNumber)) {
            var start = Number(parsed.episodeNumber)
            var end = given(parsed.episodeEndNumber) ? Number(parsed.episodeEndNumber) : start
            if (!inRange(Number(target.episodeNumber), start, end)) return false
        }
        if (given(parsed.absoluteEpisodeNumber)) {
            var absStart = Number(parsed.absoluteEpisodeNumber)
            var absEnd = given(parsed.absoluteEpisodeEndNumber) ? Number(parsed.absoluteEpisodeEndNumber) : absStart
            var targetAbs = given(target.absoluteEpisodeNumber) ? Number(target.absoluteEpisodeNumber)
                : (!given(target.seasonNumber) || Number(target.seasonNumber) === 1 ? Number(target.episodeNumber) : NaN)
            if (isFinite(targetAbs) && !inRange(targetAbs, absStart, absEnd)) return false
        }
        if (given(parsed.airDate) && given(target.airDate) && String(parsed.airDate).trim() !== ""
                && String(target.airDate).trim() !== ""
                && String(parsed.airDate).trim() !== String(target.airDate).trim()) {
            return false
        }
        return true
    }
    // What the file's own name says it is, in the page's words, or "".
    function parsedWords(file) {
        var parsed = (file && file.parsed) || ({})
        if (given(parsed.episodeNumber)) {
            var words = shortEpisode(parsed.seasonNumber, parsed.episodeNumber)
            if (given(parsed.episodeEndNumber) && Number(parsed.episodeEndNumber) !== Number(parsed.episodeNumber)) {
                words += "–E" + parsed.episodeEndNumber
            }
            return words
        }
        if (given(parsed.absoluteEpisodeNumber)) return "E" + parsed.absoluteEpisodeNumber
        if (given(parsed.seasonNumber)) return "season " + parsed.seasonNumber
        if (given(parsed.airDate) && String(parsed.airDate).trim() !== "") return "it aired on " + String(parsed.airDate).trim()
        return ""
    }
    function refusalWords(file, target) {
        var says = parsedWords(file)
        if (says === "") {
            return "The file name says it is a different episode."
        }
        var episode = given(target.episodeNumber) ? shortEpisode(target.seasonNumber, target.episodeNumber)
            : given(target.absoluteEpisodeNumber) ? "E" + target.absoluteEpisodeNumber : "this episode"
        return "The file name says " + says + ", not " + episode + "."
    }

    // A file the server could not read into an episode or the movie.
    function unsureOf(file, detail) {
        var parsed = (file && file.parsed) || ({})
        var confidence = String(parsed.confidence || "").toLowerCase()
        if (confidence === "review_required" || confidence === "low") {
            return true
        }
        var movie = kindOf((detail.release || ({})).mediaType) === "film"
        return !movie && !hasEvidence(parsed)
    }
    function nameOf(file) {
        var name = Plain.text(file.basename)
        if (name === "") {
            var path = Plain.text(file.path)
            name = path.split("/").pop()
        }
        return name !== "" ? name : "A file"
    }

    // ---- what the person chose ----

    function choiceOf(id) {
        var all = choices
        if (all[id] === undefined) {
            all[id] = { use: {}, map: {}, way: "", refusedFiles: {}, refusedTargets: {},
                        wrongReason: "", wrongNote: "", alsoTurnedDown: false }
            choices = all
        }
        return all[id]
    }
    function suggestedUse(file, covered) {
        if (file.selectable === false) return false
        if (file.selected === true) return true
        if (file.selected === false) return false
        return covered[String(file.releaseFileId || "")] === true
    }
    // The person's tick, else the server's suggestion.
    function useOf(detail, choice, fileId, covered) {
        var file = fileById(detail, fileId)
        if (file === null || file.selectable === false) return false
        if (choice.use[fileId] !== undefined) return choice.use[fileId] === true
        return suggestedUse(file, covered)
    }
    // The file the person gave this episode, else the server's suggestion when it fits.
    function fileOf(detail, choice, target, covered) {
        var wanted = ""
        if (choice.map[target.id] !== undefined) {
            wanted = String(choice.map[target.id] || "")
        } else {
            wanted = target.suggestedFile
            var suggested = fileById(detail, wanted)
            if (suggested === null || !fileFits(suggested, target.target)) {
                wanted = ""
            }
        }
        if (wanted === "" || !useOf(detail, choice, wanted, covered)) {
            return ""
        }
        return wanted
    }
    function isSuggestion(choice, target, fileId) {
        return fileId !== "" && choice.map[target.id] === undefined && target.suggestedFile === fileId
    }

    function chosenDetail() {
        if (chosenDecided) {
            // With no detail known at all, its row's words stand in.
            var entry = decidedEntry(chosenId)
            return entry !== null && idOf((entry.detail || ({})).release) !== "" ? entry.detail : null
        }
        return chosenId !== "" && details[chosenId] !== undefined ? details[chosenId] : null
    }
    // What the person chose for the chosen one; for one decided just now, nothing: the
    // server's own marks are shown.
    function choiceNow() {
        if (chosenDecided) {
            return { use: {}, map: {}, way: "", refusedFiles: {}, refusedTargets: {},
                     wrongReason: "", wrongNote: "", alsoTurnedDown: false }
        }
        return choiceOf(chosenId)
    }

    function setUse(fileId, use) {
        if (chosenDecided) return false
        var detail = chosenDetail()
        var id = String(fileId || "")
        if (detail === null || fileById(detail, id) === null || fileById(detail, id).selectable === false) {
            return false
        }
        var choice = choiceOf(chosenId)
        var covered = coveredFiles(detail)
        if (use !== true) {
            // Unticking takes the file from every episode it was given.
            var targets = targetsOf(detail)
            for (var i = 0; i < targets.length; ++i) {
                if (fileOf(detail, choice, targets[i], covered) === id) {
                    choice.map[targets[i].id] = ""
                }
            }
        }
        choice.use[id] = use === true
        delete choice.refusedFiles[id]
        changed()
        return true
    }

    // The picker of a file: the episode it is. "" is "Not part of this", which unticks it (and
    // so takes it from every episode, as the tick does).
    function setTarget(fileId, targetId) {
        if (chosenDecided) return false
        var detail = chosenDetail()
        var id = String(fileId || "")
        var which = String(targetId || "")
        if (detail === null) return false
        var file = fileById(detail, id)
        if (file === null || file.selectable === false) return false
        if (which === "") {
            return setUse(id, false)
        }
        var target = targetById(detail, which)
        if (target === null) return false
        var choice = choiceOf(chosenId)
        if (!fileFits(file, target.target)) {
            choice.refusedFiles[id] = refusalWords(file, target.target)
            changed()
            return false
        }
        var covered = coveredFiles(detail)
        var targets = targetsOf(detail)
        var held = targets.filter(function(one) { return fileOf(detail, choice, one, covered) === id })
        // A file with one episode moves to the one picked. A file given to several keeps them
        // all and gets this one too: its row shows only one, so none is taken away unseen. An
        // episode's own picker takes one away.
        if (held.length === 1 && held[0].id !== which) {
            choice.map[held[0].id] = ""
        }
        choice.use[id] = true
        choice.map[which] = id
        delete choice.refusedFiles[id]
        delete choice.refusedTargets[which]
        changed()
        return true
    }

    // The picker of an episode: the file it gets. A file may be given to more than one.
    function setFile(targetId, fileId) {
        if (chosenDecided) return false
        var detail = chosenDetail()
        var which = String(targetId || "")
        var id = String(fileId || "")
        if (detail === null) return false
        var target = targetById(detail, which)
        if (target === null) return false
        var choice = choiceOf(chosenId)
        if (id === "") {
            choice.map[which] = ""
            delete choice.refusedTargets[which]
            changed()
            return true
        }
        var file = fileById(detail, id)
        if (file === null || file.selectable === false) return false
        if (!fileFits(file, target.target)) {
            choice.refusedTargets[which] = refusalWords(file, target.target)
            changed()
            return false
        }
        choice.use[id] = true
        choice.map[which] = id
        delete choice.refusedTargets[which]
        delete choice.refusedFiles[id]
        changed()
        return true
    }

    function setWay(id) {
        if (chosenId === "" || chosenDecided) return
        choiceOf(chosenId).way = String(id || "")
        changed()
    }
    function setWrong(reason, note) {
        if (chosenId === "" || chosenDecided) return
        var choice = choiceOf(chosenId)
        choice.wrongReason = String(reason || "")
        choice.wrongNote = String(note || "")
        wrongReason = choice.wrongReason
        wrongNote = choice.wrongNote
    }
    function setAlsoTurnedDown(on) {
        if (chosenId === "" || chosenDecided) return
        choiceOf(chosenId).alsoTurnedDown = on === true
        alsoTurnedDown = on === true
    }

    function changed() {
        choices = choices
        present()
    }

    function targetById(detail, id) {
        var targets = targetsOf(detail)
        for (var i = 0; i < targets.length; ++i) {
            if (targets[i].id === id) return targets[i]
        }
        return null
    }

    // The picker of a file: "Not part of this", then the episodes.
    function targetChoices(fileId) {
        var detail = chosenDetail()
        var id = String(fileId || "")
        var out = [{ id: "", text: "Not part of this", tag: "" }]
        if (detail === null) return out
        var choice = choiceNow()
        var covered = coveredFiles(detail)
        var targets = targetsOf(detail)
        var fileCount = filesOf(detail).length
        var holders = targets.map(function(one) { return fileOf(detail, choice, one, covered) })
        var held = holders.filter(function(holder) { return holder === id }).length
        for (var i = 0; i < targets.length; ++i) {
            var holder = holders[i]
            var tag = ""
            if (holder === id && held > 1) {
                tag = "This file"               // a file given to several episodes marks each
            } else if (holder !== "" && holder !== id) {
                tag = fileCount === 2 ? "Used by the other file" : "Used by another file"
            } else if (targets[i].suggestedFile !== "" && targets[i].suggestedFile === id) {
                tag = "Suggested"
            }
            out.push({ id: targets[i].id, text: targetTitle(targets[i].target, detail), tag: tag })
        }
        return out
    }
    // The picker of an episode: the ticked files.
    function fileChoices(targetId) {
        var detail = chosenDetail()
        var out = []
        if (detail === null) return out
        var choice = choiceNow()
        var covered = coveredFiles(detail)
        var files = filesOf(detail)
        for (var i = 0; i < files.length; ++i) {
            var id = String(files[i].releaseFileId || "")
            if (id !== "" && useOf(detail, choice, id, covered)) {
                out.push({ id: id, text: nameOf(files[i]) })
            }
        }
        return out
    }

    // How the download can come: the ways the server's policy allows (and the one already
    // chosen for this copy); only when it gives no such list, the ways the copy itself can use.
    function wayChoices(detail) {
        var evidence = detail.evidence || ({})
        var release = detail.release || ({})
        var policy = evidence.routePolicy || (release.coveragePlan || ({})).routePolicy || ({})
        var source = sourceOf(detail)
        var routes = []
        function add(route) {
            var value = String(route || "").trim()
            if (value === "" || value === "debrid_first" || value === "torrent_first" || routes.indexOf(value) >= 0) return
            routes.push(value)
        }
        add(release.selectedRouteLogicalId)
        var allowed = policy.allowedRoutes || policy.allowed_routes || []
        var preferred = source.defaultRoute || source.default_route
        if (allowed.length > 0) {
            if (allowed.indexOf(preferred) >= 0) add(preferred)
            for (var i = 0; i < allowed.length; ++i) add(allowed[i])
        } else {
            add(preferred)
            var supported = source.supportedRoutes || source.supported_routes || []
            for (var j = 0; j < supported.length; ++j) add(supported[j])
        }
        return routes.map(function(route) { return { id: route, text: wayWords(route) } })
    }
    function wayOf(detail, choice) {
        var choicesNow = wayChoices(detail)
        for (var i = 0; i < choicesNow.length; ++i) {
            if (choicesNow[i].id === choice.way) return choice.way
        }
        return choicesNow.length > 0 ? choicesNow[0].id : ""
    }

    // Still waiting for a decision, by the classic screen's rule.
    function acceptedCount(detail) {
        var rows = detail.coverage || []
        var count = 0
        for (var i = 0; i < rows.length; ++i) {
            var state = String((rows[i].coverage || ({})).state || "").toLowerCase()
            if (state === "selected" || state === "submitted" || state === "imported") count += 1
        }
        return count
    }
    function editableOf(detail) {
        var state = String((detail.release || ({})).state || "").toLowerCase()
        var approved = acceptedCount(detail) > 0 && ["ready", "submitted", "downloading", "materializing", "completed"].indexOf(state) >= 0
        return !approved && state !== "cancelled" && state !== "completed"
    }

    // "the second file", as the missing words name a file.
    readonly property var ordinals: ["first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth"]

    // Puts everything of the chosen download into the properties and the two lists.
    function present() {
        var detail = chosenDetail()
        var decidedNowEntry = chosenDecided ? decidedEntry(chosenId) : null
        decidedWords = decidedNowEntry !== null ? decidedNowEntry.words : ""
        var rowAt = chosenId !== "" ? waitingModel.indexOfKey(chosenId) : -1
        // One decided here has left the list: its row as it was then stands in.
        var row = rowAt >= 0 ? waitingModel.get(rowAt) : (decidedNowEntry !== null ? decidedNowEntry.row : null)
        if (detail === null) {
            title = row ? row.title : ""
            kind = row ? row.kind : ""
            whatWords = row ? row.whatWords : ""
            foundAs = ""; factsWords = ""; whyWords = ""; whyProgress = -1; stalled = false
            editable = false
            fileModel.clear(); addModel.clear()
            ways = []; wayId = ""; canInspect = false
            mainWords = "Use these files"; canUse = false; missingWords = ""
            usedWords = usedById[chosenId] !== undefined ? usedById[chosenId] : ""
            technical = []
            technicalGroups = []
            canRetryImport = false; canRetryVerification = false; hasFiles = false; hasRealFiles = false
            var none = chosenId !== "" ? choiceOf(chosenId) : null
            wrongReason = none ? none.wrongReason : ""
            wrongNote = none ? none.wrongNote : ""
            alsoTurnedDown = none ? none.alsoTurnedDown : false
            return
        }
        var release = detail.release || ({})
        var source = sourceOf(detail)
        var choice = choiceNow()
        var covered = coveredFiles(detail)
        var codes = codesOf(detail)

        title = titleOf(release, detail)
        kind = kindOf(release.mediaType || (detail.subscription || ({})).mediaType)
        whatWords = whatOfDetail(detail)
        foundAs = Plain.text(release.releaseTitle || source.title)
        var provider = Plain.text((source.raw || ({})).provider)
        factsWords = [Plain.text(source.quality), sizeWords(source.sizeBytes),
                      provider !== "" ? "Found by " + capitalised(provider) : ""]
            .filter(function(part) { return part !== "" }).join(" · ")
        whyWords = Plain.text(release.stateReason)
        stalled = !chosenDecided && stalledIn(codes)
        whyProgress = stalled ? progressOf(detail) : -1
        editable = !chosenDecided && editableOf(detail)

        // the files
        var files = filesOf(detail)
        var targets = targetsOf(detail)
        var fileOfTarget = {}
        for (var t = 0; t < targets.length; ++t) {
            fileOfTarget[targets[t].id] = fileOf(detail, choice, targets[t], covered)
        }
        var fileRows = []
        var ticked = 0
        var unpaired = -1
        for (var f = 0; f < files.length; ++f) {
            var file = files[f]
            var id = String(file.releaseFileId || "")
            if (id === "") continue
            var use = useOf(detail, choice, id, covered)
            var mine = []
            for (var k = 0; k < targets.length; ++k) {
                if (fileOfTarget[targets[k].id] === id) mine.push(targets[k])
            }
            if (use) {
                ticked += 1
                if (mine.length === 0 && unpaired < 0) unpaired = f
            }
            var meta = [Plain.text((file.parsed || ({})).quality), sizeWords(file.sizeBytes)]
                .filter(function(part) { return part !== "" }).join(" · ")
            fileRows.push({
                id: id,
                name: nameOf(file),
                metaWords: meta,
                selectable: file.selectable !== false,
                use: use,
                unsure: unsureOf(file, detail),
                targetId: mine.length > 0 ? mine[0].id : "",
                targetWords: mine.length > 0 ? targetTitle(mine[0].target, detail)
                    : (file.selectable !== false && !use ? "Not part of this" : ""),
                moreTargets: Math.max(0, mine.length - 1),
                moreWords: mine.length > 1 ? "+" + plural(mine.length - 1, "more episode", "more episodes") : "",
                suggested: mine.length > 0 && isSuggestion(choice, mine[0], id),
                refusedWords: choice.refusedFiles[id] !== undefined ? choice.refusedFiles[id] : ""
            })
        }
        fileModel.setItems(fileRows)

        // what it will add
        var addRows = []
        var paired = 0
        for (var a = 0; a < targets.length; ++a) {
            var holder = fileOfTarget[targets[a].id]
            var holderFile = holder !== "" ? fileById(detail, holder) : null
            if (holder !== "") paired += 1
            addRows.push({
                id: targets[a].id,
                title: targetTitle(targets[a].target, detail),
                fileId: holder,
                fileName: holderFile ? nameOf(holderFile) : "",
                fileWords: holderFile ? nameOf(holderFile) : "No file chosen",
                suggested: isSuggestion(choice, targets[a], holder),
                refusedWords: choice.refusedTargets[targets[a].id] !== undefined ? choice.refusedTargets[targets[a].id] : ""
            })
        }
        addModel.setItems(addRows)

        // the ways
        var allWays = chosenDecided ? [] : wayChoices(detail)
        ways = allWays.length > 1 ? allWays : []
        wayId = chosenDecided ? "" : wayOf(detail, choice)
        canInspect = wayId !== ""               // looking inside goes through a way, as it did on the classic screen

        // the main button
        hasFiles = files.length > 0
        hasRealFiles = realFilesOf(detail).length > 0
        mainWords = stalled ? "Keep waiting" : !hasFiles ? "Use this download"
            : ticked === 1 || (ticked === 0 && files.length === 1) ? "Use this file" : "Use these files"
        var missing = ""
        if (editable && hasFiles) {
            if (unpaired >= 0) {
                missing = files.length === 1 ? "Choose what this file is, or untick it."
                    : "Choose what the " + (unpaired < ordinals.length ? ordinals[unpaired] + " file" : "file " + (unpaired + 1))
                      + " is, or untick it."
            } else if (paired === 0) {
                missing = isFilm(detail, targets) ? "Choose a file for the movie." : "Choose a file for at least one episode."
            }
        }
        if (missing === "" && editable && wayId === "") {
            missing = "Elixir has no way to download this copy."
        }
        missingWords = missing
        canUse = editable && !chosenGone && missing === ""
        usedWords = usedById[chosenId] !== undefined ? usedById[chosenId] : ""

        technical = technicalOf(detail, targets)
        technicalGroups = technicalGroupsOf(detail, targets, technical)
        canRetryImport = !chosenDecided && (detail.imports || []).length > 0
        var anime = detail.animeVerification || ({})
        canRetryVerification = !chosenDecided && ((anime.fileHashes || []).length > 0 || (anime.matchAttempts || []).length > 0
            || (anime.mismatches || []).length > 0)
        wrongReason = choice.wrongReason
        wrongNote = choice.wrongNote
        alsoTurnedDown = choice.alsoTurnedDown
    }

    // How far a stalled copy got, from the downloader's own figures.
    function progressOf(detail) {
        var evidence = detail.evidence || ({})
        var plan = (detail.release || ({})).coveragePlan || ({})
        var movie = evidence.movieEvidence || ({})
        var runtimes = [evidence.torrentRuntime, plan.torrentRuntime, (movie.runtime || ({})).torrent, evidence.debridRuntime]
        for (var i = 0; i < runtimes.length; ++i) {
            var runtime = runtimes[i]
            if (runtime && runtime.progress !== undefined && runtime.progress !== null && isFinite(Number(runtime.progress))) {
                var p = Number(runtime.progress)
                return Math.max(0, Math.min(1, p > 1 ? p / 100 : p))
            }
        }
        return -1
    }

    // ---- the technical lines: plain labels, the server's own values ----

    // The server's codes are never shown as they are. A code of a set the page knows has its
    // words below; one nobody mapped is shown with spaces for its underscores, but only when
    // none of its words is one of the server's own inner words, else it is left out.
    readonly property var innerWords: ["candidate", "release", "manifest", "resolver", "scheduler", "fingerprint",
        "import", "intent", "subscription", "slot", "payload", "parse", "overfetch", "acquisition", "target", "coverage"]
    function looseCode(value) {
        var words = Plain.text(value).replace(/([a-z0-9])([A-Z])/g, "$1 $2").replace(/[_\-.:\/]+/g, " ")
            .replace(/\s+/g, " ").trim().toLowerCase()
        if (words === "") return ""
        var parts = words.split(" ")
        for (var i = 0; i < parts.length; ++i) {
            for (var k = 0; k < innerWords.length; ++k) {
                if (parts[i].indexOf(innerWords[k]) === 0) return ""
            }
        }
        return words.charAt(0).toUpperCase() + words.slice(1)
    }
    // The words for a code of a known set, else as looseCode says.
    function codeWords(names, value) {
        var key = Plain.text(value)
        if (key === "") return ""
        if (Object.prototype.hasOwnProperty.call(names, key)) return names[key]
        if (Object.prototype.hasOwnProperty.call(names, key.toLowerCase())) return names[key.toLowerCase()]
        return looseCode(key)
    }

    // The states of a download, its jobs, its episodes, its runs of adding to the library and
    // their files, and the review mark (the server's sets of each).
    readonly property var stateNames: ({
        "review_required": "Waiting for you", "inspection_requested": "Looking inside", "approved": "Going ahead",
        "rejected": "Turned down", "auto_pruned": "Let go, another copy was used", "retry_requested": "Trying again",
        "candidate": "Found, not yet checked", "staging": "Getting ready", "ready": "Ready to go on",
        "submitted": "Sent to the downloader", "downloading": "Downloading", "materializing": "Finishing up",
        "completed": "Done", "cancelled": "Let go", "failed": "Failed", "pending": "Waiting", "blocked": "Held back",
        "imported": "In your library", "importing": "Being added to the library",
        "mismatched": "Did not match what was expected", "skipped": "Left out", "selected": "Chosen",
        "planned": "Planned", "searching": "Searching", "excluded": "Left out", "verified": "Checked",
        "open": "Still open", "resolved": "Settled", "ignored": "Set aside"
    })
    function stateWords(value) {
        return codeWords(stateNames, value)
    }
    readonly property var sureNames: ({
        "high": "Yes", "medium": "Fairly", "low": "Not very", "review_required": "No, it needs a person to look"
    })
    // The same set inside a line of several parts.
    readonly property var confidenceNames: ({
        "high": "Sure", "medium": "Fairly sure", "low": "Not sure", "review_required": "Needs a person to look"
    })
    // The torrent downloader's own states.
    readonly property var downloaderNames: ({
        "stalledDL": "Stalled", "downloading": "Downloading", "forcedDL": "Downloading, forced", "pausedDL": "Paused",
        "stoppedDL": "Paused", "queuedDL": "Queued", "metaDL": "Getting the file list", "forcedMetaDL": "Getting the file list",
        "allocating": "Making room for it", "checkingDL": "Checking", "checkingUP": "Checking",
        "checkingResumeData": "Checking", "moving": "Moving the files", "stalledUP": "Finished", "uploading": "Finished",
        "forcedUP": "Finished", "pausedUP": "Finished", "stoppedUP": "Finished", "queuedUP": "Finished",
        "error": "Something went wrong", "missingFiles": "Files are missing", "unknown": ""
    })
    readonly property var noteNames: ({
        "download_stalled": "The download stalled",
        "no_episode_marker": "No episode number in the file name",
        "month_name_in_title": "A month's name in the title"
    })
    function noteWords(code) {
        var key = String(code || "")
        var seeders = /^no_seeders_for_(\d+)_minutes$/.exec(key)
        if (seeders) return "Nobody to download from for " + seeders[1] + " minutes"
        return codeWords(noteNames, key)
    }
    // How the server read the copy's name. A way the page does not know is not shown.
    readonly property var resolverNames: ({
        "movie_single": "From the film's name",
        "movie_radarr_style": "From the film's name and year",
        "tv_sonarr_style": "From the show's name, season and episode",
        "anime_shoko_style": "From the anime's name and episode number",
        "unresolved": "It could not be read"
    })
    readonly property var sourceNames: ({
        "magnet": "Magnet link", "torrent_url": "Link to a torrent file", "nzb": "Usenet file",
        "usenet": "Usenet", "http_stream": "Web stream", "http": "Web link", "hoster": "File host"
    })
    function namedOr(names, value) {
        var key = Plain.text(value).toLowerCase()
        return Object.prototype.hasOwnProperty.call(names, key) ? names[key] : ""
    }
    function debridName(value) {
        var key = Plain.text(value).toLowerCase().replace(/[ _-]+/g, "")
        if (key === "realdebrid") return "Real-Debrid"
        if (key === "torbox") return "TorBox"
        if (key === "alldebrid") return "AllDebrid"
        if (key === "premiumize") return "Premiumize"
        return looseCode(value)
    }
    readonly property var matchNames: ({
        "movie": "One file for the movie", "single_episode": "One episode", "multi_episode_range": "Several episodes in one file",
        "season_pack": "A whole season", "multi_season_pack": "Several seasons", "series_pack": "The whole show",
        "manual_override": "Chosen by a person", "hash_verified": "Matched by a file check"
    })
    // How far the check of a downloaded file has got.
    readonly property var fileCheckNames: ({
        "pending": "File check not done yet", "hashed": "File check done",
        "invalidated": "File check out of date", "failed": "File check failed"
    })
    // What kind of download the server took it for; "unknown" says nothing.
    readonly property var kindNames: ({
        "single": "One file", "multi_episode": "Several episodes in one file", "season_pack": "A whole season",
        "multi_season_pack": "Several seasons", "series_pack": "The whole show", "unknown": ""
    })
    function kindWords(value) {
        return codeWords(kindNames, value)
    }
    function audioWords(source) {
        var hints = ((source.raw || ({})).parsedHints) || ({})
        var text = [source.language, hints.language, source.releaseTitle, source.title].join(" ").toLowerCase()
        if (/\b(english|eng|en)\b/.test(text)) return "Likely, the name says so"
        if (/\b(multi|multi-audio|dual-audio|dual audio|dual)\b/.test(text)) return "Maybe, the name says more than one language"
        return "Not known until it downloads"
    }
    function numberWords(value) {
        var n = Number(value)
        return isFinite(n) ? String(Math.round(n * 100) / 100) : ""
    }
    function meantFor(targets, detail) {
        if (targets.length === 0) return ""
        if (targets.every(function(one) { return isMovieTarget(one.target, detail) })) return "The movie"
        var bySeason = {}
        var seasons = []
        for (var i = 0; i < targets.length; ++i) {
            var t = targets[i].target
            var season = given(t.seasonNumber) ? Number(t.seasonNumber) : -1
            if (bySeason[season] === undefined) {
                bySeason[season] = []
                seasons.push(season)
            }
            var episode = given(t.episodeNumber) ? t.episodeNumber : t.absoluteEpisodeNumber
            if (given(episode)) bySeason[season].push(episode)
        }
        return seasons.map(function(season) {
            var episodes = bySeason[season]
            var head = season > 0 ? "Season " + season : season === 0 ? "Specials" : ""
            var list = episodes.length === 0 ? ""
                : episodes.length === 1 ? "episode " + episodes[0]
                : "episodes " + episodes.slice(0, -1).join(", ") + " and " + episodes[episodes.length - 1]
            return head !== "" && list !== "" ? head + ", " + list : head + list
        }).join("; ")
    }
    // The server's scope of what was asked for, for a download that lists no episodes yet.
    function scopeWords(scope, detail) {
        if (!scope || Object.keys(scope).length === 0) return ""
        var type = String(scope.mediaType || scope.media_type || (detail.release || ({})).mediaType || "").toLowerCase()
        if (type === "movie") return "The movie"
        var episodes = scope.episodeNumbers || scope.episode_numbers || []
        if (given(scope.seasonNumber) && episodes.length > 0) {
            return meantFor(episodes.map(function(episode) {
                return { target: { seasonNumber: scope.seasonNumber, episodeNumber: episode } }
            }), detail)
        }
        var ids = scope.targets || scope.targetIds || []
        var count = ids.length > 0 ? ids.length : Number(scope.targetCount)
        if (!isFinite(count) || count <= 0) return ""
        return plural(count, "episode", "episodes")
    }
    function line(out, label, value) {
        var text = Plain.text(value)
        if (text !== "") out.push({ label: label, value: text })
    }
    // A count of 0 says nothing, so it is left out.
    function countLine(out, label, value) {
        var n = Number(value)
        if (given(value) && isFinite(n) && n > 0) line(out, label, String(n))
    }
    function technicalOf(detail, targets) {
        var out = []
        var release = detail.release || ({})
        var evidence = detail.evidence || ({})
        var source = sourceOf(detail)
        var raw = source.raw || ({})
        var health = ((raw.serverEvidence || ({})).torrentHealth) || ({})

        line(out, "Found as", release.releaseTitle || source.title)
        line(out, "Found by", capitalised(raw.provider))
        line(out, "Listed on", raw.indexer)
        line(out, "Found through", namedOr(sourceNames, source.sourceKind || source.source_kind || release.sourceKind))
        // The download's own state. The review mark is sticky (it does not follow the state), so
        // it has a line of its own, only when it says something the state does not.
        var stands = stateWords(release.state)
        line(out, "Where it stands", stands)
        var marked = stateWords(detail.reviewStatus)
        if (marked !== stands) line(out, "Review", marked)
        line(out, "Quality", [Plain.text(source.quality), languageWords(source.language)]
             .filter(function(part) { return part !== "" }).join(" · "))
        line(out, "English audio", Object.keys(source).length > 0 ? audioWords(source) : "")
        line(out, "Size", sizeWords(source.sizeBytes))
        // Nobody sharing it is a fact worth a line (it is why a copy stalls); other counts of 0 say nothing.
        if (given(source.seeders) && Number(source.seeders) === 0) line(out, "People sharing it", "Nobody")
        else countLine(out, "People sharing it", source.seeders)
        countLine(out, "Trackers", given(source.trackerCount) ? source.trackerCount : health.trackerCount)
        if (given(source.cachedDebrid)) line(out, "Ready on the debrid service", source.cachedDebrid ? "Yes" : "No")
        var hash = Plain.text(source.infoHash || source.info_hash || release.infoHash)
        if (hash !== "") line(out, "Torrent hash", hash.slice(0, 12))
        line(out, "Sure of it", codeWords(sureNames, release.confidence))
        if (given(release.score)) line(out, "Score", numberWords(release.score))
        line(out, "Kind of download", kindWords(release.releaseKind))
        line(out, "How the name was read", namedOr(resolverNames, release.resolverKind))
        // What the download was asked for: from its episodes, else from the server's scope.
        var scope = evidence.targetScope || ((release.coveragePlan || ({})).targetScope) || ({})
        line(out, "Meant for", targets.length > 0 ? meantFor(targets, detail) : scopeWords(scope, detail))
        var keys = (scope.targetKeys || scope.target_keys || []).filter(function(key) {
            return String(key || "").toUpperCase() !== "MOVIE"
        })
        if (keys.length > 0) {
            line(out, "Episodes asked for", keys.slice(0, 8).join(", ") + (keys.length > 8 ? " and " + (keys.length - 8) + " more" : ""))
        }

        // where the copy is now
        var jobs = detail.jobs || []
        if (jobs.length === 0) {
            line(out, "Downloader", "Not sent to the downloader yet")
        }
        for (var j = 0; j < jobs.length; ++j) {
            line(out, "Downloader", [wayWords(jobs[j].routeLogicalId), stateWords(jobs[j].state), Plain.text(jobs[j].stateReason)]
                 .filter(function(part) { return part !== "" }).join(" · "))
        }
        var torrent = evidence.torrentRuntime || ({})
        line(out, "Downloader says", codeWords(downloaderNames, torrent.state))
        if (given(torrent.progress)) {
            var got = Number(torrent.downloadedBytes)
            var whole = Number(torrent.totalBytes)
            line(out, "Progress", Math.round(Number(torrent.progress) * 100) + "%"
                 + (got > 0 && whole > 0 ? " · " + ofWords(got, whole) : ""))
        }
        var notes = []
        addCodes(notes, evidence.diagnostics)
        for (var n = 0; n < notes.length; ++n) {
            line(out, "Noted", noteWords(notes[n]))
        }

        // the server's other reasons
        var reasons = []
        var policies = [evidence.priorityPolicy || ({}), evidence.manualReview || ({})]
        for (var p = 0; p < policies.length; ++p) {
            addCodes(reasons, policies[p].reviewReasons)
            if (policies[p].reason) reasons.push(String(policies[p].reason))
        }
        var routeDecision = (evidence.schedulerDispatch || ({})).routeDecision || evidence.routeDecision || ({})
        var blockers = routeDecision.blockers || []
        for (var b = 0; b < blockers.length; ++b) {
            if (blockers[b].detail || blockers[b].reason) reasons.push(String(blockers[b].detail || blockers[b].reason))
        }
        var seen = {}
        seen[Plain.text(release.stateReason)] = true
        for (var r = 0; r < reasons.length; ++r) {
            var said = Plain.text(reasons[r]).split("Real-Debrid API token is not configured").join("Add debrid account")
            if (said !== "" && seen[said] !== true) {
                seen[said] = true
                line(out, "Also noted", said)
            }
        }
        var resolver = evidence.resolverEvidence || ({})
        var warnings = (resolver.rejectionCodes || resolver.rejection_codes || []).map(looseCode)
        if (resolver.reason) warnings.push(Plain.text(resolver.reason))       // its own sentence
        var warned = {}
        for (var w = 0; w < warnings.length; ++w) {
            if (warnings[w] !== "" && warned[warnings[w]] !== true) {
                warned[warnings[w]] = true
                line(out, "Warning", warnings[w])
            }
        }
        // Each file's own reason the server could not decide is said in that file's notes.

        // the debrid service's own view
        var debrid = evidence.debridRuntime || evidence.debridFailure || evidence.debridSelection
            || evidence.debridStaging || evidence.debridDownload || ({})
        var service = Plain.text(debrid.providerName) || debridName(debrid.providerImplementation)
        line(out, "Debrid service", service)
        var implementation = debridName(debrid.providerImplementation)
        if (implementation !== service) line(out, "Debrid kind", implementation)
        line(out, "Debrid says", stateWords(debrid.remoteStatus))
        line(out, "Debrid state", stateWords(debrid.status))
        line(out, "Fallback", stateWords(debrid.fallbackState))
        line(out, "Debrid problem", looseCode(debrid.failureClass))
        countLine(out, "Files picked there", debrid.selectedFileCount)
        countLine(out, "Files left out there", debrid.skippedFileCount)

        // how it was planned
        var dispatch = evidence.schedulerDispatch
        if (dispatch) {
            var plan = dispatch.selectedPlanScore || ({})
            var chosenRoute = (dispatch.routeDecision || ({})).selectedRouteLogicalId
            // The plan's own key ("movie:iron") is the server's, not words: it is left out.
            if (chosenRoute) line(out, "Planned way", wayWords(chosenRoute))
            // A film's plan names no episodes; a count of 0 says nothing.
            var film = isFilm(detail, targets)
            var covered = Number(plan.coveredTargetCount)
            if (given(plan.coveredTargetCount) && isFinite(covered) && covered > 0) {
                line(out, "Planned for", film ? "The movie" : plural(covered, "episode", "episodes"))
            }
            if (!film) countLine(out, "Extra episodes", plan.overfetchCount)
        }

        // adding to the library
        var imports = detail.imports || []
        for (var i = 0; i < imports.length; ++i) {
            var run = imports[i].run || imports[i] || ({})
            // The run's own sentence, else its code for what did not match.
            var runWords = [stateWords(run.state), run.routeLogicalId ? wayWords(run.routeLogicalId) : "",
                            Number(run.retryCount) > 0 ? "tried " + (Number(run.retryCount) + 1) + " times" : "",
                            Plain.text(run.stateReason) || looseCode(run.mismatchClass)]
            line(out, "Adding to the library", runWords.filter(function(part) { return part !== "" }).join(" · "))
            line(out, "Download id", run.downloadId)
            line(out, "Id at the downloader", run.remoteReleaseId)
            var links = imports[i].fileLinks || imports[i].files || []
            for (var l = 0; l < links.length; ++l) {
                var link = links[l].link || links[l] || ({})
                var fileHash = links[l].fileHash || ({})
                line(out, "File", [Plain.text(link.localPath), stateWords(link.verificationState),
                                   looseCode(link.mismatchClass), Plain.text(link.stateReason),
                                   fileHash.ed2k ? "ED2K " + String(fileHash.ed2k).slice(0, 12) : "",
                                   codeWords(fileCheckNames, fileHash.hashStatus)]
                     .filter(function(part) { return part !== "" }).join(" · "))
                line(out, "Library file id", link.mediaFileId)
                line(out, "Library film id", link.movieId)
                line(out, "Library episode id", link.episodeId)
            }
        }

        // the anime checks
        var anime = detail.animeVerification || ({})
        var hashes = (anime.fileHashes || []).length
        var attempts = (anime.matchAttempts || []).length
        var mismatches = anime.mismatches || []
        // A count of 0 is left out.
        line(out, "File checks", [hashes > 0 ? hashes + " checked" : "",
                                  attempts > 0 ? attempts + (attempts === 1 ? " try" : " tries") + " to match" : "",
                                  mismatches.length > 0 ? mismatches.length + " did not match" : ""]
             .filter(function(part) { return part !== "" }).join(" · "))
        for (var m = 0; m < mismatches.length; ++m) {
            var one = mismatches[m] || ({})
            line(out, "Did not match", [stateWords(one.state), codeWords(confidenceNames, one.confidence), mismatchWords(one.reason)]
                 .filter(function(part) { return part !== "" }).join(" · "))
            line(out, "Expected", identityWords(one.plannedTarget || one.planned || one.plannedIdentity))
            line(out, "Found", identityWords(one.verified || one.verifiedIdentity))
        }
        return out
    }
    // What the server read from one file: { label, value }. Its own reasons are said here
    // only; a sentence already said elsewhere on the pane (in `said`) is not said again.
    function fileNotesOf(file, said) {
        var out = []
        var parsed = file.parsed || ({})
        line(out, "The file name says", parsedWords(file))
        line(out, "Packed by", parsed.releaseGroup)
        var path = Plain.text(file.path)
        if (path.indexOf("/") > 0) line(out, "In the folder", path.slice(0, path.lastIndexOf("/")))
        line(out, "Id at the provider", file.providerFileId)
        if (file.selectable === false) line(out, "Can be chosen", "No")
        var reasons = file.reviewReasons || []
        var own = {}
        for (var i = 0; i < reasons.length; ++i) {
            var reason = Plain.text(reasons[i])
            if (reason !== "" && own[reason] !== true && said[reason] !== true && saysNothing.indexOf(reason) < 0) {
                own[reason] = true
                line(out, "Noted", reason)
            }
        }
        return out
    }
    // Sentences the server puts on every file it hands over for a person to look at. They tell
    // a person nothing (and are written for the server's makers), so they are not shown.
    readonly property var saysNothing: ["Source candidate file row created for manual review mapping."]
    // Why the server matched an episode (or the movie) as it did: { label, value }.
    function targetNotesOf(coverage, said) {
        var out = []
        var cov = coverage || ({})
        line(out, "How it was matched", namedOr(matchNames, cov.coverageKind))
        line(out, "Sure of it", namedOr(sureNames, cov.confidence))
        line(out, "Where it stands", stateWords(cov.state))
        var why = Plain.text(cov.reason)
        if (said[why] !== true) line(out, "Why", why)
        return out
    }
    // The two groups under the technical lines: the files, then the episodes (or the movie),
    // each with its notes. A note that is a line above (the same label and value) is not said
    // again; an entry, or a group, with nothing left to say is left out.
    function technicalGroupsOf(detail, targets, lines) {
        var said = {}
        said[Plain.text((detail.release || ({})).stateReason)] = true    // the pane's "Why it is waiting"
        var above = {}
        for (var l = 0; l < lines.length; ++l) {
            said[lines[l].value] = true
            above[lines[l].label + "\n" + lines[l].value] = true
        }
        function own(notes) {
            return notes.filter(function(one) { return above[one.label + "\n" + one.value] !== true })
        }
        var groups = []
        var fileEntries = []
        var files = filesOf(detail)
        for (var f = 0; f < files.length; ++f) {
            if (String(files[f].releaseFileId || "") === "") continue
            var notes = own(fileNotesOf(files[f], said))
            if (notes.length > 0) fileEntries.push({ heading: nameOf(files[f]), lines: notes })
        }
        if (fileEntries.length > 0) groups.push({ title: "The files", entries: fileEntries })
        var film = isFilm(detail, targets)
        var targetEntries = []
        for (var t = 0; t < targets.length; ++t) {
            var targetLines = own(targetNotesOf(targets[t].coverage, said))
            if (targetLines.length === 0) continue
            // Under "The movie", the film's own name.
            var heading = isMovieTarget(targets[t].target, detail)
                ? (Plain.text(targets[t].target.title) || titleOf(detail.release || ({}), detail))
                : targetTitle(targets[t].target, detail)
            targetEntries.push({ heading: heading, lines: targetLines })
        }
        if (targetEntries.length > 0) groups.push({ title: film ? "The movie" : "The episodes", entries: targetEntries })
        return groups
    }
    // Why a file check did not match the plan. The server gives a code; a sentence of its own
    // is shown as it is.
    readonly property var mismatchNames: ({
        "hash_identity_disagrees_with_plan": "The file check found another episode than planned",
        "verified_episode_not_in_planned_targets": "The file check found an episode that was not asked for"
    })
    function mismatchWords(reason) {
        var said = Plain.text(reason)
        return /\s/.test(said) ? said : codeWords(mismatchNames, said)
    }
    readonly property var checkerNames: ({ "anidb": "AniDB" })
    // What the server expected or found a file to be, in words: "Season number 1 · Episode
    // number 3". Ids, the lookup key and the server's inner names are left out; a code is
    // said as looseCode says, the checker and how sure it is in the page's words.
    function identityWords(value) {
        if (value === undefined || value === null) return ""
        if (typeof value !== "object") return Plain.text(value)
        var parts = []
        var keys = Object.keys(value)
        for (var i = 0; i < keys.length; ++i) {
            var item = value[keys[i]]
            if (item === undefined || item === null || typeof item === "object") continue
            if (/(^id$|Id$|_id$)/.test(keys[i]) || keys[i] === "lookupKey") continue
            var said = Plain.text(item)
            if (keys[i] === "provider") {
                said = codeWords(checkerNames, said)
                if (said !== "") parts.push("Checked with: " + said)
                continue
            }
            if (keys[i] === "confidence") {
                said = codeWords(sureNames, said)
                if (said !== "") parts.push("Sure of it: " + said)
                continue
            }
            if (typeof item === "string" && !/\s/.test(said)) said = looseCode(said)
            var label = looseCode(keys[i])
            if (label !== "" && said !== "") parts.push(label + " " + said)
        }
        var text = parts.join(" · ")
        return text.length > 260 ? text.slice(0, 257) + "…" : text
    }

    // ---- the senders ----

    // Each sends what the classic screen sent, except that a retry leaves out the empty reason (the
    // server then keeps its own).

    function remember(kind, mode) {
        var all = sentDecisions
        all[chosenId] = { kind: kind, mode: mode || "", sentAt: Date.now() }
        sentDecisions = all
    }
    // The decision sent for this download and not yet answered, or undefined.
    function sentFor(id) {
        var sent = sentDecisions[id]
        if (sent === undefined || Date.now() - sent.sentAt > decideLimit) {
            return undefined
        }
        return sent
    }
    // The part calls this when its press ended without an answer (it failed or gave up): a
    // later answer for the same download is then not this page's own.
    function forgetSent(id) {
        var which = String(id || "")
        if (sentDecisions[which] === undefined) {
            return
        }
        var all = sentDecisions
        delete all[which]
        sentDecisions = all
        // It may have left the list while the press was out: that is now its own leaving.
        if (which === chosenId && listLoaded && !chosenGone && waitingModel.indexOfKey(which) < 0) {
            chosenGone = true
            present()
        }
    }
    // The decisions that take a download out of the list when they work.
    function takesOut(kind) {
        return kind === "approve" || kind === "reject" || kind === "retry"
    }
    // The title of a download, for words about one that may no longer be the chosen one.
    function titleFor(id) {
        var which = String(id || "")
        if (details[which] !== undefined) {
            return titleOf(details[which].release || ({}), details[which])
        }
        var entry = decidedEntry(which)
        if (entry !== null) {
            return decidedRowFor(entry).title
        }
        var at = waitingModel.indexOfKey(which)
        return at >= 0 ? waitingModel.get(at).title : ""
    }

    function approve() {
        var detail = chosenDetail()
        if (detail === null || !canDecide) return false
        var choice = choiceOf(chosenId)
        var covered = coveredFiles(detail)
        var selected = []
        var skipped = []
        var files = filesOf(detail)
        for (var i = 0; i < files.length; ++i) {
            var id = String(files[i].releaseFileId || "")
            if (id === "") continue
            if (useOf(detail, choice, id, covered)) selected.push(id)
            else skipped.push(id)
        }
        var mappings = []
        var targets = targetsOf(detail)
        for (var t = 0; t < targets.length; ++t) {
            var fileId = fileOf(detail, choice, targets[t], covered)
            if (fileId !== "") {
                mappings.push({ targetId: targets[t].id, releaseFileId: fileId, coverageKind: "manual_override",
                                confidence: "high", reason: "Approved in acquisition review." })
            }
        }
        remember("approve", "")
        apiClient.approveAcquisitionRelease(chosenId, {
            routeLogicalId: wayOf(detail, choice),
            selectedReleaseFileIds: selected,
            skippedReleaseFileIds: skipped,
            mappings: mappings,
            reason: "Approved from the Elixir acquisition review UI."
        })
        return true
    }

    function inspect() {
        var detail = chosenDetail()
        if (detail === null || !canDecide) return false
        // The classic screen sent nothing when there is no way to look inside it through.
        var way = wayOf(detail, choiceOf(chosenId))
        if (way === "") return false
        remember("inspect", "")
        apiClient.inspectAcquisitionRelease(chosenId, {
            routeLogicalId: way,
            reason: "Inspect files before manual approval."
        })
        return true
    }

    function reject(reasonWords, note) {
        var reason = Plain.text(reasonWords)
        if (reason === "" || !canDecide) return false
        setWrong(reasonWords, note)
        remember("reject", "")
        apiClient.rejectAcquisitionRelease(chosenId, {
            reason: reason,
            note: Plain.text(note),
            targetPolicy: "pending"
        })
        return true
    }

    // mode is "same_release", "source_discovery", "import" or "verification".
    function retry(mode, alsoTurnedDown) {
        var which = String(mode || "")
        if (!canDecide
                || ["same_release", "source_discovery", "import", "verification"].indexOf(which) < 0) {
            return false
        }
        if (which === "source_discovery") setAlsoTurnedDown(alsoTurnedDown === true)
        remember("retry", which)
        // No reason is given: the key is left out, so the server keeps its own default (an
        // empty one would replace it).
        apiClient.retryAcquisitionRelease(chosenId, {
            mode: which,
            clearSuppression: which === "source_discovery" && alsoTurnedDown === true
        })
        return true
    }

    // What to say once the server has answered a decision of this page's own.
    function plural(count, one, many) {
        return count + " " + (count === 1 ? one : many)
    }
    function approvedWords(detail) {
        var counts = detail.counts || ({})
        var files = filesOf(detail)
        var fileCount = given(counts.selectedFileCount) ? Number(counts.selectedFileCount)
            : files.filter(function(one) { return one.selected === true }).length
        var episodeCount = given(counts.selectedCoverageCount) ? Number(counts.selectedCoverageCount) : acceptedCount(detail)
        if (files.length === 0 && fileCount === 0) {
            return "Going ahead with this download."
        }
        var head = "Going ahead with " + plural(fileCount, "file", "files")
        if (isFilm(detail, targetsOf(detail))) return head + " for the movie."
        return episodeCount > 0 ? head + " for " + plural(episodeCount, "episode", "episodes") + "." : head + "."
    }
    readonly property string lookedWords: "Elixir looked inside this download. Its files are listed here."
    readonly property var startedWords: ({
        "inspect": "Elixir is looking inside this download. Press “Check again” in a moment to see its files.",
        "reject": "Marked as the wrong download. Elixir keeps looking.",
        "source_discovery": "This copy was let go. Elixir is looking for another.",
        "same_release": "Elixir is trying this download again.",
        "import": "Elixir is trying to add it to your library again.",
        "verification": "Elixir is checking the files again."
    })

    // fromAnswer: the detail came with a decision's answer.
    function takeDetail(detail, fromAnswer) {
        var id = idOf((detail || ({})).release)
        if (id === "" || id !== chosenId || chosenDecided) {
            return false                        // emptied, late, another page's, or decided here
        }
        if (fromAnswer !== true && (answeredAt[id] || 0) > (askedAt[id] || 0)) {
            // Asked for before a decision's answer that came first: older news.
            if (detailAskedFor === id) {
                detailTaken = true
            }
            return false
        }
        var all = details
        all[id] = JSON.parse(JSON.stringify(detail))
        details = all
        detailLoaded = true
        detailFailed = false
        detailFailure = ""
        if (detailAskedFor === id) {
            detailTaken = true
        }
        var at = waitingModel.indexOfKey(id)
        if (at >= 0) {
            var summary = null
            for (var i = 0; i < kept.length; ++i) {
                if (idOf(releaseOf(kept[i])) === id) summary = kept[i]
            }
            if (summary !== null) waitingModel.upsert(waitingRowFor(summary))
        }
        present()
        return true
    }

    // ---- what the client says ----

    Connections {
        target: apiClient
        function onAcquisitionReviewChanged() {
            if (root.signedIn()) {
                root.takeList(apiClient.acquisitionReviewReleases || [])
            }
        }
        // Any change of the shared flag starts the quiet while of a folded ask again.
        function onAcquisitionReviewLoadingChanged() {
            if (root.listFolded) {
                quietWatch.restart()
            }
        }
        function onAcquisitionReviewDetailChanged() {
            root.takeDetail(apiClient.acquisitionReviewDetail || ({}))
        }
        // Said for any download this page sent a decision for, also when another is chosen by
        // now; the answer's detail is shown only for the chosen one.
        function onAcquisitionReviewActionCompleted(releaseId, action, detail) {
            var id = String(releaseId || "")
            if (id === "") {
                return
            }
            var sent = root.sentFor(id)
            var mine = sent !== undefined && sent.kind === String(action)
            if (mine || (root.sentDecisions[id] !== undefined && sent === undefined)) {
                var all = root.sentDecisions
                delete all[id]
                root.sentDecisions = all
            }
            root.order += 1
            var answered = root.answeredAt
            answered[id] = root.order
            root.answeredAt = answered

            var kind = ""
            var words = ""
            if (mine) {
                kind = sent.kind === "retry" ? sent.mode : sent.kind
                if (kind === "inspect") {
                    var looked = root.inspectedIds
                    looked[id] = true
                    root.inspectedIds = looked
                }
                if (kind === "approve") {
                    words = root.approvedWords(detail || ({}))
                    var used = root.usedById
                    used[id] = words
                    root.usedById = used
                } else if (kind === "inspect" && root.realFilesOf(detail || ({})).length > 0) {
                    words = root.lookedWords         // the answer already lists them: nothing to wait for
                } else {
                    words = root.startedWords[kind] || ""
                }
                // A list taken before this answer may already show it waiting as the decision
                // left it; the client's own list after the answer is then the same and says
                // nothing. Then it is not kept as taken out: a later leaving is its own.
                var answerTime = root.timeOf(((detail || ({})).release || ({})).updatedAt)
                if (root.takesOut(sent.kind) && !root.seenWaitingSince(id, answerTime)) {
                    var out = root.decidedIds
                    out[id] = true
                    root.decidedIds = out
                    root.rememberDecided(id, words, detail)
                }
            }
            if (id === root.chosenId) {
                root.takeDetail(detail || ({}), true)
            }
            if (!mine) {
                return                          // not a decision this page sent
            }
            root.decided(id, kind, words)
            // It left the list while the press was out.
            if (id === root.chosenId && root.listLoaded && waitingModel.indexOfKey(id) < 0) {
                if (root.takesOut(sent.kind)) {
                    root.chooseNext(root.goneIndex)
                } else if (!root.chosenGone) {
                    root.chosenGone = true
                    root.present()
                }
            }
        }
        function onRequestFinished(ticket, ok, result) {
            // A ticket that failed only in a request the client sent by itself after this one
            // (a look that waited behind it) was answered.
            var answered = ok || Plain.onlyFollowUps(result)
            if (ticket !== 0 && ticket === root.listTicket) {
                root.listTicket = 0
                if (answered) {
                    // The answer is the list the client holds now, whether or not it told of a
                    // change (it says nothing when the list is the same as before).
                    root.endRound()
                    root.takeList(apiClient.acquisitionReviewReleases || [])
                } else if (result.notSent === true) {
                    root.folded()
                } else if (result.cancelled === true) {
                    root.endRound()
                } else {
                    root.failList(Plain.firstMessage(result))
                }
            } else if (ticket !== 0 && ticket === root.detailTicket) {
                root.detailTicket = 0
                if (answered && !root.detailTaken) {
                    // The client tells of a detail only when it differs from the one it held:
                    // the answer is what it holds, when that is the download asked for.
                    var held = apiClient.acquisitionReviewDetail || ({})
                    if (root.idOf(held.release) === root.detailAskedFor) {
                        root.takeDetail(held)
                    }
                    if (!root.detailTaken) {
                        root.detailFailed = true
                        root.detailFailure = detailWatch.said
                    }
                } else if (!answered && result.cancelled !== true) {
                    root.detailFailed = true
                    root.detailFailure = Plain.firstMessage(result)
                }
            }
        }
        // Signing in asks once; a refreshed token of the same sign-in asks nothing. Signing out
        // drops everything: the next one to sign in may be another person.
        function onAuthTokenChanged() {
            if (!root.signedIn()) {
                root.wasSignedIn = false
                root.dropAll()
                return
            }
            if (root.wasSignedIn) {
                return
            }
            root.wasSignedIn = true
            root.loadList()
        }
        // Another server: nothing of the last one is shown.
        function onBaseUrlChanged() {
            root.dropAll()
            root.loadList()
        }
    }

    function dropAll() {
        endRound()
        listLoaded = false
        listFailed = false
        listFailure = ""
        kept = []
        waitingModel.clear()
        details = ({})
        choices = ({})
        sentDecisions = ({})
        decidedIds = ({})
        askedAt = ({})
        answeredAt = ({})
        usedById = ({})
        inspectedIds = ({})
        decidedEntries = []
        decidedModel.clear()
        chosenDecided = false
        decidedWords = ""
        chosenId = ""
        chosenGone = false
        goneIndex = -1
        detailTicket = 0
        detailAskedFor = ""
        detailOwed = false
        detailLoaded = false
        detailFailed = false
        detailFailure = ""
        present()
    }
}
