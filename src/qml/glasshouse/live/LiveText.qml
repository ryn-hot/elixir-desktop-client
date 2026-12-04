import QtQuick
import "../player" as Player

// The words of Live TV and of one programme. Not visual and keeps nothing: every function gives
// words from what it is handed, so the list, a programme's page and the player can never say two
// things of the same failure or the same time.
//
// This is the one place that turns what the server says into the app's words:
//   reasonOf(error, doing, where)  a failure, as the client hands it, into a sentence, whether
//                                  trying again can help, whether an add-on's account is wanted,
//                                  and the tone
//   triesByItself(error, doing, where)  whether a page may try a read again by itself
//   stateWord, cardTime, progress, headerTime, whenWords, aboutWhen  the state and the times
//   instant(map, which)            a programme's start or end as milliseconds, -1 when not there
//   likenessOf(item)               what stays the same for one programme from read to read
//   languageWords(code)            a language by its name, through the film player's words;
//                                  "" for "und", nothing, or a code the app cannot name
//   panel(), notice(), programmeLine()  the pages' calm panels and lines
//
// A failure is matched by its code, never by the server's sentence, which is shown only in the
// fold for fixing problems. A time that is not there comes as -1 (or, to be safe, NaN, Infinity,
// null or undefined) and is never shown. Times are shown in the computer's own zone. Lists may be
// the client's own: they are read by their length, never asked whether they are arrays.
QtObject {
    id: root

    // ---- small helpers ----

    function words(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    function listOf(value) {
        return value !== null && value !== undefined && typeof value === "object" && typeof value.length === "number" ? value : []
    }
    // A time in milliseconds that is there: a finite number, not negative.
    function has(ms) {
        return typeof ms === "number" && isFinite(ms) && ms >= 0
    }

    // ---- words used on their own ----

    readonly property string untitledWords: "Untitled"
    readonly property string noImageWords: "No image"
    readonly property string askOwnerWords: "Ask the owner of the server."
    readonly property string tryAgainWords: "Try again"
    readonly property string checkAgainWords: "Check again"
    readonly property string refreshWords: "Refresh"
    readonly property string showMoreWords: "Show more"
    readonly property string stillLoadingWords: "Still loading…"
    readonly property string addonWords: "Add-on"
    readonly property string listsWords: "Lists"
    readonly property string filterWords: "Filter"
    readonly property string searchWords: "Search"
    readonly property string dateWords: "Date"
    readonly property string allWords: "All"
    readonly property string optionWords: "Option"
    readonly property string clearFiltersWords: "Clear filters"
    readonly property string anyDayWords: "Any day"
    readonly property string dateHelpWords: "Use a date like 2026-12-24."
    readonly property string watchWords: "Watch"
    readonly property string choosePictureWords: "Choose a picture"
    readonly property string aboutWords: "About this"
    readonly property string whenLabelWords: "When"
    readonly property string foldWords: "Details for fixing problems"
    // The title of the fold under a note left after a change, apart from the other folds so that
    // a row or a group never carries two folds of the same name.
    readonly property string noteFoldWords: "What the server answered"
    readonly property string movedOnWords: "This has moved on."
    readonly property string backToLiveWords: "Back to Live TV"
    readonly property string cannotPlayWords: "This can't play right now"
    readonly property string readProgrammeFailedWords: "Couldn't read this programme."
    readonly property string readListFailedWords: "Couldn't read this list."
    readonly property string vpnWords: "Live TV must use the VPN, and the VPN isn't ready."
    readonly property string setUpWords: "Set it up"
    readonly property string staleWords: "This list may be out of date."
    // The account line's note after the person's own Refresh failed.
    readonly property string checkFailedWords: "Couldn't check again just now."
    // A request a list's page made that the server no longer takes: the person is on Live TV
    // already, so the toolbar's Refresh is the way on.
    readonly property string listChangedWords: "This list has changed. Refresh to see the latest."
    // The no-answer row of reasonOf: a panel leaves it out of its second line, since its first
    // line already says the server could not be reached.
    readonly property string noAnswerWords: "Elixir didn't get an answer from the server."
    // An answer in Live's own form that Elixir could not read: the server was reached.
    readonly property string unknownAnswerWords: "The server answered in a way Elixir doesn't understand."
    readonly property string unknownWords: "Live TV didn't work this time."
    // An add-on this person is not let see, while browsing and in set-up alike.
    readonly property string notSharedWords: "This add-on isn't shared with you."

    // ---- an add-on's name ----

    // The name as sent, or "This add-on" at a sentence's start ("this add-on" inside one).
    function addonName(name, inside) {
        var given = words(name)
        if (given.trim() !== "") {
            return given
        }
        return inside === true ? "this add-on" : "This add-on"
    }
    // The button that opens the add-on's page to connect its account.
    function connectWords(name, again) {
        var given = words(name)
        var verb = again === true ? "Reconnect " : "Connect "
        return given.trim() !== "" ? verb + given + "…" : verb + "the add-on…"
    }
    function needsAccountWords(name) {
        return addonName(name) + " needs its account."
    }
    // "Couldn't reach A.", "Couldn't reach A and B.", "Couldn't reach 3 add-ons."; "" for none.
    function unreachedWords(names) {
        var given = listOf(names)
        if (given.length === 0) {
            return ""
        }
        if (given.length === 1) {
            return "Couldn't reach " + addonName(given[0], true) + "."
        }
        if (given.length === 2) {
            return "Couldn't reach " + addonName(given[0], true) + " and " + addonName(given[1], true) + "."
        }
        return "Couldn't reach " + given.length + " add-ons."
    }

    // ---- reasonOf ----

    // The table: code → [words, trying again can help, an add-on's account is wanted]. The flag
    // is the app's, not the failure's own: whether a fresh try can help is decided here, the same
    // for the list, a programme and the player. Codes whose words depend on what was being done
    // or where are worked out in reasonOf itself.
    readonly property var reasonTable: ({
        "LIVE_AUTH_REQUIRED": ["Your sign-in has run out. Sign out and sign in again.", false, false],
        "LIVE_CLIENT_AUTH_QUEUE_FULL": ["Elixir is busy renewing your sign-in. Try again in a moment.", true, false],
        "LIVE_CLIENT_AUTH_UNAVAILABLE": ["Elixir can't reach your sign-in right now.", false, false],
        "LIVE_CLIENT_BASE_URL_INVALID": ["The server's address isn't one Elixir can use.", false, false],
        "LIVE_CLIENT_ENDPOINT_INVALID": ["The server's address isn't one Elixir can use.", false, false],
        "LIVE_CLIENT_INVALID_REQUEST": ["This has moved on. Go back to Live TV for the latest list.", false, false],
        "LIVE_INVALID_REQUEST": ["This has moved on. Go back to Live TV for the latest list.", false, false],
        "LIVE_CLIENT_RESPONSE_TOO_LARGE": ["The add-on sent more than Elixir can take.", false, false],
        "LIVE_CLIENT_CONTRACT_INVALID": ["The add-on sent something Elixir can't read.", false, false],
        "LIVE_CONTRACT_INVALID": ["The add-on sent something Elixir can't read.", false, false],
        "LIVE_ACCOUNT_REQUIRED": ["This add-on needs its account.", false, true],
        "LIVE_PROVIDER_UNAVAILABLE": ["The add-on isn't working right now.", true, false],
        "LIVE_PROVIDER_TIMEOUT": ["The add-on didn't answer in time.", true, false],
        "LIVE_ITEM_NOT_FOUND": ["This programme isn't there any more.", false, false],
        "LIVE_STREAM_UNAVAILABLE": ["This picture can't be played now.", true, false],
        "LIVE_STREAM_EXPIRED": ["This picture has run out. Elixir will ask for it again.", true, false],
        "LIVE_PROTOCOL_UNSUPPORTED": ["Elixir can't play this kind of picture.", false, false],
        "LIVE_EGRESS_REQUIRED": ["Live TV must use the VPN, and the VPN isn't ready.", true, false],
        "LIVE_EGRESS_UNAVAILABLE": ["Live TV must use the VPN, and the VPN isn't ready.", true, false],
        "LIVE_RELAY_CAPACITY": ["Too many people are watching Live TV right now.", true, false],
        "LIVE_REMUX_CAPACITY": ["Too many people are watching Live TV right now.", true, false],
        "LIVE_RATE_LIMITED": ["Too many requests at once. Try again in a moment.", true, false],
        "LIVE_SESSION_NOT_FOUND": ["This playback has ended.", true, false],
        "LIVE_SESSION_EXPIRED": ["This playback has ended.", true, false],
        "LIVE_SESSION_FORBIDDEN": ["You can't watch this any more.", false, false],
        "LIVE_SESSION_CONFLICT": ["Something changed on the server while Elixir was asking. Try again.", true, false],
        "LIVE_REVISION_CONFLICT": ["Something changed on the server while Elixir was asking. Try again.", true, false],
        "LIVE_IDEMPOTENCY_CONFLICT": ["The server was already starting this. Try again.", true, false],
        "LIVE_DESTINATION_RULE_CONFLICT": ["An allowed address changed while Elixir was asking. Try again.", true, false],
        "LIVE_UPSTREAM_REJECTED": ["The server turned this picture down as unsafe.", false, false],
        // Told calmly: only LIVE_ACCOUNT_REQUIRED opens the account's road, in the list, one
        // programme and the player alike.
        "LIVE_UPSTREAM_AUTH_FAILED": ["The add-on's account was refused.", false, false],
        "LIVE_UPSTREAM_STALLED": ["The picture stopped coming.", true, false],
        "LIVE_FAILOVER_EXHAUSTED": ["Elixir tried every picture it was allowed to and none would play.", true, false],
        "LIVE_CONTROL_LEASE_UNAVAILABLE": ["Live TV is still starting on the server.", true, false],
        "LIVE_INTERNAL_ERROR": ["Something went wrong on the server.", true, false],
        "LIVE_CSRF_REQUIRED": ["The server turned the request down.", false, false],
        "LIVE_CLEANUP_INCOMPLETE": ["Live TV stopped, and the server is still clearing up.", true, false],
        "LIVE_KEY_NOT_CONFIGURED": ["A security key of Live TV isn't set up on the server.", false, false],
        "LIVE_KEY_ROTATION_INCOMPLETE": ["A change of security key didn't finish on the server.", true, false],
        "LIVE_CLIENT_CANCELLED": ["Stopped before it finished.", true, false],
        "LIVE_CLIENT_PLAYER_UNAVAILABLE": ["The player isn't ready.", true, false],
        "LIVE_CLIENT_PLAYBACK_URL_REJECTED": ["Elixir turned this picture down: its address isn't safe.", false, false],
        "LIVE_CLIENT_RECOVERY_INVALID": ["Playing stopped and couldn't be picked up again.", true, false],
        "LIVE_CLIENT_REVISION_REGRESSION": ["Playing stopped and couldn't be picked up again.", true, false],
        "LIVE_CLIENT_RECOVERY_FAILED": ["Playing stopped and couldn't be picked up again.", true, false],
        "LIVE_CLIENT_FAILED": ["Playing stopped and couldn't be picked up again.", true, false],
        "LIVE_CLIENT_UNAVAILABLE": ["Couldn't read this list.", true, false],
        "LIVE_CLIENT_CONTEXT_MISMATCH": ["Couldn't read this list.", true, false],
        // The person's own "Try again" can help; nothing tries it again by itself (triesByItself).
        "LIVE_CLIENT_UNKNOWN_ANSWER": [unknownAnswerWords, true, false]
    })

    function reasonAnswer(sentence, canRetry, needsAccount) {
        return { words: sentence, canRetry: canRetry === true, needsAccount: needsAccount === true,
                 tone: needsAccount === true ? "orange" : "calm" }
    }

    // `error` is the failure as the client hands it ({ code, message, retryable, … }), or null
    // or {} when nothing answered at all. `doing` is "browse" (the default), "play" or "setup":
    // three codes read differently while watching, and three cannot be tried again while watching;
    // Live TV set-up has words of its own (setupReasonOf). `where` is "index" (the default), "list"
    // or "programme": a missing add-on reads differently for a list's page and for a programme,
    // and a request the server no longer takes for a list's page.
    // Gives { words, canRetry, needsAccount, tone }, tone "orange" only when an account is wanted.
    function reasonOf(error, doing, where) {
        var given = error !== null && error !== undefined && typeof error === "object" ? error : null
        if (doing === "setup") {
            return setupReasonOf(given, where)
        }
        var code = given ? words(given.code) : ""
        var retryable = given ? given.retryable === true : false
        var playing = doing === "play"
        if (code === "") {
            return reasonAnswer(noAnswerWords, true, false)
        }
        if (code === "LIVE_CLIENT_NETWORK") {
            // The client's own words tell an answer it could not use from no answer at all.
            return /failed with HTTP/i.test(words(given.message))
                ? reasonAnswer(unknownAnswerWords, retryable, false)
                : reasonAnswer(noAnswerWords, true, false)
        }
        if (code === "LIVE_CAPABILITY_REQUIRED") {
            return reasonAnswer(playing ? "You can't watch Live TV on this server." : "You can't see Live TV on this server.", false, false)
        }
        if (code === "LIVE_PROVIDER_FORBIDDEN") {
            return reasonAnswer(playing ? "You can't watch this add-on's programmes." : notSharedWords, false, false)
        }
        if (code === "LIVE_PROVIDER_NOT_FOUND") {
            // The server answers this to every read while Live TV is switched off; on a list's page
            // or a programme it means that one thing has gone.
            return reasonAnswer(where === "list" ? "This list isn't there any more."
                                : where === "programme" ? "This programme isn't there any more."
                                : "Live TV is switched off on this server.", false, false)
        }
        if (!playing && where === "list" && (code === "LIVE_INVALID_REQUEST" || code === "LIVE_CLIENT_INVALID_REQUEST")) {
            return reasonAnswer(listChangedWords, false, false)
        }
        if (playing && code === "LIVE_STREAM_EXPIRED") {
            // Nothing asks for the picture again while watching: the programme is opened again.
            return reasonAnswer("This picture has run out. Open the programme to choose it again.", false, false)
        }
        var row = Object.prototype.hasOwnProperty.call(reasonTable, code) ? reasonTable[code] : null
        if (row !== null) {
            // While watching, a picture that cannot play fails again at a new start with the same
            // picture, and a player whose surface could not be made is refused the same surface
            // again: neither has a "Try again".
            var cannotHelp = playing && (code === "LIVE_STREAM_UNAVAILABLE" || code === "LIVE_CLIENT_PLAYER_UNAVAILABLE")
            return reasonAnswer(row[0], cannotHelp ? false : row[1], row[2])
        }
        // A code the app does not know: said plainly, and tried again only when the failure says so.
        return reasonAnswer(unknownWords, retryable, false)
    }

    // Whether a page may send the same read again by itself after this failure. Never after an
    // answer Elixir could not read: only the person's own "Try again" sends it again. Otherwise
    // when trying again can help.
    function triesByItself(error, doing, where) {
        var given = error !== null && error !== undefined && typeof error === "object" ? error : null
        if (given !== null && words(given.code) === "LIVE_CLIENT_UNKNOWN_ANSWER") {
            return false
        }
        return reasonOf(error, doing, where).canRetry
    }

    // ---- reasonOf for Live TV set-up ----

    // The codes set-up meets on every road, whatever it was doing: [words, trying again can help].
    // The flag only agrees with the rest of reasonOf: set-up never tries anything again by itself.
    readonly property var setupAnyTable: ({
        "timed_out": [noAnswerWords, true],
        "LIVE_CLIENT_UNKNOWN_ANSWER": [unknownAnswerWords, true],
        // Also passed by set-up for the client's own refusals of an answer's shape, which carry
        // no code.
        "LIVE_CLIENT_CONTRACT_INVALID": [unknownAnswerWords, false],
        "LIVE_CLIENT_RESPONSE_TOO_LARGE": ["The server sent more than Elixir can take.", false],
        "LIVE_CLIENT_INVALID_REQUEST": ["Elixir couldn't send this change.", false],
        "LIVE_AUTH_REQUIRED": [reasonTable["LIVE_AUTH_REQUIRED"][0], false],
        "LIVE_CLIENT_AUTH_QUEUE_FULL": [reasonTable["LIVE_CLIENT_AUTH_QUEUE_FULL"][0], reasonTable["LIVE_CLIENT_AUTH_QUEUE_FULL"][1]],
        "LIVE_CLIENT_AUTH_UNAVAILABLE": [reasonTable["LIVE_CLIENT_AUTH_UNAVAILABLE"][0], reasonTable["LIVE_CLIENT_AUTH_UNAVAILABLE"][1]],
        "LIVE_CLIENT_BASE_URL_INVALID": [reasonTable["LIVE_CLIENT_BASE_URL_INVALID"][0], reasonTable["LIVE_CLIENT_BASE_URL_INVALID"][1]],
        "LIVE_CLIENT_ENDPOINT_INVALID": [reasonTable["LIVE_CLIENT_ENDPOINT_INVALID"][0], reasonTable["LIVE_CLIENT_ENDPOINT_INVALID"][1]],
        "LIVE_RATE_LIMITED": [reasonTable["LIVE_RATE_LIMITED"][0], true],
        "LIVE_PROVIDER_UNAVAILABLE": ["Live TV set-up isn't working on the server right now.", true],
        "LIVE_CSRF_REQUIRED": [reasonTable["LIVE_CSRF_REQUIRED"][0], false]
    })

    // Set-up's own sentences that more than one road says.
    readonly property string setupChangedWords: "This changed meanwhile. Look and try once more."
    readonly property string setupAddonGoneWords: "This add-on isn't there any more."
    readonly property string setupNotThisChangeWords: "You can't make this change on this server."
    readonly property string setupCouldNotWords: "The server couldn't do this right now."

    // `where` is the place set-up asked from: "read" (a group's read), "rulesRead" (an add-on's
    // allowed addresses), "turnOff", "turnOn", "who", "stop", "address", "addressHome" (an address
    // on the home network, of any kind: the server checks that before the kind), "addressStream"
    // (an address of the kind RTMP or SRT on the internet), "key", "protect" or "profiles". Turning an add-on on and
    // the list of profiles go through the app's other connection, whose codes are its own; every
    // other place is one of Live's own roads, where a code the app does not know is an answer it
    // could not read, and a code set-up does not name but the app knows reads as reasonTable says.
    // A code that this table gives for other places reads as the nearest of them.
    function setupReasonOf(given, where) {
        var code = given ? words(given.code) : ""
        var w = words(where)
        var isRead = w === "read" || w === "rulesRead" || w === "profiles"
        if (code === "") {
            return reasonAnswer(noAnswerWords, true, false)
        }
        if (code === "LIVE_CLIENT_NETWORK") {
            // The client's own words tell an answer it could not use from no answer at all.
            return reasonAnswer(/failed with HTTP/i.test(words(given.message)) ? unknownAnswerWords : noAnswerWords, true, false)
        }
        if (Object.prototype.hasOwnProperty.call(setupAnyTable, code)) {
            return reasonAnswer(setupAnyTable[code][0], setupAnyTable[code][1], false)
        }
        if (code === "LIVE_INVALID_REQUEST") {
            return reasonAnswer(isRead ? "The server turned the request down." : "The server didn't take this change.", false, false)
        }
        if (w === "turnOn" || w === "profiles") {
            if (w === "turnOn" && code === "bad_request") {
                // A missing account or key, and an add-on that no longer reads right, alike. The
                // row then offers "Open add-on".
                return reasonAnswer("This add-on can't be turned on yet. Open it to see why.", false, true)
            }
            if (w === "turnOn" && code === "owner_only") {
                return reasonAnswer("Only the owner of the server can turn it on.", false, false)
            }
            if (w === "turnOn" && code === "not_found") {
                return reasonAnswer(setupAddonGoneWords, false, false)
            }
            if (code === "forbidden" || code === "unauthorized") {
                return reasonAnswer(w === "profiles" ? "Elixir couldn't read the profiles." : setupNotThisChangeWords, false, false)
            }
            return reasonAnswer(setupCouldNotWords, true, false)
        }
        if (code === "LIVE_PROVIDER_NOT_FOUND") {
            // The server answers this to every read while Live TV is switched off.
            return reasonAnswer(w === "rulesRead" || w === "turnOff" ? setupAddonGoneWords
                                : w === "who" ? "This profile or add-on isn't there any more."
                                : w === "address" || w === "addressHome" || w === "addressStream" ? "This address or its add-on isn't there any more."
                                : "Live TV is switched off on this server.", false, false)
        }
        if (code === "LIVE_CAPABILITY_REQUIRED") {
            return reasonAnswer(w === "read" || w === "rulesRead" ? "You can't change this part on this server."
                                : w === "addressHome" ? "This server isn't set up to take addresses on your home network."
                                : w === "addressStream" ? "This server isn't set up to take RTMP or SRT addresses."
                                : setupNotThisChangeWords, false, false)
        }
        if (code === "LIVE_PROVIDER_FORBIDDEN") {
            // As Live TV's own pages say it.
            return reasonAnswer(notSharedWords, false, false)
        }
        if (code === "LIVE_REVISION_CONFLICT") {
            // A stop is sent once more by itself first: this is the second refusal.
            return reasonAnswer(w === "stop" ? "It changed on the server each time Elixir tried to stop it, so it wasn't stopped. This is how it is now."
                                             : setupChangedWords, false, false)
        }
        if (code === "LIVE_SESSION_CONFLICT") {
            return reasonAnswer(setupChangedWords, false, false)
        }
        if (code === "LIVE_SESSION_NOT_FOUND") {
            return reasonAnswer("This playback has already ended.", false, false)
        }
        if (code === "LIVE_DESTINATION_RULE_CONFLICT") {
            return reasonAnswer("There's already an address like this, or the server can't take any more.", false, false)
        }
        if (code === "LIVE_KEY_NOT_CONFIGURED") {
            return reasonAnswer("The server has no key by that name.", false, false)
        }
        if (code === "LIVE_KEY_ROTATION_INCOMPLETE") {
            return reasonAnswer("The change of key didn't finish on the server. Try again.", true, false)
        }
        // A code the app knows from browsing and watching reads that table's sentence, with its
        // marks for trying again and for needing the add-on's account.
        if (Object.prototype.hasOwnProperty.call(reasonTable, code)) {
            var known = reasonTable[code]
            return reasonAnswer(known[0], known[1], known[2])
        }
        // A code the app does not know, on Live's own roads: an answer set-up cannot use.
        return reasonAnswer(unknownAnswerWords, true, false)
    }

    // ---- an add-on that cannot be chosen, in words (never a code) ----

    // `addon` is { readiness, disabledReason }; `error` the failure the lists' answer gave for it,
    // or null. A turned-off or unready add-on says why; one that brings no list says what its
    // lists' failure was, else that it has none yet.
    function addonReason(addon, error) {
        var reason = addon ? words(addon.disabledReason) : ""
        var readiness = addon ? words(addon.readiness) : ""
        var code = error !== null && error !== undefined && typeof error === "object" ? words(error.code) : ""
        if (reason === "account_required" || code === "LIVE_ACCOUNT_REQUIRED") {
            return "Needs its account connected"
        }
        if (reason === "extension_disabled" || reason === "instance_disabled") {
            return "Turned off"
        }
        if (reason === "provider_untrusted") {
            return "Not trusted, so turned off"
        }
        if (reason === "provider_unhealthy") {
            return "Not working right now"
        }
        if (reason === "runtime_not_ready") {
            return "Still starting"
        }
        if (reason !== "" && reason !== "provider_degraded") {
            return "Can't be used now"
        }
        if (code === "LIVE_PROVIDER_TIMEOUT") {
            return "Didn't answer in time"
        }
        if (code === "LIVE_CONTRACT_INVALID") {
            return "Sent something Elixir can't read"
        }
        if (code !== "") {
            return "Couldn't be reached"
        }
        if (reason === "provider_degraded") {
            return "Not working well"
        }
        if (readiness === "needs_account") {
            return "Needs its account connected"
        }
        if (readiness === "disabled" || readiness === "unavailable") {
            return "Can't be used now"
        }
        return "Has no lists yet"
    }

    // ---- the state and the times ----

    function stateWord(status) {
        var s = words(status)
        return s === "live" ? "On now"
            : s === "scheduled" ? "Later"
            : s === "ended" ? "Ended"
            : s === "unavailable" ? "Can't play now"
            : ""
    }

    // A programme's start or end as milliseconds, read from `startsAt` or `endsAt` only; -1 when
    // it is not there (never NaN, so a row without times compares equal to itself).
    function instant(map, which) {
        if (map === null || map === undefined || typeof map !== "object") {
            return -1
        }
        var value = which === "starts" ? map.startsAt : which === "ends" ? map.endsAt : undefined
        var ms = -1
        if (typeof value === "number") {
            ms = value
        } else if (value !== null && value !== undefined && typeof value === "object" && typeof value.getTime === "function") {
            ms = value.getTime()
        }
        return has(ms) ? ms : -1
    }

    // Whole calendar days from today to the day of `ms`, in the computer's own zone.
    function dayDiff(ms, nowMs) {
        var a = new Date(ms)
        var b = new Date(nowMs)
        var dayA = new Date(a.getFullYear(), a.getMonth(), a.getDate()).getTime()
        var dayB = new Date(b.getFullYear(), b.getMonth(), b.getDate()).getTime()
        return Math.round((dayA - dayB) / 86400000)
    }
    function clock(ms) {
        return Qt.formatTime(new Date(ms), "h:mm AP")
    }
    // The clock without its AM or PM, for the start of a span in the same half of the day.
    function bareClock(ms) {
        return clock(ms).replace(/\s*\S+$/, "")
    }
    function sameHalf(a, b) {
        return (new Date(a).getHours() < 12) === (new Date(b).getHours() < 12)
    }
    function dayShort(ms) {
        return Qt.formatDateTime(new Date(ms), "ddd")
    }
    // "Today 7:00 PM", "Tomorrow 7:00 PM", "Sat 7:00 PM" within six days, else "Nov 28, 7:00 PM".
    function scheduledForm(ms, nowMs) {
        var days = dayDiff(ms, nowMs)
        if (days === 0) {
            return "Today " + clock(ms)
        }
        if (days === 1) {
            return "Tomorrow " + clock(ms)
        }
        if (days >= 2 && days <= 6) {
            return dayShort(ms) + " " + clock(ms)
        }
        return Qt.formatDateTime(new Date(ms), "MMM d") + ", " + clock(ms)
    }
    // "Today", "Tomorrow", "Saturday" within six days, else "November 28".
    function dayLong(ms, nowMs) {
        var days = dayDiff(ms, nowMs)
        if (days === 0) {
            return "Today"
        }
        if (days === 1) {
            return "Tomorrow"
        }
        if (days >= 2 && days <= 6) {
            return Qt.formatDateTime(new Date(ms), "dddd")
        }
        return Qt.formatDateTime(new Date(ms), "MMMM d")
    }

    // "Sat 1:00 AM" within six days, else "Dec 20, 1:00 AM": the day of a live end.
    function endDayForm(ms, nowMs) {
        var days = dayDiff(ms, nowMs)
        return days >= 1 && days <= 6 ? dayShort(ms) + " " + clock(ms)
                                       : Qt.formatDateTime(new Date(ms), "MMM d") + ", " + clock(ms)
    }

    // A card's line of time. The player's top line is cardTime("live", -1, listedEnd, now).
    function cardTime(status, startMs, endMs, nowMs) {
        var s = words(status)
        var start = has(startMs)
        var end = has(endMs)
        if (s === "live") {
            // An end that has passed (the list not yet read again) is no "Until": it would read
            // as a day still to come.
            if (end && endMs > nowMs) {
                return dayDiff(endMs, nowMs) === 0 ? "Until " + clock(endMs) : "Until " + endDayForm(endMs, nowMs)
            }
            if (start) {
                return dayDiff(startMs, nowMs) === 0 ? "Started " + clock(startMs) : "Started " + dayShort(startMs) + " " + clock(startMs)
            }
            return ""
        }
        if (s === "scheduled") {
            return start ? scheduledForm(startMs, nowMs) : ""
        }
        if (s === "ended") {
            if (!end) {
                return ""
            }
            return dayDiff(endMs, nowMs) === 0 ? "Ended " + clock(endMs) : "Ended " + Qt.formatDateTime(new Date(endMs), "MMM d")
        }
        // Can't play now, a state the server does not know, or one the app does not know.
        if (!start) {
            return ""
        }
        if (!end) {
            return scheduledForm(startMs, nowMs)
        }
        var until = dayDiff(endMs, startMs) === 0 ? clock(endMs) : scheduledForm(endMs, nowMs)
        return scheduledForm(startMs, nowMs) + " – " + until
    }

    // How far through an "On now" programme is, 0 to 1; -1 when there is no line to draw.
    function progress(status, startMs, endMs, nowMs) {
        if (words(status) !== "live" || !has(startMs) || !has(endMs) || endMs <= startMs) {
            return -1
        }
        return Math.max(0, Math.min(1, (nowMs - startMs) / (endMs - startMs)))
    }

    // One programme's words beside its state.
    function headerTime(status, startMs, endMs, nowMs) {
        var s = words(status)
        if (s === "live") {
            var until = has(endMs) ? cardTime("live", -1, endMs, nowMs) : ""
            return until !== "" ? "On now · " + until : "On now"
        }
        return stateWord(s)
    }

    // One programme's words where "Watch" would be, for Later and Ended; "" otherwise.
    function whenWords(status, startMs, endMs, nowMs) {
        var s = words(status)
        if (s === "scheduled") {
            if (!has(startMs)) {
                return "Not started yet"
            }
            var days = dayDiff(startMs, nowMs)
            if (startMs < nowMs) {
                // Still listed as coming, but its start has passed.
                return days === 0 ? "Was due today at " + clock(startMs)
                                  : "Was due on " + Qt.formatDateTime(new Date(startMs), "MMMM d") + " at " + clock(startMs)
            }
            if (days === 0) {
                return "Starts today at " + clock(startMs)
            }
            if (days === 1) {
                return "Starts tomorrow at " + clock(startMs)
            }
            return "Starts on " + dayLong(startMs, nowMs) + " at " + clock(startMs)
        }
        if (s === "ended") {
            if (!has(endMs)) {
                return "This has ended."
            }
            return dayDiff(endMs, nowMs) === 0 ? "Ended at " + clock(endMs)
                : "Ended on " + Qt.formatDateTime(new Date(endMs), "MMMM d") + " at " + clock(endMs)
        }
        return ""
    }

    // One programme's "When" row in "About this"; "" when it has no start (no row).
    function aboutWhen(startMs, endMs, nowMs) {
        if (!has(startMs)) {
            return ""
        }
        var day = dayLong(startMs, nowMs) + ", "
        if (!has(endMs)) {
            return day + clock(startMs)
        }
        if (dayDiff(endMs, startMs) !== 0) {
            return day + clock(startMs) + " – " + dayShort(endMs) + " " + clock(endMs)
        }
        return day + (sameHalf(startMs, endMs) ? bareClock(startMs) : clock(startMs)) + " – " + clock(endMs)
    }

    // ---- what stays the same for one programme ----

    // The server seals a programme's key anew at every read, so a card is kept by its likeness:
    // the add-on, the kind, the title and the second line (case and spaces round them ignored)
    // and the start to the minute. The store adds "#2", "#3"… for repeats.
    function likenessOf(item) {
        var it = item !== null && item !== undefined && typeof item === "object" ? item : {}
        var start = instant(it, "starts")
        return [words(it.providerId), words(it.itemType), words(it.title).trim().toLowerCase(),
                words(it.subtitle).trim().toLowerCase(), start < 0 ? "" : String(Math.floor(start / 60000))].join("\u001f")
    }

    // ---- titles, pictures, filters ----

    function untitled(title) {
        var t = words(title).trim()
        return t !== "" ? t : untitledWords
    }
    // The play button's spoken name.
    function playName(title) {
        return "Play " + untitled(title)
    }
    // The film player's words, made at the first language to name: its languageName is the one
    // place the app names a language. Its one binding reads the player's state, which a language
    // never needs, so it is given at the making. Kept in a holder that tells no one of the change,
    // so a line being worked out that makes it does not depend on itself.
    property Component filmWordsMaker: Component { Player.PlayerText {} }
    readonly property var made: ({ filmWords: null })

    // A language by its name: "en" and "eng" give "English", "pt-BR" "Portuguese (Brazil)", a
    // name is kept. "und", nothing, and a code the app cannot name give "", so it is left out
    // rather than shown as it came.
    function languageWords(code) {
        var said = words(code).trim()
        if (said === "" || said.toLowerCase() === "und") {
            return ""
        }
        if (made.filmWords === null) {
            made.filmWords = filmWordsMaker.createObject(null, { sessionMessage: "" })
        }
        var name = made.filmWords ? words(made.filmWords.languageName(said)) : ""
        // An unknown code comes back as itself in capitals.
        return name === said.toUpperCase() ? "" : name
    }

    // "1080p · English": the parts that are there.
    function pictureLine(stream) {
        if (stream === null || stream === undefined) {
            return ""
        }
        var parts = []
        var quality = words(stream.quality).trim()
        var language = languageWords(stream.language)
        if (quality !== "") {
            parts.push(quality)
        }
        if (language !== "") {
            parts.push(language)
        }
        return parts.join(" · ")
    }
    // A picture's name, or "Picture 2" for the second when it has none.
    function pictureLabel(label, n) {
        var given = words(label).trim()
        return given !== "" ? given : "Picture " + n
    }
    // A picture row's spoken name.
    function watchName(label) {
        var given = words(label).trim()
        return given !== "" ? watchWords + " " + given : watchWords
    }
    function filterButtonWords(count) {
        return count > 0 ? filterWords + " · " + count : filterWords
    }
    // A filter's label as sent, else the kind's own word.
    function filterLabel(filter) {
        var given = filter ? words(filter.label).trim() : ""
        if (given !== "") {
            return given
        }
        var type = filter ? words(filter.type) : ""
        return type === "search" ? searchWords : type === "date" ? dateWords : filterWords
    }
    function optionLabel(option) {
        var label = option ? words(option.label).trim() : ""
        var value = option ? words(option.value).trim() : ""
        return label !== "" ? label : value !== "" ? value : optionWords
    }
    function searchPlaceholder(filter) {
        var given = filter ? words(filter.label).trim() : ""
        return given !== "" ? given : searchWords
    }

    // ---- a card ----

    // The card's foot: its time and, when two or more add-ons bring Live TV, the add-on's name.
    function cardFoot(time, name) {
        var t = words(time)
        var n = words(name)
        return n === "" ? t : t === "" ? n : t + "  ·  " + n
    }
    // What a screen reader hears after the card's title.
    function cardDescription(state, time) {
        var parts = []
        if (words(state) !== "") {
            parts.push(words(state))
        }
        if (words(time) !== "") {
            parts.push(words(time))
        }
        return parts.join(", ")
    }

    // ---- one programme ----

    // The line under the title: the second line, then the categories when they say something
    // more.
    function subtitleLine(subtitle, categories) {
        var sub = words(subtitle).trim()
        var cats = []
        var given = listOf(categories)
        for (var i = 0; i < given.length; ++i) {
            var one = words(given[i]).trim()
            if (one !== "") {
                cats.push(one)
            }
        }
        var joined = cats.join(", ")
        if (sub === "") {
            return joined
        }
        if (joined === "" || joined.toLowerCase() === sub.toLowerCase()) {
            return sub
        }
        return sub + " · " + joined
    }
    // The add-on's badges as sent, less "Replay" when nothing can play. A plain list.
    function programmeBadges(badges, canPlay) {
        var out = []
        var given = listOf(badges)
        for (var i = 0; i < given.length; ++i) {
            var badge = words(given[i])
            if (canPlay !== true && badge.trim().toLowerCase() === "replay") {
                continue
            }
            out.push(badge)
        }
        return out
    }
    // The rows of "Details for fixing problems". `about` is { name, itemKey, pictures: [{ key,
    // label, protocolHint }], failure: { code, message, and serverCode and serverMessage after an
    // answer Elixir could not read } or none }. The values are shown as sent: only here may the
    // server's own words and codes stand.
    function foldRows(about) {
        var a = about || {}
        var rows = [{ label: addonWords, value: addonName(a.name) },
                    { label: "Programme key", value: words(a.itemKey) }]
        var pictures = listOf(a.pictures)
        for (var i = 0; i < pictures.length; ++i) {
            var hint = words(pictures[i].protocolHint)
            rows.push({ label: pictureLabel(pictures[i].label, i + 1),
                        value: words(pictures[i].key) + (hint !== "" ? " · " + hint : "") })
        }
        var failure = a.failure
        if (failure && typeof failure.serverCode === "string" && failure.serverCode !== "") {
            // An answer Elixir could not read: the server's own code and words, not the app's.
            rows.push({ label: "Code", value: failure.serverCode })
            rows.push({ label: "The server said", value: words(failure.serverMessage) })
        } else if (failure && words(failure.code) !== "") {
            rows.push({ label: "Code", value: words(failure.code) })
            rows.push({ label: "The server said", value: words(failure.message) })
        }
        return rows
    }

    // ---- the pages' panels and lines ----

    // Live TV's calm panel. `state` is off, noLive, notAllowed, unreachable, nothingReady,
    // noMatch (an empty list with filters set), emptyList, or listFailed (a list's first page
    // failed with no cards on show); any other gives no panel. `ctx` is { isOwner, retrying,
    // failure: a reasonOf answer, addons: [{ name, reasonWords, needsAccount, reconnect }] }.
    // Gives { text, line, button, action, icon }; action is openStore, retry, connect,
    // clearFilters or "".
    function panel(state, ctx) {
        var c = ctx || {}
        var owner = c.isOwner === true
        var failure = c.failure && typeof c.failure === "object" ? c.failure : null
        var canRetry = failure ? failure.canRetry === true : true
        function out(text, line, button, action, icon) {
            return { text: text, line: line, button: button, action: button === "" ? "" : action, icon: icon || "live" }
        }
        if (state === "off") {
            return out("Live TV is switched off on this server.",
                       owner ? "It is switched on in the server's own settings, not from the app." : "", "", "")
        }
        if (state === "noLive") {
            return owner ? out("No Live TV yet", "Add an add-on that brings live channels.", "Open the add-on store", "openStore")
                         : out("There's no Live TV for you here yet.", askOwnerWords, "", "")
        }
        if (state === "notAllowed") {
            return out("You can't see Live TV on this server.", "", "", "")
        }
        if (state === "unreachable") {
            var said = failure ? words(failure.words) : ""
            if (said === unknownAnswerWords) {
                // The server was reached: the panel says what was read, not that it could not reach it.
                return out(unknownAnswerWords, c.retrying === true ? "Elixir keeps trying by itself." : "",
                           canRetry ? tryAgainWords : "", "retry")
            }
            var line = c.retrying === true ? "Elixir keeps trying by itself." : said !== noAnswerWords ? said : ""
            return out("Could not reach Live TV.", line, canRetry ? tryAgainWords : "", "retry")
        }
        if (state === "nothingReady") {
            var addons = listOf(c.addons)
            if (addons.length === 1) {
                var one = addons[0]
                var connect = owner && one.needsAccount === true
                return out("Live TV can't be shown right now.", addonName(one.name) + ": " + words(one.reasonWords) + ".",
                           connect ? connectWords(one.name, one.reconnect === true) : "", "connect")
            }
            return out("Live TV can't be shown right now.", "None of your add-ons that bring Live TV can be used now.", "", "")
        }
        if (state === "noMatch") {
            return out("Nothing matches these filters.", "", clearFiltersWords, "clearFilters", "sliders")
        }
        if (state === "emptyList") {
            return out("Nothing on this list right now.", "", "", "")
        }
        if (state === "listFailed") {
            return out(readListFailedWords, failure ? words(failure.words) : "", canRetry ? tryAgainWords : "", "retry")
        }
        return { text: "", line: "", button: "", action: "", icon: "" }
    }

    // Live TV's one notice line. `kind` is vpn, account, unreached or stale. `ctx` is { isOwner,
    // name, reconnect, addonId, names, checkFailed }. Gives { kind, tone, text, note, button,
    // action, addonId }; tone is "orange" only when the person can do something; action is setUp,
    // connect, refresh or "". An unknown kind gives no line (kind ""). checkFailed is true after
    // the person's own Refresh failed, until the next read ends: the account line stays, since its
    // button is what the person can do, and its note says first that the list wasn't checked again.
    function notice(kind, ctx) {
        var c = ctx || {}
        var addonId = words(c.addonId)
        function out(tone, text, note, button, action) {
            return { kind: kind, tone: tone, text: text, note: note, button: button, action: action, addonId: addonId }
        }
        if (kind === "vpn") {
            return out("orange", vpnWords, "", setUpWords, "setUp")
        }
        if (kind === "account") {
            var checked = c.checkFailed === true ? checkFailedWords : ""
            return c.isOwner === true
                ? out("orange", needsAccountWords(c.name), checked, connectWords(c.name, c.reconnect === true), "connect")
                : out("calm", needsAccountWords(c.name), checked !== "" ? checked + " " + askOwnerWords : askOwnerWords, "", "")
        }
        if (kind === "unreached") {
            return out("calm", unreachedWords(c.names), "", "", "")
        }
        if (kind === "stale") {
            return out("calm", staleWords, "", refreshWords, "refresh")
        }
        return { kind: "", tone: "calm", text: "", note: "", button: "", action: "", addonId: "" }
    }

    // One programme's line where "Watch" would be. `kind` is nothingToPlay, unavailable,
    // account or failed. `ctx` is { isOwner, name, reconnect, failure: a reasonOf answer }.
    // Gives { tone, text, note, button, action }; action is check (read again), connect or "".
    function programmeLine(kind, ctx) {
        var c = ctx || {}
        function out(tone, text, note, button, action) {
            return { tone: tone, text: text, note: note, button: button, action: button === "" ? "" : action }
        }
        if (kind === "nothingToPlay") {
            return out("calm", cannotPlayWords, addonName(c.name) + " has nothing to play for this yet.", checkAgainWords, "check")
        }
        if (kind === "unavailable") {
            return out("calm", cannotPlayWords, addonName(c.name) + " says it isn't available now.", checkAgainWords, "check")
        }
        if (kind === "account") {
            return c.isOwner === true
                ? out("orange", needsAccountWords(c.name), "", connectWords(c.name, c.reconnect === true), "connect")
                : out("calm", needsAccountWords(c.name), askOwnerWords, "", "")
        }
        if (kind === "failed") {
            var failure = c.failure && typeof c.failure === "object" ? c.failure : null
            var canRetry = failure ? failure.canRetry === true : true
            return out("calm", readProgrammeFailedWords, failure ? words(failure.words) : "", canRetry ? tryAgainWords : "", "check")
        }
        return out("calm", "", "", "", "")
    }
}
