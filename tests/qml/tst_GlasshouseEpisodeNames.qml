import QtQuick
import QtTest
import "../../src/qml/glasshouse" as Glasshouse

// The keeper of episode names of the Glasshouse look, alone: what it asks of the client and
// when. How the pages use it is tested with them (tst_GlasshouseHome.qml and the Details tests).
TestCase {
    id: testCase
    name: "GlasshouseEpisodeNames"
    when: windowShown

    QtObject {
        id: apiClient
        property string authToken: "token"
        signal requestFinished(double ticket, bool ok, var result)
        signal episodeNamesReceived(string seasonId, var episodes)
        property double lastTicket: 0
        property double openTicket: 0           // the ticket begun and not yet ended
        property int nameFetches: 0
        property int outsideTickets: 0          // asks made with no ticket open
        property var asked: []                  // the seasons asked for, in order
        function beginRequestTicket() { lastTicket += 1; openTicket = lastTicket; return lastTicket }
        function endRequestTicket(ticket) { if (ticket === openTicket) openTicket = 0 }
        function fetchEpisodeNames(seasonId) {
            nameFetches += 1
            asked = asked.concat([seasonId])
            if (openTicket === 0) outsideTickets += 1
        }
    }

    Component { id: keeperComponent; Glasshouse.EpisodeNames {} }

    function init() {
        apiClient.authToken = "token"
        apiClient.nameFetches = 0
        apiClient.outsideTickets = 0
        apiClient.openTicket = 0
        apiClient.asked = []
    }

    function makeKeeper() {
        var keeper = createTemporaryObject(keeperComponent, testCase)
        verify(keeper !== null)
        return keeper
    }

    // Nobody is signed in: nothing is sent, and what was wanted is dropped, not kept for later.
    // Signed in again, it asks as before, inside a ticket.
    function test_asked_while_nobody_is_signed_in_it_sends_nothing_and_keeps_nothing() {
        var keeper = makeKeeper()
        apiClient.authToken = ""
        keeper.want("season-2", "ep-24", 1)
        keeper.ask()
        compare(apiClient.nameFetches, 0, "episode names were asked for with nobody signed in")
        compare(Object.keys(keeper.wanted).length, 0)
        compare(Object.keys(keeper.asked).length, 0)
        compare(Object.keys(keeper.tickets).length, 0)

        // by itself, when the turn of the event loop ends: the same
        keeper.want("season-3", "ep-31", 1)
        wait(30)
        compare(apiClient.nameFetches, 0)
        compare(Object.keys(keeper.wanted).length, 0)

        apiClient.authToken = "token"
        keeper.ask()
        compare(apiClient.nameFetches, 0)                   // nothing left over to send now

        keeper.want("season-2", "ep-24", 1)
        keeper.ask()
        compare(apiClient.nameFetches, 1)
        compare(apiClient.asked, ["season-2"])
        compare(apiClient.outsideTickets, 0)
        compare(Object.keys(keeper.tickets).length, 1)
    }

    // Signed in, it asks once per season and per list, by itself when the turn of the event
    // loop ends.
    function test_signed_in_it_asks_by_itself_once_per_season() {
        var keeper = makeKeeper()
        keeper.want("season-2", "ep-24", 1)
        keeper.want("season-2", "ep-25", 1)
        keeper.want("season-3", "ep-31", 1)
        tryCompare(apiClient, "nameFetches", 2)
        compare(apiClient.outsideTickets, 0)
        keeper.want("season-2", "ep-24", 1)                 // on its way: not again
        keeper.ask()
        compare(apiClient.nameFetches, 2)
    }
}
