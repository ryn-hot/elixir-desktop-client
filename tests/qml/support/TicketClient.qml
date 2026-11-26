import QtQuick

// A stand-in for apiClient in the tests of the rebuilt screens. It gives out request tickets
// the way the real client does, keeps a note of every call a screen makes, and answers a ticket
// only when the test says so.
//
//     Support.TicketClient {
//         id: apiClient
//         property var things: []
//         function fetchThings() { note("fetchThings", []) }
//     }
//     ...
//     compare(apiClient.sent("fetchThings"), 1)
//     apiClient.answer()                       // the oldest ticket still waiting worked
//     apiClient.answer("The server said no.")  // ...or it failed, with the server's words
//
// As with the real client, a ticket's answer never arrives from inside the call that began it:
// a ticket under which nothing was sent is answered "not sent" a turn of the event loop later.
QtObject {
    id: root
    // what every rebuilt screen reads
    property string authToken: "token"
    property bool hasRefreshToken: false
    property bool refreshInFlight: false
    property string baseUrl: "http://192.168.1.20:44301"
    property string activeProfileName: "Sam"
    property string homeRole: "owner"
    property var capabilities: ["settings_view", "settings_manage", "library_scan", "live_manage", "secrets_manage"]
    signal requestFinished(double ticket, bool ok, var result)
    signal requestFailed(string endpoint, string error)
    signal sessionStateChanged()
    // The real client tells of a change of role or rights through sessionStateChanged.
    onHomeRoleChanged: sessionStateChanged()
    onCapabilitiesChanged: sessionStateChanged()
    onActiveProfileNameChanged: sessionStateChanged()

    property double lastTicket: 0
    property double openTicket: 0              // the ticket begun and not yet ended
    property var waiting: []                   // tickets with calls under them, not yet answered; oldest first
    property var calls: []                     // { name, args, ticket }, in the order they were made
    property int outsideTickets: 0             // calls made with no ticket open

    function beginRequestTicket() {
        lastTicket += 1
        openTicket = lastTicket
        return lastTicket
    }
    function endRequestTicket(ticket) {
        if (ticket === openTicket) {
            openTicket = 0
        }
        if (waiting.indexOf(ticket) < 0) {
            // nothing was sent under it
            Qt.callLater(function() {
                root.requestFinished(ticket, false, { ticket: ticket, ok: false, requests: 0, failed: 0, failures: [], cancelled: false, notSent: true })
            })
        }
    }
    // A stand-in call notes itself with this.
    function note(name, args) {
        var all = calls.slice()
        all.push({ name: name, args: args || [], ticket: openTicket })
        calls = all
        if (openTicket === 0) {
            outsideTickets += 1
        } else if (waiting.indexOf(openTicket) < 0) {
            var held = waiting.slice()
            held.push(openTicket)
            waiting = held
        }
    }
    function sent(name) {
        var count = 0
        for (var i = 0; i < calls.length; ++i) {
            if (calls[i].name === name) {
                count += 1
            }
        }
        return count
    }
    function last(name) {
        for (var i = calls.length - 1; i >= 0; --i) {
            if (calls[i].name === name) {
                return calls[i]
            }
        }
        return null
    }
    function forget() {
        calls = []
        waiting = []
        outsideTickets = 0
    }
    // Answers a waiting ticket: the oldest, or the one named. With no message it worked; with
    // one it failed, and the message is the server's words. Returns the ticket answered, 0 if
    // none was waiting. `followUp` true says the request itself worked and the failure is of a
    // list the real client fetches by itself afterwards, under the same ticket (a changed
    // download kind, a source switched, a video stopped all do this).
    function answer(message, ticket, endpoint, followUp) {
        var which = ticket !== undefined && ticket !== null ? ticket : (waiting.length > 0 ? waiting[0] : 0)
        if (which === 0 || waiting.indexOf(which) < 0) {
            return 0
        }
        waiting = waiting.filter(function(one) { return one !== which })
        var requests = 0
        for (var i = 0; i < calls.length; ++i) {
            if (calls[i].ticket === which) {
                requests += 1
            }
        }
        var ok = message === undefined || message === null
        requestFinished(which, ok, {
            ticket: which, ok: ok, requests: requests, failed: ok ? 0 : 1, cancelled: false, notSent: false,
            failures: ok ? [] : [{ endpoint: endpoint || "", message: String(message), followUp: followUp === true }]
        })
        return which
    }
    // The ticket a call went out under.
    function ticketOf(name) {
        var call = last(name)
        return call ? call.ticket : 0
    }
}
