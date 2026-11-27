import QtQuick
import "Plain.js" as Plain

// One thing the person asked for, and how it went.
//
//     Ask { id: saving; failWords: "Could not save." }
//     Toggle { checked: store.on; busy: saving.busy; onAsked: function(wanted) { saving.run(function() { apiClient.setThing(wanted) }) } }
//
// run() puts the calls it is given inside one request ticket, so the answer belongs to this
// press and to nothing else. While the answer is on its way `busy` is true and a second run()
// does nothing. `slow` turns true after 150 ms: time to show a spinner. Then either `done` is
// true for a moment (show a tick, or "Saved"), or `error` holds what went wrong: `failWords`,
// then the reason. The reason is in the app's words when the server did not answer, or the
// person is signed out or not allowed; anything else is given as the server's own words, in
// quotation marks. retry() sends the same again.
//
// Some calls go on to fetch a list by themselves once the change is made. When the change
// worked and only that fetch failed, the press still worked: `done` is true, and `stale` says
// that what is shown may be out of date.
//
// Things a server or a screen can do that the plain case does not cover:
//   A good answer that says the thing was not done (a switch the server refused, reported
//   inside a reply that itself went well). Give `judge` a function that reads the result and
//   returns what to say, or "" when it really worked.
//   Words of the server's own that no person should be shown. Give `explain` a function that
//   turns a failed result into plain words; "" leaves the usual words.
//   A change that must not simply be sent again: one that asks the person first, or that has
//   to wait its turn behind another. Give `retryVia` a function for "Try again" to call in
//   place of sending the same again, or set `canRetry` to false to offer no "Try again".
//   A call whose own answer is told by a signal before its ticket ends, because the client
//   goes on to fetch lists under the same ticket. release() ends the press at that signal.
//
// A request that can take long sets `patience`. When that time is up the answer is still waited
// for and the control stays busy, since asking again would start the work twice; `waiting`
// turns true so the row can say `stillGoing`. After `limit` the wait is given up for good.
Item {
    id: root
    visible: false
    property double ticket: 0
    readonly property bool busy: ticket !== 0
    property bool slow: false
    property bool done: false
    property string error: ""
    property string failWords: "That did not work."
    property int patience: 0               // milliseconds before `waiting`; 0 never says so
    property string stillGoing: "This is taking a while. It is still going."
    property bool waiting: false           // patience ran out; the answer is still waited for
    property int limit: 600000             // milliseconds before giving up for good; 0 never gives up
    property string gaveUpWords: "No answer came. Check whether it happened before you try again."
    property int doneFor: 2200             // how long `done` stays true
    property var again: null
    property var judge: null
    property var explain: null
    property var retryVia: null
    property bool canRetry: true
    property bool stale: false             // it worked, but a list fetched afterwards did not arrive
    readonly property bool offersRetry: canRetry && (typeof retryVia === "function" || again !== null)
    signal finished(bool ok, var result)

    function run(send) {
        if (busy || typeof send !== "function") {
            return false
        }
        error = ""
        done = false
        stale = false
        waiting = false
        again = send
        var opened = apiClient.beginRequestTicket()
        ticket = opened
        send()
        apiClient.endRequestTicket(opened)
        slowTimer.restart()
        if (patience > 0) {
            patienceTimer.restart()
        }
        if (limit > 0) {
            limitTimer.restart()
        }
        return true
    }

    // For whoever owns the Ask and learns the outcome some other way (a second step, a state
    // read afterwards): says it worked, or that it did not and why.
    function succeed() {
        error = ""
        done = true
        doneTimer.restart()
    }
    function fail(words) {
        doneTimer.stop()
        done = false
        error = String(words || failWords)
    }

    // For an owner that hears from elsewhere that the server has answered the press itself,
    // while the ticket still waits for lists the client fetches by itself afterwards: the press
    // is over now and it worked. Busy ends, `done` is true for a moment, and nothing more is
    // said here when the ticket ends. Returns the ticket, for an owner that wants to know how
    // those lists went, or 0 when nothing was out.
    function release() {
        if (ticket === 0) {
            return 0
        }
        var released = ticket
        slowTimer.stop()
        patienceTimer.stop()
        limitTimer.stop()
        ticket = 0
        slow = false
        waiting = false
        succeed()
        return released
    }

    function retry() {
        if (!canRetry) {
            return false
        }
        if (typeof retryVia === "function") {
            return retryVia() !== false
        }
        return again ? run(again) : false
    }

    // Forgets the last result: a row that shows "Saved" or an error goes quiet again.
    function clear() {
        error = ""
        done = false
        stale = false
        doneTimer.stop()
    }

    // What to say about a ticket that did not work.
    function words(result) {
        if (result && result.cancelled === true) {
            return ""                           // signed out or changed server under way: nothing to report
        }
        if (typeof explain === "function") {
            var plain = String(explain(result) || "")
            if (plain !== "") {
                return plain
            }
        }
        var why = Plain.reason(Plain.firstMessage(result))
        return why === "" ? failWords : failWords + " " + why
    }

    Timer { id: slowTimer; interval: 150; onTriggered: if (root.busy) root.slow = true }
    Timer { id: doneTimer; interval: root.doneFor; onTriggered: root.done = false }
    Timer { id: patienceTimer; interval: Math.max(1, root.patience); onTriggered: if (root.busy) root.waiting = true }
    Timer {
        id: limitTimer
        interval: Math.max(1, root.limit)
        onTriggered: {
            if (!root.busy) {
                return
            }
            // The answer is no longer waited for. `waiting: true` in the result tells an owner
            // that this is not the server's answer, and that the work may still be going on.
            root.ticket = 0
            root.slow = false
            root.waiting = false
            root.error = root.gaveUpWords
            root.finished(false, ({ ticket: 0, ok: false, waiting: true, gaveUp: true, failures: [] }))
        }
    }
    Connections {
        target: apiClient
        function onRequestFinished(finished, ok, result) {
            if (root.ticket === 0 || finished !== root.ticket) {
                return
            }
            slowTimer.stop()
            patienceTimer.stop()
            limitTimer.stop()
            root.ticket = 0
            root.slow = false
            root.waiting = false
            // The request itself worked when the ticket did, or when only what the client
            // fetched by itself afterwards failed.
            var sent = ok || Plain.onlyFollowUps(result)
            var refusal = sent && typeof root.judge === "function" ? String(root.judge(result) || "") : ""
            var worked = sent && refusal === ""
            if (worked) {
                root.stale = !ok
                root.done = true
                doneTimer.restart()
            } else {
                root.error = refusal !== "" ? refusal : root.words(result)
            }
            root.finished(worked, result)
        }
    }
}
