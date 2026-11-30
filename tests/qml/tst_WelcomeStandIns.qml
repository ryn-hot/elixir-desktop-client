import QtQuick
import QtTest
import "support" as Support

// The four stand-ins of the Welcome page's tests, held to the ways of the real C++ that their
// heads list: each test pins one, so that a stand-in made kinder later fails here by itself.
// No password or reset code is ever printed: the stand-ins record only that one was given.
TestCase {
    id: testCase
    name: "WelcomeStandIns"

    Component { id: clientMaker; Support.WelcomeClient {} }
    Component { id: sessionMaker; Support.WelcomeSession {} }
    Component { id: discoveryMaker; Support.WelcomeDiscovery {} }
    Component { id: onlineMaker; Support.WelcomeOnline {} }

    readonly property string home: "http://192.0.2.10:44301"
    readonly property string studio: "http://198.51.100.7:44301"
    property var client: null
    property var session: null
    property var discovery: null
    property var online: null
    property var log: []
    property var finished: []

    function make(options) {
        client = createTemporaryObject(clientMaker, testCase)
        session = createTemporaryObject(sessionMaker, testCase)
        discovery = createTemporaryObject(discoveryMaker, testCase)
        online = createTemporaryObject(onlineMaker, testCase)
        client.session = session
        online.session = session
        session.client = client
        session.online = online
        session.discovery = discovery
        session.setUp(options || ({ baseUrl: home, email: "sam@example.test" }))
        log = []
        finished = []
        client.authTokenChanged.connect(function() { testCase.log.push("authToken " + (client.authToken === "" ? "empty" : "set")) })
        client.refreshTokenChanged.connect(function() { testCase.log.push("refreshToken " + client.hasRefreshToken) })
        client.sessionStateChanged.connect(function() { testCase.log.push("sessionState") })
        client.refreshInFlightChanged.connect(function() { testCase.log.push("refreshInFlight " + client.refreshInFlight) })
        client.signInKeptUnansweredChanged.connect(function() { testCase.log.push("keptUnanswered " + client.signInKeptUnanswered) })
        client.baseUrlChanged.connect(function() { testCase.log.push("client.baseUrl " + client.baseUrl) })
        client.loginSucceeded.connect(function() { testCase.log.push("loginSucceeded") })
        client.loginFailed.connect(function(words) { testCase.log.push("loginFailed " + words) })
        client.requestFailedDetailed.connect(function(endpoint, error) { testCase.log.push("detailed " + endpoint + " " + (error.code || "")) })
        client.requestFailed.connect(function(endpoint, words) { testCase.log.push("failed " + endpoint + " " + words) })
        client.sessionRestored.connect(function() { testCase.log.push("sessionRestored") })
        client.sessionRestoreFailed.connect(function(words) { testCase.log.push("sessionRestoreFailed " + words) })
        client.authExpired.connect(function(words) { testCase.log.push("authExpired " + words) })
        client.logoutCompleted.connect(function() { testCase.log.push("logoutCompleted") })
        client.passwordResetStarted.connect(function(code, expiresAt) { testCase.log.push("resetStarted " + (code !== "")) })
        client.passwordResetCompleted.connect(function() { testCase.log.push("resetCompleted") })
        client.passwordResetFailed.connect(function(words) { testCase.log.push("resetFailed " + words) })
        client.accountRequestFinished.connect(function(id, ok, detail) {
            testCase.log.push("finished " + id + " " + ok)
            testCase.finished.push({ id: id, ok: ok, detail: detail })
        })
    }
    function cleanup() {
        client = null
        session = null
        discovery = null
        online = null
    }
    function since(entry) {
        var at = log.indexOf(entry)
        return at < 0 ? [] : log.slice(at)
    }
    function onlyFailures() {
        return log.filter(function(one) { return /^(loginFailed|detailed|failed|finished|resetFailed)/.test(one) })
    }
    function finishedFor(id) {
        for (var i = 0; i < finished.length; ++i) {
            if (finished[i].id === id) {
                return finished[i]
            }
        }
        return null
    }

    // ---------------- sessionManager ----------------

    function test_session_tidies_the_address_as_qurl() {
        make()
        var cases = [
            [" 192.168.1.10:44301/ ", "http://192.168.1.10:44301"],
            ["https://Living-Room.LOCAL:8443/path?q=1#x", "https://living-room.local:8443"],
            ["sam@den.local:44301", "http://den.local:44301"],
            ["1", "http://0.0.0.1"],
            ["192.168", "http://192.0.0.168"],
            ["0.0.0.192.168.1.10:44301", "http://0.0.0.192.168.1.10:44301"],
            ["has space", ""],
            ["den.local:99999", ""],
            ["ftp://den.local", "http://ftp"]
        ]
        for (var i = 0; i < cases.length; ++i) {
            compare(session.tidyServer(cases[i][0]), cases[i][1], cases[i][0])
        }
        session.baseUrl = " 192.168.1.10:44301/ "
        compare(session.baseUrl, "http://192.168.1.10:44301")
        compare(client.baseUrl, "http://192.168.1.10:44301")
    }

    function test_session_change_of_address_in_the_cpp_order() {
        make({ baseUrl: home, email: "sam@example.test", kept: [home, studio], signedIn: true })
        var heard = []
        session.baseUrlChanged.connect(function() {
            heard.push("session.baseUrl " + session.baseUrl + " kept " + session.hasRefreshToken + "/" + client.hasRefreshToken)
            testCase.log.push("session.baseUrl")
        })
        compare(client.authToken !== "", true)
        session.baseUrl = "198.51.100.7:44301"
        compare(log, ["authToken empty", "sessionState", "refreshToken false", "client.baseUrl " + studio,
                      "session.baseUrl", "refreshToken true"])
        // While baseUrlChanged is heard, the new server's kept sign-in is not loaded yet.
        compare(heard, ["session.baseUrl " + studio + " kept false/false"])
        // On the next line it is.
        compare(client.hasRefreshToken, true)
        compare(session.hasRefreshToken, true)
        compare(session.keeps(home), true)
        compare(session.saved.filter(function(one) { return one.key === "baseUrl" }).map(function(one) { return one.value }), [studio])
    }

    function test_session_tells_only_a_tidied_difference() {
        make({ baseUrl: home, signedIn: true })
        var told = 0
        session.baseUrlChanged.connect(function() { told += 1 })
        session.baseUrl = home + "/"
        session.baseUrl = "  " + home.toUpperCase().replace("HTTP://", "http://") + "  "
        compare(told, 0)
        compare(session.baseUrl, home)
        compare(client.authToken !== "", true, "the sign-in in use is not ended by the same address")
    }

    function test_session_keychain_kept_across_changes_and_cleared_by_clearAuth() {
        make({ baseUrl: home, kept: [home] })
        compare(client.hasRefreshToken, true)
        session.baseUrl = studio
        compare(client.hasRefreshToken, false)
        compare(session.keeps(home), true)
        session.baseUrl = home
        compare(client.hasRefreshToken, true)
        session.clearAuth()
        compare(client.hasRefreshToken, false)
        compare(session.keeps(home), false)
        compare(session.called("clearAuth"), 1)
    }

    function test_session_wiring_of_the_kept_values() {
        make({ baseUrl: home, registryUrl: "https://control.example.test" })
        compare(online.baseUrl, "https://control.example.test")
        compare(discovery.registryBaseUrl, "https://control.example.test")
        session.baseUrl = studio
        compare(session.registryUrl, "https://control.example.test", "the online account's address does not follow")
        session.networkType = "lan"
        compare(client.networkType, "lan")
        compare(discovery.preferredNetworkType, "lan")
        session.registryUrl = "control.example.test/"
        compare(online.baseUrl, "http://control.example.test")
        compare(discovery.registryBaseUrl, "http://control.example.test")
        var told = 0
        session.emailChanged.connect(function() { told += 1 })
        session.email = "sam@example.test"
        session.email = "sam@example.test"
        compare(told, 1)
        session.controlPlaneToken = "online-token"
        compare(online.authToken, "online-token")
        compare(discovery.authToken, "online-token")
        session.clearControlPlaneAuth()
        compare(online.authToken, "")
        compare(discovery.authToken, "")
    }

    // ---------------- apiClient: the account requests ----------------

    function test_client_numbers_and_records_without_the_password() {
        make()
        var first = client.signIn(" sam@example.test ", "hunter22")
        var second = client.signIn("sam@example.test", "hunter22")
        verify(first !== 0)
        verify(second !== 0 && second !== first)
        compare(client.outstanding("signIn"), [first, second])
        compare(client.lastCall("signIn").args[1].given, true)
        compare(client.lastCall("signIn").args[1].length, 8)
        compare(JSON.stringify(client.calls).indexOf("hunter22"), -1)
        compare(client.requestOf(first).email, "sam@example.test")
        compare(client.requestOf(first).path, "/api/v1/auth/login")
    }

    function test_client_sign_in_token_before_session_check() {
        make()
        var number = client.signIn("sam@example.test", "hunter22")
        compare(client.answerSignIn(number, {}), true)
        compare(log, ["authToken set", "refreshToken true", "sessionState"])
        compare(client.requestOf(number).stage, "session", "the session check is out")
        compare(client.authToken !== "", true)
        compare(session.authToken, client.authToken)
        compare(session.keeps(home), true)
        compare(finished.length, 0)
        log = []
        compare(client.answerSession(number, {}), true)
        compare(log, ["sessionState", "loginSucceeded"], "the press's end is queued")
        compare(client.deliver(), 1)
        compare(log, ["sessionState", "loginSucceeded", "finished " + number + " true"])
        var detail = finishedFor(number).detail
        compare([detail.kind, detail.stage, detail.status, detail.code, detail.answered, detail.readable, detail.cancelled],
                ["signIn", "request", 200, "", true, true, false])
        compare(client.activeProfileName, "Sam")
    }

    function test_client_refusal_order() {
        make()
        var number = client.signIn("sam@example.test", "wrong-password")
        client.wrongPassword(number)
        client.deliver()
        compare(log, ["loginFailed invalid credentials", "detailed /api/v1/auth/login unauthorized",
                      "failed /api/v1/auth/login invalid credentials", "finished " + number + " false"])
        var detail = finishedFor(number).detail
        compare([detail.stage, detail.status, detail.code, detail.answered, detail.readable, detail.cancelled],
                ["request", 401, "unauthorized", true, true, false])
        compare(detail.message, "invalid credentials")
        compare(client.authToken, "")
    }

    function test_client_no_answer_and_pages() {
        make()
        var one = client.signIn("sam@example.test", "hunter22")
        var two = client.signIn("sam@example.test", "hunter22")
        var three = client.createAccount("alex@example.test", "hunter22")
        client.noAnswer(one, "Connection refused")
        client.answer(two, { status: 404, page: "<html>Not found</html>" })
        client.answerCreate(three, { status: 200, page: "<html>Hello</html>" })
        client.deliver()
        var a = finishedFor(one).detail, b = finishedFor(two).detail, c = finishedFor(three).detail
        compare([a.status, a.answered, a.readable, a.code, a.message], [0, false, false, "", "Connection refused"])
        compare([b.status, b.answered, b.readable, b.code, b.message], [404, true, false, "", "<html>Not found</html>"])
        // code is the server's own only: the client's invalid_json is not put there.
        compare([c.kind, c.status, c.answered, c.readable, c.code, c.message],
                ["createAccount", 200, true, false, "", "Invalid JSON: illegal value"])
        verify(log.indexOf("detailed /api/v1/auth/signup invalid_json") >= 0)
    }

    function test_client_unreadable_token_tells_only_loginFailed() {
        make()
        var number = client.signIn("sam@example.test", "hunter22")
        client.answer(number, { json: {} })
        client.deliver()
        compare(onlyFailures(), ["loginFailed Invalid authentication response.", "finished " + number + " false"])
        compare(finishedFor(number).detail.message, "Invalid authentication response.")
        var other = client.signIn("sam@example.test", "hunter22")
        log = []
        client.answer(other, { json: [1] })
        client.deliver()
        compare(onlyFailures(), ["loginFailed Unexpected login response.", "finished " + other + " false"])
        compare([finishedFor(other).detail.status, finishedFor(other).detail.readable, finishedFor(other).detail.message],
                [200, false, "Unexpected login response."])
    }

    function test_client_refusal_before_sending_finishes_after_the_call() {
        make({ baseUrl: "" })
        var inside = []
        client.accountRequestFinished.connect(function(id, ok, detail) { inside.push(id) })
        var number = client.signIn("sam@example.test", "hunter22")
        compare(inside, [], "queued: never inside the call that gave the number")
        compare(log, ["loginFailed Base URL is not set.", "detailed /api/v1/auth/login base_url_missing",
                      "failed /api/v1/auth/login Base URL is not set."], "the old signals come inside the call")
        compare(client.outstanding(), [])
        client.deliver()
        compare(inside, [number])
        var detail = finishedFor(number).detail
        compare([detail.status, detail.code, detail.answered, detail.readable, detail.message],
                [0, "", false, false, "Base URL is not set."])
    }

    function test_client_two_presses_either_order() {
        make()
        var first = client.signIn("sam@example.test", "wrong-password")
        var second = client.signIn("sam@example.test", "hunter22")
        client.signInWorks(second)
        client.wrongPassword(first)
        client.deliver()
        compare(finished.map(function(one) { return one.id + " " + one.ok }), [second + " true", first + " false"])
        compare(client.authToken !== "", true, "the late refusal of the first does not undo the second")
    }

    function test_client_session_check_refused() {
        make()
        var number = client.signIn("sam@example.test", "hunter22")
        client.answerSignIn(number, {})
        log = []
        client.answerSession(number, { status: 500, code: "internal_error", message: "authentication service unavailable" })
        client.deliver()
        compare(log, ["authToken empty", "refreshToken false", "sessionState",
                      "loginFailed authentication service unavailable", "detailed /api/v1/auth/session internal_error",
                      "failed /api/v1/auth/session authentication service unavailable", "finished " + number + " false"])
        var detail = finishedFor(number).detail
        compare([detail.stage, detail.status, detail.code], ["session", 500, "internal_error"])
        compare(session.keeps(home), false)
    }

    function test_client_session_check_401_waits_for_a_renewal() {
        make()
        var number = client.signIn("sam@example.test", "hunter22")
        client.answerSignIn(number, {})
        log = []
        client.answerSession(number, { status: 401, code: "unauthorized", message: "account session is no longer valid" })
        compare(log, ["refreshInFlight true"])
        compare(client.waiting(), [number])
        client.restoreRefused()
        client.deliver()
        compare(log.indexOf("loginFailed invalid refresh token or account session") > log.indexOf("refreshInFlight false"), true)
        verify(log.indexOf("authExpired invalid refresh token or account session") > 0)
        // The press ends with the last answer to its own requests: the check's 401.
        var detail = finishedFor(number).detail
        compare([detail.stage, detail.code, detail.status, detail.answered, detail.readable, detail.message],
                ["session", "unauthorized", 401, true, true, "account session is no longer valid"])
        compare(log.indexOf("finished " + number + " false") > log.indexOf("authExpired invalid refresh token or account session"), true)
    }

    function test_client_change_of_address_cuts_off_silently() {
        make({ baseUrl: home, kept: [home] })
        var number = client.signIn("sam@example.test", "hunter22")
        var check = client.checkServer("198.51.100.7")
        client.restoreSession()
        compare(client.refreshInFlight, true)
        log = []
        session.baseUrl = studio
        compare(onlyFailures(), [], "a cut request tells nothing old, and its end is queued")
        client.deliver()
        compare(onlyFailures(), ["finished " + number + " false"])
        var detail = finishedFor(number).detail
        compare([detail.cancelled, detail.answered, detail.stage, detail.status, detail.code, detail.readable, detail.message],
                [true, false, "request", 0, "", false, "The request was dropped."])
        compare(client.refreshInFlight, false)
        verify(log.indexOf("sessionRestoreFailed") < 0 && log.join().indexOf("sessionRestoreFailed") < 0)
        compare(client.outstanding("check"), [check], "a check of an address is its own request")
        compare(client.answer(number, {}), false, "a cut request cannot be answered")
        verify(log.indexOf("finished " + number + " false") > log.indexOf("client.baseUrl " + studio),
               "the cancelled end comes after the change of address")
    }

    function test_client_waiting_request_fails_on_the_shared_signals_when_cut_off() {
        make()
        var number = client.signIn("sam@example.test", "hunter22")
        client.answerSignIn(number, {})
        client.answerSession(number, { status: 401, code: "unauthorized", message: "invalid or expired token" })
        log = []
        session.baseUrl = studio
        compare(onlyFailures(), ["loginFailed Server changed.", "detailed /api/v1/auth/session auth_refresh_failed",
                                 "failed /api/v1/auth/session Server changed."])
        client.deliver()
        compare(since("client.baseUrl " + studio).slice(0, 2), ["client.baseUrl " + studio, "finished " + number + " false"])
        var detail = finishedFor(number).detail
        compare([detail.cancelled, detail.stage, detail.status, detail.code], [true, "session", 0, ""])
    }

    function test_client_reset_two_steps() {
        make()
        var start = client.askPasswordReset(" sam@example.test ")
        client.answerResetStart(start, {})
        client.deliver()
        compare(log, ["resetStarted true", "finished " + start + " true"])
        var detail = finishedFor(start).detail
        compare(detail.kind, "resetStart")
        compare(String(detail.resetCode).length > 20, true)
        compare(String(detail.expiresAt) !== "", true)
        var done = client.finishPasswordReset(detail.resetCode, "new-password-1")
        compare(JSON.stringify(client.calls).indexOf(String(detail.resetCode)), -1)
        client.answerResetComplete(done, {})
        client.deliver()
        compare(since("resetCompleted"), ["resetCompleted", "finished " + done + " true"])
        var wrong = client.finishPasswordReset("not-the-code", "new-password-1")
        client.answer(wrong, { status: 400, code: "bad_request", message: "invalid token" })
        client.deliver()
        compare(since("resetFailed invalid token"), ["resetFailed invalid token", "detailed /api/v1/auth/reset/complete bad_request",
                                                     "failed /api/v1/auth/reset/complete invalid token", "finished " + wrong + " false"])
        compare(finishedFor(wrong).detail.message, "invalid token")
        compare(client.answerResetStart(wrong, {}), false, "a number of another kind is not answered")
    }

    function test_client_checks_of_an_address() {
        make({ baseUrl: home, signedIn: true })
        var token = client.authToken
        var results = []
        client.serverChecked.connect(function(id, result) { results.push({ id: id, result: result }) })
        var a = client.checkServer("192.0.2.10")
        var b = client.checkServer("example.test")
        var c = client.checkServer("192.0.2.99")
        compare(client.outstanding("check"), [a, b, c])
        compare(client.calls.length, 3)
        compare(client.authToken, token)
        client.checkNotElixir(b, 404)
        client.checkFindsElixir(a, "Living Room Server")
        client.checkTimesOut(c)
        compare(results, [], "queued")
        client.deliver()
        compare(results.map(function(one) { return one.id }), [b, a, c])
        var found = results[1].result
        compare([found.address, found.answered, found.status, found.isElixir, found.name], ["192.0.2.10", true, 200, true, "Living Room Server"])
        compare([results[0].result.answered, results[0].result.isElixir, results[0].result.status], [true, false, 404])
        compare([results[2].result.answered, results[2].result.status, results[2].result.timedOut, results[2].result.error],
                [false, 0, true, "No answer within 8 seconds."])
        compare(found.timedOut, false)
        found.name = "Changed"
        compare(found.name, "Living Room Server", "a write into what the client gave is lost")
    }

    // ---------------- apiClient: renewals and sign-outs ----------------

    function test_client_restore_without_a_kept_sign_in() {
        make()
        client.restoreSession()
        compare(log, ["sessionRestoreFailed No remembered session is available."])
        compare(client.refreshInFlight, false)
        log = []
        client.refreshAuth()
        compare(log, ["authExpired This device is no longer signed in."])
    }

    function test_client_restore_answered() {
        make({ baseUrl: home, kept: [home] })
        client.restoreSession()
        client.refreshAuth()
        compare(log, ["refreshInFlight true"], "one renewal at a time")
        compare(client.outstanding("renewal").length, 1)
        client.answerRenewal({})
        compare(log, ["refreshInFlight true", "authToken set", "refreshToken true", "sessionState"],
                "the token turns up before the session check")
        compare(client.refreshInFlight, true)
        client.answerRenewal({})
        compare(since("refreshInFlight false"), ["refreshInFlight false", "sessionRestored"])
    }

    function test_client_restore_refused_forgets() {
        make({ baseUrl: home, kept: [home] })
        client.restoreSession()
        client.restoreRefused()
        compare(log, ["refreshInFlight true", "refreshInFlight false", "refreshToken false",
                      "sessionRestoreFailed invalid refresh token or account session",
                      "authExpired invalid refresh token or account session",
                      "detailed /api/v1/auth/refresh unauthorized",
                      "failed /api/v1/auth/refresh invalid refresh token or account session"])
        compare(session.keeps(home), false)
        compare(client.signInKeptUnanswered, false)
    }

    function test_client_restore_unanswered_keeps_then_answers() {
        make({ baseUrl: home, kept: [home] })
        client.restoreSession()
        client.restoreUnanswered("Connection refused")
        compare(log, ["refreshInFlight true", "refreshInFlight false", "keptUnanswered true",
                      "sessionRestoreFailed Connection refused", "detailed /api/v1/auth/refresh ",
                      "failed /api/v1/auth/refresh Connection refused"])
        compare(session.keeps(home), true)
        compare(client.hasRefreshToken, true)
        compare(log.join().indexOf("authExpired"), -1)
        log = []
        client.refreshAuth()
        client.answerRenewal({ status: 503, code: "internal_error", message: "unavailable" })
        compare(client.signInKeptUnanswered, true, "a 5xx is no refusal")
        compare(log.join().indexOf("authExpired"), -1)
        log = []
        client.refreshAuth()
        client.restoreWorks()
        compare(log.filter(function(one) { return one === "sessionRestored" }).length, 1,
                "a renewal that works after one unanswered says so as a restore, once")
        compare(client.signInKeptUnanswered, false)
    }

    function test_client_kept_unanswered_ends_at_a_sign_in_and_a_change_of_address() {
        make({ baseUrl: home, kept: [home] })
        client.restoreSession()
        client.restoreUnanswered()
        compare(client.signInKeptUnanswered, true)
        client.signInWorks(client.signIn("sam@example.test", "hunter22"))
        compare(client.signInKeptUnanswered, false)
        client.refreshAuth()
        client.restoreUnanswered()
        compare(client.signInKeptUnanswered, true)
        session.baseUrl = studio
        compare(client.signInKeptUnanswered, false)
    }

    function test_client_sign_out_telling_the_server() {
        make({ baseUrl: home, kept: [home], signedIn: true })
        var number = client.signIn("sam@example.test", "hunter22")
        log = []
        client.signOutTellingServer(5000)
        compare(log, ["authToken empty", "refreshToken false", "sessionState", "logoutCompleted"])
        client.deliver()
        compare(log.slice(4), ["finished " + number + " false"])
        compare(finishedFor(number).detail.cancelled, true)
        compare(session.keeps(home), false)
        var told = []
        client.serverToldOfSignOut.connect(function(yes, problem) { told.push(yes) })
        compare(client.toldOfSignOut(true), true)
        compare(told, [true])
    }

    function test_client_logout_refuses_until_answered() {
        make({ baseUrl: home, signedIn: true })
        client.logout()
        log = []
        var number = client.signIn("sam@example.test", "hunter22")
        client.deliver()
        compare(log, ["loginFailed Sign-out is in progress.", "detailed /api/v1/auth/login auth_context_transition",
                      "failed /api/v1/auth/login Sign-out is in progress.", "finished " + number + " false"])
        compare(finishedFor(number).detail.code, "")
        log = []
        client.answerLogout()
        compare(log, ["authToken empty", "sessionState", "logoutCompleted"])
    }

    function test_client_hands_out_what_the_cpp_hands_out() {
        make({ baseUrl: home, signedIn: true })
        verify(!Array.isArray(client.capabilities))
        verify(client.capabilities instanceof Array)
        verify(client.capabilities.length > 0)
        var errors = []
        client.requestFailedDetailed.connect(function(endpoint, error) { errors.push(error) })
        client.wrongPassword(client.signIn("sam@example.test", "wrong-password"))
        client.deliver()
        errors[0].code = "changed"
        compare(errors[0].code, "unauthorized")
        compare(errors[0].status, 401)
        var detail = finished[0].detail
        detail.ok = true
        compare(detail.ok, undefined)
    }

    // ---------------- apiClient: as the C++ was built ----------------

    function test_client_ends_come_by_themselves_at_the_next_turn() {
        make()
        var checks = []
        client.serverChecked.connect(function(id, result) { checks.push(id) })
        var number = client.signIn("sam@example.test", "wrong-password")
        var check = client.checkServer("192.0.2.10")
        client.wrongPassword(number)
        client.checkFindsElixir(check, "Living Room Server")
        compare(finished.length, 0)
        compare(checks, [])
        compare(client.undelivered(), 2)
        tryCompare(testCase.finished, "length", 1)
        compare(checks, [check])
        compare(client.undelivered(), 0)
    }

    function test_client_new_calls_share_one_counter() {
        make()
        var a = client.signIn("sam@example.test", "hunter22")
        var b = client.checkServer("192.0.2.10")
        var c = client.askPasswordReset("sam@example.test")
        var d = client.checkServer("has space")
        var numbers = [a, b, c, d]
        for (var i = 1; i < numbers.length; ++i) {
            verify(numbers[i] > numbers[i - 1], "one counter, new for each call")
        }
    }

    function test_client_session_401_then_renewal_unanswered() {
        make()
        var number = client.signIn("sam@example.test", "hunter22")
        client.answerSignIn(number, {})
        client.answerSession(number, { status: 401, code: "unauthorized", message: "account session is no longer valid" })
        log = []
        client.restoreUnanswered("Connection refused")
        compare(log, ["refreshInFlight false", "keptUnanswered true", "authToken empty", "sessionState",
                      "refreshToken false", "keptUnanswered false",
                      "loginFailed Connection refused", "detailed /api/v1/auth/session auth_refresh_failed",
                      "failed /api/v1/auth/session Connection refused",
                      "detailed /api/v1/auth/refresh ", "failed /api/v1/auth/refresh Connection refused"])
        compare(client.signInKeptUnanswered, false)
        compare(session.keeps(home), false, "the failed sign-in's new kept sign-in is forgotten")
        client.deliver()
        var detail = finishedFor(number).detail
        compare(finishedFor(number).ok, false)
        compare([detail.stage, detail.status, detail.code, detail.readable], ["session", 401, "unauthorized", true])
    }

    function test_client_unanswered_renewal_lets_the_access_token_go() {
        make({ baseUrl: home, kept: [home], signedIn: true })
        client.refreshAuth()
        client.restoreUnanswered("Connection refused")
        compare(log, ["refreshInFlight true", "refreshInFlight false", "keptUnanswered true", "authToken empty",
                      "sessionState", "detailed /api/v1/auth/refresh ", "failed /api/v1/auth/refresh Connection refused"])
        compare(client.authToken, "")
        compare(session.authToken, "")
        compare(client.accessTokenExpiresAt, "")
        compare(client.activeProfileName, "")
        compare(client.hasRefreshToken, true)
        compare(session.keeps(home), true)
    }

    function test_client_kept_unanswered_ends_when_the_kept_sign_in_goes() {
        make({ baseUrl: home, kept: [home] })
        client.restoreSession()
        client.restoreUnanswered()
        compare(client.signInKeptUnanswered, true)
        log = []
        session.clearAuth()
        compare(client.signInKeptUnanswered, false)
        compare(log, ["refreshToken false", "keptUnanswered false"])
        session.keepSignIn(home)
        client.restoreSession()
        client.restoreUnanswered()
        log = []
        client.logout()
        compare(log, ["refreshToken false", "keptUnanswered false", "logoutCompleted"])
        // setBaseUrl clears it too, even from no address.
        client.setRefreshToken("kept-refresh-9")
        client.restoreSession()
        client.restoreUnanswered()
        compare(client.signInKeptUnanswered, true)
        client.priv.baseUrl = ""
        client.takeBaseUrl(studio)
        compare(client.signInKeptUnanswered, false)
    }

    function test_client_reset_start_needs_its_code_and_expiry() {
        make()
        var number = client.askPasswordReset("sam@example.test")
        client.answerResetStart(number, { json: { token: "8c1e6f2a-4b3d-4e5f-9a70-000000000001" } })
        client.deliver()
        compare(log, ["resetStarted true", "finished " + number + " false"])
        var detail = finishedFor(number).detail
        compare([detail.status, detail.readable, detail.resetCode, detail.expiresAt], [200, false, undefined, undefined])
    }

    function test_client_reset_complete_takes_only_the_plain_ok() {
        make()
        var object = client.finishPasswordReset("good-code", "new-password-1")
        client.answerResetComplete(object, { json: {} })
        client.deliver()
        compare(log, ["resetCompleted", "finished " + object + " false"])
        compare(finishedFor(object).detail.readable, false)
        log = []
        var page = client.finishPasswordReset("good-code", "new-password-1")
        client.answerResetComplete(page, { page: "<html>Router</html>" })
        client.deliver()
        compare(log, ["resetFailed Invalid JSON: illegal value", "detailed /api/v1/auth/reset/complete invalid_json",
                      "failed /api/v1/auth/reset/complete Invalid JSON: illegal value", "finished " + page + " false"])
        log = []
        var plain = client.finishPasswordReset("good-code", "new-password-1")
        client.answerResetComplete(plain, { page: '"ok"' })
        client.deliver()
        compare(log, ["resetCompleted", "finished " + plain + " true"])
        compare([finishedFor(plain).detail.readable, finishedFor(plain).detail.message], [true, ""])
    }

    function test_client_a_bare_json_value_is_invalid_json() {
        make()
        var number = client.signIn("sam@example.test", "hunter22")
        client.answer(number, { json: "ok" })
        client.deliver()
        compare(log, ["loginFailed Invalid JSON: illegal value", "detailed /api/v1/auth/login invalid_json",
                      "failed /api/v1/auth/login Invalid JSON: illegal value", "finished " + number + " false"])
    }

    function test_client_code_only_from_an_elixir_refusal() {
        make()
        var one = client.signIn("sam@example.test", "hunter22")
        client.answer(one, { status: 404, json: { error: "no such route" } })
        var two = client.signIn("sam@example.test", "hunter22")
        client.answer(two, { status: 400, code: "bad_request" })
        client.deliver()
        var a = finishedFor(one).detail, b = finishedFor(two).detail
        compare([a.status, a.code, a.readable, a.message], [404, "", false, "no such route"])
        compare([b.status, b.code, b.readable], [400, "", false])
        verify(log.indexOf("detailed /api/v1/auth/login bad_request") >= 0, "the shared signal still has the code")
    }

    function test_client_session_capabilities_checked() {
        make()
        var number = client.signIn("sam@example.test", "hunter22")
        client.answerSignIn(number, {})
        log = []
        client.answerSession(number, { json: {
            session_id: client.sessionId, home_id: client.homeId, active_profile_id: client.activeProfileId, role: "owner",
            access_expires_at: new Date(Date.now() + 86400000).toISOString(), capability_revision: 1,
            capabilities: ["library_scan", "library_scan"],
            profile: { id: client.activeProfileId, display_name: "Sam", profile_type: "standard" } } })
        client.deliver()
        compare(onlyFailures(), ["loginFailed Invalid account-session capabilities.", "finished " + number + " false"])
        compare(finishedFor(number).detail.message, "Invalid account-session capabilities.")
    }

    function test_client_checks_as_the_cpp_reads_them() {
        make()
        var results = []
        client.serverChecked.connect(function(id, result) { results.push(result) })
        var bad = client.checkServer("has space")
        compare(client.outstanding("check"), [], "an address that is not one is not asked")
        var page = client.checkServer("192.0.2.10")
        client.answerCheck(page, { status: 404, isElixir: true, name: "Router" })
        var named = client.checkServer("192.0.2.11")
        client.checkFindsElixir(named, "  Living Room Server  ")
        compare(results, [])
        client.deliver()
        compare([results[0].address, results[0].answered, results[0].error, results[0].timedOut],
                ["has space", false, "The address is not valid.", false])
        compare([results[1].isElixir, results[1].name], [false, ""], "only a 2xx is Elixir")
        compare(results[2].name, "Living Room Server")
    }

    // ---------------- serverDiscovery ----------------

    function test_discovery_rows_read_as_the_cpp_hands_them() {
        make()
        discovery.found("Living Room Server", "living-room.local.", 44301)
        var list = discovery.mdnsModel
        compare(list.count, 1)
        verify(list.get(0) !== list.get(0))
        var row = list.get(0)
        compare(row.key, "mdns:Living Room Server|_elixir-media._tcp.|local.")
        compare([row.name, row.source, row.status, row.selectedEndpoint, row.selectedNetwork, row.selectedDetail],
                ["Living Room Server", "mdns", "discovered", "living-room.local:44301", "lan", ""])
        verify(!Array.isArray(row.lanAddresses))
        compare(row.lanAddresses[0], "living-room.local:44301")
        row.name = "Den"
        compare(list.get(0).name, "Living Room Server")
        compare(Object.keys(list.get(5)).length, 0)
    }

    function test_discovery_signals_in_the_cpp_order() {
        make()
        var said = []
        var list = discovery.mdnsModel
        list.rowsInserted.connect(function() { said.push("inserted") })
        list.countChanged.connect(function() { said.push("count " + list.count) })
        list.dataChanged.connect(function() { said.push("data") })
        list.modelReset.connect(function() { said.push("reset") })
        discovery.found("Living Room Server", "living-room.local", 44301)
        compare(said, ["inserted", "count 1"])
        compare(discovery.probesOut().length, 1, "a server found is checked at once")
        discovery.probeAnswers("mdns:Living Room Server|_elixir-media._tcp.|local.", "lan", true, "OK")
        compare(said.slice(2), ["data"])
        compare([list.get(0).selectedReachable, list.get(0).selectedDetail], [true, "OK"])
        discovery.found("Living Room Server", "living-room.local", 44301)
        compare(said.slice(3), ["data"])
        compare(list.get(0).selectedDetail, "", "a row found again forgets its check")
        discovery.lost("Living Room Server")
        compare(list.count, 0)
    }

    function test_discovery_refreshMdns_and_its_message() {
        make()
        discovery.found("Living Room Server", "living-room.local", 44301)
        var messages = 0
        var browsing = []
        discovery.statusMessageChanged.connect(function() { messages += 1 })
        discovery.browsingChanged.connect(function() { browsing.push(discovery.browsing) })
        var resets = 0
        discovery.mdnsModel.modelReset.connect(function() { resets += 1 })
        discovery.refreshMdns()
        compare(discovery.mdnsModel.count, 0)
        compare(resets, 1)
        compare(discovery.statusMessage, "mDNS browsing started.")
        discovery.refreshMdns()
        compare(resets, 1, "an empty list is not reset")
        compare(messages, 1, "the same message twice tells once")
        compare(browsing, [true, false, true])
        compare(discovery.called("refreshMdns"), 2)
    }

    function test_discovery_without_bonjour() {
        make()
        discovery.bonjour = false
        discovery.refreshMdns()
        compare(discovery.statusMessage, "mDNS discovery requires a Bonjour/Avahi DNS-SD runtime.")
        compare(discovery.browsing, false)
    }

    function test_discovery_choice_of_address() {
        make()
        discovery.refreshRegistry()
        discovery.registryArrives([{ server_id: "s1", device_name: "Studio Server", status: "online",
                                     lan_addresses: ["10.0.0.5:44301", "10.0.0.6:44301"],
                                     wan_direct_endpoint: "https://studio.example.test:44301" }])
        var list = discovery.registryModel
        compare(list.get(0).selectedEndpoint, "10.0.0.5:44301")
        compare(discovery.probesOut().map(function(one) { return one.endpointType + " " + one.endpoint }),
                ["lan http://10.0.0.5:44301", "wan https://studio.example.test:44301"])
        discovery.probeAnswers("registry:s1", "lan", false, "Connection refused")
        discovery.probeAnswers("registry:s1", "wan", true, "OK")
        compare([list.get(0).selectedEndpoint, list.get(0).selectedNetwork], ["https://studio.example.test:44301", "wan"])
        var data = 0
        list.dataChanged.connect(function() { data += 1 })
        session.networkType = "lan"
        compare(data, 1)
        compare([list.get(0).selectedEndpoint, list.get(0).selectedReachable, list.get(0).selectedDetail],
                ["10.0.0.5:44301", false, "Connection refused"])
    }

    function test_discovery_online_list() {
        make({ baseUrl: home, registryUrl: "" })
        discovery.refreshRegistry()
        compare(discovery.statusMessage, "Registry base URL is not set.")
        compare(discovery.registryWaiting(), 0)
        session.registryUrl = "https://control.example.test"
        discovery.found("Living Room Server", "living-room.local", 44301)
        discovery.answerProbes(true)
        discovery.refreshRegistry()
        var said = []
        var list = discovery.registryModel
        list.modelReset.connect(function() { said.push("reset") })
        list.countChanged.connect(function() { said.push("count " + list.count) })
        discovery.registryArrives([{ server_id: "s1", device_name: "Studio Server", wan_direct_endpoint: "studio.example.test:44301" }])
        compare(said, ["reset", "count 1"])
        compare(discovery.statusMessage, "Found 1 registry server(s).")
        compare(discovery.probesOut().length, 2, "every row of both lists is checked")
        compare(discovery.mdnsModel.get(0).selectedReachable, true, "probeAll does not forget old results first")
        discovery.refreshRegistry()
        discovery.registryArrives([{ server_id: "s2", device_name: "Other" }])
        compare(said.slice(2), ["reset", "count 1"], "countChanged also when the count is the same")
        discovery.refreshRegistry()
        discovery.registryFails('{"code":"unauthorized","message":"invalid or expired token"}')
        compare(discovery.statusMessage, 'Registry fetch failed: {"code":"unauthorized","message":"invalid or expired token"}')
        compare(list.count, 1, "a failure keeps the old rows")
        compare(list.get(0).name, "Other")
    }

    // ---------------- controlPlaneClient ----------------

    function test_online_refusal_is_the_raw_body() {
        make({ baseUrl: home, registryUrl: "https://control.example.test" })
        var said = []
        online.loginFailed.connect(function(words) { said.push("loginFailed " + words) })
        online.requestFailed.connect(function(endpoint, words) { said.push("failed " + endpoint + " " + words) })
        online.authExpired.connect(function() { said.push("authExpired") })
        online.login("sam@example.test", "wrong-password")
        compare(JSON.stringify(online.calls).indexOf("wrong-password"), -1)
        online.onlineRefused(401, "unauthorized", "invalid credentials")
        var body = '{"code":"unauthorized","message":"invalid credentials"}'
        compare(said, ["loginFailed " + body, "failed /api/v1/auth/login " + body])
        said = []
        online.signup("sam@example.test", "hunter22")
        online.onlineNoAnswer("Connection refused")
        compare(said, ["loginFailed Connection refused", "failed /api/v1/auth/signup Connection refused"])
        said = []
        online.login("sam@example.test", "hunter22")
        online.answerOnline({ status: 200, body: "<html>" })
        online.login("sam@example.test", "hunter22")
        online.answerOnline({ status: 200, json: [1] })
        compare(said, ["loginFailed Invalid JSON: illegal value", "failed /api/v1/auth/login Invalid JSON: illegal value",
                       "loginFailed Unexpected login response."])
    }

    function test_online_sign_in_reaches_the_session_and_discovery() {
        make({ baseUrl: home, registryUrl: "https://control.example.test" })
        var said = []
        online.authTokenChanged.connect(function() { said.push("token " + (session.controlPlaneToken !== "")) })
        online.loginSucceeded.connect(function() { said.push("loginSucceeded") })
        online.login("sam@example.test", "hunter22")
        online.login("sam@example.test", "hunter22")
        compare(online.outstanding().length, 2)
        online.onlineWorks(online.outstanding()[1])
        compare(said, ["token true", "loginSucceeded"])
        compare(discovery.authToken, online.authToken)
        compare(online.outstanding().length, 1)
    }

    function test_online_a_bare_json_value_is_invalid_json() {
        make({ baseUrl: home, registryUrl: "https://control.example.test" })
        var said = []
        online.loginFailed.connect(function(words) { said.push("loginFailed " + words) })
        online.requestFailed.connect(function(endpoint, words) { said.push("failed " + endpoint) })
        online.login("sam@example.test", "hunter22")
        online.answerOnline({ status: 200, json: "ok" })
        compare(said, ["loginFailed Invalid JSON: illegal value", "failed /api/v1/auth/login"])
    }

    function test_online_without_an_address_fails_inside_the_call() {
        make({ baseUrl: home, registryUrl: "" })
        var said = []
        online.loginFailed.connect(function(words) { said.push(words) })
        online.login("sam@example.test", "hunter22")
        compare(said, ["Base URL is not set."])
        compare(online.outstanding(), [])
    }

    // ---------------- a reset started without a code, the set-up code, too many tries ----------------

    // sendPasswordResetStart: no code handed back is a reset started, with an empty code.
    function test_client_reset_start_without_a_code_is_a_success() {
        make()
        var number = client.askPasswordReset("sam@example.test")
        client.answerResetStart(number, { json: { status: "accepted" } })
        client.deliver()
        compare(log, ["resetStarted false", "finished " + number + " true"])
        var detail = finishedFor(number).detail
        compare([detail.status, detail.readable, detail.resetCode], [200, true, ""])
        log = []
        client.startPasswordReset("sam@example.test")
        client.answer(client.outstanding("resetStart")[0], { json: { status: "accepted" } })
        client.deliver()
        compare(log, ["resetStarted false"], "the older call: started, nothing failed")
    }
    // Without a code, only {"status": "accepted"} is an Elixir server's answer.
    function test_client_reset_start_without_a_code_needs_accepted_data() {
        return [ { tag: "an empty object", json: {} }, { tag: "another status", json: { status: "ok" } } ]
    }
    function test_client_reset_start_without_a_code_needs_accepted(data) {
        make()
        var number = client.askPasswordReset("sam@example.test")
        client.answerResetStart(number, { json: data.json })
        client.deliver()
        compare(log, ["resetStarted false", "finished " + number + " false"])
        var detail = finishedFor(number).detail
        compare([detail.status, detail.readable, detail.resetCode], [200, false, undefined])
    }

    // sendAccountSignIn: the set-up code is sent only when it is not empty, and recorded by length.
    function test_client_set_up_code_sent_only_when_given() {
        make()
        var none = client.createAccount("sam@example.test", "hunter22")
        var empty = client.createAccount("sam@example.test", "hunter22", "  ")
        var given = client.createAccount("sam@example.test", "hunter22", " ABCD-EFGH-JKMN ")
        compare([client.requestOf(none).setupCodeSent, client.requestOf(empty).setupCodeSent, client.requestOf(given).setupCodeSent],
                [false, false, true])
        compare(client.requestOf(given).setupCodeLength, 14, "trimmed")
        compare(JSON.stringify(client.calls).indexOf("ABCD"), -1, "never recorded as text")
        compare(client.lastCall("createAccount").args[2].length, 16, "the call as made")
        client.signup("sam@example.test", "hunter22", "ABCD-EFGH-JKMN")
        var old = client.outstanding("createAccount")
        compare(client.requestOf(old[old.length - 1]).setupCodeSent, true, "the older call too")
    }

    // Sign-up's three refusals come by their code, as any Elixir refusal does.
    function test_client_sign_up_refusals_by_code() {
        make()
        var codes = ["signup_closed", "setup_code_required", "setup_code_wrong"]
        for (var i = 0; i < codes.length; ++i) {
            log = []
            var number = client.createAccount("sam@example.test", "hunter22", "ABCD-EFGH-JKMN")
            client.answerCreate(number, { status: 403, code: codes[i], message: "refused" })
            client.deliver()
            compare(log, ["loginFailed refused", "detailed /api/v1/auth/signup " + codes[i],
                          "failed /api/v1/auth/signup refused", "finished " + number + " false"])
            var detail = finishedFor(number).detail
            compare([detail.status, detail.code, detail.readable], [403, codes[i], true])
        }
    }

    // retryAfterSecondsOf and addAnswerWords: the wait in whole seconds, never a sign-out.
    function test_client_too_many_tries_carries_the_wait() {
        make({ baseUrl: home, email: "sam@example.test", kept: [home] })
        verify(client.hasRefreshToken)
        var errors = []
        client.requestFailedDetailed.connect(function(endpoint, error) { errors.push(error) })
        var a = client.signIn("sam@example.test", "hunter22")
        client.answer(a, { status: 429, code: "too_many_tries", message: "too many tries", retryAfter: "120" })
        var b = client.finishPasswordReset("ABCD-EFGH-JKMN", "hunter22")
        client.answer(b, { status: 429, code: "too_many_tries", message: "too many tries" })
        var c = client.askPasswordReset("sam@example.test")
        client.answer(c, { status: 429, code: "too_many_tries", message: "too many tries", retryAfter: "Wed, 21 Oct 2026 07:28:00 GMT" })
        client.deliver()
        compare(finishedFor(a).detail.retryAfterSeconds, 120)
        compare(finishedFor(b).detail.retryAfterSeconds, 0)
        compare(finishedFor(c).detail.retryAfterSeconds, 0, "a date is no wait in seconds")
        compare(errors[0].retryAfterSeconds, 120)
        compare(errors[1].retryAfterSeconds, undefined)
        compare(log.filter(function(one) { return one.indexOf("authExpired") === 0 }), [])
        verify(client.hasRefreshToken, "the kept sign-in stays")
    }

    // finishRefreshFailure: a renewal answered 429 was not turned down.
    function test_client_renewal_answered_429_keeps_the_sign_in() {
        make({ baseUrl: home, email: "sam@example.test", kept: [home] })
        client.restoreSession()
        client.answerRenewal({ status: 429, code: "too_many_tries", message: "too many tries", retryAfter: "60" })
        compare(client.signInKeptUnanswered, true)
        verify(client.hasRefreshToken)
        compare(log.filter(function(one) { return one.indexOf("authExpired") === 0 }), [])
    }

    // addAnswerWords: the add-on shop's "set-up needed" is said plainly on its routes only, and
    // none of them is a sign-in's: there it keeps its own words.
    function test_client_the_shops_set_up_needed_only_on_its_routes() {
        make()
        var number = client.signIn("sam@example.test", "hunter22")
        client.answer(number, { status: 409, code: "conflict", message: client.shopSetUpNeeded })
        client.deliver()
        verify(log.indexOf("loginFailed " + client.shopSetUpNeeded) >= 0)
        verify(log.indexOf("failed /api/v1/auth/login " + client.shopSetUpNeeded) >= 0)
        compare(finishedFor(number).detail.message, client.shopSetUpNeeded)
        var plain = [["DELETE", "/api/v1/library/items/item-1"], ["DELETE", "/api/v1/library/episodes/episode-1"],
                     ["POST", "/api/v1/library/episodes/episode-1/restore"],
                     ["POST", "/api/v1/library/items/item-1/restore-blocked-episodes"],
                     ["POST", "/api/v1/extensions/extension-1/enable"], ["GET", "/api/v1/extensions/instances"],
                     ["POST", "/api/v1/extension-setup/retry"], ["GET", "/api/v1/network/protection/status"]]
        var kept = [["GET", "/api/v1/library/items/item-1"], ["POST", "/api/v1/marketplace/installations/uninstall"],
                    ["POST", "/api/v1/auth/login"], ["DELETE", "/api/v1/library/items/item-1/extra"]]
        for (var i = 0; i < plain.length; ++i) verify(client.saysSetUpNeededPlainly(plain[i][0], plain[i][1]), plain[i].join(" "))
        for (var j = 0; j < kept.length; ++j) verify(!client.saysSetUpNeededPlainly(kept[j][0], kept[j][1]), kept[j].join(" "))
    }

    // ControlPlaneClient is unchanged: its refusal of a new account is its raw body.
    function test_online_sign_up_closed_is_the_raw_body() {
        make({ baseUrl: home, registryUrl: "https://control.example.test" })
        var said = []
        online.loginFailed.connect(function(words) { said.push(words) })
        online.signup("sam@example.test", "hunter22")
        online.onlineRefused(403, "signup_closed", "sign-up is closed")
        compare(said, ['{"code":"signup_closed","message":"sign-up is closed"}'])
    }
}
