import QtQuick

// Which episode a series stopped in, by number and name. The library list names the episode and
// its season by id only; the season's own list of episodes has the rest. Whoever shows a series
// in progress asks here: one quiet request per season (apiClient.fetchEpisodeNames), and what
// comes back is kept, so an episode whose name is known is never asked about again. The frame
// keeps one of these for all its pages; a page with no frame around it makes its own.
//
// A failure is said nowhere: words() goes on giving "" and the card keeps the words it had. A
// season that did not answer, whose list did not hold the episode, or whose episode has no name
// yet, is asked again only when the page that wants it has been given a newer library list:
// want() takes the number of that list (listArrived() hands them out), and a season is asked at
// most once per list. One request per season at a time, however long the answer takes.
Item {
    id: root
    visible: false
    property var names: ({})                // episode id -> { season, episode, absolute, title }
    property int rev: 0                     // goes up when names arrive or are forgotten: read words() again
    property var asked: ({})                // season id -> { ticket (0 once answered), list (the list it was asked for) }
    property var tickets: ({})              // ticket -> season id
    property var wanted: ({})               // episode id -> { season, list }, until this turn of the event loop ends
    property int lists: 0                   // the number of the newest library list a page has reported

    function known(episodeId) {
        return episodeId !== "" && names[episodeId] !== undefined
    }
    // The episode as the approved design writes it: "S2 · E4  The Night Market", "S2 · E4" when
    // it has no name, "Special · E2" for a season numbered 0. An episode with no number in its
    // season goes by its running number alone ("E25  Finale"), since that number is not the
    // season's. "" while the episode is not known.
    // spoken: the same for a screen reader, "Season 2, Episode 4, The Night Market".
    function words(episodeId, spoken) {
        var one = episodeId !== "" ? names[episodeId] : undefined
        if (!one) return ""
        var inSeason = one.episode > 0
        var number = inSeason ? one.episode : one.absolute
        var season = !inSeason && number > 0 ? "" : one.season > 0 ? (spoken ? "Season " : "S") + one.season : "Special"
        if (spoken) {
            var parts = []
            if (season !== "") parts.push(season)
            if (number > 0) parts.push("Episode " + number)
            if (one.title !== "") parts.push(one.title)
            return parts.join(", ")
        }
        var head = season + (season !== "" && number > 0 ? " · " : "") + (number > 0 ? "E" + number : "")
        return one.title !== "" ? head + "  " + one.title : head
    }
    // Nothing more to ask about: the episode is known and has a name.
    function settled(episodeId) {
        var one = names[episodeId]
        return one !== undefined && one.title !== ""
    }
    // Someone wants an episode's name, having been given library list number 'list'. The asking
    // waits for the end of this turn of the event loop: a library row tells its card the new
    // episode and the new season one after the other, and the pair in between must never be
    // asked for.
    function want(seasonId, episodeId, list) {
        if (seasonId === "" || episodeId === "" || settled(episodeId)) {
            return
        }
        wanted[episodeId] = { season: seasonId, list: list }
        soon.start()
    }
    // With nobody signed in nothing is sent, and what was wanted is dropped: a page in sight
    // wants it again when it is given a list under a sign-in.
    function ask() {
        var now = wanted
        wanted = ({})
        soon.stop()
        if (String(apiClient.authToken || "") === "") {
            return
        }
        for (var episodeId in now) {
            var seasonId = now[episodeId].season
            if (settled(episodeId)) {
                continue
            }
            var before = asked[seasonId]
            if (before !== undefined && (before.ticket !== 0 || before.list === now[episodeId].list)) {
                continue                    // on its way, or already asked for this list
            }
            var ticket = apiClient.beginRequestTicket()
            asked[seasonId] = { ticket: ticket, list: now[episodeId].list }
            tickets[ticket] = seasonId
            apiClient.fetchEpisodeNames(seasonId)
            apiClient.endRequestTicket(ticket)
        }
    }
    // A page was given a library list: this is its number, to hand to want().
    function listArrived() {
        lists += 1
        return lists
    }
    // Signed out, or another server: nothing of the old one is kept. An answer still on its way
    // finds no season waiting for it and is dropped.
    function forget() {
        names = ({})
        asked = ({})
        tickets = ({})
        wanted = ({})
        soon.stop()
        rev += 1
    }

    Timer { id: soon; interval: 0; onTriggered: root.ask() }
    Connections {
        target: apiClient
        function onRequestFinished(ticket, ok, result) {
            var seasonId = root.tickets[ticket]
            if (seasonId === undefined) {
                return
            }
            // Good or bad, the season is no longer being waited for.
            delete root.tickets[ticket]
            if (root.asked[seasonId] !== undefined && root.asked[seasonId].ticket === ticket) {
                root.asked[seasonId].ticket = 0
            }
        }
        function onEpisodeNamesReceived(seasonId, episodes) {
            if (root.asked[seasonId] === undefined) {
                return                      // asked by another keeper of names
            }
            for (var i = 0; i < episodes.length; ++i) {
                var one = episodes[i]
                root.names[String(one.id)] = {
                    season: Number(one.season) || 0, episode: Number(one.episode) || 0,
                    absolute: Number(one.absolute) || 0, title: String(one.title || "")
                }
            }
            root.rev += 1
        }
    }
}
