import QtQuick
import QtTest
import "../../src/qml/glasshouse/live" as Live

// The words of Live TV and of one programme (glasshouse/live/LiveText.qml). What matters: every
// failure the app can be handed turns into one plain sentence, with whether trying again can help,
// whether an add-on's account is wanted and the tone; a code the app does not know says so plainly
// and follows the failure's own retry flag; every line of time reads right against a clock the
// test sets (built in the computer's own zone, so it holds in any zone); a time that is not there
// is -1, never NaN; the key a card is kept by ignores the sealed key that changes at every read;
// an add-on without a name still reads as a sentence; and none of the words a person must not see
// is ever given by the app itself.
TestCase {
    id: testCase
    name: "GlasshouseLiveText"
    when: windowShown

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component { id: textComponent; Live.LiveText {} }

    property var text: null

    function init() {
        text = createTemporaryObject(textComponent, host)
        verify(text !== null)
    }

    // ---- what the client hands over ----

    // A failure map as the client's C++ hands it: a write into it is lost, so it is frozen here.
    function failure(code, fields) {
        var out = { code: code, message: "The Live request could not be completed.", retryable: false }
        for (var key in fields) {
            out[key] = fields[key]
        }
        return Object.freeze(out)
    }
    // A list made as the client's C++ makes one: it works as a list and `instanceof Array` is
    // true, but the engine's own "is this an array" question answers false for it.
    function cppList(values) {
        var out = Object.create(Array.prototype)
        for (var i = 0; i < values.length; ++i) {
            Object.defineProperty(out, String(i), { enumerable: true, value: values[i] })
        }
        Object.defineProperty(out, "length", { enumerable: false, value: values.length })
        return Object.freeze(out)
    }

    // The test's clock: Wednesday 2 December 2026, 6:00 PM, in the computer's own zone.
    function at(month, day, hour, minute) {
        return new Date(2026, month - 1, day, hour, minute || 0).getTime()
    }
    readonly property real now: at(12, 2, 18, 0)

    // ---- reasonOf: every code the app can be handed ----

    function test_reason_of_every_known_code_data() {
        var could = "The Live request could not be completed."
        return [
            { tag: "network, no answer", code: "LIVE_CLIENT_NETWORK", message: could, retryable: true,
              words: "Elixir didn't get an answer from the server.", canRetry: true },
            { tag: "network, an answer it could not use", code: "LIVE_CLIENT_NETWORK", message: "The Live request failed with HTTP 502.", retryable: true,
              words: "The server answered in a way Elixir doesn't understand.", canRetry: true },
            { tag: "network, an answer it could not use, not retryable as sent", code: "LIVE_CLIENT_NETWORK", message: "The Live request failed with HTTP 418.", retryable: false,
              words: "The server answered in a way Elixir doesn't understand.", canRetry: false },
            // An answer in Live's own form whose code the app does not know: the server was reached.
            { tag: "an answer Elixir doesn't understand", code: "LIVE_CLIENT_UNKNOWN_ANSWER", retryable: true,
              words: "The server answered in a way Elixir doesn't understand.", canRetry: true },
            { tag: "sign-in", code: "LIVE_AUTH_REQUIRED", words: "Your sign-in has run out. Sign out and sign in again.", canRetry: false },
            { tag: "sign-in queue full", code: "LIVE_CLIENT_AUTH_QUEUE_FULL", retryable: true,
              words: "Elixir is busy renewing your sign-in. Try again in a moment.", canRetry: true },
            { tag: "sign-in unavailable", code: "LIVE_CLIENT_AUTH_UNAVAILABLE", words: "Elixir can't reach your sign-in right now.", canRetry: false },
            { tag: "base address", code: "LIVE_CLIENT_BASE_URL_INVALID", words: "The server's address isn't one Elixir can use.", canRetry: false },
            { tag: "address of the request", code: "LIVE_CLIENT_ENDPOINT_INVALID", words: "The server's address isn't one Elixir can use.", canRetry: false },
            { tag: "client's bad request", code: "LIVE_CLIENT_INVALID_REQUEST", words: "This has moved on. Go back to Live TV for the latest list.", canRetry: false },
            { tag: "server's bad request", code: "LIVE_INVALID_REQUEST", words: "This has moved on. Go back to Live TV for the latest list.", canRetry: false },
            { tag: "too large", code: "LIVE_CLIENT_RESPONSE_TOO_LARGE", words: "The add-on sent more than Elixir can take.", canRetry: false },
            { tag: "client's contract", code: "LIVE_CLIENT_CONTRACT_INVALID", words: "The add-on sent something Elixir can't read.", canRetry: false },
            { tag: "server's contract", code: "LIVE_CONTRACT_INVALID", words: "The add-on sent something Elixir can't read.", canRetry: false },
            { tag: "right, browsing", code: "LIVE_CAPABILITY_REQUIRED", doing: "browse", words: "You can't see Live TV on this server.", canRetry: false },
            { tag: "right, by default", code: "LIVE_CAPABILITY_REQUIRED", words: "You can't see Live TV on this server.", canRetry: false },
            { tag: "right, watching", code: "LIVE_CAPABILITY_REQUIRED", doing: "play", words: "You can't watch Live TV on this server.", canRetry: false },
            { tag: "not shared, browsing", code: "LIVE_PROVIDER_FORBIDDEN", doing: "browse", words: "This add-on isn't shared with you.", canRetry: false },
            { tag: "not shared, by default", code: "LIVE_PROVIDER_FORBIDDEN", words: "This add-on isn't shared with you.", canRetry: false },
            { tag: "not shared, watching", code: "LIVE_PROVIDER_FORBIDDEN", doing: "play", words: "You can't watch this add-on's programmes.", canRetry: false },
            { tag: "not found, by default", code: "LIVE_PROVIDER_NOT_FOUND", words: "Live TV is switched off on this server.", canRetry: false },
            { tag: "account", code: "LIVE_ACCOUNT_REQUIRED", words: "This add-on needs its account.", canRetry: false, needsAccount: true },
            { tag: "account, watching", code: "LIVE_ACCOUNT_REQUIRED", doing: "play", words: "This add-on needs its account.", canRetry: false, needsAccount: true },
            { tag: "add-on not working", code: "LIVE_PROVIDER_UNAVAILABLE", retryable: true, words: "The add-on isn't working right now.", canRetry: true },
            { tag: "add-on too slow", code: "LIVE_PROVIDER_TIMEOUT", retryable: true, words: "The add-on didn't answer in time.", canRetry: true },
            { tag: "programme gone", code: "LIVE_ITEM_NOT_FOUND", words: "This programme isn't there any more.", canRetry: false },
            { tag: "picture unavailable", code: "LIVE_STREAM_UNAVAILABLE", words: "This picture can't be played now.", canRetry: true },
            { tag: "picture run out", code: "LIVE_STREAM_EXPIRED", words: "This picture has run out. Elixir will ask for it again.", canRetry: true },
            // While watching, a new start with the same picture fails again: no "Try again".
            { tag: "picture unavailable, browsing", code: "LIVE_STREAM_UNAVAILABLE", doing: "browse", words: "This picture can't be played now.", canRetry: true },
            { tag: "picture run out, browsing", code: "LIVE_STREAM_EXPIRED", doing: "browse", words: "This picture has run out. Elixir will ask for it again.", canRetry: true },
            { tag: "picture unavailable, watching", code: "LIVE_STREAM_UNAVAILABLE", doing: "play", words: "This picture can't be played now.", canRetry: false },
            { tag: "picture run out, watching", code: "LIVE_STREAM_EXPIRED", doing: "play", words: "This picture has run out. Open the programme to choose it again.", canRetry: false },
            { tag: "kind of picture", code: "LIVE_PROTOCOL_UNSUPPORTED", words: "Elixir can't play this kind of picture.", canRetry: false },
            { tag: "VPN required", code: "LIVE_EGRESS_REQUIRED", words: "Live TV must use the VPN, and the VPN isn't ready.", canRetry: true },
            { tag: "VPN unavailable", code: "LIVE_EGRESS_UNAVAILABLE", retryable: true, words: "Live TV must use the VPN, and the VPN isn't ready.", canRetry: true },
            { tag: "too many, one way", code: "LIVE_RELAY_CAPACITY", retryable: true, words: "Too many people are watching Live TV right now.", canRetry: true },
            { tag: "too many, the other way", code: "LIVE_REMUX_CAPACITY", retryable: true, words: "Too many people are watching Live TV right now.", canRetry: true },
            { tag: "too many requests", code: "LIVE_RATE_LIMITED", retryable: true, retryAfterSeconds: 7,
              words: "Too many requests at once. Try again in a moment.", canRetry: true },
            { tag: "too many requests, watching", code: "LIVE_RATE_LIMITED", doing: "play", retryable: true,
              words: "Too many requests at once. Try again in a moment.", canRetry: true },
            { tag: "playback not found", code: "LIVE_SESSION_NOT_FOUND", words: "This playback has ended.", canRetry: true },
            { tag: "playback run out", code: "LIVE_SESSION_EXPIRED", words: "This playback has ended.", canRetry: true },
            { tag: "playback refused", code: "LIVE_SESSION_FORBIDDEN", words: "You can't watch this any more.", canRetry: false },
            { tag: "changed, playback", code: "LIVE_SESSION_CONFLICT", words: "Something changed on the server while Elixir was asking. Try again.", canRetry: true },
            { tag: "changed, records", code: "LIVE_REVISION_CONFLICT", words: "Something changed on the server while Elixir was asking. Try again.", canRetry: true },
            { tag: "already starting", code: "LIVE_IDEMPOTENCY_CONFLICT", words: "The server was already starting this. Try again.", canRetry: true },
            { tag: "allowed address", code: "LIVE_DESTINATION_RULE_CONFLICT", words: "An allowed address changed while Elixir was asking. Try again.", canRetry: true },
            { tag: "unsafe picture", code: "LIVE_UPSTREAM_REJECTED", words: "The server turned this picture down as unsafe.", canRetry: false },
            // Only LIVE_ACCOUNT_REQUIRED opens the account's road; a refused account is told calmly.
            { tag: "account refused", code: "LIVE_UPSTREAM_AUTH_FAILED", words: "The add-on's account was refused.", canRetry: false },
            { tag: "account refused, watching", code: "LIVE_UPSTREAM_AUTH_FAILED", doing: "play", words: "The add-on's account was refused.", canRetry: false },
            { tag: "picture stopped", code: "LIVE_UPSTREAM_STALLED", words: "The picture stopped coming.", canRetry: true },
            { tag: "every picture tried", code: "LIVE_FAILOVER_EXHAUSTED", words: "Elixir tried every picture it was allowed to and none would play.", canRetry: true },
            { tag: "still starting", code: "LIVE_CONTROL_LEASE_UNAVAILABLE", retryable: true, words: "Live TV is still starting on the server.", canRetry: true },
            { tag: "server fault", code: "LIVE_INTERNAL_ERROR", words: "Something went wrong on the server.", canRetry: true },
            { tag: "turned down", code: "LIVE_CSRF_REQUIRED", words: "The server turned the request down.", canRetry: false },
            { tag: "still clearing up", code: "LIVE_CLEANUP_INCOMPLETE", retryable: true, words: "Live TV stopped, and the server is still clearing up.", canRetry: true },
            { tag: "key not set up", code: "LIVE_KEY_NOT_CONFIGURED", words: "A security key of Live TV isn't set up on the server.", canRetry: false },
            { tag: "key change unfinished", code: "LIVE_KEY_ROTATION_INCOMPLETE", retryable: true, words: "A change of security key didn't finish on the server.", canRetry: true },
            { tag: "stopped", code: "LIVE_CLIENT_CANCELLED", words: "Stopped before it finished.", canRetry: true },
            { tag: "player not ready", code: "LIVE_CLIENT_PLAYER_UNAVAILABLE", words: "The player isn't ready.", canRetry: true },
            // While watching, another start on the same surface cannot help: Back only.
            { tag: "player not ready, watching", code: "LIVE_CLIENT_PLAYER_UNAVAILABLE", doing: "play", words: "The player isn't ready.", canRetry: false },
            { tag: "address not safe", code: "LIVE_CLIENT_PLAYBACK_URL_REJECTED", words: "Elixir turned this picture down: its address isn't safe.", canRetry: false },
            { tag: "pick up, invalid", code: "LIVE_CLIENT_RECOVERY_INVALID", words: "Playing stopped and couldn't be picked up again.", canRetry: true },
            { tag: "pick up, went back", code: "LIVE_CLIENT_REVISION_REGRESSION", words: "Playing stopped and couldn't be picked up again.", canRetry: true },
            { tag: "pick up, failed", code: "LIVE_CLIENT_RECOVERY_FAILED", words: "Playing stopped and couldn't be picked up again.", canRetry: true },
            { tag: "player failed", code: "LIVE_CLIENT_FAILED", words: "Playing stopped and couldn't be picked up again.", canRetry: true },
            { tag: "classic model unavailable", code: "LIVE_CLIENT_UNAVAILABLE", words: "Couldn't read this list.", canRetry: true },
            { tag: "answer for another list", code: "LIVE_CLIENT_CONTEXT_MISMATCH", words: "Couldn't read this list.", canRetry: true }
        ]
    }
    function test_reason_of_every_known_code(data) {
        var fields = { retryable: data.retryable === true }
        if (data.message !== undefined) {
            fields.message = data.message
        }
        if (data.retryAfterSeconds !== undefined) {
            fields.retryAfterSeconds = data.retryAfterSeconds
        }
        var said = data.doing === undefined ? text.reasonOf(failure(data.code, fields))
                                            : text.reasonOf(failure(data.code, fields), data.doing)
        compare(said.words, data.words)
        compare(said.canRetry, data.canRetry)
        compare(said.needsAccount, data.needsAccount === true)
        compare(said.tone, data.needsAccount === true ? "orange" : "calm")
        // The exact shape every caller reads, and nothing else.
        compare(Object.keys(said).sort().join(","), "canRetry,needsAccount,tone,words")
        // The flag of a known code is the table's, whatever the failure says.
        var flipped = text.reasonOf(failure(data.code, { retryable: !(data.retryable === true), message: fields.message }),
                                    data.doing)
        if (data.code !== "LIVE_CLIENT_NETWORK" || !/HTTP/.test(String(data.message))) {
            compare(flipped.canRetry, data.canRetry)
        }
    }

    // `where` changes one code's words only, and the player (which passes "play" and no `where`)
    // reads the first.
    function test_reason_of_where_data() {
        return [
            { tag: "index", where: "index", words: "Live TV is switched off on this server." },
            { tag: "not given", where: undefined, words: "Live TV is switched off on this server." },
            { tag: "a list's page", where: "list", words: "This list isn't there any more." },
            { tag: "a programme", where: "programme", words: "This programme isn't there any more." },
            { tag: "something else", where: "elsewhere", words: "Live TV is switched off on this server." }
        ]
    }
    function test_reason_of_where(data) {
        var notFound = failure("LIVE_PROVIDER_NOT_FOUND", { message: "The Live resource was not found." })
        compare(text.reasonOf(notFound, "browse", data.where).words, data.words)
        compare(text.reasonOf(notFound, "browse", data.where).canRetry, false)
        compare(text.reasonOf(notFound, "play", data.where).words, data.words)
        // Any other code reads the same wherever it is.
        compare(text.reasonOf(failure("LIVE_ITEM_NOT_FOUND"), "browse", data.where).words, "This programme isn't there any more.")
        compare(text.reasonOf(failure("LIVE_PROVIDER_TIMEOUT"), "browse", data.where).words, "The add-on didn't answer in time.")
    }

    // On a list's page the person is on Live TV already: a request the server no longer takes
    // says the list has changed, and the toolbar's Refresh is the way on. One programme and the
    // player keep the moved-on sentence.
    function test_reason_of_a_changed_list_data() {
        return [
            { tag: "server's, a list's page", code: "LIVE_INVALID_REQUEST", doing: "browse", where: "list",
              words: "This list has changed. Refresh to see the latest." },
            { tag: "client's, a list's page", code: "LIVE_CLIENT_INVALID_REQUEST", doing: "browse", where: "list",
              words: "This list has changed. Refresh to see the latest." },
            { tag: "server's, the index", code: "LIVE_INVALID_REQUEST", doing: "browse", where: "index",
              words: "This has moved on. Go back to Live TV for the latest list." },
            { tag: "server's, a programme", code: "LIVE_INVALID_REQUEST", doing: "browse", where: "programme",
              words: "This has moved on. Go back to Live TV for the latest list." },
            { tag: "server's, the player", code: "LIVE_INVALID_REQUEST", doing: "play", where: undefined,
              words: "This has moved on. Go back to Live TV for the latest list." }
        ]
    }
    function test_reason_of_a_changed_list(data) {
        var said = text.reasonOf(failure(data.code, { retryable: true }), data.doing, data.where)
        compare(said.words, data.words)
        compare(said.canRetry, false)
        compare(said.needsAccount, false)
        compare(said.tone, "calm")
    }

    // No sentence promises that Elixir asks again by itself: nothing asks again after these.
    function test_no_promise_of_trying_by_itself() {
        var doings = ["browse", "play"]
        var wheres = ["index", "list", "programme"]
        var codes = ["LIVE_RATE_LIMITED", "LIVE_STREAM_EXPIRED"]
        for (var c = 0; c < codes.length; ++c) {
            for (var d = 0; d < doings.length; ++d) {
                for (var w = 0; w < wheres.length; ++w) {
                    var said = text.reasonOf(failure(codes[c], { retryable: true }), doings[d], wheres[w]).words
                    verify(said.indexOf("Elixir will try again") < 0, codes[c] + " " + doings[d] + " " + wheres[w] + ": " + said)
                    if (doings[d] === "play") {
                        verify(said.indexOf("Elixir will") < 0, codes[c] + " " + wheres[w] + ": " + said)
                    }
                }
            }
        }
    }

    function test_reason_of_an_unknown_code_follows_its_retryable() {
        var unknown = text.reasonOf(failure("LIVE_SOMETHING_NEW", { retryable: true, message: "The Live grant was revoked." }))
        compare(unknown.words, "Live TV didn't work this time.")
        compare(unknown.canRetry, true)
        compare(unknown.needsAccount, false)
        compare(unknown.tone, "calm")
        compare(text.reasonOf(failure("LIVE_SOMETHING_NEW", { retryable: false })).canRetry, false)
        compare(text.reasonOf(Object.freeze({ code: "LIVE_SOMETHING_NEW" })).canRetry, false)
        compare(text.reasonOf(Object.freeze({ code: "LIVE_SOMETHING_NEW", retryable: "true" })).canRetry, false)
        compare(text.reasonOf(failure("LIVE_SOMETHING_NEW", { retryable: true }), "play").words, "Live TV didn't work this time.")
        // Codes the server has and never sends this app read the same way.
        compare(text.reasonOf(failure("LIVE_PROVIDER_GRANT_REVOKED")).words, "Live TV didn't work this time.")
        compare(text.reasonOf(failure("LIVE_REMUX_UNAVAILABLE", { retryable: true })).canRetry, true)
    }

    function test_reason_of_no_answer_data() {
        return [
            { tag: "null", error: null },
            { tag: "undefined", error: undefined },
            { tag: "an empty map", error: {} },
            { tag: "an empty code", error: { code: "", message: "", retryable: false } },
            { tag: "a message alone", error: { message: "Connection refused" } },
            { tag: "not a map", error: "LIVE_CLIENT_NETWORK" }
        ]
    }
    function test_reason_of_no_answer(data) {
        var said = text.reasonOf(data.error)
        compare(said.words, "Elixir didn't get an answer from the server.")
        compare(said.words, text.noAnswerWords)
        compare(said.canRetry, true)
        compare(said.needsAccount, false)
        compare(said.tone, "calm")
        compare(text.reasonOf(data.error, "play").words, "Elixir didn't get an answer from the server.")
    }

    // Every code the C++ can hand a page or the player: the server's 32 the client knows, the
    // three it learns now, the client's own, the player's own and the classic model's. None reads
    // as a code the app does not know.
    function test_every_code_the_app_can_be_handed_is_known() {
        var codes = [
            "LIVE_INVALID_REQUEST", "LIVE_CONTRACT_INVALID", "LIVE_AUTH_REQUIRED", "LIVE_CSRF_REQUIRED",
            "LIVE_CAPABILITY_REQUIRED", "LIVE_PROVIDER_FORBIDDEN", "LIVE_PROVIDER_NOT_FOUND", "LIVE_ACCOUNT_REQUIRED",
            "LIVE_PROVIDER_UNAVAILABLE", "LIVE_PROVIDER_TIMEOUT", "LIVE_ITEM_NOT_FOUND", "LIVE_STREAM_UNAVAILABLE",
            "LIVE_STREAM_EXPIRED", "LIVE_PROTOCOL_UNSUPPORTED", "LIVE_EGRESS_REQUIRED", "LIVE_EGRESS_UNAVAILABLE",
            "LIVE_RELAY_CAPACITY", "LIVE_REMUX_CAPACITY", "LIVE_RATE_LIMITED", "LIVE_SESSION_NOT_FOUND",
            "LIVE_SESSION_EXPIRED", "LIVE_SESSION_FORBIDDEN", "LIVE_SESSION_CONFLICT", "LIVE_REVISION_CONFLICT",
            "LIVE_DESTINATION_RULE_CONFLICT", "LIVE_IDEMPOTENCY_CONFLICT", "LIVE_UPSTREAM_REJECTED",
            "LIVE_UPSTREAM_AUTH_FAILED", "LIVE_UPSTREAM_STALLED", "LIVE_FAILOVER_EXHAUSTED",
            "LIVE_CONTROL_LEASE_UNAVAILABLE", "LIVE_INTERNAL_ERROR",
            "LIVE_CLEANUP_INCOMPLETE", "LIVE_KEY_NOT_CONFIGURED", "LIVE_KEY_ROTATION_INCOMPLETE",
            "LIVE_CLIENT_AUTH_UNAVAILABLE", "LIVE_CLIENT_AUTH_QUEUE_FULL", "LIVE_CLIENT_BASE_URL_INVALID",
            "LIVE_CLIENT_ENDPOINT_INVALID", "LIVE_CLIENT_INVALID_REQUEST", "LIVE_CLIENT_NETWORK",
            "LIVE_CLIENT_RESPONSE_TOO_LARGE", "LIVE_CLIENT_CONTRACT_INVALID",
            "LIVE_CLIENT_CANCELLED", "LIVE_CLIENT_FAILED", "LIVE_CLIENT_PLAYER_UNAVAILABLE",
            "LIVE_CLIENT_PLAYBACK_URL_REJECTED", "LIVE_CLIENT_RECOVERY_FAILED", "LIVE_CLIENT_RECOVERY_INVALID",
            "LIVE_CLIENT_REVISION_REGRESSION", "LIVE_CLIENT_UNAVAILABLE", "LIVE_CLIENT_CONTEXT_MISMATCH",
            "LIVE_CLIENT_UNKNOWN_ANSWER"
        ]
        compare(codes.length, 53)
        for (var i = 0; i < codes.length; ++i) {
            var said = text.reasonOf(failure(codes[i], { retryable: true }))
            verify(said.words !== "Live TV didn't work this time.", codes[i] + " reads as unknown")
            verify(said.words !== "", codes[i] + " has no words")
        }
    }

    // reasonOf writes nothing into what it is handed and keeps nothing.
    function test_reason_of_keeps_nothing() {
        var given = failure("LIVE_ACCOUNT_REQUIRED", { providerId: "p" })
        var one = JSON.stringify(text.reasonOf(given))
        text.reasonOf(failure("LIVE_PROVIDER_NOT_FOUND"), "play", "programme")
        compare(JSON.stringify(text.reasonOf(given)), one)
        compare(given.code, "LIVE_ACCOUNT_REQUIRED")
    }

    // ---- the folds' titles ----

    // The fold under a note left after a change is titled apart from the other folds, so a row
    // never carries two folds of the same name.
    function test_fold_titles() {
        compare(text.foldWords, "Details for fixing problems")
        compare(text.noteFoldWords, "What the server answered")
    }

    // ---- an answer Elixir cannot read, and what is tried again by itself ----

    function test_unknown_answer_words() {
        compare(text.unknownAnswerWords, "The server answered in a way Elixir doesn't understand.")
        // The 1xx/3xx road of the network failure says the same words.
        compare(text.reasonOf(failure("LIVE_CLIENT_NETWORK", { message: "The Live request failed with HTTP 302.", retryable: true })).words,
                text.unknownAnswerWords)
    }

    // A page sends the same read again by itself only when trying again can help, and never after
    // an answer Elixir could not read, whatever the failure's own mark says.
    function test_tries_by_itself_data() {
        return [
            { tag: "an answer Elixir doesn't understand, marked worth trying", error: failure("LIVE_CLIENT_UNKNOWN_ANSWER",
                  { message: "The server answered in a way Elixir doesn't understand.", retryable: true, status: 503,
                    serverCode: "LIVE_NOT_YET_KNOWN", serverMessage: "A Live answer this app does not know." }), tries: false },
            { tag: "an answer Elixir doesn't understand, not marked", error: failure("LIVE_CLIENT_UNKNOWN_ANSWER",
                  { message: "The server answered in a way Elixir doesn't understand.", retryable: false }), tries: false },
            { tag: "an answer Elixir doesn't understand, while watching", error: failure("LIVE_CLIENT_UNKNOWN_ANSWER", { retryable: true }),
              doing: "play", tries: false },
            { tag: "no answer", error: failure("LIVE_CLIENT_NETWORK", { retryable: true }), tries: true },
            { tag: "an answer it could not use", error: failure("LIVE_CLIENT_NETWORK",
                  { message: "The Live request failed with HTTP 502.", retryable: true }), tries: true },
            { tag: "sign-in run out", error: failure("LIVE_AUTH_REQUIRED", { retryable: false }), tries: false },
            { tag: "add-on not working", error: failure("LIVE_PROVIDER_UNAVAILABLE", { retryable: true }), tries: true },
            { tag: "nothing answered at all", error: null, tries: true },
            { tag: "an empty map", error: {}, tries: true }
        ]
    }
    function test_tries_by_itself(data) {
        var doing = data.doing === undefined ? "browse" : data.doing
        compare(text.triesByItself(data.error, doing, "index"), data.tries)
    }

    // ---- reasonOf for Live TV set-up ----

    // Every road set-up meets: the server's codes, the client's own, and the codes the app's other
    // connection sends for turning an add-on on and for the list of profiles.
    function test_reason_of_setup_every_code_and_road_data() {
        var unknown = "The server answered in a way Elixir doesn't understand."
        var noAnswer = "Elixir didn't get an answer from the server."
        var meanwhile = "This changed meanwhile. Look and try once more."
        var all = ["read", "rulesRead", "turnOff", "turnOn", "who", "stop", "address", "addressHome", "addressStream", "key", "protect", "profiles"]
        var live = ["read", "rulesRead", "turnOff", "who", "stop", "address", "addressHome", "addressStream", "key", "protect"]
        var changes = ["turnOff", "who", "stop", "address", "key", "protect"]
        var rows = []
        function add(tag, code, wheres, words, canRetry, extra) {
            for (var i = 0; i < wheres.length; ++i) {
                var row = { tag: tag + ", " + wheres[i], code: code, where: wheres[i], words: words, canRetry: canRetry }
                for (var key in extra) {
                    row[key] = extra[key]
                }
                rows.push(row)
            }
        }
        add("no answer", null, all, noAnswer, true)
        add("network, no answer", "LIVE_CLIENT_NETWORK", all, noAnswer, true, { message: "The Live request could not be completed." })
        add("network, an answer it could not use", "LIVE_CLIENT_NETWORK", all, unknown, true,
            { message: "The Live request failed with HTTP 302.", retryable: false })
        add("timed out", "timed_out", all, noAnswer, true)
        add("an answer Elixir doesn't understand", "LIVE_CLIENT_UNKNOWN_ANSWER", all, unknown, true,
            { message: unknown, retryable: true, serverCode: "LIVE_NOT_YET_KNOWN", serverMessage: "A Live answer this app does not know." })
        add("a code of its own on Live's roads", "LIVE_NOT_YET_KNOWN", live, unknown, true,
            { message: "A Live answer this app does not know.", retryable: false })
        add("a code of its own elsewhere", "something_new", ["turnOn", "profiles"], "The server couldn't do this right now.", true)
        add("an answer of the wrong shape", "LIVE_CLIENT_CONTRACT_INVALID", all, unknown, false,
            { message: "Live egress status response was invalid.", retryable: true })
        add("too large", "LIVE_CLIENT_RESPONSE_TOO_LARGE", all, "The server sent more than Elixir can take.", false)
        add("the client's bad request", "LIVE_CLIENT_INVALID_REQUEST", all, "Elixir couldn't send this change.", false)
        add("sign-in", "LIVE_AUTH_REQUIRED", all, "Your sign-in has run out. Sign out and sign in again.", false)
        add("sign-in queue full", "LIVE_CLIENT_AUTH_QUEUE_FULL", all, "Elixir is busy renewing your sign-in. Try again in a moment.", true)
        add("sign-in unavailable", "LIVE_CLIENT_AUTH_UNAVAILABLE", all, "Elixir can't reach your sign-in right now.", false)
        add("base address", "LIVE_CLIENT_BASE_URL_INVALID", all, "The server's address isn't one Elixir can use.", false)
        add("address of the request", "LIVE_CLIENT_ENDPOINT_INVALID", all, "The server's address isn't one Elixir can use.", false)
        add("switched off", "LIVE_PROVIDER_NOT_FOUND", ["read", "protect"], "Live TV is switched off on this server.", false)
        add("add-on gone", "LIVE_PROVIDER_NOT_FOUND", ["rulesRead", "turnOff"], "This add-on isn't there any more.", false)
        add("profile or add-on gone", "LIVE_PROVIDER_NOT_FOUND", ["who"], "This profile or add-on isn't there any more.", false)
        add("address or add-on gone", "LIVE_PROVIDER_NOT_FOUND", ["address", "addressHome", "addressStream"], "This address or its add-on isn't there any more.", false)
        add("not allowed, a read", "LIVE_CAPABILITY_REQUIRED", ["read", "rulesRead"], "You can't change this part on this server.", false)
        add("not allowed, a stream address", "LIVE_CAPABILITY_REQUIRED", ["addressStream"], "This server isn't set up to take RTMP or SRT addresses.", false)
        // The server checks the home network before RTMP and SRT: an RTMP or SRT address on the
        // home network is passed as this place too.
        add("not allowed, an address on the home network", "LIVE_CAPABILITY_REQUIRED", ["addressHome"],
            "This server isn't set up to take addresses on your home network.", false)
        add("not shared, on Live's roads", "LIVE_PROVIDER_FORBIDDEN", live, "This add-on isn't shared with you.", false)
        add("not allowed, a change", "LIVE_CAPABILITY_REQUIRED", ["turnOff", "who", "stop", "address", "key", "protect"],
            "You can't make this change on this server.", false)
        add("moved on", "LIVE_REVISION_CONFLICT", ["turnOff", "who", "address", "addressHome", "addressStream", "key"], meanwhile, false)
        add("moved on twice, a stop", "LIVE_REVISION_CONFLICT", ["stop"],
            "It changed on the server each time Elixir tried to stop it, so it wasn't stopped. This is how it is now.", false)
        add("the rule moved on", "LIVE_SESSION_CONFLICT", ["protect"], meanwhile, false)
        add("playback already ended", "LIVE_SESSION_NOT_FOUND", ["stop"], "This playback has already ended.", false)
        add("address taken", "LIVE_DESTINATION_RULE_CONFLICT", ["address", "addressHome", "addressStream"],
            "There's already an address like this, or the server can't take any more.", false)
        add("no such key", "LIVE_KEY_NOT_CONFIGURED", ["key"], "The server has no key by that name.", false)
        add("key change unfinished", "LIVE_KEY_ROTATION_INCOMPLETE", ["key"], "The change of key didn't finish on the server. Try again.", true)
        add("turned down, a read", "LIVE_INVALID_REQUEST", ["read", "rulesRead", "profiles"], "The server turned the request down.", false)
        add("turned down, a change", "LIVE_INVALID_REQUEST", ["turnOff", "who", "stop", "address", "addressHome", "addressStream", "key", "protect", "turnOn"],
            "The server didn't take this change.", false)
        add("too many requests", "LIVE_RATE_LIMITED", all, "Too many requests at once. Try again in a moment.", true, { retryAfterSeconds: 5 })
        add("set-up not working", "LIVE_PROVIDER_UNAVAILABLE", all, "Live TV set-up isn't working on the server right now.", true)
        add("forgery guard", "LIVE_CSRF_REQUIRED", all, "The server turned the request down.", false)
        // Every refusal of a bad request: a missing account or key, and an add-on that no longer
        // reads right. The row offers "Open add-on".
        add("can't be turned on yet", "bad_request", ["turnOn"], "This add-on can't be turned on yet. Open it to see why.", false, { needsAccount: true })
        add("owner only", "owner_only", ["turnOn"], "Only the owner of the server can turn it on.", false)
        add("add-on gone, turning on", "not_found", ["turnOn"], "This add-on isn't there any more.", false)
        add("refused, turning on", "forbidden", ["turnOn"], "You can't make this change on this server.", false)
        add("signed out, turning on", "unauthorized", ["turnOn"], "You can't make this change on this server.", false)
        add("refused, profiles", "forbidden", ["profiles"], "Elixir couldn't read the profiles.", false)
        add("signed out, profiles", "unauthorized", ["profiles"], "Elixir couldn't read the profiles.", false)
        add("another code, profiles", "bad_request", ["profiles"], "The server couldn't do this right now.", true)
        add("another code, turning on", "conflict", ["turnOn"], "The server couldn't do this right now.", true)
        // A code the table names for other places reads the nearest row where it is not named.
        add("switched off, elsewhere", "LIVE_PROVIDER_NOT_FOUND", ["stop", "key"], "Live TV is switched off on this server.", false)
        add("moved on, elsewhere", "LIVE_REVISION_CONFLICT", ["read", "protect"], meanwhile, false)
        add("the rule moved on, elsewhere", "LIVE_SESSION_CONFLICT", ["who", "stop"], meanwhile, false)
        add("playback ended, elsewhere", "LIVE_SESSION_NOT_FOUND", ["read"], "This playback has already ended.", false)
        add("address taken, elsewhere", "LIVE_DESTINATION_RULE_CONFLICT", ["rulesRead"],
            "There's already an address like this, or the server can't take any more.", false)
        add("no such key, elsewhere", "LIVE_KEY_NOT_CONFIGURED", ["read"], "The server has no key by that name.", false)
        add("key change unfinished, elsewhere", "LIVE_KEY_ROTATION_INCOMPLETE", ["read"], "The change of key didn't finish on the server. Try again.", true)
        // A code the app knows from browsing and watching, and set-up's table does not name, reads
        // that table's sentence with its marks (every such code: test_reason_of_setup_known_codes).
        add("an add-on's account, on Live's roads", "LIVE_ACCOUNT_REQUIRED", live, "This add-on needs its account.", false,
            { needsAccount: true })
        add("a server fault, on Live's roads", "LIVE_INTERNAL_ERROR", live, "Something went wrong on the server.", true)
        add("an add-on too slow, on Live's roads", "LIVE_PROVIDER_TIMEOUT", live, "The add-on didn't answer in time.", true)
        return rows
    }
    function test_reason_of_setup_every_code_and_road(data) {
        var error = null
        if (data.code !== null) {
            var fields = { retryable: data.retryable === undefined ? false : data.retryable,
                           message: data.message === undefined ? "Something the server said." : data.message }
            if (data.serverCode !== undefined) {
                fields.serverCode = data.serverCode
                fields.serverMessage = data.serverMessage
            }
            if (data.retryAfterSeconds !== undefined) {
                fields.retryAfterSeconds = data.retryAfterSeconds
            }
            error = failure(data.code, fields)
        }
        var said = text.reasonOf(error, "setup", data.where)
        compare(said.words, data.words)
        compare(said.canRetry, data.canRetry)
        compare(said.needsAccount, data.needsAccount === true)
        compare(said.tone, data.needsAccount === true ? "orange" : "calm")
        compare(Object.keys(said).sort().join(","), "canRetry,needsAccount,tone,words")
        // The answer is the table's, whatever the failure's own mark says.
        if (error !== null) {
            var flipped = {}
            for (var key in error) {
                flipped[key] = error[key]
            }
            flipped.retryable = !(error.retryable === true)
            compare(text.reasonOf(Object.freeze(flipped), "setup", data.where).canRetry, data.canRetry)
        }
        // Set-up never tries anything again by itself after an answer it could not read.
        if (data.code === "LIVE_CLIENT_UNKNOWN_ANSWER") {
            compare(text.triesByItself(error, "setup", data.where), false)
        }
    }

    // The codes of the app's table of reasons that set-up's own table does not name: on every one of
    // Live's own roads each reads the sentence that table gives it, with its marks for trying again
    // and for needing the add-on's account; never the sentence for an answer the app does not
    // understand, which is for a code it does not know.
    function setupNamedCodes() {
        return ["LIVE_CLIENT_NETWORK", "timed_out", "LIVE_CLIENT_UNKNOWN_ANSWER", "LIVE_CLIENT_CONTRACT_INVALID",
                "LIVE_CLIENT_RESPONSE_TOO_LARGE", "LIVE_CLIENT_INVALID_REQUEST", "LIVE_AUTH_REQUIRED", "LIVE_CLIENT_AUTH_QUEUE_FULL",
                "LIVE_CLIENT_AUTH_UNAVAILABLE", "LIVE_CLIENT_BASE_URL_INVALID", "LIVE_CLIENT_ENDPOINT_INVALID", "LIVE_RATE_LIMITED",
                "LIVE_PROVIDER_UNAVAILABLE", "LIVE_CSRF_REQUIRED", "LIVE_INVALID_REQUEST", "LIVE_PROVIDER_NOT_FOUND",
                "LIVE_CAPABILITY_REQUIRED", "LIVE_REVISION_CONFLICT", "LIVE_SESSION_CONFLICT", "LIVE_SESSION_NOT_FOUND",
                "LIVE_DESTINATION_RULE_CONFLICT", "LIVE_KEY_NOT_CONFIGURED", "LIVE_KEY_ROTATION_INCOMPLETE"]
    }
    function test_reason_of_setup_known_codes_data() {
        // Asked before init() makes the words, so it makes its own.
        var table = createTemporaryObject(textComponent, host).reasonTable
        var named = setupNamedCodes()
        var rows = []
        for (var code in table) {
            if (named.indexOf(code) < 0) {
                var row = table[code]
                rows.push({ tag: code, code: code, words: row[0], canRetry: row[1], needsAccount: row[2] })
            }
        }
        return rows
    }
    function test_reason_of_setup_known_codes(data) {
        var unknown = "The server answered in a way Elixir doesn't understand."
        var live = ["read", "rulesRead", "turnOff", "who", "stop", "address", "addressHome", "addressStream", "key", "protect"]
        for (var i = 0; i < live.length; ++i) {
            var marks = [true, false]
            for (var r = 0; r < marks.length; ++r) {
                var said = text.reasonOf(failure(data.code, { retryable: marks[r], message: "Something the server said." }), "setup", live[i])
                compare(said.words, data.words, data.code + " at " + live[i])
                verify(said.words !== unknown, data.code + " at " + live[i])
                compare(said.canRetry, data.canRetry, data.code + " at " + live[i])
                compare(said.needsAccount, data.needsAccount, data.code + " at " + live[i])
                compare(said.tone, data.needsAccount ? "orange" : "calm")
                verify(!/provider|catalog|egress|session|lease|relay|remux|failover|manifest|upstream|endpoint|token|payload|capabilit|grant|revision/i
                       .test(said.words), said.words)
            }
        }
    }
    // Every code of the table is either named by set-up or read as the table reads it: the list
    // above is not shorter than the table, and the two sentences that read for such codes are pinned.
    function test_reason_of_setup_known_codes_cover_the_table() {
        var rows = test_reason_of_setup_known_codes_data()
        verify(rows.length >= 25, "only " + rows.length + " codes")
        var named = setupNamedCodes()
        var all = 0
        for (var code in text.reasonTable) {
            ++all
        }
        var namedInTable = named.filter(function(one) { return Object.prototype.hasOwnProperty.call(text.reasonTable, one) }).length
        compare(rows.length + namedInTable, all)
        compare(text.reasonOf(failure("LIVE_INTERNAL_ERROR"), "setup", "who").words, "Something went wrong on the server.")
        compare(text.reasonOf(failure("LIVE_PROVIDER_TIMEOUT"), "setup", "read").words, "The add-on didn't answer in time.")
        // A code the app does not know still reads as an answer set-up cannot use.
        compare(text.reasonOf(failure("LIVE_NOT_YET_KNOWN", { retryable: false }), "setup", "stop").words,
                "The server answered in a way Elixir doesn't understand.")
    }

    // The branch of set-up is its own: browsing and watching read every code as before.
    function test_reason_of_setup_never_changes_browse_or_play() {
        var codes = test_reason_of_every_known_code_data()
        var doings = [undefined, "browse", "play"]
        var wheres = [undefined, "index", "list", "programme", "read", "turnOff", "who", "stop", "protect", "turnOn", "profiles"]
        var checked = 0
        for (var c = 0; c < codes.length; ++c) {
            var fields = { retryable: codes[c].retryable === true }
            if (codes[c].message !== undefined) {
                fields.message = codes[c].message
            }
            var given = failure(codes[c].code, fields)
            for (var d = 0; d < doings.length; ++d) {
                // The set-up's own places are no list and no programme: they read as the index.
                var said = text.reasonOf(given, doings[d], "index")
                for (var w = 0; w < wheres.length; ++w) {
                    if (wheres[w] === "list" || wheres[w] === "programme") {
                        continue
                    }
                    compare(JSON.stringify(text.reasonOf(given, doings[d], wheres[w])), JSON.stringify(said),
                            codes[c].tag + " " + doings[d] + " " + wheres[w])
                    ++checked
                }
            }
        }
        verify(checked > 1000)
        // A code the app does not know still follows its own mark outside set-up, and reads as an
        // answer set-up cannot use inside it.
        compare(text.reasonOf(failure("LIVE_SOMETHING_NEW", { retryable: true }), "browse", "read").words, "Live TV didn't work this time.")
        compare(text.reasonOf(failure("LIVE_SOMETHING_NEW", { retryable: false }), "play").canRetry, false)
        compare(text.reasonOf(failure("LIVE_SOMETHING_NEW", { retryable: false }), "setup", "read").words,
                "The server answered in a way Elixir doesn't understand.")
        // No word of browsing or watching reaches set-up for the codes they share.
        compare(text.reasonOf(failure("LIVE_CAPABILITY_REQUIRED"), "setup", "read").words, "You can't change this part on this server.")
        compare(text.reasonOf(failure("LIVE_INVALID_REQUEST"), "setup", "read").words, "The server turned the request down.")
        compare(text.reasonOf(failure("LIVE_PROVIDER_UNAVAILABLE", { retryable: true }), "setup", "read").words,
                "Live TV set-up isn't working on the server right now.")
    }

    // ---- the state words ----

    function test_state_words() {
        compare(text.stateWord("live"), "On now")
        compare(text.stateWord("scheduled"), "Later")
        compare(text.stateWord("ended"), "Ended")
        compare(text.stateWord("unavailable"), "Can't play now")
        compare(text.stateWord("unknown"), "")
        compare(text.stateWord(""), "")
        compare(text.stateWord(undefined), "")
        compare(text.stateWord("something new"), "")
    }

    // ---- the card's line of time ----

    function test_card_time_every_row_data() {
        return [
            { tag: "on now, ends today", status: "live", start: at(12, 2, 17, 30), end: at(12, 2, 19, 20), words: "Until 7:20 PM" },
            { tag: "on now, ends tomorrow", status: "live", start: at(12, 2, 17, 30), end: at(12, 3, 1, 0), words: "Until Thu 1:00 AM" },
            { tag: "on now, ends on Saturday", status: "live", start: at(12, 2, 17, 30), end: at(12, 5, 1, 0), words: "Until Sat 1:00 AM" },
            { tag: "on now, no end, started today", status: "live", start: at(12, 2, 17, 30), end: -1, words: "Started 5:30 PM" },
            { tag: "on now, no end, started yesterday", status: "live", start: at(12, 1, 23, 30), end: -1, words: "Started Tue 11:30 PM" },
            { tag: "on now, no end, started last Friday", status: "live", start: at(11, 27, 23, 30), end: -1, words: "Started Fri 11:30 PM" },
            { tag: "on now, no times", status: "live", start: -1, end: -1, words: "" },
            { tag: "on now, ends in six days", status: "live", start: at(12, 2, 17, 30), end: at(12, 8, 1, 0), words: "Until Tue 1:00 AM" },
            { tag: "on now, ends in a week", status: "live", start: at(12, 2, 17, 30), end: at(12, 9, 1, 0), words: "Until Dec 9, 1:00 AM" },
            { tag: "on now, ends in eighteen days", status: "live", start: at(12, 2, 17, 30), end: at(12, 20, 1, 0), words: "Until Dec 20, 1:00 AM" },
            { tag: "on now, its end passed earlier today", status: "live", start: at(12, 2, 16, 0), end: at(12, 2, 17, 0), words: "Started 4:00 PM" },
            { tag: "on now, its end passed yesterday", status: "live", start: at(12, 1, 21, 0), end: at(12, 1, 23, 0), words: "Started Tue 9:00 PM" },
            { tag: "on now, its end passed, no start", status: "live", start: -1, end: at(12, 1, 23, 0), words: "" },
            { tag: "on now, its end is now", status: "live", start: -1, end: at(12, 2, 18, 0), words: "" },
            { tag: "later, today", status: "scheduled", start: at(12, 2, 19, 0), end: at(12, 2, 21, 0), words: "Today 7:00 PM" },
            { tag: "later, tomorrow", status: "scheduled", start: at(12, 3, 19, 0), end: -1, words: "Tomorrow 7:00 PM" },
            { tag: "later, on Saturday", status: "scheduled", start: at(12, 5, 19, 0), end: -1, words: "Sat 7:00 PM" },
            { tag: "later, six days on", status: "scheduled", start: at(12, 8, 19, 0), end: -1, words: "Tue 7:00 PM" },
            { tag: "later, a week on", status: "scheduled", start: at(12, 9, 19, 0), end: -1, words: "Dec 9, 7:00 PM" },
            { tag: "later, next month", status: "scheduled", start: at(1, 28, 19, 0) + 365 * 86400000, end: -1, words: "Jan 28, 7:00 PM" },
            { tag: "later, its start already gone", status: "scheduled", start: at(11, 28, 19, 0), end: -1, words: "Nov 28, 7:00 PM" },
            { tag: "later, no start", status: "scheduled", start: -1, end: at(12, 2, 21, 0), words: "" },
            { tag: "ended today", status: "ended", start: at(12, 2, 13, 0), end: at(12, 2, 15, 0), words: "Ended 3:00 PM" },
            { tag: "ended another day", status: "ended", start: at(11, 19, 13, 0), end: at(11, 19, 15, 0), words: "Ended Nov 19" },
            { tag: "ended, no end", status: "ended", start: at(12, 2, 13, 0), end: -1, words: "" },
            { tag: "can't play, both times", status: "unavailable", start: at(12, 2, 17, 10), end: at(12, 2, 19, 5), words: "Today 5:10 PM – 7:05 PM" },
            { tag: "can't play, ends the next day", status: "unavailable", start: at(12, 2, 23, 0), end: at(12, 3, 1, 0), words: "Today 11:00 PM – Tomorrow 1:00 AM" },
            { tag: "can't play, start only", status: "unavailable", start: at(12, 3, 17, 10), end: -1, words: "Tomorrow 5:10 PM" },
            { tag: "can't play, no times", status: "unavailable", start: -1, end: -1, words: "" },
            { tag: "unknown, both times", status: "unknown", start: at(12, 2, 17, 10), end: at(12, 2, 19, 5), words: "Today 5:10 PM – 7:05 PM" },
            { tag: "unknown, start only", status: "unknown", start: at(12, 5, 9, 0), end: -1, words: "Sat 9:00 AM" },
            { tag: "unknown, no times", status: "unknown", start: -1, end: -1, words: "" },
            { tag: "a state the app does not know", status: "paused", start: at(12, 2, 17, 10), end: -1, words: "Today 5:10 PM" }
        ]
    }
    function test_card_time_every_row(data) {
        compare(text.cardTime(data.status, data.start, data.end, now), data.words)
    }

    // A time that is not there may come as -1, NaN, Infinity, null or undefined: all read alike.
    function test_card_time_takes_any_missing_time_as_not_there() {
        var missing = [-1, -5, NaN, Infinity, -Infinity, null, undefined]
        for (var i = 0; i < missing.length; ++i) {
            compare(text.cardTime("live", missing[i], missing[i], now), "")
            compare(text.cardTime("live", at(12, 2, 17, 30), missing[i], now), "Started 5:30 PM")
            compare(text.cardTime("scheduled", missing[i], at(12, 2, 21, 0), now), "")
            compare(text.cardTime("ended", at(12, 2, 13, 0), missing[i], now), "")
            compare(text.progress("live", missing[i], at(12, 2, 19, 0), now), -1)
            compare(text.headerTime("live", -1, missing[i], now), "On now")
            compare(text.whenWords("scheduled", missing[i], -1, now), "Not started yet")
            compare(text.aboutWhen(missing[i], at(12, 2, 19, 0), now), "")
        }
    }

    // The player's top line: the listed end, with no start.
    function test_card_time_as_the_player_calls_it() {
        compare(text.cardTime("live", -1, at(12, 2, 19, 20), now), "Until 7:20 PM")
        compare(text.cardTime("live", -1, at(12, 3, 1, 0), now), "Until Thu 1:00 AM")
        compare(text.cardTime("live", -1, at(12, 5, 1, 0), now), "Until Sat 1:00 AM")
        compare(text.cardTime("live", -1, -1, now), "")
        compare(text.cardTime("live", -1, NaN, now), "")
        // A day later the same end reads by its day.
        compare(text.cardTime("live", -1, at(12, 3, 19, 20), now), "Until Thu 7:20 PM")
        compare(text.cardTime("live", -1, at(12, 3, 19, 20), at(12, 3, 0, 5)), "Until 7:20 PM")
    }

    // A live end that has passed gives no "Until" line; one more than six days away reads with
    // its date, as the scheduled form does.
    function test_card_time_of_a_live_end_across_days() {
        // Late on Wednesday, as a person would see it.
        var late = at(12, 2, 23, 0)
        compare(text.cardTime("live", -1, at(12, 1, 23, 0), late), "")
        compare(text.cardTime("live", -1, at(12, 20, 1, 0), late), "Until Dec 20, 1:00 AM")
        compare(text.cardTime("live", -1, at(12, 3, 1, 0), late), "Until Thu 1:00 AM")
        // Midnight: an end just after it, seen just before and just after.
        compare(text.cardTime("live", -1, at(12, 3, 0, 30), at(12, 2, 23, 59)), "Until Thu 12:30 AM")
        compare(text.cardTime("live", -1, at(12, 3, 0, 30), at(12, 3, 0, 0)), "Until 12:30 AM")
        compare(text.cardTime("live", -1, at(12, 3, 0, 0), at(12, 3, 0, 0)), "")
        compare(text.cardTime("live", -1, at(12, 3, 0, 0), at(12, 3, 0, 1)), "")
        // The heading of one programme and the player's top line follow.
        compare(text.headerTime("live", at(12, 1, 21, 0), at(12, 1, 23, 0), now), "On now")
        compare(text.headerTime("live", -1, at(12, 20, 1, 0), now), "On now · Until Dec 20, 1:00 AM")
    }

    // A programme still listed as coming whose start has passed says it was due, never "Starts".
    function test_when_words_of_a_start_that_has_passed() {
        compare(text.whenWords("scheduled", at(12, 2, 17, 0), -1, now), "Was due today at 5:00 PM")
        compare(text.whenWords("scheduled", at(12, 1, 19, 0), -1, now), "Was due on December 1 at 7:00 PM")
        compare(text.whenWords("scheduled", at(11, 28, 19, 0), -1, now), "Was due on November 28 at 7:00 PM")
        // Midnight: a start just before it, seen just after, and one just after it, seen before.
        compare(text.whenWords("scheduled", at(12, 2, 23, 50), -1, at(12, 3, 0, 5)), "Was due on December 2 at 11:50 PM")
        compare(text.whenWords("scheduled", at(12, 3, 0, 0), -1, at(12, 2, 23, 59)), "Starts tomorrow at 12:00 AM")
        compare(text.whenWords("scheduled", at(12, 3, 0, 0), -1, at(12, 3, 0, 0)), "Starts today at 12:00 AM")
        // The rest read as before.
        compare(text.whenWords("scheduled", -1, -1, now), "Not started yet")
        compare(text.whenWords("scheduled", at(12, 2, 19, 0), -1, now), "Starts today at 7:00 PM")
        compare(text.whenWords("scheduled", at(12, 3, 19, 0), -1, now), "Starts tomorrow at 7:00 PM")
        compare(text.whenWords("scheduled", at(12, 8, 19, 0), -1, now), "Starts on Tuesday at 7:00 PM")
        compare(text.whenWords("scheduled", at(12, 9, 19, 0), -1, now), "Starts on December 9 at 7:00 PM")
        // The card's own line of a start that has passed has no "Starts" in it and stays.
        compare(text.cardTime("scheduled", at(12, 1, 19, 0), -1, now), "Dec 1, 7:00 PM")
    }

    // ---- one programme's lines ----

    function test_header_and_when_words() {
        compare(text.headerTime("live", at(12, 2, 17, 30), at(12, 2, 19, 20), now), "On now · Until 7:20 PM")
        compare(text.headerTime("live", -1, at(12, 3, 1, 0), now), "On now · Until Thu 1:00 AM")
        compare(text.headerTime("live", at(12, 2, 17, 30), -1, now), "On now")
        compare(text.headerTime("live", -1, -1, now), "On now")
        compare(text.headerTime("scheduled", at(12, 2, 19, 0), -1, now), "Later")
        compare(text.headerTime("ended", -1, at(12, 2, 15, 0), now), "Ended")
        compare(text.headerTime("unavailable", at(12, 2, 17, 10), at(12, 2, 19, 5), now), "Can't play now")
        compare(text.headerTime("unknown", at(12, 2, 17, 10), at(12, 2, 19, 5), now), "")

        compare(text.whenWords("scheduled", at(12, 2, 19, 0), -1, now), "Starts today at 7:00 PM")
        compare(text.whenWords("scheduled", at(12, 3, 19, 0), -1, now), "Starts tomorrow at 7:00 PM")
        compare(text.whenWords("scheduled", at(12, 5, 19, 0), -1, now), "Starts on Saturday at 7:00 PM")
        compare(text.whenWords("scheduled", at(12, 8, 19, 0), -1, now), "Starts on Tuesday at 7:00 PM")
        compare(text.whenWords("scheduled", at(12, 9, 19, 0), -1, now), "Starts on December 9 at 7:00 PM")
        compare(text.whenWords("scheduled", at(11, 28, 19, 0), -1, now), "Was due on November 28 at 7:00 PM")
        compare(text.whenWords("scheduled", -1, -1, now), "Not started yet")
        compare(text.whenWords("ended", at(12, 2, 13, 0), at(12, 2, 15, 0), now), "Ended at 3:00 PM")
        compare(text.whenWords("ended", -1, at(11, 19, 15, 0), now), "Ended on November 19 at 3:00 PM")
        compare(text.whenWords("ended", at(12, 2, 13, 0), -1, now), "This has ended.")
        compare(text.whenWords("live", at(12, 2, 17, 0), at(12, 2, 19, 0), now), "")
        compare(text.whenWords("unknown", at(12, 2, 17, 0), at(12, 2, 19, 0), now), "")
    }

    function test_about_when_data() {
        return [
            { tag: "today, the same half of the day", start: at(12, 2, 17, 30), end: at(12, 2, 19, 20), words: "Today, 5:30 – 7:20 PM" },
            { tag: "today, across noon", start: at(12, 2, 11, 30), end: at(12, 2, 13, 0), words: "Today, 11:30 AM – 1:00 PM" },
            { tag: "tomorrow", start: at(12, 3, 19, 0), end: at(12, 3, 21, 0), words: "Tomorrow, 7:00 – 9:00 PM" },
            { tag: "Saturday", start: at(12, 5, 19, 0), end: at(12, 5, 21, 0), words: "Saturday, 7:00 – 9:00 PM" },
            { tag: "a week on", start: at(12, 9, 19, 0), end: at(12, 9, 21, 0), words: "December 9, 7:00 – 9:00 PM" },
            { tag: "gone by", start: at(11, 28, 19, 0), end: at(11, 28, 21, 0), words: "November 28, 7:00 – 9:00 PM" },
            { tag: "start only", start: at(12, 2, 19, 0), end: -1, words: "Today, 7:00 PM" },
            { tag: "ends another day", start: at(12, 2, 23, 0), end: at(12, 3, 1, 0), words: "Today, 11:00 PM – Thu 1:00 AM" },
            { tag: "both in the morning", start: at(12, 2, 9, 0), end: at(12, 2, 10, 30), words: "Today, 9:00 – 10:30 AM" },
            { tag: "end only", start: -1, end: at(12, 2, 19, 0), words: "" },
            { tag: "no times", start: -1, end: -1, words: "" }
        ]
    }
    function test_about_when(data) {
        compare(text.aboutWhen(data.start, data.end, now), data.words)
    }

    function test_progress_clamps() {
        compare(text.progress("live", at(12, 2, 17, 0), at(12, 2, 19, 0), now), 0.5)
        compare(text.progress("live", at(12, 2, 18, 30), at(12, 2, 19, 0), now), 0)
        compare(text.progress("live", at(12, 2, 16, 0), at(12, 2, 17, 0), now), 1)
        compare(text.progress("scheduled", at(12, 2, 17, 0), at(12, 2, 19, 0), now), -1)
        compare(text.progress("ended", at(12, 2, 17, 0), at(12, 2, 19, 0), now), -1)
        compare(text.progress("live", at(12, 2, 17, 0), -1, now), -1)
        compare(text.progress("live", at(12, 2, 19, 0), at(12, 2, 19, 0), now), -1)
        compare(text.progress("live", at(12, 2, 19, 0), at(12, 2, 17, 0), now), -1)
    }

    // ---- instant ----

    function test_instant_reads_starts_at_and_ends_at_only() {
        var start = new Date(2026, 11, 2, 17, 30)
        var end = new Date(2026, 11, 2, 19, 20)
        var item = Object.freeze({ startsAt: start, endsAt: end, startsAtUtc: new Date(2020, 0, 1), endsAtLocal: new Date(2020, 0, 1) })
        compare(text.instant(item, "starts"), start.getTime())
        compare(text.instant(item, "ends"), end.getTime())
        // The other names are never read.
        var others = Object.freeze({ startsAtUtc: start, startsAtLocal: start, endsAtUtc: end, endsAtLocal: end })
        compare(text.instant(others, "starts"), -1)
        compare(text.instant(others, "ends"), -1)
        // Not there, in every way it can be not there: -1, never NaN.
        var missing = [{}, { startsAt: undefined, endsAt: undefined }, { startsAt: null, endsAt: null },
                       { startsAt: new Date(NaN), endsAt: new Date(NaN) }, { startsAt: NaN, endsAt: Infinity },
                       { startsAt: "", endsAt: "" }, { startsAt: "2026-12-02T17:30:00Z", endsAt: "soon" }]
        for (var i = 0; i < missing.length; ++i) {
            compare(text.instant(missing[i], "starts"), -1)
            compare(text.instant(missing[i], "ends"), -1)
            verify(!isNaN(text.instant(missing[i], "starts")))
        }
        compare(text.instant(null, "starts"), -1)
        compare(text.instant(undefined, "ends"), -1)
        // A row's own times, already milliseconds, read as they are.
        compare(text.instant({ startsAt: 1764700000000, endsAt: -1 }, "starts"), 1764700000000)
        compare(text.instant({ startsAt: 1764700000000, endsAt: -1 }, "ends"), -1)
        // Only "starts" and "ends" are asked.
        compare(text.instant(item, "middle"), -1)
    }

    // ---- likenessOf ----

    function test_likeness_ignores_the_sealed_key() {
        var start = new Date(2026, 11, 2, 17, 30, 12)
        function programme(fields) {
            var out = { providerId: "7f9c2d6e-4b1a-4c3e-9d2f-1a2b3c4d5e6f", itemKey: "sealed-key-0000000001",
                        itemType: "event", title: "Harbor City FC vs Northgate United", subtitle: "League · Matchday 14",
                        status: "live", startsAt: start, endsAt: new Date(2026, 11, 2, 19, 20) }
            for (var key in fields) {
                out[key] = fields[key]
            }
            return Object.freeze(out)
        }
        var first = text.likenessOf(programme({}))
        compare(first, ["7f9c2d6e-4b1a-4c3e-9d2f-1a2b3c4d5e6f", "event", "harbor city fc vs northgate united",
                        "league · matchday 14", String(Math.floor(start.getTime() / 60000))].join("\u001f"))
        // A new sealed key, a new state, a new end, new seconds of the start: the same card.
        compare(text.likenessOf(programme({ itemKey: "sealed-key-0000000002", status: "ended",
                                            endsAt: new Date(2026, 11, 2, 20, 0),
                                            startsAt: new Date(2026, 11, 2, 17, 30, 48) })), first)
        // Case and spaces round the title and the second line are ignored.
        compare(text.likenessOf(programme({ title: "  HARBOR CITY FC VS NORTHGATE UNITED ", subtitle: "League · MATCHDAY 14 " })), first)
        // Another add-on, kind, title, second line or minute of the start: another card.
        verify(text.likenessOf(programme({ providerId: "another" })) !== first)
        verify(text.likenessOf(programme({ itemType: "channel" })) !== first)
        verify(text.likenessOf(programme({ title: "Evening Bulletin" })) !== first)
        verify(text.likenessOf(programme({ subtitle: "Matchday 15" })) !== first)
        verify(text.likenessOf(programme({ startsAt: new Date(2026, 11, 2, 17, 31) })) !== first)
        // No start, and no title: still a likeness, never "NaN" or "undefined".
        var bare = text.likenessOf(Object.freeze({ providerId: "p", itemType: "channel" }))
        compare(bare, ["p", "channel", "", "", ""].join("\u001f"))
        compare(text.likenessOf(Object.freeze({ providerId: "p", itemType: "channel", title: "News 1", startsAt: undefined })),
                ["p", "channel", "news 1", "", ""].join("\u001f"))
        compare(text.likenessOf(null), ["", "", "", "", ""].join("\u001f"))
    }

    // ---- an add-on's words ----

    function test_nameless_addon_words() {
        compare(text.addonName("Local Channels"), "Local Channels")
        compare(text.addonName("Local Channels", true), "Local Channels")
        compare(text.addonName(""), "This add-on")
        compare(text.addonName("   "), "This add-on")
        compare(text.addonName(undefined), "This add-on")
        compare(text.addonName("", true), "this add-on")
        compare(text.connectWords("Local Channels", false), "Connect Local Channels…")
        compare(text.connectWords("Local Channels", true), "Reconnect Local Channels…")
        compare(text.connectWords("", false), "Connect the add-on…")
        compare(text.connectWords("", true), "Reconnect the add-on…")
        compare(text.connectWords(null), "Connect the add-on…")
        compare(text.needsAccountWords("Local Channels"), "Local Channels needs its account.")
        compare(text.needsAccountWords(""), "This add-on needs its account.")
        compare(text.unreachedWords(cppList(["Local Channels"])), "Couldn't reach Local Channels.")
        compare(text.unreachedWords(cppList([""])), "Couldn't reach this add-on.")
        compare(text.unreachedWords(cppList(["Local Channels", "Metro Sports"])), "Couldn't reach Local Channels and Metro Sports.")
        compare(text.unreachedWords(cppList(["Local Channels", ""])), "Couldn't reach Local Channels and this add-on.")
        compare(text.unreachedWords(["A", "B", "C"]), "Couldn't reach 3 add-ons.")
        compare(text.unreachedWords([]), "")

        // The notice line, the calm panel and one programme's line say the nameless forms too.
        var owner = text.notice("account", { isOwner: true, name: "", reconnect: false, addonId: "p" })
        compare(owner.text, "This add-on needs its account.")
        compare(owner.button, "Connect the add-on…")
        compare(text.notice("account", { isOwner: true, name: "", reconnect: true }).button, "Reconnect the add-on…")
        compare(text.panel("nothingReady", { isOwner: true, addons: cppList([{ name: "", reasonWords: "Needs its account connected",
                                                                              needsAccount: true, reconnect: false }]) }).line,
                "This add-on: Needs its account connected.")
        compare(text.programmeLine("nothingToPlay", { name: "" }).note, "This add-on has nothing to play for this yet.")
        compare(text.programmeLine("unavailable", { name: "" }).note, "This add-on says it isn't available now.")
        compare(text.programmeLine("account", { isOwner: true, name: "", reconnect: true }).button, "Reconnect the add-on…")
    }

    function test_addon_reasons_data() {
        return [
            { tag: "account required", addon: { readiness: "needs_account", disabledReason: "account_required" }, words: "Needs its account connected" },
            { tag: "account, by its lists' failure", addon: { readiness: "ready", disabledReason: "" }, error: { code: "LIVE_ACCOUNT_REQUIRED" }, words: "Needs its account connected" },
            { tag: "account, by readiness alone", addon: { readiness: "needs_account", disabledReason: "" }, words: "Needs its account connected" },
            { tag: "add-on turned off", addon: { readiness: "disabled", disabledReason: "extension_disabled" }, words: "Turned off" },
            { tag: "copy turned off", addon: { readiness: "disabled", disabledReason: "instance_disabled" }, words: "Turned off" },
            { tag: "not trusted", addon: { readiness: "disabled", disabledReason: "provider_untrusted" }, words: "Not trusted, so turned off" },
            { tag: "unhealthy", addon: { readiness: "unavailable", disabledReason: "provider_unhealthy" }, words: "Not working right now" },
            { tag: "starting", addon: { readiness: "unavailable", disabledReason: "runtime_not_ready" }, words: "Still starting" },
            { tag: "degraded, no lists", addon: { readiness: "degraded", disabledReason: "provider_degraded" }, words: "Not working well" },
            { tag: "degraded, lists timed out", addon: { readiness: "degraded", disabledReason: "provider_degraded" }, error: { code: "LIVE_PROVIDER_TIMEOUT" }, words: "Didn't answer in time" },
            { tag: "lists timed out", addon: { readiness: "ready" }, error: { code: "LIVE_PROVIDER_TIMEOUT" }, words: "Didn't answer in time" },
            { tag: "lists unreadable", addon: { readiness: "ready" }, error: { code: "LIVE_CONTRACT_INVALID" }, words: "Sent something Elixir can't read" },
            { tag: "lists unavailable", addon: { readiness: "ready" }, error: { code: "LIVE_PROVIDER_UNAVAILABLE" }, words: "Couldn't be reached" },
            { tag: "lists, another failure", addon: { readiness: "ready" }, error: { code: "LIVE_INTERNAL_ERROR" }, words: "Couldn't be reached" },
            { tag: "ready, no lists", addon: { readiness: "ready", disabledReason: "" }, words: "Has no lists yet" },
            { tag: "ready, nothing said", addon: {}, words: "Has no lists yet" },
            { tag: "a reason the app does not know", addon: { readiness: "disabled", disabledReason: "provider_quarantined" }, words: "Can't be used now" },
            { tag: "unavailable, no reason", addon: { readiness: "unavailable", disabledReason: "" }, words: "Can't be used now" },
            { tag: "turned off, no reason", addon: { readiness: "disabled" }, words: "Can't be used now" }
        ]
    }
    function test_addon_reasons(data) {
        var addon = Object.freeze(data.addon)
        var error = data.error === undefined ? null : Object.freeze(data.error)
        compare(text.addonReason(addon, error), data.words)
    }

    function test_untitled() {
        compare(text.untitled("Evening Bulletin"), "Evening Bulletin")
        compare(text.untitled("  Evening Bulletin "), "Evening Bulletin")
        compare(text.untitled(""), "Untitled")
        compare(text.untitled("   "), "Untitled")
        compare(text.untitled(undefined), "Untitled")
        compare(text.untitled(null), "Untitled")
        compare(text.playName(""), "Play Untitled")
        compare(text.playName("News 1"), "Play News 1")
    }

    function test_picture_words() {
        compare(text.pictureLine({ quality: "1080p", language: "English" }), "1080p · English")
        compare(text.pictureLine({ quality: "720p", language: "" }), "720p")
        compare(text.pictureLine({ quality: "", language: "English" }), "English")
        compare(text.pictureLine({ quality: "", language: "" }), "")
        compare(text.pictureLine(null), "")
        compare(text.pictureLabel("Main feed", 1), "Main feed")
        compare(text.pictureLabel("", 2), "Picture 2")
        compare(text.watchName("Backup feed"), "Watch Backup feed")
        compare(text.watchName(""), "Watch")
    }

    // A picture's language is said by its name, as the film player names a track's; "und" and a
    // code the app cannot name are left out rather than shown as they came.
    function test_picture_language_by_its_name_data() {
        return [
            { tag: "en", language: "en", line: "1080p · English", name: "English" },
            { tag: "eng", language: "eng", line: "1080p · English", name: "English" },
            { tag: "fr", language: "fr", line: "1080p · French", name: "French" },
            { tag: "pt-BR", language: "pt-BR", line: "1080p · Portuguese (Brazil)", name: "Portuguese (Brazil)" },
            { tag: "a full name", language: "English", line: "1080p · English", name: "English" },
            { tag: "und", language: "und", line: "1080p", name: "" },
            { tag: "UND", language: "UND", line: "1080p", name: "" },
            { tag: "empty", language: "", line: "1080p", name: "" },
            { tag: "spaces", language: "  ", line: "1080p", name: "" },
            { tag: "not there", language: undefined, line: "1080p", name: "" },
            { tag: "null", language: null, line: "1080p", name: "" },
            { tag: "unknown code", language: "qqz", line: "1080p", name: "" },
            { tag: "unknown code with a region", language: "qq-ZZ", line: "1080p", name: "" }
        ]
    }
    function test_picture_language_by_its_name(data) {
        compare(text.languageWords(data.language), data.name)
        compare(text.pictureLine({ quality: "1080p", language: data.language }), data.line)
        compare(text.pictureLine({ quality: "", language: data.language }), data.name)
    }

    // ---- the pages' lines ----

    function test_panels_data() {
        var unreached = { words: "The add-on isn't working right now.", canRetry: true, needsAccount: false, tone: "calm" }
        var noAnswer = { words: "Elixir didn't get an answer from the server.", canRetry: true, needsAccount: false, tone: "calm" }
        var fixed = { words: "Your sign-in has run out. Sign out and sign in again.", canRetry: false, needsAccount: false, tone: "calm" }
        var one = [{ name: "Local Channels", reasonWords: "Needs its account connected", needsAccount: true, reconnect: false }]
        var oneAgain = [{ name: "Local Channels", reasonWords: "Needs its account connected", needsAccount: true, reconnect: true }]
        var oneOff = [{ name: "Local Channels", reasonWords: "Turned off", needsAccount: false, reconnect: false }]
        var two = [{ name: "Local Channels", reasonWords: "Turned off" }, { name: "Metro Sports", reasonWords: "Still starting" }]
        return [
            { tag: "off, owner", state: "off", ctx: { isOwner: true },
              p: ["Live TV is switched off on this server.", "It is switched on in the server's own settings, not from the app.", "", ""] },
            { tag: "off, someone else", state: "off", ctx: { isOwner: false }, p: ["Live TV is switched off on this server.", "", "", ""] },
            { tag: "no Live TV, owner", state: "noLive", ctx: { isOwner: true },
              p: ["No Live TV yet", "Add an add-on that brings live channels.", "Open the add-on store", "openStore"] },
            { tag: "no Live TV, someone else", state: "noLive", ctx: { isOwner: false },
              p: ["There's no Live TV for you here yet.", "Ask the owner of the server.", "", ""] },
            { tag: "not allowed", state: "notAllowed", ctx: { isOwner: true }, p: ["You can't see Live TV on this server.", "", "", ""] },
            { tag: "unreachable, retrying", state: "unreachable", ctx: { retrying: true, failure: unreached },
              p: ["Could not reach Live TV.", "Elixir keeps trying by itself.", "Try again", "retry"] },
            { tag: "unreachable, after", state: "unreachable", ctx: { retrying: false, failure: unreached },
              p: ["Could not reach Live TV.", "The add-on isn't working right now.", "Try again", "retry"] },
            { tag: "unreachable, no answer", state: "unreachable", ctx: { retrying: false, failure: noAnswer },
              p: ["Could not reach Live TV.", "", "Try again", "retry"] },
            { tag: "unreachable, trying cannot help", state: "unreachable", ctx: { retrying: false, failure: fixed },
              p: ["Could not reach Live TV.", "Your sign-in has run out. Sign out and sign in again.", "", ""] },
            { tag: "unreachable, nothing known", state: "unreachable", ctx: {}, p: ["Could not reach Live TV.", "", "Try again", "retry"] },
            // The server was reached: the panel says what was read, never that it could not reach it.
            { tag: "unreachable, an answer Elixir doesn't understand", state: "unreachable",
              ctx: { retrying: false, failure: { words: "The server answered in a way Elixir doesn't understand.", canRetry: true,
                                                 needsAccount: false, tone: "calm" } },
              p: ["The server answered in a way Elixir doesn't understand.", "", "Try again", "retry"] },
            { tag: "nothing ready, one, owner", state: "nothingReady", ctx: { isOwner: true, addons: one },
              p: ["Live TV can't be shown right now.", "Local Channels: Needs its account connected.", "Connect Local Channels…", "connect"] },
            { tag: "nothing ready, one again, owner", state: "nothingReady", ctx: { isOwner: true, addons: oneAgain },
              p: ["Live TV can't be shown right now.", "Local Channels: Needs its account connected.", "Reconnect Local Channels…", "connect"] },
            { tag: "nothing ready, one, someone else", state: "nothingReady", ctx: { isOwner: false, addons: one },
              p: ["Live TV can't be shown right now.", "Local Channels: Needs its account connected.", "", ""] },
            { tag: "nothing ready, one turned off", state: "nothingReady", ctx: { isOwner: true, addons: oneOff },
              p: ["Live TV can't be shown right now.", "Local Channels: Turned off.", "", ""] },
            { tag: "nothing ready, two", state: "nothingReady", ctx: { isOwner: true, addons: two },
              p: ["Live TV can't be shown right now.", "None of your add-ons that bring Live TV can be used now.", "", ""] },
            { tag: "nothing matches", state: "noMatch", ctx: {}, p: ["Nothing matches these filters.", "", "Clear filters", "clearFilters"], icon: "sliders" },
            { tag: "an empty list", state: "emptyList", ctx: {}, p: ["Nothing on this list right now.", "", "", ""] },
            { tag: "a list that failed", state: "listFailed", ctx: { failure: unreached },
              p: ["Couldn't read this list.", "The add-on isn't working right now.", "Try again", "retry"] },
            { tag: "a list that failed for good", state: "listFailed", ctx: { failure: fixed },
              p: ["Couldn't read this list.", "Your sign-in has run out. Sign out and sign in again.", "", ""] },
            { tag: "no panel", state: "shown", ctx: {}, p: ["", "", "", ""], icon: "" }
        ]
    }
    function test_panels(data) {
        var ctx = {}
        for (var key in data.ctx) {
            ctx[key] = key === "addons" ? cppList(data.ctx[key]) : data.ctx[key]
        }
        var p = text.panel(data.state, Object.freeze(ctx))
        compare(p.text, data.p[0])
        compare(p.line, data.p[1])
        compare(p.button, data.p[2])
        compare(p.action, data.p[3])
        compare(p.icon, data.icon === undefined ? "live" : data.icon)
        compare(Object.keys(p).sort().join(","), "action,button,icon,line,text")
    }

    function test_notices_data() {
        return [
            { tag: "VPN", kind: "vpn", ctx: { isOwner: true },
              n: ["orange", "Live TV must use the VPN, and the VPN isn't ready.", "", "Set it up", "setUp"] },
            { tag: "account, owner", kind: "account", ctx: { isOwner: true, name: "Local Channels", reconnect: false, addonId: "p1" },
              n: ["orange", "Local Channels needs its account.", "", "Connect Local Channels…", "connect"], addonId: "p1" },
            { tag: "account again, owner", kind: "account", ctx: { isOwner: true, name: "Local Channels", reconnect: true, addonId: "p1" },
              n: ["orange", "Local Channels needs its account.", "", "Reconnect Local Channels…", "connect"], addonId: "p1" },
            { tag: "account, someone else", kind: "account", ctx: { isOwner: false, name: "Local Channels", reconnect: false, addonId: "p1" },
              n: ["calm", "Local Channels needs its account.", "Ask the owner of the server.", "", ""], addonId: "p1" },
            { tag: "account after a failed Refresh, owner", kind: "account",
              ctx: { isOwner: true, name: "Local Channels", reconnect: false, addonId: "p1", checkFailed: true },
              n: ["orange", "Local Channels needs its account.", "Couldn't check again just now.", "Connect Local Channels…", "connect"], addonId: "p1" },
            { tag: "account after a failed Refresh, someone else", kind: "account",
              ctx: { isOwner: false, name: "Local Channels", reconnect: false, addonId: "p1", checkFailed: true },
              n: ["calm", "Local Channels needs its account.", "Couldn't check again just now. Ask the owner of the server.", "", ""], addonId: "p1" },
            { tag: "couldn't reach one", kind: "unreached", ctx: { names: ["Local Channels"] },
              n: ["calm", "Couldn't reach Local Channels.", "", "", ""] },
            { tag: "couldn't reach two", kind: "unreached", ctx: { names: ["Local Channels", "Metro Sports"] },
              n: ["calm", "Couldn't reach Local Channels and Metro Sports.", "", "", ""] },
            { tag: "couldn't reach three", kind: "unreached", ctx: { names: ["A", "B", "C"] },
              n: ["calm", "Couldn't reach 3 add-ons.", "", "", ""] },
            { tag: "older copy", kind: "stale", ctx: {}, n: ["calm", "This list may be out of date.", "", "Refresh", "refresh"] }
        ]
    }
    function test_notices(data) {
        var ctx = {}
        for (var key in data.ctx) {
            ctx[key] = key === "names" ? cppList(data.ctx[key]) : data.ctx[key]
        }
        var n = text.notice(data.kind, Object.freeze(ctx))
        compare(n.kind, data.kind)
        compare(n.tone, data.n[0])
        compare(n.text, data.n[1])
        compare(n.note, data.n[2])
        compare(n.button, data.n[3])
        compare(n.action, data.n[4])
        compare(n.addonId, data.addonId === undefined ? "" : data.addonId)
        compare(Object.keys(n).sort().join(","), "action,addonId,button,kind,note,text,tone")
    }
    function test_no_notice() {
        var n = text.notice("", {})
        compare(n.kind, "")
        compare(n.text, "")
        compare(text.notice("something new", {}).kind, "")
    }

    function test_programme_lines_data() {
        var unreached = { words: "The add-on isn't working right now.", canRetry: true, needsAccount: false, tone: "calm" }
        var fixed = { words: "You can't see Live TV on this server.", canRetry: false, needsAccount: false, tone: "calm" }
        return [
            { tag: "nothing to play", kind: "nothingToPlay", ctx: { name: "Local Channels" },
              l: ["calm", "This can't play right now", "Local Channels has nothing to play for this yet.", "Check again", "check"] },
            { tag: "can't play now", kind: "unavailable", ctx: { name: "Local Channels" },
              l: ["calm", "This can't play right now", "Local Channels says it isn't available now.", "Check again", "check"] },
            { tag: "account, owner", kind: "account", ctx: { isOwner: true, name: "Local Channels", reconnect: false },
              l: ["orange", "Local Channels needs its account.", "", "Connect Local Channels…", "connect"] },
            { tag: "account again, owner", kind: "account", ctx: { isOwner: true, name: "Local Channels", reconnect: true },
              l: ["orange", "Local Channels needs its account.", "", "Reconnect Local Channels…", "connect"] },
            { tag: "account, someone else", kind: "account", ctx: { isOwner: false, name: "Local Channels" },
              l: ["calm", "Local Channels needs its account.", "Ask the owner of the server.", "", ""] },
            { tag: "read failed", kind: "failed", ctx: { failure: unreached },
              l: ["calm", "Couldn't read this programme.", "The add-on isn't working right now.", "Try again", "check"] },
            { tag: "read failed for good", kind: "failed", ctx: { failure: fixed },
              l: ["calm", "Couldn't read this programme.", "You can't see Live TV on this server.", "", ""] },
            { tag: "no line", kind: "", ctx: {}, l: ["calm", "", "", "", ""] }
        ]
    }
    function test_programme_lines(data) {
        var l = text.programmeLine(data.kind, Object.freeze(data.ctx))
        compare(l.tone, data.l[0])
        compare(l.text, data.l[1])
        compare(l.note, data.l[2])
        compare(l.button, data.l[3])
        compare(l.action, data.l[4])
        compare(Object.keys(l).sort().join(","), "action,button,note,text,tone")
    }

    function test_programme_line_and_badges() {
        compare(text.subtitleLine("League · Matchday 14", cppList(["Football"])), "League · Matchday 14 · Football")
        compare(text.subtitleLine("League · Matchday 14", cppList(["Football", "Sport"])), "League · Matchday 14 · Football, Sport")
        compare(text.subtitleLine("Football", cppList(["football"])), "Football")
        compare(text.subtitleLine("", cppList(["Drama", "Classic"])), "Drama, Classic")
        compare(text.subtitleLine("Matchday 14", cppList([])), "Matchday 14")
        compare(text.subtitleLine("", null), "")

        // A "Replay" badge is left out only when nothing can play; every other badge as sent.
        compare(text.programmeBadges(cppList(["Replay", "HD"]), false).join("|"), "HD")
        compare(text.programmeBadges(cppList([" replay ", "HD"]), false).join("|"), "HD")
        compare(text.programmeBadges(cppList(["Replay", "HD"]), true).join("|"), "Replay|HD")
        compare(text.programmeBadges(null, false).length, 0)

        compare(text.cardFoot("Until 7:20 PM", "Local Channels"), "Until 7:20 PM  ·  Local Channels")
        compare(text.cardFoot("Until 7:20 PM", ""), "Until 7:20 PM")
        compare(text.cardFoot("", "Local Channels"), "Local Channels")
        compare(text.cardDescription("On now", "Until 7:20 PM"), "On now, Until 7:20 PM")
        compare(text.cardDescription("", "Today 7:00 PM"), "Today 7:00 PM")
        compare(text.cardDescription("", ""), "")
        compare(text.filterButtonWords(0), "Filter")
        compare(text.filterButtonWords(2), "Filter · 2")
    }

    function test_filter_labels() {
        compare(text.filterLabel({ label: "Sport", type: "single_select" }), "Sport")
        compare(text.filterLabel({ label: "", type: "single_select" }), "Filter")
        compare(text.filterLabel({ label: "", type: "multi_select" }), "Filter")
        compare(text.filterLabel({ label: "", type: "toggle" }), "Filter")
        compare(text.filterLabel({ label: "", type: "search" }), "Search")
        compare(text.filterLabel({ label: "", type: "date" }), "Date")
        compare(text.filterLabel(null), "Filter")
        compare(text.optionLabel({ label: "Football", value: "football" }), "Football")
        compare(text.optionLabel({ label: "", value: "football" }), "football")
        compare(text.optionLabel({}), "Option")
        compare(text.searchPlaceholder({ label: "Find a channel", type: "search" }), "Find a channel")
        compare(text.searchPlaceholder({ label: "", type: "search" }), "Search")
    }

    // The fold holds the technical words in grey: the add-on, the programme's key, each picture
    // with its key and kind, and after a failure the code and the server's sentence, as sent.
    function test_fold_rows() {
        var rows = text.foldRows({ name: "Local Channels", itemKey: "sealed-key-0000000001",
                                   pictures: cppList([{ key: "pick-0000000000000001", label: "Main feed", protocolHint: "hls" },
                                                      { key: "pick-0000000000000002", label: "", protocolHint: "" }]),
                                   failure: { code: "LIVE_PROVIDER_TIMEOUT", message: "The Live provider did not respond in time." } })
        var flat = []
        for (var i = 0; i < rows.length; ++i) {
            flat.push(rows[i].label + "=" + rows[i].value)
        }
        compare(flat.join("|"), ["Add-on=Local Channels", "Programme key=sealed-key-0000000001",
                                 "Main feed=pick-0000000000000001 · hls", "Picture 2=pick-0000000000000002",
                                 "Code=LIVE_PROVIDER_TIMEOUT", "The server said=The Live provider did not respond in time."].join("|"))
        compare(text.foldRows({ name: "", itemKey: "k", pictures: [] }).length, 2)
        compare(text.foldRows({ name: "", itemKey: "k", pictures: [] })[0].value, "This add-on")
    }

    // After an answer Elixir could not read, the fold shows the server's own code and words, not
    // the app's; every other failure shows its code and words as before.
    function test_fold_rows_show_the_servers_own_code() {
        function flat(rows) {
            var out = []
            for (var i = 0; i < rows.length; ++i) {
                out.push(rows[i].label + "=" + rows[i].value)
            }
            return out.join("|")
        }
        var unread = text.foldRows({ name: "Local Channels", itemKey: "k", pictures: [],
                                     failure: Object.freeze({ code: "LIVE_CLIENT_UNKNOWN_ANSWER",
                                                              message: "The server answered in a way Elixir doesn't understand.",
                                                              serverCode: "LIVE_NOT_YET_KNOWN",
                                                              serverMessage: "A Live answer this app does not know." }) })
        compare(flat(unread), "Add-on=Local Channels|Programme key=k|Code=LIVE_NOT_YET_KNOWN|The server said=A Live answer this app does not know.")
        // The server sent no words: the row is still there, empty.
        var bare = text.foldRows({ name: "Local Channels", itemKey: "k", pictures: [],
                                   failure: { code: "LIVE_CLIENT_UNKNOWN_ANSWER", message: "x", serverCode: "LIVE_NOT_YET_KNOWN", serverMessage: "" } })
        compare(flat(bare), "Add-on=Local Channels|Programme key=k|Code=LIVE_NOT_YET_KNOWN|The server said=")
        // An empty server code keeps today's rows.
        var empty = text.foldRows({ name: "Local Channels", itemKey: "k", pictures: [],
                                    failure: { code: "LIVE_CLIENT_NETWORK", message: "The Live request could not be completed.", serverCode: "" } })
        compare(flat(empty), "Add-on=Local Channels|Programme key=k|Code=LIVE_CLIENT_NETWORK|The server said=The Live request could not be completed.")
    }

    // ---- never on screen ----

    function forbiddenWords() {
        // Its own list, never the app's, so that a word dropped from the app's list is still caught.
        return /provider|catalog|egress|session|lease|relay|remux|failover|manifest|upstream|endpoint|token|payload|capabilit|grant|revision/i
    }

    // Every string the file can give, worked out from every input of the tests above; what the
    // add-on and the server send and the file passes through as sent (names, labels, and the
    // fold's values) is taken out before the check.
    function test_no_forbidden_word() {
        var all = []
        function take(value, where, served) {
            if (value === null || value === undefined) {
                return
            }
            if (typeof value === "string") {
                all.push([value, where, served || []])
                return
            }
            if (typeof value === "object") {
                for (var key in value) {
                    take(value[key], where + "." + key, served)
                }
            }
        }
        for (var name in text) {
            var v = text[name]
            if (name !== "parent" && name !== "objectName" && (typeof v === "string" || (v !== null && typeof v === "object"))) {
                take(v, name)
            }
        }
        var doings = [undefined, "browse", "play"]
        var wheres = [undefined, "index", "list", "programme"]
        var codes = test_reason_of_every_known_code_data()
        for (var c = 0; c < codes.length; ++c) {
            for (var d = 0; d < doings.length; ++d) {
                for (var w = 0; w < wheres.length; ++w) {
                    take(text.reasonOf(failure(codes[c].code, { message: codes[c].message || "", retryable: true }), doings[d], wheres[w]), "reasonOf")
                }
            }
        }
        take(text.reasonOf(failure("LIVE_SOMETHING_NEW", { retryable: true })), "reasonOf")
        take(text.reasonOf(null), "reasonOf")
        var statuses = ["live", "scheduled", "ended", "unavailable", "unknown", "", "paused"]
        var rows = test_card_time_every_row_data()
        for (var s = 0; s < statuses.length; ++s) {
            take(text.stateWord(statuses[s]), "stateWord")
            for (var r = 0; r < rows.length; ++r) {
                take(text.cardTime(statuses[s], rows[r].start, rows[r].end, now), "cardTime")
                take(text.headerTime(statuses[s], rows[r].start, rows[r].end, now), "headerTime")
                take(text.whenWords(statuses[s], rows[r].start, rows[r].end, now), "whenWords")
                take(text.aboutWhen(rows[r].start, rows[r].end, now), "aboutWhen")
            }
        }
        var reasons = test_addon_reasons_data()
        for (var a = 0; a < reasons.length; ++a) {
            take(text.addonReason(reasons[a].addon, reasons[a].error || null), "addonReason")
        }
        var panels = test_panels_data()
        for (var p = 0; p < panels.length; ++p) {
            var ctx = {}
            for (var key in panels[p].ctx) {
                ctx[key] = panels[p].ctx[key]
            }
            take(text.panel(panels[p].state, ctx), "panel", ["Local Channels", "Metro Sports"])
        }
        var notices = test_notices_data()
        for (var n = 0; n < notices.length; ++n) {
            take(text.notice(notices[n].kind, notices[n].ctx), "notice", ["Local Channels", "Metro Sports"])
        }
        var lines = test_programme_lines_data()
        for (var l = 0; l < lines.length; ++l) {
            take(text.programmeLine(lines[l].kind, lines[l].ctx), "programmeLine", ["Local Channels"])
        }
        var names = ["Local Channels", "", undefined]
        for (var m = 0; m < names.length; ++m) {
            take(text.addonName(names[m]), "addonName", ["Local Channels"])
            take(text.addonName(names[m], true), "addonName", ["Local Channels"])
            take(text.connectWords(names[m], false), "connectWords", ["Local Channels"])
            take(text.connectWords(names[m], true), "connectWords", ["Local Channels"])
            take(text.needsAccountWords(names[m]), "needsAccountWords", ["Local Channels"])
            take(text.unreachedWords([names[m]]), "unreachedWords", ["Local Channels"])
        }
        take(text.unreachedWords(["A", "B", "C"]), "unreachedWords")
        take(text.untitled(""), "untitled")
        take(text.playName(""), "playName")
        take(text.pictureLabel("", 3), "pictureLabel")
        take(text.watchName(""), "watchName")
        take(text.filterButtonWords(0), "filterButtonWords")
        take(text.filterButtonWords(4), "filterButtonWords")
        var kinds = ["single_select", "multi_select", "toggle", "search", "date", ""]
        for (var k = 0; k < kinds.length; ++k) {
            take(text.filterLabel({ label: "", type: kinds[k] }), "filterLabel")
            take(text.searchPlaceholder({ label: "", type: kinds[k] }), "searchPlaceholder")
        }
        take(text.optionLabel({}), "optionLabel")
        // The fold's labels are the app's own; its values are what was sent, and may hold anything.
        var fold = text.foldRows({ name: "", itemKey: "k", pictures: [{ key: "q", label: "", protocolHint: "hls" }],
                                   failure: { code: "LIVE_UPSTREAM_STALLED", message: "The Live upstream source is unavailable." } })
        for (var f = 0; f < fold.length; ++f) {
            take(fold[f].label, "foldRows.label")
        }

        verify(all.length > 1500, "only " + all.length + " strings")
        for (var i = 0; i < all.length; ++i) {
            var said = all[i][0]
            var cut = all[i][2]
            for (var j = 0; j < cut.length; ++j) {
                if (cut[j] !== "") {
                    said = said.split(cut[j]).join("")
                }
            }
            verify(!forbiddenWords().test(said), all[i][1] + " gives: " + all[i][0])
        }
    }

    // The part has no state: the same question always gives the same answer.
    function test_it_keeps_nothing() {
        var one = text.cardTime("live", at(12, 2, 17, 30), at(12, 2, 19, 20), now)
        text.cardTime("ended", -1, at(11, 19, 15, 0), now)
        text.panel("nothingReady", { isOwner: true, addons: [{ name: "X", reasonWords: "Turned off" }] })
        compare(text.cardTime("live", at(12, 2, 17, 30), at(12, 2, 19, 20), now), one)
    }
}
