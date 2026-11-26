import QtQuick

// Lets go of a request for a list or a state that never answers.
//
// The app's requests have no time limit of their own. Without this, a first look that the
// server never answers would say "Checking…" for ever, and every later look would wait behind
// it: a store sends one such request at a time. A store hands its ticket to a watch; if the
// ticket is still the same when the limit passes, `gaveUp` says so, and the store forgets the
// ticket and says the server did not answer. An answer that still comes later is no longer the
// store's own request, and is taken or left like any other news from the client.
Timer {
    id: root
    property double ticket: 0               // the request waited for; 0 when there is none
    property int limit: 60000
    // What a store gives as the failure's message: Plain.reason() turns it into
    // "The server did not answer."
    readonly property string said: "The request timed out."
    signal gaveUp(double ticket)

    interval: Math.max(1, limit)
    repeat: false
    running: false
    onTicketChanged: {
        if (ticket !== 0) {
            restart()                       // a new request has the whole limit
        } else {
            stop()
        }
    }
    onLimitChanged: if (ticket !== 0) restart()
    onTriggered: {
        var waitedFor = ticket
        if (waitedFor !== 0) {
            gaveUp(waitedFor)
        }
    }
}
