import QtQuick

// What is playing, in words, for the player's top, and the next episode's picture, for its card.
// Not visual. The server's answer to "play" names no title, so this reads what the page that
// pressed Play told the frame (stackView.frame.playing), the library (libraryModel), a copy it
// keeps of the last next episode the logic showed, and the frame's keeper of episode names. When
// an episode's line is not known, the keeper is asked for it with the season of the answer's next
// episode (its own rule: one quiet request per season per list), and its words are taken when
// they come. A season's last episode may have no line: its next episode is in the next season,
// whose list does not hold it.
//
// A start that failed has no playback to name the item: then the note of the press is shown,
// unless a playback has begun since that note was left (the frame stamps each note; this marks
// the frame's playingUsed with the stamp of the note a playback began after). When the logic
// started the next episode of what was named (Play now, the countdown, the card at the end) and
// that start failed, the next episode is named: the failure and its "Try again" are about it.
//
// In:  stackView (its frame may be missing, and the frame's note or keeper of names with it).
// Out: title, line ("S2 · E4 · The Night Market" for an episode, the year for a film, "" when
//      not known), nextArt (the library's picture of the next episode's show, "" for none),
//      itemId (the item the words are about).
//
// It decides when a playback begins (sessionId becomes non-empty) and when playbackState
// changes. What it shows stays through a retry, which empties the id and gives a new one for
// the same item, and is replaced only when a new playback names another item. What the C++
// hands out is not plain JavaScript and a map kept from it changes under the hand: everything
// kept here is a copy.
Item {
    id: root
    visible: false

    property var stackView: null

    readonly property string title: d.title
    readonly property string line: d.line
    readonly property string itemId: d.itemId
    readonly property string nextArt: { libraryModel.count; return artOf(d.next) }

    readonly property var frame: stackView && stackView.frame !== undefined && stackView.frame !== null ? stackView.frame : null

    QtObject {
        id: d
        property string title: ""
        property string line: ""
        property string itemId: ""
        property var next: ({})                 // the last next episode the logic showed, a plain copy
        property string nextOf: ""              // the item that next episode was given with
        property bool showWanted: false         // an episode named with no note and no show yet
        property var note: ({})                 // the note read when the item was named, a plain copy
        property string lineWanted: ""          // the episode whose line the keeper may yet give
        property string lineSession: ""         // the playback it is wanted for
        property bool lineAsked: false          // the keeper was asked for this playback
    }
    readonly property var names: frame !== null && frame.episodeNames ? frame.episodeNames : null

    function copy(value) {
        if (value === undefined || value === null) {
            return ({})
        }
        var plain = JSON.parse(JSON.stringify(value))
        return plain !== null && typeof plain === "object" ? plain : ({})
    }
    function text(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    // The library's row for an id, a plain copy, or null.
    function libraryRow(id) {
        if (id === "") {
            return null
        }
        var at = libraryModel.indexOfId(id)
        return at >= 0 ? copy(libraryModel.get(at)) : null
    }
    function artOf(next) {
        var show = text(next.media_item_id) !== "" ? text(next.media_item_id) : text(next.series_id)
        var row = libraryRow(show)
        if (row === null) {
            return ""
        }
        return text(row.backdrop) !== "" ? text(row.backdrop) : text(row.poster)
    }
    // As the frame's keeper of names writes an episode, with " · " before the name.
    function episodeWords(season, episode, absolute, name) {
        var inSeason = episode > 0
        var number = inSeason ? episode : absolute
        var head = !inSeason && number > 0 ? "" : season > 0 ? "S" + season : "Special"
        head = head + (head !== "" && number > 0 ? " · " : "") + (number > 0 ? "E" + number : "")
        return name !== "" ? head + " · " + name : head
    }
    function nextWords(next) {
        return episodeWords(Number(next.season_number) || 0, Number(next.episode_number) || 0,
                            Number(next.absolute_episode_number) || 0, text(next.title).trim())
    }

    function keepNext() {
        var next = copy(playerController.upNext)
        // The logic empties the next episode when it starts it: the copy outlives that.
        if (text(next.episode_id) !== "") {
            d.next = next
            // The controller sets the item before its next episode.
            d.nextOf = text(copy(playerController.playbackState).item_id)
        }
        // The controller sets the next episode after the item: an episode named with no note
        // takes its show's title from the next episode as soon as it comes.
        if (d.showWanted && text(next.series_id) !== "") {
            d.showWanted = false
            var row = libraryRow(text(next.series_id))
            if (row !== null) {
                d.title = text(row.title)
            } else if (aboutShow(d.note, next)) {
                d.title = text(d.note.title)
            }
        }
    }
    // The note can be shown to be about the show of this next episode.
    function aboutShow(note, next) {
        var show = text(note.mediaId)
        return show !== "" && text(note.kind) !== "movie"
            && (text(next.media_item_id) === show || text(next.series_id) === show)
    }

    function decide() {
        if (text(playerController.sessionId) === "") {
            failedStart()
            return
        }
        var note = frame !== null ? copy(frame.playing) : ({})
        // A playback began after this note was left: a later failure does not show it.
        var stamp = Number(note.stamp) || 0
        if (frame !== null && stamp > (Number(frame.playingUsed) || 0)) {
            frame.playingUsed = stamp
        }
        var state = copy(playerController.playbackState)
        var id = text(state.item_id)
        if (id === "" || id === d.itemId) {
            return
        }
        d.showWanted = false
        d.note = note
        var isEpisode = text(state.item_type) === "episode"
        var words = isEpisode ? episode(id, note) : film(id, note)
        d.itemId = id
        d.title = words.title
        d.line = words.line
        d.lineWanted = isEpisode && words.line === "" ? id : ""
        d.lineSession = text(playerController.sessionId)
        d.lineAsked = false
        // A turn later: the logic sets the next episode after the item.
        if (d.lineWanted !== "") {
            Qt.callLater(root.askLine)
        }
    }

    // The logic says the start failed and no playback began since the note was left: the note
    // names what was pressed.
    function failedStart() {
        if (text(playerController.sessionState) !== "error") {
            return
        }
        if (d.itemId !== "") {
            failedNext()
            return
        }
        if (frame === null) {
            return
        }
        var note = copy(frame.playing)
        var stamp = Number(note.stamp) || 0
        if (text(note.mediaId) === "" || stamp <= (Number(frame.playingUsed) || 0)) {
            return
        }
        if (text(note.kind) === "movie") {
            var words = film(text(note.mediaId), note)
            d.title = words.title
            d.line = words.line
        } else {
            d.title = text(note.title)
            d.line = text(note.line)
        }
    }

    // The kept next episode was given with what is named, the logic emptied its own (a retry of
    // the same item keeps it), and no press has left a note since: that start was the next
    // episode's. The show's title stays.
    function failedNext() {
        var nextId = text(d.next.episode_id)
        if (nextId === "" || nextId === d.itemId || d.nextOf !== d.itemId) {
            return
        }
        if (text(copy(playerController.upNext).episode_id) !== "") {
            return
        }
        if (frame !== null && (Number(copy(frame.playing).stamp) || 0) > (Number(frame.playingUsed) || 0)) {
            return
        }
        d.showWanted = false
        d.line = episodeLine(nextId, d.note)
        d.itemId = nextId
        d.lineWanted = ""
        d.lineAsked = false
    }

    function film(id, note) {
        if (text(note.mediaId) === id) {
            var year = Number(note.year) || 0
            if (year <= 0) {
                var row = libraryRow(id)
                year = row !== null ? Number(row.year) || 0 : 0
            }
            return { title: text(note.title), line: year > 0 ? String(year) : "" }
        }
        var own = libraryRow(id)
        if (own === null) {
            return { title: "", line: "" }
        }
        var ownYear = Number(own.year) || 0
        return { title: text(own.title), line: ownYear > 0 ? String(ownYear) : "" }
    }

    function episode(id, note) {
        var title = ""
        if (noteNames(id, note)) {
            title = text(note.title)
        } else {
            // No note for a series: the show the answer's next episode belongs to, if it names one.
            var next = copy(playerController.upNext)
            var show = text(next.series_id) !== "" ? text(next.series_id) : text(d.next.series_id)
            var row = libraryRow(show)
            title = row !== null ? text(row.title) : ""
            d.showWanted = text(next.series_id) === ""
        }
        return { title: title, line: episodeLine(id, note) }
    }

    // The note can be shown to be about this episode's show: the press named it, the page knew
    // it, or the kept next episode belongs to the note's show and is this one or this one's own
    // (on a first start the page is made after the answer, so it already holds this one's).
    function noteNames(id, note) {
        if (text(note.mediaId) === "" || text(note.kind) === "movie") {
            return false
        }
        if (text(note.episodeId) === id || (note.lines && note.lines[id] !== undefined)) {
            return true
        }
        return (text(d.next.episode_id) === id || d.nextOf === id) && aboutShow(note, d.next)
    }

    // Asks the keeper of names once for this playback's episode, with the season the answer's
    // next episode names. Nothing with no keeper or no season.
    function askLine() {
        if (d.lineWanted === "" || d.lineAsked || d.line !== "" || names === null || typeof names.want !== "function") {
            return
        }
        if (text(playerController.sessionId) !== d.lineSession) {
            return
        }
        var seasonId = text(copy(playerController.upNext).season_id)
        if (seasonId === "") {
            return
        }
        d.lineAsked = true
        names.want(seasonId, d.lineWanted, Number(names.lists) || 0)
    }
    // The keeper learnt names: the wanted line, if it is among them.
    function takeLine() {
        if (d.lineWanted === "" || d.lineWanted !== d.itemId || d.line !== "" || names === null) {
            return
        }
        var words = text(names.words(d.lineWanted, false)).replace("  ", " · ")
        if (words !== "") {
            d.line = words
            d.lineWanted = ""
        }
    }

    function episodeLine(id, note) {
        if (text(note.episodeId) === id && text(note.line) !== "") {
            return text(note.line)
        }
        var lines = note.lines
        if (lines && text(lines[id]) !== "") {
            return text(lines[id])
        }
        if (text(d.next.episode_id) === id) {
            return nextWords(d.next)
        }
        var names = frame !== null && frame.episodeNames ? frame.episodeNames : null
        if (names !== null && typeof names.words === "function") {
            return text(names.words(id, false)).replace("  ", " · ")
        }
        return ""
    }

    Connections {
        target: playerController
        function onSessionIdChanged() { root.decide() }
        // playbackState tells of a change through the shared signal.
        function onMediaInteractionsChanged() { root.decide() }
        function onSessionStateChanged() { root.decide() }
        function onUpNextChanged() {
            root.keepNext()
            root.askLine()
        }
    }
    Connections {
        target: root.names
        ignoreUnknownSignals: true
        function onRevChanged() { root.takeLine() }
    }

    // The page is made after the first start's answer: what is playing is already there.
    Component.onCompleted: {
        keepNext()
        decide()
    }
}
