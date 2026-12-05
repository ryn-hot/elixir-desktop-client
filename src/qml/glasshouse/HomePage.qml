import QtQuick
import QtQuick.Controls
import Elixir 1.0

// Home and the library, in the Glasshouse look. One page serves four sidebar entries: Home
// (sectionFilter "all": a featured title, Continue watching and a row per kind) and Movies,
// TV Shows and Anime (a grid of that kind). A search shows its matches as a grid on all four.
//
// It reads the same library model as the classic page did and sends the same requests. What is
// different is how it behaves:
//
//   Rows and grids are fed by the model directly, so a refetch changes only the cards that
//   changed. Only the cards near the window exist.
//
//   Every request the page starts is tied to the click that started it (a request ticket), so
//   the button that was pressed shows busy, a second press sends nothing, and the page reports
//   only its own failures.
//
//   While it is hidden the page does nothing: it listens for no library events and starts no
//   request. The frame asks it to refresh when it is shown again.
Item {
    id: root
    objectName: "homeView"                  // the frame, the tests and the tours know a library page by this name

    // ---- what the frame hands in ----
    property StackView stackView: null
    property string sectionFilter: "all"    // "all" is Home; "movies", "series", "anime"
    property bool everything: false         // Home's "See all": every title, as a grid
    property var detailsPage: Qt.resolvedUrl("details/DetailsPage.qml")   // a title's own page

    // ---- what the frame reads ----
    readonly property bool seeThrough: true // drawn on the window's own wash; the stack's background stays away
    // The library's search, as it stood when this page was last looked at. A hidden page does
    // not follow it: a search typed on Home rebuilds nothing on the Movies page behind it.
    property string query: ""
    Binding { target: root; property: "query"; value: libraryModel.searchQuery; when: root.visible; restoreMode: Binding.RestoreNone }
    readonly property bool searchActive: query.trim() !== ""
    readonly property string pageTitle: everything && !searchActive ? "Recently added" : ""
    // The featured title's picture is drawn by the frame, behind the glass, so the sidebar and
    // toolbar frost it. The page says which picture, how far it has scrolled and how much of
    // the toolbar's tint to keep.
    readonly property string backdropSource: heroShown && hero.backdrop ? String(hero.backdrop) : ""
    readonly property real backdropShift: scroller ? scroller.contentY : 0
    readonly property real toolbarTint: backdropSource !== "" ? 0.22 + 0.28 * Math.min(1, Math.max(0, backdropShift / 160)) : 0.50

    // ---- state ----
    readonly property var frame: stackView && stackView.frame !== undefined ? stackView.frame : null
    readonly property bool gridMode: searchActive || sectionFilter !== "all" || everything
    readonly property var gridModel: searchActive ? libraryModel.searchModel
                                    : sectionFilter === "movies" ? libraryModel.moviesModel()
                                    : sectionFilter === "series" ? libraryModel.seriesModel()
                                    : sectionFilter === "anime" ? libraryModel.animeModel()
                                    : libraryModel.allModel()
    readonly property int gridCount: gridModel ? gridModel.count : 0
    readonly property bool hasItems: libraryModel.count > 0
    // The server sends 200 titles at most. At 200 the counts are of the list, not of the library, and are not shown.
    readonly property bool cutShort: libraryModel.count >= 200
    // The featured title is the library's first: the one that changed most recently. It is read
    // again after every list, because the model says its count changed after each one.
    readonly property var hero: libraryModel.count > 0 ? libraryModel.get(0) : ({})
    readonly property bool heroShown: !gridMode && hasItems
    readonly property Item scroller: homeLoader.item
    readonly property string sectionWord: sectionFilter === "movies" ? "movies" : sectionFilter === "series" ? "TV shows" : sectionFilter === "anime" ? "anime" : "titles"

    property double fetchTicket: 0          // the library is on its way
    property bool fetchAgain: false         // asked again while it was on its way: ask once more when it is in
    property bool wasHidden: false
    property bool listed: false             // a list has arrived, or failed, at least once
    property string fetchError: ""
    property double scanTicket: 0
    property string scanError: ""
    property bool scanFoundNothing: false   // the last scan ran to its end and the library is still empty
    property bool scanAwaitsList: false     // a scan ran to its end; the list that follows says whether it found anything
    property double playTicket: 0
    property string playingId: ""           // the title playback is being started for
    // Which episode a series stopped in: asked of, and kept by, the frame's keeper of episode
    // names, so a Home built again knows them at once. A page with no such frame keeps its own.
    readonly property Item names: frame && frame.episodeNames ? frame.episodeNames : ownNames.item
    property int listSeen: 0                // the number of the newest library list this page was given; 0 before the first
    // "Loading" is said only until the page's first answer. After that a page with nothing on it
    // keeps its note while it asks again (the button shows busy), as a page with rows keeps its rows.
    readonly property bool loading: fetchTicket !== 0 && !hasItems && !listed
    readonly property bool scanning: scanTicket !== 0

    // ---- sizes: as many cards as fit, at about the design's size ----
    readonly property real contentW: Math.max(320, width - 2 * Tokens.margin)
    readonly property int stillsAcross: Math.max(2, Math.round(contentW / 229))
    readonly property real stillW: Math.floor((contentW - Tokens.gutter * (stillsAcross - 1)) / stillsAcross)
    readonly property int postersAcross: Math.max(3, Math.round(contentW / 143))
    readonly property real posterW: Math.floor((contentW - Tokens.gutter * (postersAcross - 1)) / postersAcross)
    readonly property real posterH: Math.round(posterW * 1.5)

    // ---- words ----
    function kindWord(type) {
        return type === "movie" ? "Movie" : type === "series" ? "TV show" : type === "anime" ? "Anime" : ""
    }
    function lengthWords(seconds) {
        var minutes = Math.round(seconds / 60)
        if (minutes < 1) return ""
        if (minutes < 60) return minutes + " min"
        var rest = minutes % 60
        return Math.floor(minutes / 60) + "h " + (rest < 10 ? "0" : "") + rest + "m"
    }
    // How much is left to watch, in seconds. From where playback stopped when the server said so
    // (for a series that is the episode it stopped in), else from the running time.
    function secondsLeft(resume, duration, progress, runtime) {
        if (resume > 0 && duration > resume) return duration - resume
        if (runtime > 0 && progress > 0 && progress < 1) return Math.round(runtime * (1 - progress))
        return 0
    }
    function leftWords(seconds) {
        if (seconds <= 0) return ""
        if (seconds < 45) return "Less than a minute left"
        return lengthWords(Math.max(60, seconds)) + " left"
    }
    function countWords(count, one, many) {
        return count === 1 ? "1 " + one : count + " " + many
    }
    function metaLine(item) {
        var parts = []
        var kind = kindWord(String(item.type || ""))
        if (kind !== "") parts.push(kind)
        if (item.year > 0) parts.push(String(item.year))
        var length = lengthWords(item.runtime || 0)
        if (length !== "") parts.push(length)
        var genres = item.genres || []
        if (genres.length > 0) parts.push(genres.slice(0, 3).join(", "))
        return parts.join("  ·  ")
    }

    // ---- what the frame, the tours and the cards call ----
    function setSearchQuery(query) {
        libraryModel.searchQuery = query
    }
    function openDetails(mediaId) {
        if (root.stackView && mediaId !== "") {
            root.stackView.push(root.detailsPage, { mediaId: mediaId, stackView: root.stackView })
        }
    }
    function openEverything() {
        if (root.stackView) {
            root.stackView.push(Qt.resolvedUrl("HomePage.qml"), {
                stackView: root.stackView, sectionFilter: "all", everything: true, detailsPage: root.detailsPage
            })
        }
    }
    function openSection(section) {
        if (root.frame && typeof root.frame.openLibraryList === "function") {
            root.frame.openLibraryList(section)
        }
    }
    // Asks for the library. One request at a time; its answer, good or bad, comes back to this page alone.
    // With nobody signed in nothing is asked and no ticket is taken; the page counts as not yet
    // shown again, so it asks the next time it comes into sight under a sign-in.
    function refresh() {
        if (String(apiClient.authToken || "") === "") {
            wasHidden = true
            return
        }
        if (fetchTicket !== 0) {
            fetchAgain = true               // the answer on its way may be from before what prompted this
            return
        }
        fetchAgain = false
        fetchTicket = apiClient.beginRequestTicket()
        apiClient.fetchLibrary()
        apiClient.endRequestTicket(fetchTicket)
        fetchWatch.restart()
    }
    function scan() {
        if (scanTicket !== 0) {
            return
        }
        scanError = ""
        scanFoundNothing = false
        scanAwaitsList = false
        scanTicket = apiClient.beginRequestTicket()
        apiClient.runScan(false)
        apiClient.endRequestTicket(scanTicket)
    }
    // Starts playback. The frame opens the player when the server answers; until then the button
    // that was pressed shows busy and no second start is sent.
    // episodeId: the episode the button's own words are about (the one a series stopped in). The
    // server is then asked for that episode, so what plays is what the card says. Without it
    // the server chooses, as it always has.
    function play(mediaId, episodeId) {
        if (playTicket !== 0 || mediaId === "") {
            return
        }
        playingId = mediaId
        notePlaying(mediaId, episodeId !== undefined ? String(episodeId) : "")
        playTicket = apiClient.beginRequestTicket()
        if (episodeId !== undefined && episodeId !== "") {
            apiClient.startEpisodePlayback(mediaId, episodeId)
        } else {
            apiClient.startPlayback(mediaId, "")
        }
        apiClient.endRequestTicket(playTicket)
        playWatch.restart()
    }
    // The server's answer to a start names no title, so the frame is told what this press
    // started, for the player's title. A page with no frame tells nobody.
    function notePlaying(mediaId, episodeId) {
        if (!frame || typeof frame.notePlaying !== "function") {
            return
        }
        var at = libraryModel.indexOfId(mediaId)
        var item = at >= 0 ? libraryModel.get(at) : ({})
        // The episode a series stopped in is the one the server is likely to choose.
        var lines = ({})
        var resumeId = String(item.resumeEpisodeId || "")
        var resumeWords = resumeId !== "" ? playerWords(episodeWords(resumeId, false)) : ""
        if (resumeWords !== "") {
            lines[resumeId] = resumeWords
        }
        frame.notePlaying({
            mediaId: mediaId,
            title: String(item.title || ""),
            year: Number(item.year) || 0,
            kind: String(item.type || ""),
            art: String(item.backdrop || "") !== "" ? String(item.backdrop) : String(item.poster || ""),
            episodeId: episodeId,
            line: episodeId !== "" ? playerWords(episodeWords(episodeId, false)) : "",
            lines: lines
        })
    }
    // The player's top writes " · " where a card writes two spaces before the episode's name.
    function playerWords(words) {
        return String(words || "").replace("  ", " · ")
    }
    // How much is left, as a card says it. For a series it is the episode it stopped in, and says so
    // unless the card names the episode (named).
    function cardLeftWords(type, resume, duration, progress, runtime, named) {
        var words = leftWords(secondsLeft(resume, duration, progress, runtime))
        return words !== "" && type !== "movie" && !named ? words + " in this episode" : words
    }
    // The episode a card stopped in, as the approved design writes it ("S2 · E4  The Night
    // Market"), or for a screen reader (spoken). "" while it is not known.
    function episodeWords(episodeId, spoken) {
        return names ? names.words(episodeId, spoken) : ""
    }
    // A card of this page wants an episode's name. A hidden page asks for nothing: its cards
    // ask again when it is shown.
    function wantEpisodeName(seasonId, episodeId) {
        if (visible && names && listSeen > 0) {
            names.want(seasonId, episodeId, listSeen)
        }
    }
    function askForEpisodeNames() {         // what the keeper does by itself when this turn of the event loop ends
        if (names) {
            names.ask()
        }
    }
    // Brings a row the keyboard has come to into the window.
    function reveal(row) {
        var page = root.scroller
        if (!page || !row) {
            return
        }
        var top = row.mapToItem(page.contentItem, 0, 0).y
        var most = Math.max(0, page.contentHeight - page.height)
        if (top - 16 < page.contentY) {
            page.contentY = Math.max(0, Math.min(most, top - 16))
        } else if (top + row.height + 16 > page.contentY + page.height) {
            page.contentY = Math.max(0, Math.min(most, top + row.height + 16 - page.height))
        }
    }

    // Shown again after being hidden, behind a title's page, the player or another place: what
    // it shows may be old (how much is left, what a scan found), so it asks.
    onVisibleChanged: {
        if (!visible) {
            wasHidden = true
        } else if (wasHidden) {
            wasHidden = false
            refresh()
        }
    }
    // A request that never answers must not hold the page. After this long the page stops
    // waiting: the library fetch counts as failed and can be tried again; a start that got no
    // answer frees the buttons. A late answer still fills the library; it is just no longer waited for.
    property int fetchPatience: 20000       // milliseconds
    property int playPatience: 60000        // a start can take a while when the server has to find the stream
    Timer {
        id: fetchWatch
        interval: root.fetchPatience
        onTriggered: {
            if (root.fetchTicket !== 0) {
                root.fetchTicket = 0
                root.listed = true
                root.fetchError = "The server is taking too long to answer."
                root.scanAwaitsList = false
                if (root.hasItems && root.visible && root.frame) {
                    root.frame.toast("Could not refresh your library", root.fetchError, { tone: "bad" })
                }
                if (root.fetchAgain) {
                    root.refresh()          // what was asked for meanwhile is still asked for
                }
            }
        }
    }
    Loader { id: ownNames; active: !(root.frame && root.frame.episodeNames); sourceComponent: EpisodeNames {} }
    Timer {
        id: playWatch
        interval: root.playPatience
        onTriggered: {
            root.playTicket = 0
            root.playingId = ""
        }
    }
    function firstFailure(result) {
        var failures = result && result.failures ? result.failures : []
        return failures.length > 0 ? String(failures[0].message || "") : ""
    }

    Component.onCompleted: {
        query = libraryModel.searchQuery
        // "See all" opens over a Home that has just been filled; it does not ask again.
        if (!everything) {
            refresh()
        } else {
            listed = true
        }
    }

    Connections {
        target: apiClient
        function onRequestFinished(ticket, ok, result) {
            if (ticket === root.fetchTicket) {
                fetchWatch.stop()
                root.fetchTicket = 0
                root.listed = true
                if (ok && root.names) {
                    root.listSeen = root.names.listArrived()
                }
                root.fetchError = ok || result.cancelled ? "" : (root.firstFailure(result) || "The server did not answer.")
                if (root.fetchError !== "" && root.hasItems && root.visible && root.frame) {
                    // the rows on screen are still good; say so quietly and leave them be
                    root.frame.toast("Could not refresh your library", root.fetchError, { tone: "bad" })
                }
                if (root.fetchAgain) {
                    root.refresh()
                } else if (root.scanAwaitsList) {
                    root.scanAwaitsList = false
                    root.scanFoundNothing = ok && !root.hasItems
                }
            } else if (ticket === root.scanTicket) {
                root.scanTicket = 0
                root.scanError = ok || result.cancelled ? "" : (root.firstFailure(result) || "The server did not answer.")
                if (ok && !result.cancelled) {
                    // The list that follows the scan decides. It is on its way, or will be asked for
                    // when this page is shown again; if it is already here, it has decided.
                    if (root.fetchTicket !== 0 || !root.visible) {
                        root.scanAwaitsList = true
                    } else {
                        root.scanFoundNothing = !root.hasItems
                    }
                }
            } else if (ticket === root.playTicket) {
                playWatch.stop()
                root.playTicket = 0
                root.playingId = ""
            }
        }
    }
    Connections {
        target: apiClient
        enabled: root.visible               // a hidden page leaves library events alone; it asks when it is shown again
        function onScanCompleted() {
            root.refresh()
        }
    }
    Connections {
        target: libraryModel
        // A list has arrived, through this page or another: an old failure of this page's no longer describes anything.
        function onCountChanged() {
            if (root.fetchTicket === 0) {
                root.fetchError = ""
            }
            if (libraryModel.count > 0) {
                root.scanFoundNothing = false       // there is something now: "found nothing" is over
            }
        }
    }

    // One rounded shape for every poster on the page, and one for the wide stills.
    ArtMask { id: posterMask; width: root.posterW; height: root.posterH }
    ArtMask { id: stillMask; width: root.stillW; height: Math.round(root.stillW * 9 / 16) }

    // ---- Home: the featured title, Continue watching and a row per kind ----
    Loader {
        id: homeLoader
        anchors.fill: parent
        active: root.sectionFilter === "all" && !root.everything
        visible: !root.gridMode && root.hasItems
        sourceComponent: Flickable {
            id: page
            objectName: "libraryScroller"
            contentWidth: width
            contentHeight: rows.y + rows.height + 48
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick

            Column {
                id: featured
                objectName: "hero"
                x: Tokens.margin
                // the buttons keep their place whatever the title's length: the column is set from its foot
                y: Math.max(8, 276 - height)
                width: Math.min(640, root.contentW)
                spacing: 0
                Txt {
                    objectName: "heroTitle"
                    width: parent.width
                    text: String(root.hero.title || "")
                    font.pixelSize: Tokens.fsHero; font.weight: Font.Bold; font.letterSpacing: -0.8
                    wrapMode: Text.WordWrap; maximumLineCount: 2; lineHeight: 1.04
                }
                Item { width: 1; height: 10 }
                Txt {
                    objectName: "heroMeta"
                    width: parent.width
                    visible: text !== ""
                    text: root.metaLine(root.hero)
                    font.pixelSize: Tokens.fsControl; color: Qt.rgba(1, 1, 1, 0.74)
                }
                Item { width: 1; height: 10 }
                Txt {
                    objectName: "heroOverview"
                    width: Math.min(520, parent.width)
                    visible: text !== ""
                    text: String(root.hero.overview || "")
                    wrapMode: Text.WordWrap; maximumLineCount: 3; lineHeight: 1.35
                    font.pixelSize: Tokens.fsBody; color: Qt.rgba(1, 1, 1, 0.86)
                }
                Item { width: 1; height: 18 }
                Row {
                    spacing: 10
                    Btn {
                        objectName: "heroPlay"
                        readonly property int toGo: root.secondsLeft(root.hero.resumeSeconds || 0, root.hero.durationSeconds || 0, 0, 0)
                        // the server picks up where you stopped once you are half a minute in
                        readonly property bool resumes: (root.hero.resumeSeconds || 0) >= 30 && toGo > 0
                        variant: "primary"; size: "large"; icon: "play"; glow: true
                        text: resumes ? "Resume" : "Play"
                        detail: resumes ? root.leftWords(toGo) : ""
                        width: Math.max(128, implicitWidth)
                        busy: root.playingId !== "" && root.playingId === String(root.hero.mediaId || "")
                        // "Resume" and its time left are about the episode a series stopped in: that one plays
                        onClicked: root.play(String(root.hero.mediaId || ""), resumes ? String(root.hero.resumeEpisodeId || "") : "")
                        onActiveFocusChanged: if (activeFocus) page.contentY = 0
                    }
                    Btn {
                        objectName: "heroMore"
                        variant: "secondary"; size: "large"; icon: "info"; text: "More info"; onArt: true
                        onClicked: root.openDetails(String(root.hero.mediaId || ""))
                        onActiveFocusChanged: if (activeFocus) page.contentY = 0
                    }
                }
            }

            Column {
                id: rows
                y: 316
                width: page.width
                spacing: 30

                Shelf {
                    id: continueRow
                    objectName: "shelf_continue"
                    width: parent.width
                    visible: count > 0
                    title: "Continue watching"
                    model: libraryModel.continueWatchingModel()
                    cardWidth: root.stillW
                    rowHeight: Math.round(root.stillW * 9 / 16) + 44
                    onOpened: function(card) { root.openDetails(card.mediaId) }
                    onPlayed: function(card) { root.play(card.mediaId, card.resumeEpisodeId) }
                    onReached: root.reveal(continueRow)
                    delegate: ContinueCard {
                        required mediaId
                        required title
                        required progress
                        required property int year
                        required property string type
                        required property string backdrop
                        required property string poster
                        required property int resumeSeconds
                        required property int durationSeconds
                        required property int runtime
                        required property string resumeEpisodeId
                        required property string resumeSeasonId
                        // The episode it stopped in, once the page knows its number and name.
                        readonly property bool ofEpisode: type !== "movie" && resumeEpisodeId !== ""
                        readonly property int namesRev: root.names ? root.names.rev : 0
                        readonly property string episode: namesRev >= 0 && ofEpisode ? root.episodeWords(resumeEpisodeId, false) : ""
                        readonly property string whatItIs: (year > 0 ? year + " · " : "") + root.kindWord(type)
                        // Asked for once the page has its library list: when the card is made, when it comes to
                        // name another episode, and with each newer list (a season that failed is tried again).
                        readonly property string wanted: ofEpisode && root.visible && root.listSeen > 0 ? resumeSeasonId + " " + resumeEpisodeId + " " + root.listSeen : ""
                        onWantedChanged: if (wanted !== "") root.wantEpisodeName(resumeSeasonId, resumeEpisodeId)
                        Component.onCompleted: if (wanted !== "") root.wantEpisodeName(resumeSeasonId, resumeEpisodeId)
                        cardW: root.stillW
                        mask: stillMask
                        source: backdrop !== "" ? backdrop : poster
                        timeLeft: root.cardLeftWords(type, resumeSeconds, durationSeconds, progress, runtime, episode !== "")
                        sub: episode !== "" ? episode : whatItIs
                        spoken: [title,
                                 episode !== "" ? root.episodeWords(resumeEpisodeId, true) : whatItIs.replace(" · ", ", "),
                                 timeLeft].filter(function(part) { return part !== "" }).join(", ")
                        focused: ListView.isCurrentItem && ListView.view.activeFocus
                        busy: root.playingId !== "" && root.playingId === mediaId
                        onClicked: root.openDetails(mediaId)
                        // the card's words are about one episode: Play plays that one
                        onPlayClicked: root.play(mediaId, resumeEpisodeId)
                    }
                }
                Shelf {
                    id: recentRow
                    objectName: "shelf_recent"
                    width: parent.width
                    visible: count > 0
                    title: "Recently added"
                    link: "See all"
                    mixed: true
                    model: libraryModel.allModel()
                    cardWidth: root.posterW
                    rowHeight: root.posterH + 44
                    onLinkClicked: root.openEverything()
                    onOpened: function(card) { root.openDetails(card.mediaId) }
                    onPlayed: function(card) { root.play(card.mediaId) }
                    onReached: root.reveal(recentRow)
                    delegate: posterDelegate
                }
                Shelf {
                    id: moviesRow
                    objectName: "shelf_movies"
                    width: parent.width
                    visible: count > 0
                    title: "Movies"
                    detail: root.cutShort ? "" : root.countWords(count, "title", "titles")
                    link: "See all"
                    model: libraryModel.moviesModel()
                    cardWidth: root.posterW
                    rowHeight: root.posterH + 44
                    onLinkClicked: root.openSection("movies")
                    onOpened: function(card) { root.openDetails(card.mediaId) }
                    onPlayed: function(card) { root.play(card.mediaId) }
                    onReached: root.reveal(moviesRow)
                    delegate: posterDelegate
                }
                Shelf {
                    id: seriesRow
                    objectName: "shelf_series"
                    width: parent.width
                    visible: count > 0
                    title: "TV Shows"
                    detail: root.cutShort ? "" : root.countWords(count, "title", "titles")
                    link: "See all"
                    model: libraryModel.seriesModel()
                    cardWidth: root.posterW
                    rowHeight: root.posterH + 44
                    onLinkClicked: root.openSection("series")
                    onOpened: function(card) { root.openDetails(card.mediaId) }
                    onPlayed: function(card) { root.play(card.mediaId) }
                    onReached: root.reveal(seriesRow)
                    delegate: posterDelegate
                }
                Shelf {
                    id: animeRow
                    objectName: "shelf_anime"
                    width: parent.width
                    visible: count > 0
                    title: "Anime"
                    detail: root.cutShort ? "" : root.countWords(count, "title", "titles")
                    link: "See all"
                    model: libraryModel.animeModel()
                    cardWidth: root.posterW
                    rowHeight: root.posterH + 44
                    onLinkClicked: root.openSection("anime")
                    onOpened: function(card) { root.openDetails(card.mediaId) }
                    onPlayed: function(card) { root.play(card.mediaId) }
                    onReached: root.reveal(animeRow)
                    delegate: posterDelegate
                }
            }
        }
    }

    Component {
        id: posterDelegate
        PosterCard {
            required mediaId
            required title
            required year
            required property string type
            required property string poster
            required progress
            posterW: root.posterW
            mask: posterMask
            source: poster
            // "Recently added" holds every kind, so its cards say which; a row of one kind does not repeat its title
            kindLabel: ListView.view && ListView.view.mixed ? root.kindWord(type) : ""
            focused: ListView.isCurrentItem && ListView.view.activeFocus
            busy: root.playingId !== "" && root.playingId === mediaId
            onClicked: root.openDetails(mediaId)
            onPlayClicked: root.play(mediaId)
        }
    }

    // ---- Movies, TV Shows, Anime, "See all" and search: a grid ----
    Loader {
        id: gridLoader
        anchors.fill: parent
        active: root.gridMode              // built for a section or a search, and gone when Home's rows are back
        visible: root.gridCount > 0
        sourceComponent: GridView {
            id: grid
            objectName: "libraryGrid"
            model: root.gridModel
            cellWidth: root.posterW + Tokens.gutter
            cellHeight: root.posterH + 44 + 22
            leftMargin: Tokens.margin; rightMargin: Tokens.margin - Tokens.gutter
            topMargin: 22; bottomMargin: 32
            boundsBehavior: Flickable.StopAtBounds
            cacheBuffer: Math.round(cellHeight * 2)
            activeFocusOnTab: true
            keyNavigationEnabled: true
            // The grid follows the card the keyboard is on, and only then: a refetch that takes
            // the first card away must not scroll a page someone is reading.
            currentIndex: -1
            highlightFollowsCurrentItem: activeFocus
            onActiveFocusChanged: if (activeFocus && currentIndex < 0 && count > 0) currentIndex = Math.max(0, indexAt(contentX + leftMargin + 4, contentY + 60))
            Keys.onReturnPressed: if (currentItem) root.openDetails(currentItem.mediaId)
            Keys.onEnterPressed: if (currentItem) root.openDetails(currentItem.mediaId)
            Keys.onSpacePressed: if (currentItem) root.play(currentItem.mediaId)
            header: Item {
                width: root.contentW
                height: 40
                SectionHeader {
                    objectName: "gridHeader"
                    width: root.contentW
                    small: !root.searchActive
                    title: root.searchActive ? "Results for “" + root.query.trim() + "”"
                                             : root.cutShort && root.everything ? "The 200 most recent"
                                             : root.countWords(root.gridCount, "title", "titles")
                    // 200 is all the server sends, across every kind: on a section the count is of
                    // what is here, and the line beside it says there may be more
                    detail: root.searchActive ? root.countWords(root.gridCount, "match", "matches")
                                              : root.cutShort && root.everything ? "The server lists no more than 200 at a time"
                                              : root.cutShort ? "Among the 200 most recent of your library" : "Recently added first"
                }
            }
            delegate: PosterCard {
                required mediaId
                required title
                required year
                required property string type
                required property string poster
                required progress
                posterW: root.posterW
                mask: posterMask
                source: poster
                // a search runs across the whole library, so its cards say what each one is
                kindLabel: root.searchActive || root.everything ? root.kindWord(type) : ""
                focused: GridView.isCurrentItem && GridView.view.activeFocus
                busy: root.playingId !== "" && root.playingId === mediaId
                onClicked: root.openDetails(mediaId)
                onPlayClicked: root.play(mediaId)
            }
        }
    }

    // ---- nothing to show: say why, and offer the one thing that helps ----
    Column {
        id: note
        objectName: "libraryNote"
        readonly property string kind: root.loading ? "loading"
                                     : root.fetchError !== "" && !root.hasItems ? "failed"
                                     : root.searchActive ? (root.gridCount === 0 ? "no-matches" : "")
                                     : !root.listed ? ""
                                     : !root.hasItems && root.sectionFilter === "all" ? "empty"
                                     : root.gridMode && root.gridCount === 0 ? "empty-section"
                                     : ""
        visible: kind !== ""
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -24
        width: Math.min(440, root.contentW)
        spacing: 0
        Spinner {
            visible: note.kind === "loading"; running: visible
            anchors.horizontalCenter: parent.horizontalCenter; size: 22; color: Tokens.text2
        }
        Item { visible: note.kind === "loading"; width: 1; height: 14 }
        Txt {
            objectName: "libraryNoteTitle"
            width: parent.width; horizontalAlignment: Text.AlignHCenter
            font.pixelSize: note.kind === "loading" ? Tokens.fsBody : Tokens.fsTitle3
            font.weight: note.kind === "loading" ? Font.Normal : Font.Bold
            color: note.kind === "loading" ? Tokens.text2 : Tokens.text
            text: note.kind === "loading" ? "Loading your library"
                : note.kind === "no-matches" ? "No matches"
                : note.kind === "failed" ? "Could not load your library"
                : note.kind === "empty" ? "Welcome to Elixir"
                : note.kind === "empty-section" ? "No " + root.sectionWord + " yet"
                : ""
        }
        Item { visible: noteText.visible; width: 1; height: 8 }
        Txt {
            id: noteText
            objectName: "libraryNoteText"
            visible: text !== ""
            width: parent.width; horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap; maximumLineCount: 4; lineHeight: 1.35
            font.pixelSize: Tokens.fsBody; color: Tokens.text2
            text: note.kind === "no-matches" ? "Nothing in your library has that in its title or description."
                : note.kind === "failed" ? root.fetchError
                : note.kind === "empty" ? "Scan your library folders, or use Find & Add to get something to watch."
                : note.kind === "empty-section" ? "They show up here once your library has some."
                : ""
        }
        Item { visible: noteButton.visible; width: 1; height: 18 }
        Btn {
            id: noteButton
            objectName: "libraryNoteButton"
            visible: note.kind === "failed" || note.kind === "empty"
            anchors.horizontalCenter: parent.horizontalCenter
            variant: "primary"
            icon: note.kind === "failed" ? "refresh" : ""
            text: note.kind === "failed" ? "Try again" : root.scanning ? "Scanning" : "Scan library"
            busy: note.kind === "failed" ? root.fetchTicket !== 0 : root.scanning
            onClicked: note.kind === "failed" ? root.refresh() : root.scan()
        }
        Item { visible: scanEmpty.visible; width: 1; height: 12 }
        Txt {
            id: scanEmpty
            objectName: "libraryScanEmpty"
            visible: note.kind === "empty" && root.scanFoundNothing && !root.scanning
            width: parent.width; horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap; maximumLineCount: 2
            text: "The scan finished and found nothing. Check the folders the server is set to look in."
            color: Tokens.text2; font.pixelSize: Tokens.fsSmall
        }
        Item { visible: scanFailed.visible; width: 1; height: 12 }
        Row {
            id: scanFailed
            objectName: "libraryScanError"
            visible: note.kind === "empty" && root.scanError !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6
            Icon { name: "warning"; size: 13; color: Tokens.redText; strokeWidth: 2.0; anchors.verticalCenter: parent.verticalCenter }
            Txt {
                width: Math.min(implicitWidth, note.width - 24)
                text: "The scan did not finish: " + root.scanError
                color: Tokens.redText; font.pixelSize: Tokens.fsSmall
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
}
