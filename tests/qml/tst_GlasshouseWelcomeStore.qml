import QtQuick
import QtTest
import "../../src/qml/glasshouse/welcome" as Welcome
import "support" as Support

// The Welcome card's logic (glasshouse/welcome/WelcomeStore.qml) on the four stand-ins written
// from the app's C++, driven by hand as the real connection would behave: the two new signals
// come queued (client.deliver()), the lists are read as the C++ hands them out, and nothing
// answers until a test says so. One group per rule S1 to S11 of the specification, then what the
// last milestones found by being wrong. No password or reset code is ever printed: the stand-ins
// record only their length, and a test that holds a code checks it with verify() and its own
// words, never with compare().
TestCase {
    id: testCase
    name: "GlasshouseWelcomeStore"

    // apiClient's stand-in, with the request tickets' signal the real one has (Settings' store,
    // which the Welcome store borrows its helpers from, listens to it).
    Component { id: clientMaker; Support.WelcomeClient { signal requestFinished(double ticket, bool ok, var result) } }
    Component { id: sessionMaker; Support.WelcomeSession {} }
    Component { id: discoveryMaker; Support.WelcomeDiscovery {} }
    Component { id: onlineMaker; Support.WelcomeOnline {} }
    Component { id: textMaker; Welcome.WelcomeText {} }
    Component { id: storeMaker; Welcome.WelcomeStore {} }

    // The frame's StackView, as far as the page uses it.
    QtObject {
        id: stack
        property var journal: null
        property var log: []
        function clear() { note("clear", []) }
        function push(page, properties) { note("push", [String(page), properties !== undefined && properties.stackView === stack]) }
        function note(name, args) {
            log = log.concat([{ name: name, args: args }])
            if (journal) {
                journal.push({ who: "stackView", name: name, args: args })
            }
        }
    }

    readonly property string home: "http://192.0.2.10:44301"
    readonly property string studio: "http://198.51.100.7:44301"
    readonly property string here: "http://127.0.0.1:44301"
    readonly property string sam: "sam@example.test"
    property var client: null
    property var session: null
    property var discovery: null
    property var online: null
    property var words: null
    property var store: null
    property var journal: []
    property var focusLog: []

    // The four, the words and the store. `options` is the session's start (setUp); `extra` are
    // more properties for the store; `before` runs after the start and before the store is made.
    function make(options, extra, before) {
        var shared = []
        client = createTemporaryObject(clientMaker, testCase)
        session = createTemporaryObject(sessionMaker, testCase)
        discovery = createTemporaryObject(discoveryMaker, testCase)
        online = createTemporaryObject(onlineMaker, testCase)
        client.session = session
        online.session = session
        session.client = client
        session.online = online
        session.discovery = discovery
        session.setUp(options || ({ baseUrl: home, email: sam, registryUrl: "https://account.example.test" }))
        if (before) {
            before()
        }
        client.journal = shared
        stack.journal = shared
        journal = shared
        stack.log = []
        words = createTemporaryObject(textMaker, testCase)
        var properties = { apiClient: client, sessionManager: session, serverDiscovery: discovery,
                           controlPlaneClient: online, text: words, stackView: stack }
        for (var key in (extra || ({}))) {
            properties[key] = extra[key]
        }
        store = createTemporaryObject(storeMaker, testCase, properties)
        verify(store !== null)
        focusLog = []
        store.focusWanted.connect(function(field, select) { testCase.focusLog.push(field + (select ? " selected" : "")) })
        return store
    }
    function cleanup() {
        store = null
        words = null
        client = null
        session = null
        discovery = null
        online = null
        stack.journal = null
    }
    function timer(name) {
        var found = findChild(store, name)
        verify(found !== null, "timer " + name)
        return found
    }
    function savedOf(key) { return session.saved.filter(function(one) { return one.key === key }) }
    // The newest check out for that address.
    function checkOut(address) {
        var all = client.outstanding("check")
        for (var i = all.length - 1; i >= 0; --i) {
            if (client.requestOf(all[i]).address === address) {
                return all[i]
            }
        }
        return 0
    }
    function pressOut(kind) {
        var all = client.outstanding(kind)
        return all.length > 0 ? all[all.length - 1] : 0
    }
    function rowNamed(rows, name) {
        for (var i = 0; i < rows.length; ++i) {
            if (rows[i].name === name) {
                return rows[i]
            }
        }
        return null
    }
    // Types letter by letter; at every key nothing is written to the session.
    function typeLetters(fn, text) {
        var before = session.saved.length
        for (var i = 1; i <= text.length; ++i) {
            fn(text.slice(0, i))
            compare(session.saved.length, before, "nothing saved at key " + i)
        }
    }
    function signInFilled() {
        store.typeEmail(sam)
        store.typePassword("correct horse")
    }
    // Every property of the store a face can bind to, as text, for the reset code's check.
    function anyPropertyHolds(secret) {
        var seen = 0
        for (var name in store) {
            seen += 1
        }
        verify(seen > 60, "the store's properties are enumerated")
        for (var key in store) {
            if (key === "resetCodeNotForShowing") {
                continue
            }
            var value
            try { value = store[key] } catch (error) { continue }
            if (typeof value === "string" && value.indexOf(secret) >= 0) {
                return key
            }
            // Plain rows and maps only; the objects handed in are not the store's to show.
            if (value !== null && typeof value === "object" && value.objectName === undefined) {
                var json = ""
                try { json = JSON.stringify(value) } catch (error2) { json = "" }
                if (json && json.indexOf(secret) >= 0) {
                    return key
                }
            }
        }
        return ""
    }

    // ---- S1. The address changes only in continueWithServer() ----

    function test_s1_typing_writes_nothing() {
        make()
        store.showFace("server")
        var checks = client.called("checkServer")
        typeLetters(store.typeAddress, "192.168.1.10:44301")
        compare(store.addressTyped, "192.168.1.10:44301")
        compare(savedOf("baseUrl").length, 0)
        compare(session.baseUrl, home)
        compare(client.called("checkServer"), checks)
        compare(client.calls.filter(function(one) { return one.name === "signIn" || one.name === "logout" }).length, 0)
    }
    function test_s1_typing_clears_the_address_error() {
        make()
        store.showFace("server")
        store.typeAddress("192.168.1.10:99999")
        store.continueWithServer()
        verify(store.addressError !== "")
        store.typeAddress("192.168.1.10:9999")
        compare(store.addressError, "")
    }
    function test_s1_a_wrong_address_takes_settings_words_and_sends_nothing() {
        make()
        store.showFace("server")
        var checks = client.called("checkServer")
        store.typeAddress("192.168.1.10:99999")
        store.continueWithServer()
        compare(store.addressError, store.serverStore.checkAddress("192.168.1.10:99999").problem)
        compare(store.addressError, "The number after the colon must be from 1 to 65535.")
        compare(client.called("checkServer"), checks)
        compare(store.busy, "")
        store.typeAddress("192.168.1.10 :44301")
        store.continueWithServer()
        compare(store.addressError, "An address has no spaces in it.")
        compare(savedOf("baseUrl").length, 0)
    }
    function test_s1_an_elixir_answer_writes_the_address_with_its_name() {
        make()
        store.showFace("server")
        store.typeAddress("198.51.100.7:44301")
        store.continueWithServer()
        compare(store.busy, "check")
        var n = checkOut(studio)
        verify(n !== 0, "the typed address is checked")
        compare(savedOf("baseUrl").length, 0)
        client.checkFindsElixir(n, "Studio Server")
        compare(session.baseUrl, home, "queued: nothing before the answer arrives")
        client.deliver()
        compare(session.baseUrl, studio)
        compare(savedOf("baseUrl").length, 1)
        compare(store.serverName, "Studio Server")
        compare(store.face, "signin")
        compare(store.busy, "")
    }
    function test_s1_no_port_typed_tries_44301_once() {
        make()
        store.showFace("server")
        store.typeAddress("192.0.2.10")
        store.continueWithServer()
        var first = checkOut("http://192.0.2.10")
        verify(first !== 0)
        client.checkNoAnswer(first)
        client.deliver()
        var second = checkOut(home)
        verify(second !== 0, "a second try at port 44301")
        compare(store.busy, "check")
        client.checkFindsElixir(second, "Living Room Server")
        client.deliver()
        compare(session.baseUrl, home)
        compare(store.serverName, "Living Room Server")
    }
    function test_s1_nothing_answers_anywhere() {
        make({ baseUrl: studio, email: sam })
        store.showFace("server")
        store.typeAddress("192.0.2.10")
        store.continueWithServer()
        client.checkTimesOut(checkOut("http://192.0.2.10"))
        client.deliver()
        client.checkNoAnswer(checkOut(home))
        client.deliver()
        compare(store.addressError, "Nothing answered at 192.0.2.10.")
        compare(store.busy, "")
        compare(savedOf("baseUrl").length, 0)
        compare(session.baseUrl, studio)
        compare(store.face, "server")
    }
    function test_s1_no_second_try_with_a_port_or_https() {
        make({ baseUrl: studio, email: sam })
        store.showFace("server")
        store.typeAddress("192.0.2.10:8080")
        store.continueWithServer()
        client.checkNoAnswer(checkOut("http://192.0.2.10:8080"))
        client.deliver()
        compare(client.outstanding("check").filter(function(n) { return client.requestOf(n).address === home }).length, 0)
        compare(store.addressError, "Nothing answered at 192.0.2.10:8080.")
        store.typeAddress("https://media.example.test")
        store.continueWithServer()
        client.checkNoAnswer(checkOut("https://media.example.test"))
        client.deliver()
        compare(checkOut("https://media.example.test:44301"), 0)
        compare(store.addressError, "Nothing answered at media.example.test.")
        compare(store.busy, "")
    }
    function test_s1_something_not_elixir_writes_nothing() {
        make()
        store.showFace("server")
        store.typeAddress("192.0.2.30")
        store.continueWithServer()
        client.checkNotElixir(checkOut("http://192.0.2.30"), 200)
        client.deliver()
        compare(store.addressError, words.notElixir)
        compare(checkOut("http://192.0.2.30:44301"), 0, "no second try when something answered")
        compare(savedOf("baseUrl").length, 0)
        compare(store.busy, "")
    }
    function test_s1_a_chosen_row_is_taken_as_it_is() {
        make()
        store.showFace("server")
        var key = discovery.found("Studio Server", "198.51.100.7", 44301)
        var checks = client.called("checkServer")
        store.chooseServer(key)
        compare(store.chosenKey, key)
        store.continueWithServer()
        compare(client.called("checkServer"), checks, "a row is not checked again at Continue")
        compare(session.baseUrl, studio)
        compare(store.face, "signin")
        compare(store.serverName, "Studio Server")
    }
    function test_s1_an_old_check_is_not_applied_after_typing() {
        make()
        store.showFace("server")
        store.typeAddress("198.51.100.7:44301")
        store.continueWithServer()
        var n = checkOut(studio)
        store.typeAddress("198.51.100.8:44301")
        compare(store.busy, "")
        client.checkFindsElixir(n, "Studio Server")
        client.deliver()
        compare(session.baseUrl, home)
        compare(savedOf("baseUrl").length, 0)
        compare(store.face, "server")
        compare(store.addressError, "")
    }
    function test_s1_continue_twice_checks_once() {
        make()
        store.showFace("server")
        store.typeAddress("198.51.100.7:44301")
        store.continueWithServer()
        store.continueWithServer()
        store.submit()
        compare(client.calls.filter(function(one) { return one.name === "checkServer" && one.args[0] === studio }).length, 1)
    }

    // ---- S2. Nothing changes the server by itself ----

    function test_s2_first_start_offers_the_first_row_that_answers() {
        make({ baseUrl: here, email: "" })
        compare(store.firstStart, true)
        compare(store.face, "server")
        var den = discovery.found("Den", "192.0.2.20", 44301)
        var room = discovery.found("Living Room Server", "192.0.2.10", 44301)
        compare(store.chosenKey, "")
        client.checkNoAnswer(checkOut("http://192.0.2.20:44301"))
        client.checkFindsElixir(checkOut(home), "Living Room Server")
        client.deliver()
        compare(store.chosenKey, room)
        compare(savedOf("baseUrl").length, 0, "offered, not taken")
        compare(session.baseUrl, here)
        store.continueWithServer()
        compare(session.baseUrl, home)
    }
    function test_s2_a_person_s_choice_is_not_overridden() {
        make({ baseUrl: here, email: "" })
        var den = discovery.found("Den", "192.0.2.20", 44301)
        store.chooseServer(den)
        discovery.found("Living Room Server", "192.0.2.10", 44301)
        client.checkFindsElixir(checkOut(home), "Living Room Server")
        client.deliver()
        compare(store.chosenKey, den)
    }
    function test_s2_not_a_first_start() {
        make()
        compare(store.firstStart, false)
        compare(store.face, "signin")
        discovery.found("Living Room Server", "192.0.2.10", 44301)
        client.checkFindsElixir(checkOut(home), "Living Room Server")
        client.deliver()
        compare(store.chosenKey, "")
        make({ baseUrl: here, email: sam })
        compare(store.firstStart, false, "an email is kept")
        compare(store.face, "signin")
    }
    // A first start is told by the address a fresh installation starts with, which is handed in
    // (the preview, which may not use that port, names the sample server's).
    function test_s2_a_first_start_is_told_by_the_address_handed_in() {
        make({ baseUrl: home, email: "" })
        compare(store.firstStart, false, "another address than a fresh installation's")
        compare(store.face, "signin")
        make({ baseUrl: home, email: "" }, { defaultAddress: home })
        compare(store.firstStart, true)
        compare(store.face, "server")
        // started once: a second start changes nothing and makes no second store of Settings'
        var settings = store.serverStore
        store.typeAddress("192.0.2.30")
        store.start()
        verify(store.serverStore === settings, "one store of Settings'")
        compare(store.addressTyped, "192.0.2.30")
        compare(store.face, "server")
    }
    function test_s2_rows_and_timers_write_nothing() {
        make({ baseUrl: here, email: "" })
        var den = discovery.found("Den", "192.0.2.20", 44301)
        discovery.found("Living Room Server", "192.0.2.10", 44301)
        client.checkFindsElixir(checkOut(home), "Living Room Server")
        client.checkFindsElixir(checkOut("http://192.0.2.20:44301"), "Den")
        client.deliver()
        discovery.lost("Den")
        discovery.answerProbes(true)
        timer("homeLookingTimer").triggered()
        timer("lookAgainQuiet").triggered()
        wait(20)
        compare(savedOf("baseUrl").length, 0)
        compare(savedOf("selectedServerId").length, 0)
        compare(session.baseUrl, here)
    }

    // ---- S3. A sign-in kept for the chosen server is brought back by the card ----

    function continueToStudio() {
        store.showFace("server")
        store.typeAddress("198.51.100.7:44301")
        store.continueWithServer()
        client.checkFindsElixir(checkOut(studio), "Studio Server")
        client.deliver()
        compare(session.baseUrl, studio)
    }
    function test_s3_kept_sign_in_answered() {
        make({ baseUrl: home, email: sam, kept: [studio] })
        continueToStudio()
        compare(client.called("restoreSession"), 1)
        compare(store.busy, "restore")
        compare(store.restoring, true)
        compare(store.restoringWords, "Signing in to Studio Server…")
        var restored = 0
        client.sessionRestored.connect(function() { restored += 1 })
        verify(client.restoreWorks())
        compare(restored, 1)
        compare(store.busy, "")
        compare(store.restoring, false)
        compare(stack.log.length, 0, "the frame opens the app on sessionRestored, not the card")
    }
    function test_s3_kept_sign_in_refused() {
        make({ baseUrl: home, email: sam, kept: [studio] })
        continueToStudio()
        verify(client.restoreRefused())
        compare(store.busy, "")
        compare(store.face, "signin")
        verify(store.noticeShown !== "keptUnanswered")
    }
    function test_s3_kept_sign_in_unanswered_then_answered_by_the_frame() {
        make({ baseUrl: home, email: sam, kept: [studio] })
        continueToStudio()
        verify(client.restoreUnanswered())
        compare(store.busy, "")
        compare(store.face, "signin")
        compare(client.signInKeptUnanswered, true)
        compare(store.noticeShown, "keptUnanswered")
        compare(store.noticeWords, "Studio Server isn't answering. Elixir will sign you in when it is back.")
        // the frame's half-minute check
        var restored = 0
        client.sessionRestored.connect(function() { restored += 1 })
        client.refreshAuth()
        compare(store.restoring, false, "the frame's own renewal does not hide the fields")
        verify(client.restoreWorks())
        compare(restored, 1)
        verify(store.noticeShown !== "keptUnanswered")
    }
    function test_s3_no_kept_sign_in_no_restore() {
        make()
        continueToStudio()
        compare(client.called("restoreSession"), 0)
        compare(store.busy, "")
        compare(store.face, "signin")
    }
    function test_s3_a_restore_under_way_when_the_card_is_made() {
        make({ baseUrl: home, email: sam, kept: [home] }, {}, function() { client.restoreSession() })
        compare(store.busy, "restore")
        compare(store.restoring, true)
        compare(store.face, "signin")
        verify(client.restoreUnanswered())
        compare(store.busy, "")
        compare(store.noticeShown, "keptUnanswered")
    }
    // The app's own order at its start: the card is made first, then the app asks for the kept
    // sign-in. The wait shows, not the fields; the frame opens the app, not the store.
    function test_s3_a_restore_that_begins_just_after_the_card_is_made() {
        make({ baseUrl: home, email: sam, kept: [home] })
        compare(store.busy, "")
        client.restoreSession()
        compare(store.busy, "restore", "the wait, not the fields")
        compare(store.restoring, true)
        compare(store.face, "signin")
        verify(client.restoreWorks())
        client.deliver()
        compare(store.busy, "")
        compare(store.done, "", "the frame opens the app for a sign-in brought back")
        compare(stack.log.length, 0)
    }
    // A renewal under a press of the card's own does not put the wait in place of that press.
    function test_s3_a_renewal_under_a_press_is_not_a_restore() {
        make({ baseUrl: home, email: sam, kept: [home] })
        signInFilled()
        store.signIn()
        compare(store.busy, "signin")
        client.refreshAuth()
        compare(client.refreshInFlight, true, "a renewal is under way")
        compare(store.busy, "signin", "the press stays the press")
        compare(store.restoring, false)
    }
    // The wait ends: the fields come back (the card shows the face, not the wait) with the line
    // of the give-up and its "Try again". The face was the sign-in face all along.
    function test_s3_restore_gives_up() {
        make({ baseUrl: home, email: sam, kept: [studio] })
        continueToStudio()
        compare(store.restoring, true)
        timer("accountAuthGiveUp").triggered()
        compare(store.restoring, false, "the fields, not the wait")
        compare(store.busy, "")
        compare(store.linksLive, true)
        compare(store.face, "signin")
        compare(store.problem, words.gaveUp("Studio Server", studio).words)
        compare(store.problemAction, "tryAgain")
        compare(timer("accountAuthGiveUp").running, false)
    }
    // "Try again" while the renewal that gave up is still out: the wait again, no new request,
    // never a sign-in by hand (S-1).
    function test_s3_try_again_while_the_restore_is_still_out() {
        make({ baseUrl: home, email: sam, kept: [studio] })
        store.typePassword("typed before")
        continueToStudio()
        compare(client.called("restoreSession"), 1)
        timer("accountAuthGiveUp").triggered()
        compare(client.refreshInFlight, true, "the renewal is still out")
        store.tryAgain()
        compare(store.busy, "restore", "the wait again")
        compare(store.restoring, true)
        compare(store.problem, "")
        compare(store.passwordError, "")
        compare(client.called("restoreSession"), 1, "no new request")
        compare(client.called("signIn"), 0, "never a sign-in by hand")
        compare(timer("accountAuthGiveUp").running, true, "the wait gives up again in time")
        var restored = 0
        client.sessionRestored.connect(function() { restored += 1 })
        verify(client.restoreWorks())
        compare(restored, 1)
        compare(store.busy, "")
        compare(client.called("signIn"), 0)
    }
    // While a kept sign-in is brought back the line of welcome says only "Welcome back." (V-3).
    function test_s3_the_line_while_a_kept_sign_in_is_brought_back() {
        make({ baseUrl: home, email: sam, kept: [studio] })
        continueToStudio()
        compare(store.restoring, true)
        compare(store.line, "Welcome back.")
        verify(client.restoreUnanswered())
        compare(store.line, "Welcome back. Sign in to Studio Server.")
        make({ baseUrl: home, email: "", kept: [home] }, {}, function() { client.restoreSession() })
        compare(store.restoring, true)
        compare(store.line, "Welcome back.")
    }

    // ---- S4. Each account request is a press with a number ----

    function test_s4_only_the_finish_with_the_press_number_counts() {
        make()
        signInFilled()
        store.signIn()
        compare(store.busy, "signin")
        var n = pressOut("signIn")
        verify(client.wrongPassword(n))
        compare(store.passwordError, "", "the old signals are not listened to")
        compare(store.busy, "signin")
        client.deliver()
        compare(store.passwordError, words.wrongPassword)
        compare(store.busy, "")
    }
    function test_s4_one_press_at_a_time() {
        make()
        signInFilled()
        store.signIn()
        store.signIn()
        store.submit()
        store.createAccount()
        compare(client.called("signIn"), 1)
        compare(client.called("createAccount"), 0)
    }
    function test_s4_give_up_after_30_seconds() {
        make()
        signInFilled()
        store.signIn()
        compare(timer("accountAuthGiveUp").interval, 30000)
        compare(timer("accountAuthGiveUp").running, true)
        timer("accountAuthGiveUp").triggered()
        compare(store.busy, "")
        compare(store.problem, words.gaveUp("", home).words)
        compare(store.problemAction, "tryAgain")
    }
    function test_s4_two_presses_answered_in_the_other_order() {
        make()
        signInFilled()
        store.signIn()
        var first = pressOut("signIn")
        timer("accountAuthGiveUp").triggered()
        store.signIn()
        var second = pressOut("signIn")
        verify(second !== first)
        // the second answers first, refused; then the first, late
        client.wrongPassword(second)
        client.deliver()
        compare(store.passwordError, words.wrongPassword)
        store.typePassword("another try")
        compare(store.passwordError, "")
        client.noAnswer(first)
        client.deliver()
        compare(store.problem, "", "a late refusal is not the newer press's")
        compare(store.passwordError, "")
    }
    function test_s4_a_late_refusal_is_not_shown_as_the_newer_press() {
        make()
        signInFilled()
        store.signIn()
        var first = pressOut("signIn")
        timer("accountAuthGiveUp").triggered()
        store.signIn()
        client.wrongPassword(first)
        client.deliver()
        compare(store.passwordError, "")
        compare(store.busy, "signin", "the newer press still waits")
    }
    function test_s4_a_late_success_still_signs_in() {
        make()
        signInFilled()
        store.signIn()
        var n = pressOut("signIn")
        timer("accountAuthGiveUp").triggered()
        verify(client.signInWorks(n))
        client.deliver()
        compare(store.done, "signin")
        timer("signedInMoment").triggered()
        compare(client.called("fetchLibrary"), 1)
        compare(stack.log.map(function(one) { return one.name }), ["clear", "push"])
    }
    function test_s4_a_change_of_address_while_out() {
        make()
        signInFilled()
        store.signIn()
        session.baseUrl = studio
        client.deliver()
        compare(store.busy, "")
        compare(store.problem, "The server changed. Sign in again.")
    }
    function test_s4_session_check_refused_after_the_token() {
        make()
        signInFilled()
        store.signIn()
        var n = pressOut("signIn")
        verify(client.answer(n, {}))
        verify(client.authToken !== "", "the token comes before the check")
        verify(client.answerSession(n, { status: 401, code: "unauthorized", message: "account session is no longer valid" }))
        verify(client.restoreRefused())
        client.deliver()
        compare(store.busy, "")
        compare(store.problem, words.serverSubject("", home) + " wouldn't finish signing you in. Try again.")
        compare(stack.log.length, 0)
    }

    // Every row of WelcomeText.said, reached from a detail the stand-in makes as the C++ does.
    function test_s4_every_row_of_said_from_a_real_detail_data() {
        var who = "The server at 192.0.2.10"
        return [
            { tag: "signIn 401", face: "signin", answer: function(n) { client.wrongPassword(n) }, field: "passwordError", words: "That email and password don't match." },
            { tag: "signIn no answer", face: "signin", answer: function(n) { client.noAnswer(n) }, field: "problem", words: who + " isn't answering.", action: "tryAgain" },
            { tag: "signIn 404 page", face: "signin", answer: function(n) { client.answer(n, { status: 404, page: "<html>Not found</html>" }) }, field: "problem", words: "That address doesn't look like an Elixir server.", action: "differentServer" },
            { tag: "signIn 200 page", face: "signin", answer: function(n) { client.answer(n, { status: 200, page: "<html>router</html>" }) }, field: "problem", words: "That address doesn't look like an Elixir server.", action: "differentServer" },
            { tag: "signIn 302", face: "signin", answer: function(n) { client.answer(n, { status: 302, page: "" }) }, field: "problem", words: "That address doesn't look like an Elixir server.", action: "differentServer" },
            { tag: "signIn 500", face: "signin", answer: function(n) { client.answer(n, { status: 500, code: "internal_error", message: "authentication service unavailable" }) }, field: "problem", words: who + " has a problem. Try again in a moment." },
            { tag: "signIn 502 page", face: "signin", answer: function(n) { client.answer(n, { status: 502, page: "<html>Bad gateway</html>" }) }, field: "problem", words: who + " isn't answering.", action: "tryAgain" },
            { tag: "signIn 503", face: "signin", answer: function(n) { client.answer(n, { status: 503, page: "" }) }, field: "problem", words: who + " isn't answering.", action: "tryAgain" },
            { tag: "signIn session unreadable", face: "signin", answer: function(n) { client.answer(n, {}); client.answerSession(n, { json: {} }) }, field: "problem", words: who + " wouldn't finish signing you in. Try again." },
            { tag: "signIn 400 empty", face: "signin", answer: function(n) { client.answer(n, { status: 400, code: "bad_request", message: "email and password are required" }) }, field: "problem", words: who + " couldn't sign you in. Try again." },
            { tag: "create 409", face: "create", answer: function(n) { client.answer(n, { status: 409, code: "conflict", message: "email already registered" }) }, field: "emailError", words: "This email already has an account.", action: "signInInstead", errorAction: true },
            { tag: "create 400 short", face: "create", answer: function(n) { client.answer(n, { status: 400, code: "bad_request", message: "email required and password must be at least 8 characters" }) }, field: "passwordError", words: "Use at least 8 characters." },
            { tag: "resetStart no answer", face: "password", answer: function(n) { client.noAnswer(n) }, field: "problem", words: who + " isn't answering.", action: "tryAgain" },
            { tag: "resetComplete ran out", face: "code", answer: function(n) { client.answer(n, { status: 400, code: "bad_request", message: "token expired" }) }, field: "codeError", words: "This reset ran out. Start again." },
            { tag: "resetComplete invalid", face: "code", answer: function(n) { client.answer(n, { status: 400, code: "bad_request", message: "invalid token" }) }, field: "codeError", words: "That reset didn't work. Start again." },
            { tag: "resetComplete used", face: "code", answer: function(n) { client.answer(n, { status: 400, code: "bad_request", message: "token already used" }) }, field: "codeError", words: "That reset didn't work. Start again." },
            { tag: "resetComplete short", face: "code", answer: function(n) { client.answer(n, { status: 400, code: "bad_request", message: "new password must be at least 8 characters" }) }, field: "newPasswordError", words: "Use at least 8 characters." },
            { tag: "cancelled", face: "signin", answer: function(n) { session.baseUrl = studio }, field: "problem", words: "The server changed. Sign in again." }
        ]
    }
    function test_s4_every_row_of_said_from_a_real_detail(data) {
        make()
        var kind = "signIn"
        if (data.face === "signin") {
            signInFilled()
            store.signIn()
        } else if (data.face === "create") {
            store.showFace("create")
            store.typeEmail("alex@example.test")
            store.typePassword("long enough")
            store.createAccount()
            kind = "createAccount"
        } else if (data.face === "password") {
            store.showFace("password")
            store.typeEmail("riley@example.test")
            store.askReset()
            kind = "resetStart"
        } else {
            store.showFace("password")
            store.typeEmail("riley@example.test")
            store.openCode()
            store.typeCode("a-code-the-person-typed")
            store.typeNewPassword("quietfox1")
            store.finishReset()
            kind = "resetComplete"
        }
        var n = pressOut(kind)
        verify(n !== 0, "a press of " + kind)
        data.answer(n)
        client.deliver()
        compare(store.busy, "")
        compare(store[data.field], data.words)
        if (data.field === "problem") {
            compare(store.problemAction, data.action === undefined ? "" : data.action)
            compare(store.problemActionWords, words.actionWords(store.problemAction))
        }
        if (data.errorAction) {
            compare(store.emailErrorAction, data.action)
        }
    }

    // ---- S5. A sign-in that worked does what today's screen does ----

    // ConnectServerView.qml, onLoginSucceeded:
    //   612  root.endAccountAuth()          the press ends (no call outside the page)
    //   613  statusText = "Login successful…"  the button says "Signed in"
    //   614  apiClient.fetchLibrary()
    //   616  root.stackView.clear()
    //   617  root.stackView.push(Qt.resolvedUrl("InitialHomeView.qml"), { stackView: root.stackView })
    function test_s5_after_a_sign_in_the_calls_of_today_in_order() {
        make()
        signInFilled()
        store.signIn()
        verify(client.signInWorks(pressOut("signIn")))
        client.deliver()
        compare(store.busy, "")
        compare(store.done, "signin")
        compare(store.buttonWords, "Signed in")
        compare(client.called("fetchLibrary"), 0, "\"Signed in\" shows for a moment first")
        compare(stack.log.length, 0)
        compare(timer("signedInMoment").running, true)
        timer("signedInMoment").triggered()
        var after = journal.slice(journal.map(function(one) { return one.name }).indexOf("signIn") + 1)
        compare(after.map(function(one) { return one.who + "." + one.name }),
                ["apiClient.fetchLibrary", "stackView.clear", "stackView.push"])
        compare(after[2].args[0], String(Qt.resolvedUrl("../../src/qml/views/InitialHomeView.qml")))
        compare(after[2].args[1], true, "the page is handed the stack")
    }
    function test_s5_opened_only_once() {
        make()
        signInFilled()
        store.signIn()
        verify(client.signInWorks(pressOut("signIn")))
        client.deliver()
        timer("signedInMoment").triggered()
        timer("signedInMoment").triggered()
        store.opened()
        compare(client.called("fetchLibrary"), 1)
        compare(stack.log.length, 2)
    }
    function test_s5_an_account_created_takes_the_same_road() {
        make()
        store.showFace("create")
        store.typeEmail("alex@example.test")
        store.typePassword("long enough")
        store.createAccount()
        verify(client.signInWorks(pressOut("createAccount")))
        client.deliver()
        compare(store.done, "create")
        timer("signedInMoment").triggered()
        compare(client.called("fetchLibrary"), 1)
        compare(stack.log.map(function(one) { return one.name }), ["clear", "push"])
    }
    function test_s5_a_sign_in_that_appears_by_itself() {
        make()
        store.opened()
        var after = journal.map(function(one) { return one.who + "." + one.name })
        compare(after.filter(function(one) { return one !== "apiClient.checkServer" }),
                ["apiClient.fetchLibrary", "stackView.clear", "stackView.push"])
    }

    // ---- S6. Empty fields are said, nothing sent ----

    function test_s6_empty_fields_on_sign_in() {
        make({ baseUrl: home, email: "" })
        store.signIn()
        compare(store.emailError, "Enter your email.")
        compare(store.passwordError, "Enter your password.")
        compare(focusLog, ["email"])
        store.typeEmail(sam)
        compare(store.emailError, "")
        store.submit()
        compare(store.passwordError, "Enter your password.")
        compare(focusLog, ["email", "password"])
        store.typeEmail("   ")
        store.typePassword("x")
        store.signIn()
        compare(store.emailError, "Enter your email.")
        compare(client.called("signIn"), 0)
        compare(store.busy, "")
    }
    function test_s6_short_new_passwords_are_caught_before_sending() {
        make()
        store.showFace("create")
        store.typeEmail("alex@example.test")
        store.typePassword("1234567")
        store.createAccount()
        compare(store.passwordError, "Use at least 8 characters.")
        compare(client.called("createAccount"), 0)
        store.typePassword("")
        store.createAccount()
        compare(store.passwordError, "Enter your password.")
        store.showFace("password")
        store.typeEmail("")
        store.askReset()
        compare(store.emailError, "Enter your email.")
        compare(client.called("askPasswordReset"), 0)
        store.openCode()
        store.typeCode("typed-code")
        store.typeNewPassword("short")
        store.finishReset()
        compare(store.newPasswordError, "Use at least 8 characters.")
        compare(client.called("finishPasswordReset"), 0)
    }

    // ---- S7. The email is kept as today; the password never ----

    function test_s7_email_written_when_sent_not_at_each_key() {
        make({ baseUrl: home, email: "" })
        typeLetters(store.typeEmail, "riley@example.test")
        typeLetters(store.typePassword, "correct horse")
        compare(savedOf("email").length, 0)
        compare(session.email, "")
        store.signIn()
        compare(savedOf("email").length, 1)
        compare(session.email, "riley@example.test")
        var call = client.lastCall("signIn")
        compare(call.args[0], "riley@example.test")
        compare(call.args[1].length, 13)
        compare(session.saved.filter(function(one) { return String(one.value).indexOf("horse") >= 0 }).length, 0)
    }
    function test_s7_the_kept_email_is_filled_in() {
        make()
        compare(store.email, sam)
        compare(store.keptEmail, sam)
    }
    function test_s7_password_selected_after_a_refusal_and_cleared_when_the_page_goes() {
        make()
        signInFilled()
        store.signIn()
        client.wrongPassword(pressOut("signIn"))
        client.deliver()
        compare(store.password, "correct horse", "selected, not cleared")
        compare(focusLog[focusLog.length - 1], "password selected")
        var cleared = 0
        store.fieldsCleared.connect(function() { cleared += 1 })
        store.showFace("create")
        store.typePassword("long enough")
        store.typeSetupCode("ABCD-EFGH-JKMN")
        store.leave()
        compare(store.password, "")
        compare(store.newPassword, "")
        compare(store.onlinePassword, "")
        compare(store.resetCodeNotForShowing, "")
        compare(store.setupCode, "")
        compare(cleared, 1)
    }

    // ---- S8. The servers' rows ----

    function test_s8_rows_from_the_lists_with_their_checks() {
        make()
        store.showFace("server")
        var key = discovery.found("Living Room Server", "192.0.2.10", 44301)
        compare(store.homeRows.length, 1)
        var row = store.homeRows[0]
        compare(row.key, key)
        compare(row.name, "Living Room Server")
        compare(row.detail, "192.0.2.10 · At home")
        compare(row.state, "checking")
        compare(row.inUse, true)
        compare(row.address, home)
        verify(checkOut(home) !== 0, "the card checks each row")
        client.checkFindsElixir(checkOut(home), "Living Room Server")
        client.deliver()
        compare(store.homeRows[0].state, "answers")
        discovery.found("Den", "192.0.2.20", 44301)
        compare(store.homeRows.length, 2)
        compare(rowNamed(store.homeRows, "Den").inUse, false)
        client.checkNotElixir(checkOut("http://192.0.2.20:44301"), 404)
        client.deliver()
        compare(rowNamed(store.homeRows, "Den").state, "notAnswering")
        // the list's own probe says it answers: the card's check is what counts
        discovery.answerProbes(true)
        compare(rowNamed(store.homeRows, "Den").state, "notAnswering")
        compare(store.homeFound, 2)
        compare(store.homeWords, "")
    }
    function test_s8_this_computer() {
        make({ baseUrl: here, email: sam })
        store.showFace("server")
        compare(store.homeRows.length, 1)
        compare(store.homeRows[0].name, "This computer")
        compare(store.homeRows[0].inUse, true)
        compare(store.homeRows[0].detail, "127.0.0.1")
        compare(store.homeFound, 0)
        client.checkNoAnswer(checkOut(here))
        client.deliver()
        compare(store.homeRows[0].state, "notAnswering")
        discovery.found("mac-mini", "127.0.0.1", 44301)
        compare(store.homeRows.length, 1, "a row has this computer's address")
        compare(store.homeRows[0].name, "mac-mini")
        make()
        compare(store.homeRows.length, 0, "not this computer's address")
    }
    function test_s8_rows_come_and_go_and_a_late_check_after_a_row_has_gone() {
        make({ baseUrl: here, email: "" })
        var den = discovery.found("Den", "192.0.2.20", 44301)
        var n = checkOut("http://192.0.2.20:44301")
        store.chooseServer(den)
        discovery.lost("Den")
        compare(rowNamed(store.homeRows, "Den"), null)
        compare(store.chosenKey, "")
        client.checkFindsElixir(n, "Den")
        client.deliver()
        compare(rowNamed(store.homeRows, "Den"), null)
        discovery.found("Den", "192.0.2.20", 44301)
        compare(rowNamed(store.homeRows, "Den").state, "answers")
        discovery.refreshMdns()
        compare(rowNamed(store.homeRows, "Den"), null, "the list emptied by a new look")
    }
    function test_s8_the_online_account_s_rows() {
        make({ baseUrl: home, email: sam, registryUrl: "https://account.example.test", controlPlaneToken: "token" })
        compare(discovery.called("refreshRegistry"), 1)
        compare(store.accountShown, true)
        compare(store.accountWords, "Getting the servers on your online account…")
        verify(discovery.registryArrives([{ server_id: "s1", device_name: "Studio Server", status: "online",
                                            lan_addresses: [], wan_direct_endpoint: "198.51.100.7:44301" }]))
        compare(store.accountRows.length, 1)
        compare(store.accountRows[0].name, "Studio Server")
        compare(store.accountRows[0].detail, "198.51.100.7 · Over the internet")
        compare(store.accountRows[0].state, "checking")
        compare(store.accountWords, "")
        client.checkFindsElixir(checkOut(studio), "Studio Server")
        client.deliver()
        compare(store.accountRows[0].state, "answers")
        make()
        compare(store.accountShown, false)
        compare(discovery.called("refreshRegistry"), 0)
    }
    function test_s8_look_again() {
        make({ baseUrl: home, email: sam, registryUrl: "https://account.example.test", controlPlaneToken: "token" })
        store.showFace("server")
        discovery.found("Living Room Server", "192.0.2.10", 44301)
        client.checkFindsElixir(checkOut(home), "Living Room Server")
        client.deliver()
        discovery.registryFails("", "Connection refused")
        var mdns = discovery.called("refreshMdns")
        var registry = discovery.called("refreshRegistry")
        timer("lookAgainQuiet").triggered()
        timer("lookAgainQuiet").stop()
        store.lookAgain()
        compare(discovery.called("refreshMdns"), mdns + 1)
        compare(discovery.called("refreshRegistry"), registry + 1)
        discovery.found("Living Room Server", "192.0.2.10", 44301)
        verify(checkOut(home) !== 0, "checked again")
        compare(store.homeRows[0].state, "checking")
        // twice quickly
        store.lookAgain()
        compare(discovery.called("refreshMdns"), mdns + 1)
        compare(client.outstanding("check").filter(function(n) { return client.requestOf(n).address === home }).length, 1)
    }
    function test_s8_no_servers_found_after_four_seconds() {
        make()
        store.showFace("server")
        compare(timer("homeLookingTimer").interval, 4000)
        compare(store.lookingHome, true)
        compare(store.homeWords, "Looking for servers at home…")
        timer("homeLookingTimer").triggered()
        compare(store.lookingHome, false)
        compare(store.homeWords, "No servers found at home.")
        discovery.found("Den", "192.0.2.20", 44301)
        compare(store.homeWords, "")
    }
    function test_s8_this_computer_cannot_look() {
        make(null, {}, function() { discovery.bonjour = false })
        compare(store.homeWords, "This computer cannot look for servers at home.")
    }

    // ---- S9. The online account ----

    function onlineFilled() {
        store.showFace("server")
        store.toggleMore()
        compare(store.moreOpen, true)
        store.typeOnlineEmail("sam@account.example.test")
        store.typeOnlinePassword("online pass")
    }
    function test_s9_sign_in_and_its_writes() {
        make()
        compare(store.onlineAddress, "https://account.example.test")
        onlineFilled()
        typeLetters(store.typeOnlineAddress, "account2.example.test")
        compare(savedOf("registryUrl").length, 0)
        compare(savedOf("controlPlaneEmail").length, 0)
        store.onlineSignIn()
        compare(store.busy, "online")
        compare(store.onlineAction, "signIn")
        compare(session.registryUrl, "http://account2.example.test")
        compare(savedOf("controlPlaneEmail").length, 1)
        compare(online.called("login"), 1)
        store.onlineSignIn()
        store.onlineCreate()
        compare(online.called("login") + online.called("signup"), 1, "one at a time")
        var registry = discovery.called("refreshRegistry")
        verify(online.onlineWorks())
        compare(store.busy, "")
        compare(store.onlineSignedIn, true)
        compare(store.accountShown, true)
        compare(discovery.called("refreshRegistry"), registry + 1)
    }
    function test_s9_the_address_is_checked_with_settings_words() {
        make()
        onlineFilled()
        store.typeOnlineAddress("account.example.test/sign-in")
        store.onlineSignIn()
        compare(store.onlineAddressError, store.serverStore.checkOnlineAddress("account.example.test/sign-in").problem)
        compare(store.onlineAddressError, "Elixir uses only the computer's name and port here. Leave out what comes after them.")
        compare(online.called("login"), 0)
        store.typeOnlineAddress("account.example.test")
        compare(store.onlineAddressError, "")
        store.typeOnlineEmail("")
        store.onlineSignIn()
        compare(store.onlineEmailError, "Enter your email.")
        compare(online.called("login"), 0)
    }
    function test_s9_raw_answers_data() {
        return [
            { tag: "refused", create: false, reply: { status: 401, code: "unauthorized", message: "invalid credentials" }, field: "onlinePasswordError", words: "That email and password don't match." },
            { tag: "taken", create: true, reply: { status: 409, code: "conflict", message: "email already registered" }, field: "onlineEmailError", words: "This email already has an account." },
            { tag: "not an object", create: false, reply: { status: 200, json: [1] }, field: "onlineProblem", words: "Your online account isn't answering." },
            { tag: "a bare value", create: false, reply: { status: 200, json: "ok" }, field: "onlineProblem", words: "Your online account isn't answering." },
            { tag: "a web page", create: false, reply: { status: 502, body: "<html>Bad gateway</html>" }, field: "onlineProblem", words: "Your online account isn't answering." },
            { tag: "Qt's text", create: false, reply: { status: 0, error: "Connection refused" }, field: "onlineProblem", words: "Your online account isn't answering." },
            { tag: "a refusal it does not know", create: false, reply: { status: 400, code: "bad_request", message: "email and password are required" }, field: "onlineProblem", words: "Your online account couldn't sign you in." },
            { tag: "a refusal it does not know, creating", create: true, reply: { status: 500, code: "internal_error", message: "database unavailable" }, field: "onlineProblem", words: "Your online account couldn't create the account." }
        ]
    }
    function test_s9_raw_answers(data) {
        make()
        onlineFilled()
        if (data.create) {
            store.onlineCreate()
            compare(store.onlineAction, "create")
        } else {
            store.onlineSignIn()
        }
        verify(online.answerOnline(data.reply))
        compare(store.busy, "")
        compare(store[data.field], data.words)
        verify(store.onlineProblem.indexOf("{") < 0 && store.onlineProblem.indexOf("Connection") < 0)
    }
    function test_s9_gives_up_and_a_late_refusal_is_not_shown() {
        make()
        onlineFilled()
        store.onlineSignIn()
        timer("accountAuthGiveUp").triggered()
        compare(store.busy, "")
        compare(store.onlineProblem, "Your online account isn't answering.")
        online.onlineRefused(401, "unauthorized", "invalid credentials")
        compare(store.onlinePasswordError, "")
    }
    function test_s9_without_an_address() {
        make({ baseUrl: home, email: sam, registryUrl: "" })
        onlineFilled()
        store.typeOnlineAddress("")
        store.onlineSignIn()
        compare(store.onlineAddressError, "Type the online account's address.")
        compare(online.called("login"), 0)
    }

    // ---- S10. The notice ----

    function test_s10_the_notice_by_its_kind_never_its_text() {
        make(null, { notice: "invalid or expired token", noticeKind: "signedOut" })
        compare(store.noticeShown, "signedOut")
        compare(store.noticeWords, "You were signed out. Sign in again to carry on.")
        make(null, { notice: "Control plane session expired.", noticeKind: "online" })
        compare(store.noticeWords, words.noticeWords("online"))
        make(null, { notice: "invalid or expired token", noticeKind: "" })
        compare(store.noticeWords, "")
        compare(store.noticeShown, "")
    }
    function test_s10_the_frame_s_notice_goes_at_a_press() {
        make(null, { notice: "x", noticeKind: "signedOut" })
        signInFilled()
        store.signIn()
        compare(store.noticeShown, "")
    }

    // The frame hands the page a new note in place (the online account's sign-in ran out while
    // the card shows): it is said, also after a press that put an older note away.
    function test_s10_a_note_handed_in_later_is_said() {
        make()
        signInFilled()
        store.signIn()
        verify(client.wrongPassword(client.outstanding("signIn")[0]))
        client.deliver()
        compare(store.noticeShown, "")
        store.notice = "Control plane session expired."
        store.noticeKind = "online"
        compare(store.noticeShown, "online")
        compare(store.noticeWords, words.noticeWords("online"))
        // and it goes at the next press, as any note of the frame's
        store.signIn()
        compare(store.noticeShown, "")
    }
    // A2-8. The same note handed in again, as the frame hands it (cleared first, then set), is
    // said again after a press put it away.
    function test_s10_the_same_note_handed_in_again_is_said_again() {
        make(null, { notice: "Control plane session expired.", noticeKind: "online" })
        compare(store.noticeShown, "online")
        signInFilled()
        store.signIn()
        compare(store.noticeShown, "")
        verify(client.wrongPassword(client.outstanding("signIn")[0]))
        client.deliver()
        compare(store.noticeShown, "")
        store.notice = ""
        store.noticeKind = ""
        store.notice = "Control plane session expired."
        store.noticeKind = "online"
        compare(store.noticeShown, "online")
        compare(store.noticeWords, words.noticeWords("online"))
    }
    // C2-2. The calm line goes once the server has answered a press of the card's own, well or
    // with a refusal, and comes back when a later renewal again ends without an answer.
    function calmLine() {
        make({ baseUrl: home, email: sam, kept: [home] }, {}, function() { client.restoreSession() })
        verify(client.restoreUnanswered())
        compare(store.noticeShown, "keptUnanswered")
    }
    function test_s3_a_refusal_under_the_calm_line_ends_it() {
        calmLine()
        signInFilled()
        store.signIn()
        verify(client.wrongPassword(pressOut("signIn")))
        client.deliver()
        compare(store.passwordError, "That email and password don't match.")
        compare(client.signInKeptUnanswered, true, "the client still keeps the sign-in unanswered")
        compare(store.noticeShown, "", "the calm line is gone")
        compare(store.noticeWords, "")
        // the frame's half-minute check, again without an answer: the calm line again
        client.refreshAuth()
        verify(client.restoreUnanswered())
        compare(client.signInKeptUnanswered, true)
        compare(store.noticeShown, "keptUnanswered")
    }
    function test_s3_a_press_with_no_answer_leaves_the_calm_line() {
        calmLine()
        signInFilled()
        store.signIn()
        verify(client.noAnswer(pressOut("signIn")))
        client.deliver()
        compare(store.busy, "")
        compare(store.noticeShown, "keptUnanswered")
        compare(store.noticeWords, "The server at 192.0.2.10 isn't answering. Elixir will sign you in when it is back.")
    }

    // ---- S11. A reset in two steps ----

    readonly property string secretCode: "f00dfeed-4b3d-4e5f-9a70-1234567890ab"
    function test_s11_two_steps_with_the_code_out_of_sight() {
        make()
        store.showFace("password")
        compare(store.resetStep, 1)
        store.typeEmail("riley@example.test")
        store.askReset()
        compare(store.busy, "resetStart")
        compare(client.lastCall("askPasswordReset").args[0], "riley@example.test")
        compare(session.email, "riley@example.test")
        verify(client.answerResetStart(pressOut("resetStart"), { resetCode: secretCode }))
        client.deliver()
        compare(store.busy, "")
        compare(store.resetStep, 2)
        verify(store.resetCodeNotForShowing === secretCode, "the code is kept")
        var holder = anyPropertyHolds(secretCode)
        verify(holder === "", "no other property holds the code: " + holder)
        compare(store.code, "")
        compare(focusLog[focusLog.length - 1], "newPassword")
        store.typeNewPassword("quietfox1")
        store.finishReset()
        compare(store.busy, "resetComplete")
        var sent = client.lastCall("finishPasswordReset")
        verify(sent.args[0].length === secretCode.length, "the kept code is sent")
        verify(client.answerResetComplete(pressOut("resetComplete"), {}))
        client.deliver()
        compare(store.face, "signin")
        compare(store.email, "riley@example.test")
        compare(store.noticeShown, "passwordChanged")
        compare(store.noticeWords, "Password changed. Sign in with your new password.")
        compare(store.resetStep, 1)
        verify(store.resetCodeNotForShowing === "", "the code is forgotten")
        compare(store.newPassword, "")
    }
    function test_s11_a_typed_code_in_place_of_the_kept_one() {
        make()
        store.showFace("password")
        store.typeEmail("riley@example.test")
        store.askReset()
        client.answerResetStart(pressOut("resetStart"), { resetCode: secretCode })
        client.deliver()
        store.openCode()
        compare(store.codeOpen, true)
        store.typeCode("  typed-code-12  ")
        store.typeNewPassword("quietfox1")
        store.finishReset()
        compare(client.lastCall("finishPasswordReset").args[0].length, 13)
    }
    function test_s11_a_kept_code_refused_starts_again() {
        make()
        store.showFace("password")
        store.typeEmail("riley@example.test")
        store.askReset()
        client.answerResetStart(pressOut("resetStart"), { resetCode: secretCode })
        client.deliver()
        store.typeNewPassword("quietfox1")
        store.finishReset()
        client.answerResetComplete(pressOut("resetComplete"), { status: 400, code: "bad_request", message: "token expired" })
        client.deliver()
        compare(store.resetStep, 1)
        compare(store.problem, "This reset ran out. Start again.")
        verify(store.resetCodeNotForShowing === "", "the old code is forgotten")
    }
    function test_s11_back_forgets_the_code() {
        make()
        store.showFace("password")
        store.typeEmail("riley@example.test")
        store.askReset()
        client.answerResetStart(pressOut("resetStart"), { resetCode: secretCode })
        client.deliver()
        store.back()
        compare(store.face, "signin")
        compare(store.resetStep, 1)
        verify(store.resetCodeNotForShowing === "", "forgotten")
    }

    // ---- the faces and their moves ----

    function test_faces_and_back() {
        make()
        compare(store.canGoBack, false)
        store.showFace("server")
        compare(store.face, "server")
        compare(store.canGoBack, true)
        store.back()
        compare(store.face, "signin")
        store.showFace("create")
        compare(store.line, "Create an account on the server at 192.0.2.10.")
        store.back()
        compare(store.line, "Welcome back. Sign in to the server at 192.0.2.10.")
        make({ baseUrl: here, email: "" })
        compare(store.canGoBack, false, "no Back on a first start")
        compare(store.line, "Find your Elixir server.")
    }
    function test_links_wait_while_busy() {
        make()
        signInFilled()
        store.signIn()
        compare(store.linksLive, false)
        store.showFace("server")
        compare(store.face, "signin")
    }
    function test_problem_actions() {
        make()
        signInFilled()
        store.signIn()
        client.answer(pressOut("signIn"), { status: 404, page: "<html/>" })
        client.deliver()
        compare(store.problemAction, "differentServer")
        store.act(store.problemAction)
        compare(store.face, "server")
        store.back()
        store.signIn()
        client.noAnswer(pressOut("signIn"))
        client.deliver()
        compare(store.problemAction, "tryAgain")
        store.tryAgain()
        compare(client.called("signIn"), 3)
        compare(store.problem, "")
    }
    // ---- what the readers of the first cut found ----

    // R-2. A press made while a renewal of the kept sign-in is under way is held, busy as
    // pressed, and sent when that renewal ends without a sign-in; if the renewal signs the person
    // in, the press is dropped. No two sign-ins race. The kept sign-in got no answer first, so
    // the card shows its fields and the frame's half-minute check renews it.
    function holdAPress(kind) {
        make({ baseUrl: home, email: sam, kept: [home] }, {}, function() { client.restoreSession() })
        verify(client.restoreUnanswered())
        compare(store.noticeShown, "keptUnanswered")
        client.refreshAuth()
        compare(client.refreshInFlight, true, "the frame's renewal is under way")
        compare(store.busy, "", "the fields, with the calm line")
        if (kind === "create") {
            store.showFace("create")
        }
        store.typeEmail("riley@example.test")
        store.typePassword("correct horse")
        if (kind === "create") store.createAccount()
        else store.signIn()
        compare(store.busy, kind === "create" ? "create" : "signin", "busy as pressed")
        compare(store.buttonWords, kind === "create" ? "Creating account…" : "Signing in…")
        compare(timer("accountAuthGiveUp").running, true, "the give-up runs")
        compare(client.called("signIn") + client.called("createAccount"), 0, "nothing sent while the renewal is out")
        compare(savedOf("email").length, 0, "the email is kept when the press is sent")
    }
    // What became of the renewal is judged a turn after it ends, on what it left: the client
    // tells refreshInFlight before it lets a key go (finishRefreshFailure), so the key seen at
    // that signal is not to be trusted.
    function test_r2_a_press_held_and_dropped_when_the_renewal_signs_in() {
        holdAPress("signin")
        var restored = 0
        client.sessionRestored.connect(function() { restored += 1 })
        verify(client.restoreWorks())
        compare(restored, 1, "the frame opens the app")
        wait(0)     // a turn of the event loop, where a held press is judged
        compare(store.busy, "", "the held press is dropped")
        compare(store.done, "")
        compare(timer("accountAuthGiveUp").running, false)
        wait(0)
        compare(client.called("signIn"), 0, "no second sign-in")
        compare(stack.log.length, 0, "the card does not open the app itself")
    }
    // A-2-1. The renewal gets its key, then its session check gets no answer: the key is let go
    // just after refreshInFlight drops, the sign-in is still kept, and the press is sent, once.
    function test_r2_the_renewal_s_key_then_its_check_unanswered_sends_the_press() {
        holdAPress("signin")
        verify(client.answerRenewal({}))
        verify(String(client.authToken) !== "", "the renewal's key is held")
        compare(client.refreshInFlight, true, "its session check is out")
        verify(client.answerRenewal({ status: 0, error: "Connection refused" }))
        compare(client.authToken, "")
        compare(client.hasRefreshToken, true)
        wait(0)     // a turn of the event loop, where a held press is judged
        compare(client.called("signIn"), 1, "the press is sent")
        wait(0)
        compare(client.called("signIn"), 1, "once")
        compare(store.busy, "signin")
        compare(timer("accountAuthGiveUp").running, true)
        verify(client.wrongPassword(pressOut("signIn")))
        client.deliver()
        compare(store.passwordError, words.wrongPassword)
        compare(store.busy, "")
    }
    // A-2-2. The renewal is refused (also after its key, at its session check): the sign-in is
    // no longer kept and the frame builds the sign-in page again with its signed-out note. The
    // held press is dropped and never sent: not a turn later, not after a new press.
    function test_r2_a_press_held_and_dropped_when_the_renewal_is_refused_data() {
        return [
            { tag: "the renewal refused", afterKey: false },
            { tag: "its session check refused after the key", afterKey: true }
        ]
    }
    function test_r2_a_press_held_and_dropped_when_the_renewal_is_refused(data) {
        holdAPress("signin")
        if (data.afterKey) {
            verify(client.answerRenewal({}))
            verify(String(client.authToken) !== "")
            verify(client.answerRenewal({ status: 401, code: "unauthorized", message: "invalid or expired token" }))
        } else {
            verify(client.restoreRefused())
        }
        compare(client.hasRefreshToken, false, "no sign-in kept any more")
        wait(0)     // a turn of the event loop, where a held press is judged
        compare(client.called("signIn"), 0, "nothing sent")
        compare(store.busy, "")
        compare(timer("accountAuthGiveUp").running, false)
        wait(0)
        compare(client.called("signIn"), 0, "nothing sent a turn later")
        // a new press on the same store is its own, and the dropped one does not come with it
        store.typePassword("another horse")
        store.signIn()
        compare(client.called("signIn"), 1)
        compare(client.lastCall("signIn").args[1].length, 13, "the new press's own password")
        wait(0)
        compare(client.called("signIn"), 1, "one sign-in in all")
    }
    // A store whose page has gone sends nothing later.
    function test_r2_a_held_press_of_a_page_that_has_gone_is_not_sent() {
        holdAPress("signin")
        store.leave()
        verify(client.restoreUnanswered())
        wait(0)
        wait(0)
        compare(client.called("signIn"), 0)
    }
    // A-2-5. A held press that gave up is emptied, and so at every new press: a renewal that
    // begins and ends while a later press is out sends nothing more.
    function test_r2_a_held_press_that_gave_up_is_not_sent_under_a_later_press() {
        holdAPress("signin")
        timer("accountAuthGiveUp").triggered()
        compare(store.busy, "")
        verify(client.restoreUnanswered())
        wait(0)
        compare(client.called("signIn"), 0)
        store.signIn()
        compare(store.busy, "signin")
        compare(client.called("signIn"), 1, "the new press is sent at once")
        client.refreshAuth()                    // the frame's half-minute check
        compare(client.refreshInFlight, true)
        verify(client.restoreUnanswered())
        wait(0)
        wait(0)
        compare(client.called("signIn"), 1, "one sign-in in all")
        compare(store.busy, "signin")
    }
    function test_r2_a_press_held_and_sent_when_the_renewal_gets_no_answer_data() {
        return [ { tag: "sign in", kind: "signin", call: "signIn" }, { tag: "new account", kind: "create", call: "createAccount" } ]
    }
    function test_r2_a_press_held_and_sent_when_the_renewal_gets_no_answer(data) {
        holdAPress(data.kind)
        store.typePassword("changed")
        verify(client.restoreUnanswered())
        wait(0)     // a turn of the event loop, where a held press is judged
        compare(client.called(data.call), 1, "sent when the renewal ends")
        wait(0)
        compare(client.called(data.call), 1, "once")
        var call = client.lastCall(data.call)
        compare(call.args[0], "riley@example.test")
        compare(call.args[1].length, 13, "the password as it was at the press")
        compare(session.email, "riley@example.test")
        compare(store.busy, data.kind)
        compare(timer("accountAuthGiveUp").running, true)
        verify(client.signInWorks(pressOut(data.call)))
        client.deliver()
        compare(store.done, data.kind, "and it goes on as any press")
        compare(client.called("signIn") + client.called("createAccount"), 1)
    }
    function test_r2_a_held_press_that_gives_up_sends_nothing_later() {
        holdAPress("signin")
        timer("accountAuthGiveUp").triggered()
        compare(store.busy, "")
        compare(store.problem, words.gaveUp("", home).words)
        compare(store.problemAction, "tryAgain")
        verify(client.restoreUnanswered())
        wait(0)     // a turn of the event loop, where a held press is sent
        compare(client.called("signIn"), 0, "nothing sent later")
        compare(store.busy, "")
        compare(store.problem, words.gaveUp("", home).words)
    }

    // S-2, ruled again (A2-3). The online account's answers carry no numbers and are not
    // counted: a refusal is shown for the press under way, a success always ends it. A press that
    // is never answered spoils nothing after it.
    function test_s9_a_press_never_answered_spoils_nothing_after_it() {
        make()
        onlineFilled()
        store.onlineSignIn()
        timer("accountAuthGiveUp").triggered()           // the first press is never answered
        compare(store.onlineProblem, "Your online account isn't answering.")
        store.typeOnlinePassword("second try")
        store.onlineSignIn()
        compare(store.busy, "online")
        var second = online.outstanding()[1]
        verify(online.onlineRefused(401, "unauthorized", "invalid credentials", second))
        compare(store.onlinePasswordError, "That email and password don't match.", "the refusal is shown")
        compare(store.busy, "")
        compare(timer("accountAuthGiveUp").running, false)
        store.typeOnlinePassword("third try")
        store.onlineSignIn()
        compare(store.busy, "online")
        compare(store.onlineSignInWords, "Signing in…")
        var third = online.outstanding()[1]
        verify(online.onlineWorks(third))
        compare(store.onlineSignedIn, true)
        compare(store.busy, "", "not busy once signed in")
        compare(store.onlineAction, "")
        compare(store.onlineSignInWords, words.buttonWords("onlineSignIn", ""))
        compare(timer("accountAuthGiveUp").running, false, "the give-up stopped")
        compare(store.onlineAddressError, "")
        compare(store.onlineEmailError, "")
        compare(store.onlinePasswordError, "")
        compare(store.onlineProblem, "")
        compare(store.onlinePassword, "")
    }
    // What is left, recorded for the owner: a late refusal of an earlier press is shown under a
    // newer one until that one's own answer comes; that answer, with no press under way, is then
    // not shown. A success always wins. (This replaces the first round's test of answers matched
    // to presses in the order sent.)
    function test_s9_a_late_refusal_is_shown_under_a_newer_press_and_a_success_wins() {
        make()
        onlineFilled()
        store.onlineSignIn()
        var first = online.outstanding()[0]
        timer("accountAuthGiveUp").triggered()
        store.typeOnlinePassword("second try")
        store.onlineSignIn()
        var second = online.outstanding()[1]
        verify(online.onlineRefused(401, "unauthorized", "invalid credentials", first))
        compare(store.onlinePasswordError, "That email and password don't match.")
        compare(store.busy, "")
        verify(online.onlineRefused(409, "conflict", "email already registered", second))
        compare(store.onlineEmailError, "", "an answer with no press under way is not shown")
        compare(store.onlinePasswordError, "That email and password don't match.")
        store.typeOnlinePassword("third try")
        store.onlineSignIn()
        verify(online.onlineWorks())
        compare(store.busy, "")
        compare(store.onlineSignedIn, true)
        compare(store.onlinePasswordError, "")
    }
    // P-4. The online account's password goes when its sign-in works, late or not; a late one
    // also takes the "isn't answering" line away.
    function test_s9_a_late_online_sign_in_empties_its_password() {
        make()
        onlineFilled()
        store.onlineSignIn()
        timer("accountAuthGiveUp").triggered()
        compare(store.onlineProblem, "Your online account isn't answering.")
        var cleared = 0
        store.fieldsCleared.connect(function() { cleared += 1 })
        verify(online.onlineWorks())
        compare(store.onlinePassword, "")
        compare(cleared, 1)
        compare(store.onlineSignedIn, true)
        compare(store.onlineProblem, "", "the line that it isn't answering goes")
        compare(store.busy, "")
    }

    // S-3. A reset's completion that worked after its give-up is told; also when "Try again" has
    // sent the same code again meanwhile, whose answer is then not shown.
    function resetToStepTwo() {
        store.showFace("password")
        store.typeEmail("riley@example.test")
        store.askReset()
        client.answerResetStart(pressOut("resetStart"), { resetCode: secretCode })
        client.deliver()
        compare(store.resetStep, 2)
        store.typeNewPassword("quietfox1")
    }
    function test_s11_a_reset_that_worked_after_its_give_up_is_told() {
        make()
        resetToStepTwo()
        store.finishReset()
        var n = pressOut("resetComplete")
        timer("accountAuthGiveUp").triggered()
        compare(store.problem, words.gaveUp("", home).words)
        verify(client.answerResetComplete(n, {}))
        client.deliver()
        compare(store.face, "signin")
        compare(store.noticeShown, "passwordChanged")
        compare(store.problem, "")
        compare(store.email, "riley@example.test")
        compare(store.resetStep, 1)
        verify(store.resetCodeNotForShowing === "", "the code is forgotten")
    }
    function test_s11_a_late_reset_success_wins_over_its_retry() {
        make()
        resetToStepTwo()
        store.finishReset()
        var first = pressOut("resetComplete")
        timer("accountAuthGiveUp").triggered()
        store.tryAgain()
        compare(store.busy, "resetComplete")
        var second = pressOut("resetComplete")
        verify(second !== first)
        verify(client.answerResetComplete(first, {}))
        client.deliver()
        compare(store.face, "signin")
        compare(store.noticeShown, "passwordChanged")
        compare(store.busy, "", "not left busy")
        compare(timer("accountAuthGiveUp").running, false, "no give-up left running")
        verify(client.answerResetComplete(second, { status: 400, code: "bad_request", message: "token already used" }))
        client.deliver()
        compare(store.problem, "", "the retry's refusal is not shown")
        compare(store.codeError, "")
        compare(store.noticeShown, "passwordChanged")
        compare(store.face, "signin")
    }

    // S-6. A sign-in that appears while a typed address is checked drops that check.
    function test_s4_a_late_sign_in_drops_a_typed_check() {
        make()
        signInFilled()
        store.signIn()
        var n = pressOut("signIn")
        timer("accountAuthGiveUp").triggered()
        store.showFace("server")
        store.typeAddress("198.51.100.7:44301")
        store.continueWithServer()
        compare(store.busy, "check")
        var check = checkOut(studio)
        verify(client.signInWorks(n))
        client.deliver()
        compare(store.done, "signin")
        compare(store.busy, "")
        compare(timer("serverCheckGiveUp").running, false)
        client.checkFindsElixir(check, "Studio Server")
        client.deliver()
        compare(session.baseUrl, home, "the address is not changed under a sign-in just made")
        compare(savedOf("baseUrl").length, 0)
        timer("signedInMoment").triggered()
        compare(client.called("fetchLibrary"), 1)
    }

    // T-2. The store's own limit for a typed address's check.
    function test_s1_a_check_that_never_answers_gives_up() {
        make()
        store.showFace("server")
        store.typeAddress("192.0.2.10")
        store.continueWithServer()
        verify(checkOut("http://192.0.2.10") !== 0)
        compare(timer("serverCheckGiveUp").running, true)
        timer("serverCheckGiveUp").triggered()
        verify(checkOut(home) !== 0, "one more try at port 44301")
        compare(store.busy, "check")
        timer("serverCheckGiveUp").triggered()
        compare(store.busy, "")
        compare(store.addressError, "Nothing answered at 192.0.2.10.")
        compare(savedOf("baseUrl").length, 0)
        // a port typed: no second try
        store.typeAddress("192.0.2.10:8080")
        store.continueWithServer()
        timer("serverCheckGiveUp").triggered()
        compare(store.busy, "")
        compare(store.addressError, "Nothing answered at 192.0.2.10:8080.")
    }

    // K-2. After "Try again" the keyboard goes where the press belongs.
    function test_try_again_asks_for_the_keyboard_where_the_press_belongs_data() {
        return [
            { tag: "sign in", kind: "signIn", field: "password" },
            { tag: "new account", kind: "createAccount", field: "password" },
            { tag: "reset, step one", kind: "resetStart", field: "email" },
            { tag: "reset, step two", kind: "resetComplete", field: "newPassword" }
        ]
    }
    function test_try_again_asks_for_the_keyboard_where_the_press_belongs(data) {
        make()
        if (data.kind === "signIn") {
            signInFilled()
            store.signIn()
        } else if (data.kind === "createAccount") {
            store.showFace("create")
            store.typeEmail("alex@example.test")
            store.typePassword("long enough")
            store.createAccount()
        } else if (data.kind === "resetStart") {
            store.showFace("password")
            store.typeEmail("riley@example.test")
            store.askReset()
        } else {
            resetToStepTwo()
            store.finishReset()
        }
        client.noAnswer(pressOut(data.kind))
        client.deliver()
        compare(store.problemAction, "tryAgain")
        focusLog = []
        store.act("tryAgain")
        verify(store.busy !== "", "the press went again")
        compare(focusLog, [data.field])
    }

    // P-1. The reset is forgotten whenever the card leaves the new-password face, by any road.
    function test_s11_the_reset_is_forgotten_by_a_different_server() {
        make()
        resetToStepTwo()
        store.finishReset()
        client.answer(pressOut("resetComplete"), { status: 404, page: "<html>Not found</html>" })
        client.deliver()
        compare(store.problemAction, "differentServer")
        store.act(store.problemAction)
        compare(store.face, "server")
        compare(store.resetStep, 1)
        compare(store.newPassword, "")
        compare(store.codeOpen, false)
        verify(store.resetCodeNotForShowing === "", "the code is forgotten")
        // a new server taken: the face opens at its first step
        store.typeAddress("198.51.100.7:44301")
        store.continueWithServer()
        client.checkFindsElixir(checkOut(studio), "Studio Server")
        client.deliver()
        store.showFace("password")
        compare(store.resetStep, 1)
        compare(client.called("finishPasswordReset"), 1)
    }
    function test_s11_the_reset_is_forgotten_when_a_restore_takes_the_card() {
        make({ baseUrl: home, email: sam, kept: [home] })
        resetToStepTwo()
        client.restoreSession()
        compare(store.restoring, true)
        compare(store.face, "signin")
        compare(store.resetStep, 1)
        compare(store.newPassword, "")
        verify(store.resetCodeNotForShowing === "", "the code is forgotten")
    }
    // K-1. The kept code refused: back to step one, the faces' fields emptied, the keyboard to Email.
    function test_s11_a_kept_code_refused_empties_the_fields_and_asks_for_the_email() {
        make()
        resetToStepTwo()
        store.finishReset()
        var cleared = 0
        store.fieldsCleared.connect(function() { cleared += 1 })
        focusLog = []
        client.answerResetComplete(pressOut("resetComplete"), { status: 400, code: "bad_request", message: "invalid token" })
        client.deliver()
        compare(store.resetStep, 1)
        compare(store.problem, "That reset didn't work. Start again.")
        compare(store.newPassword, "")
        compare(cleared, 1, "the faces empty their password and code fields")
        compare(focusLog, ["email"])
    }

    // P-2. A password typed for one server is not carried to another; the email stays.
    function test_s7_a_password_is_not_carried_to_another_server() {
        make()
        signInFilled()
        var cleared = 0
        store.fieldsCleared.connect(function() { cleared += 1 })
        store.showFace("server")
        var room = discovery.found("Living Room Server", "192.0.2.10", 44301)
        client.checkFindsElixir(checkOut(home), "Living Room Server")
        client.deliver()
        store.chooseServer(room)
        store.continueWithServer()
        compare(store.password, "correct horse", "the same server: the password stays")
        compare(cleared, 0)
        store.showFace("server")
        store.typeAddress("198.51.100.7:44301")
        store.continueWithServer()
        client.checkFindsElixir(checkOut(studio), "Studio Server")
        client.deliver()
        compare(session.baseUrl, studio)
        compare(store.password, "", "another server: the password goes")
        compare(cleared, 1)
        compare(store.email, sam)
    }

    // F-1. The online account's list says the card's own words where Settings' send the person away.
    function test_s8_the_online_list_s_lines_on_the_card() {
        make({ baseUrl: home, email: sam, registryUrl: "https://account.example.test", controlPlaneToken: "token" })
        verify(discovery.registryFails("{\"code\":\"unauthorized\",\"message\":\"invalid or expired token\"}", ""))
        compare(store.accountWords, "Your sign-in to the online account has run out. Sign in to it again under More options.")
        make({ baseUrl: home, email: sam, registryUrl: "", controlPlaneToken: "token" })
        compare(store.accountWords, "The online account's address is not set. It is under More options.")
        verify(store.accountWords.indexOf("Connect screen") < 0 && store.accountWords.indexOf("Advanced") < 0)
    }

    // F-3. Continue writes the chosen server's id as today's "Use" did: the row's id for a row of
    // the online account, empty otherwise; only when it differs.
    function test_s1_continue_writes_the_chosen_server_s_id() {
        make({ baseUrl: home, email: sam, registryUrl: "https://account.example.test", controlPlaneToken: "token", selectedServerId: "old" })
        verify(discovery.registryArrives([{ server_id: "s1", device_name: "Studio Server", status: "online",
                                            lan_addresses: [], wan_direct_endpoint: "198.51.100.7:44301" }]))
        client.checkFindsElixir(checkOut(studio), "Studio Server")
        client.deliver()
        store.showFace("server")
        store.chooseServer(store.accountRows[0].key)
        store.continueWithServer()
        compare(session.baseUrl, studio)
        compare(session.selectedServerId, "s1")
        compare(savedOf("selectedServerId").length, 1)
        // a row found at home: empty
        var room = discovery.found("Living Room Server", "192.0.2.10", 44301)
        client.checkFindsElixir(checkOut(home), "Living Room Server")
        client.deliver()
        store.showFace("server")
        store.chooseServer(room)
        store.continueWithServer()
        compare(session.baseUrl, home)
        compare(session.selectedServerId, "")
        compare(savedOf("selectedServerId").length, 2)
        // a typed address: empty, and not written again when it already is
        store.showFace("server")
        store.typeAddress("198.51.100.8:44301")
        store.continueWithServer()
        client.checkFindsElixir(checkOut("http://198.51.100.8:44301"), "Den")
        client.deliver()
        compare(session.baseUrl, "http://198.51.100.8:44301")
        compare(savedOf("selectedServerId").length, 2, "written only when it differs")
        compare(savedOf("networkType").length, 0, "how to reach the server has its own control")
    }

    // A2-4. A row of the online account at the address already saved writes its id alone, and
    // only when it differs from the saved one.
    function test_s1_the_saved_address_on_an_account_row_writes_its_id_alone() {
        make({ baseUrl: home, email: sam, registryUrl: "https://account.example.test", controlPlaneToken: "token", selectedServerId: "s1" })
        verify(discovery.registryArrives([{ server_id: "s2", device_name: "Living Room Server", status: "online",
                                            lan_addresses: [], wan_direct_endpoint: "192.0.2.10:44301" }]))
        client.checkFindsElixir(checkOut(home), "Living Room Server")
        client.deliver()
        store.showFace("server")
        store.chooseServer(store.accountRows[0].key)
        var written = session.saved.length
        store.continueWithServer()
        compare(store.face, "signin")
        compare(session.saved.length, written + 1, "one value written")
        compare(savedOf("baseUrl").length, 0)
        compare(savedOf("selectedServerId").length, 1)
        compare(session.selectedServerId, "s2")
        // the same row again: its id is the saved one, nothing written
        store.showFace("server")
        store.chooseServer(store.accountRows[0].key)
        store.continueWithServer()
        compare(session.saved.length, written + 1)
    }

    // V-4. Opened from the sign-in face, the server face offers the server in use as chosen when
    // it can be chosen; Continue keeps it. A choice the person made is never replaced.
    function test_s2_the_server_in_use_is_offered_when_the_face_opens() {
        make({ baseUrl: home, email: sam, registryUrl: "https://account.example.test", selectedServerId: "s1" })
        var room = discovery.found("Living Room Server", "192.0.2.10", 44301)
        compare(store.homeRows[0].state, "checking")
        store.showFace("server")
        compare(store.chosenKey, room, "a row being checked can be chosen")
        compare(store.canContinue, true)
        client.checkFindsElixir(checkOut(home), "Living Room Server")
        client.deliver()
        compare(store.chosenKey, room)
        var written = session.saved.length
        store.continueWithServer()
        compare(store.face, "signin")
        compare(session.saved.length, written, "Continue keeps the server in use: nothing at all is written")
        compare(savedOf("baseUrl").length, 0)
        compare(savedOf("selectedServerId").length, 0)
        compare(session.baseUrl, home)
        compare(session.selectedServerId, "s1", "the kept id stays")
        // the person's own choice stays
        var den = discovery.found("Den", "192.0.2.20", 44301)
        store.showFace("server")
        store.chooseServer(den)
        store.back()
        store.showFace("server")
        compare(store.chosenKey, den)
    }
    function test_s2_the_server_in_use_is_not_offered_when_it_cannot_be_chosen() {
        make()
        discovery.found("Living Room Server", "192.0.2.10", 44301)
        client.checkNoAnswer(checkOut(home))
        client.deliver()
        compare(store.homeRows[0].state, "notAnswering")
        store.showFace("server")
        compare(store.chosenKey, "", "a row that is not answering cannot be chosen")
        compare(store.canContinue, false)
        // no row in use at all
        make({ baseUrl: studio, email: sam })
        discovery.found("Den", "192.0.2.20", 44301)
        store.showFace("server")
        compare(store.chosenKey, "")
    }
    // Offered while it was being checked, it is no longer offered once it is not answering; the
    // person's own choice of it stays.
    function test_s2_the_server_in_use_offer_goes_when_it_cannot_be_chosen() {
        make()
        var room = discovery.found("Living Room Server", "192.0.2.10", 44301)
        store.showFace("server")
        compare(store.chosenKey, room)
        client.checkNoAnswer(checkOut(home))
        client.deliver()
        compare(store.homeRows[0].state, "notAnswering")
        compare(store.chosenKey, "", "a row that cannot be chosen is not offered")
        compare(store.canContinue, false)
    }
    function test_s2_the_server_in_use_offered_when_its_row_comes() {
        make()
        store.showFace("server")
        compare(store.chosenKey, "")
        var room = discovery.found("Living Room Server", "192.0.2.10", 44301)
        compare(store.chosenKey, room)
        // typing takes the offer away, and it does not come back
        store.typeAddress("198.51.100.7")
        compare(store.chosenKey, "")
        client.checkFindsElixir(checkOut(home), "Living Room Server")
        client.deliver()
        compare(store.chosenKey, "")
    }

    // W-1. A server whose name is known is not called "not an Elixir server" by the line.
    function test_a_named_server_s_unreadable_answer() {
        make()
        client.checkFindsElixir(checkOut(home), "Living Room Server")
        client.deliver()
        signInFilled()
        store.signIn()
        client.answer(pressOut("signIn"), { status: 404, page: "<html>Not found</html>" })
        client.deliver()
        compare(store.line, "Welcome back. Sign in to Living Room Server.")
        compare(store.problem, "Living Room Server sent an answer Elixir couldn't read.")
        compare(store.problemAction, "differentServer")
    }

    function test_the_server_name_from_its_own_check() {
        make()
        compare(store.serverName, "")
        compare(store.line, "Welcome back. Sign in to the server at 192.0.2.10.")
        client.checkFindsElixir(checkOut(home), "Living Room Server")
        client.deliver()
        compare(store.serverName, "Living Room Server")
        compare(store.line, "Welcome back. Sign in to Living Room Server.")
    }

    // ---- a reset started without a code, the set-up code, too many tries ----

    // A server that hands back no code: step two asks for one at once, with its line.
    function test_a_reset_without_a_code_asks_for_one() {
        make()
        store.showFace("password")
        store.typeEmail("riley@example.test")
        store.askReset()
        verify(client.answerResetStart(pressOut("resetStart"), { json: { status: "accepted" } }))
        client.deliver()
        compare(store.busy, "")
        compare(store.problem, "")
        compare(store.resetStep, 2)
        compare(store.codeOpen, true, "the Reset code field shows at once")
        compare(store.codeAsked, true, "with its line")
        verify(store.resetCodeNotForShowing === "", "no code kept")
        compare(focusLog[focusLog.length - 1], "code")
        store.typeCode(" ABcd-EFgh-jkMN ")
        store.typeNewPassword("quietfox1")
        store.finishReset()
        compare(store.busy, "resetComplete")
        compare(client.lastCall("finishPasswordReset").args[0].length, 14, "the code as typed, without the spaces around it")
        verify(client.answerResetComplete(pressOut("resetComplete"), {}))
        client.deliver()
        compare(store.face, "signin")
        compare(store.noticeShown, "passwordChanged")
        compare(store.codeAsked, false)
    }
    // With nothing typed in the field asked for, nothing is sent.
    function test_the_reset_code_asked_for_must_be_typed() {
        make()
        store.showFace("password")
        store.typeEmail("riley@example.test")
        store.askReset()
        client.answerResetStart(pressOut("resetStart"), { json: { status: "accepted" } })
        client.deliver()
        store.typeNewPassword("quietfox1")
        store.finishReset()
        compare(client.called("finishPasswordReset"), 0)
        compare(focusLog[focusLog.length - 1], "code")
        store.back()
        compare(store.codeAsked, false, "forgotten with the reset")
        compare(store.codeOpen, false)
    }
    // With a code handed back (a server that hands the code back), step two is as before: no
    // field, no line.
    function test_a_code_handed_back_is_kept_as_before() {
        make()
        store.showFace("password")
        store.typeEmail("riley@example.test")
        store.askReset()
        client.answerResetStart(pressOut("resetStart"), { resetCode: secretCode })
        client.deliver()
        compare(store.resetStep, 2)
        compare(store.codeOpen, false)
        compare(store.codeAsked, false)
        compare(focusLog[focusLog.length - 1], "newPassword")
        store.openCode()
        compare(store.codeAsked, false, "a code typed by choice has no line")
    }

    // The first account's set-up code, asked for by the server.
    function test_the_set_up_code_is_asked_for_and_sent() {
        make()
        store.showFace("create")
        store.typeEmail("riley@example.test")
        store.typePassword("quietfox1")
        store.createAccount()
        var first = pressOut("createAccount")
        compare(client.requestOf(first).setupCodeSent, false, "none sent before it is asked for")
        compare(client.lastCall("createAccount").args[2].given, false)
        compare(store.setupCodeAsked, false)
        verify(client.answerCreate(first, { status: 403, code: "setup_code_required", message: "a set-up code is required" }))
        client.deliver()
        compare(store.setupCodeAsked, true)
        compare(store.setupCodeError, "")
        compare(store.problem, "")
        compare(store.emailError, "")
        compare(store.passwordError, "")
        compare(store.email, "riley@example.test", "the email is kept")
        compare(store.password, "quietfox1", "the password is kept")
        compare(focusLog[focusLog.length - 1], "setupCode")
        store.typeSetupCode(" ABCD-EFGH-JKMN ")
        store.submit()
        var second = pressOut("createAccount")
        verify(second !== first)
        compare(client.requestOf(second).setupCodeSent, true)
        compare(client.lastCall("createAccount").args[2].length, 14, "the code without the spaces around it")
        verify(client.answerCreate(second, { status: 403, code: "setup_code_wrong", message: "wrong set-up code" }))
        client.deliver()
        compare(store.setupCodeError, "That set-up code isn't right.")
        compare(store.problem, "")
        compare(focusLog[focusLog.length - 1], "setupCode selected")
        store.typeSetupCode("ABCD-EFGH-JKMP")
        compare(store.setupCodeError, "", "typing clears it")
        store.submit()
        verify(client.signInWorks(pressOut("createAccount")))
        client.deliver()
        compare(store.done, "create")
        // the account is made: the code and its field go
        store.opened()
        compare(store.setupCode, "")
        compare(store.setupCodeAsked, false)
    }
    function test_sign_up_closed_is_said_under_no_field() {
        make()
        store.showFace("create")
        store.typeEmail("riley@example.test")
        store.typePassword("quietfox1")
        store.createAccount()
        client.answerCreate(pressOut("createAccount"), { status: 403, code: "signup_closed", message: "sign-up is closed" })
        client.deliver()
        compare(store.problem, "This server isn't taking new accounts. Ask the person who runs it.")
        compare(store.problemAction, "")
        compare(store.emailError, "")
        compare(store.passwordError, "")
        compare(store.setupCodeAsked, false)
    }
    function test_the_set_up_code_goes_with_its_server() {
        make()
        store.showFace("create")
        store.typeEmail("riley@example.test")
        store.typePassword("quietfox1")
        store.createAccount()
        client.answerCreate(pressOut("createAccount"), { status: 403, code: "setup_code_required", message: "a set-up code is required" })
        client.deliver()
        store.typeSetupCode("ABCD-EFGH-JKMN")
        store.showFace("server")
        store.typeAddress("198.51.100.7:44301")
        store.continueWithServer()
        client.checkFindsElixir(checkOut(studio), "Studio Server")
        client.deliver()
        compare(session.baseUrl, studio)
        compare(store.setupCodeAsked, false)
        compare(store.setupCode, "")
        compare(store.setupCodeError, "")
    }
    function test_the_online_account_closed_to_new_accounts() {
        make()
        store.typeOnlineAddress("https://account.example.test")
        store.typeOnlineEmail("riley@example.test")
        store.typeOnlinePassword("quietfox1")
        store.onlineCreate()
        compare(store.busy, "online")
        verify(online.onlineRefused(403, "signup_closed", "sign-up is closed"))
        compare(store.onlineProblem, "This server isn't taking new accounts. Ask the person who runs it.")
        compare(store.onlineEmailError, "")
    }

    // Too many tries, under no field, with the wait in words; nobody is signed out.
    function test_too_many_tries_data() {
        return [
            { tag: "sign-in", kind: "signIn", retryAfter: "120", words: "Too many tries. Wait 2 minutes and try again." },
            { tag: "new account", kind: "createAccount", retryAfter: "30", words: "Too many tries. Wait 30 seconds and try again." },
            { tag: "reset's start", kind: "resetStart", retryAfter: undefined, words: "Too many tries. Wait a moment and try again." },
            { tag: "reset's end", kind: "resetComplete", retryAfter: "60", words: "Too many tries. Wait 1 minute and try again." }
        ]
    }
    function test_too_many_tries(data) {
        make({ baseUrl: home, email: sam, registryUrl: "https://account.example.test", kept: [home] })
        verify(client.hasRefreshToken)
        if (data.kind === "signIn") {
            signInFilled()
            store.signIn()
        } else if (data.kind === "createAccount") {
            store.showFace("create")
            signInFilled()
            store.createAccount()
        } else {
            store.showFace("password")
            store.typeEmail(sam)
            store.askReset()
            if (data.kind === "resetComplete") {
                client.answerResetStart(pressOut("resetStart"), { resetCode: secretCode })
                client.deliver()
                store.typeNewPassword("quietfox1")
                store.finishReset()
            }
        }
        var reply = { status: 429, code: "too_many_tries", message: "too many tries" }
        if (data.retryAfter !== undefined) {
            reply.retryAfter = data.retryAfter
        }
        verify(client.answer(pressOut(data.kind), reply))
        client.deliver()
        compare(store.busy, "")
        compare(store.problem, data.words)
        compare(store.emailError, "")
        compare(store.passwordError, "")
        compare(store.codeError, "")
        compare(store.newPasswordError, "")
        verify(client.hasRefreshToken, "the kept sign-in stays")
        compare(session.called("clearAuth"), 0, "nobody is signed out")
    }

    // The set-up code asked for, then sign-up closed (someone made the first account meanwhile):
    // the field and its line go before the sentence is shown.
    function test_sign_up_closed_after_the_set_up_code_was_asked_for() {
        make()
        store.showFace("create")
        store.typeEmail("riley@example.test")
        store.typePassword("quietfox1")
        store.createAccount()
        client.answerCreate(pressOut("createAccount"), { status: 403, code: "setup_code_required", message: "a set-up code is required" })
        client.deliver()
        store.typeSetupCode("ABCD-EFGH-JKMN")
        store.submit()
        client.answerCreate(pressOut("createAccount"), { status: 403, code: "signup_closed", message: "sign-up is closed" })
        client.deliver()
        compare(store.setupCodeAsked, false, "the field goes")
        compare(store.setupCode, "")
        compare(store.setupCodeError, "")
        compare(store.problem, "This server isn't taking new accounts. Ask the person who runs it.")
        compare(store.password, "quietfox1", "what was typed elsewhere stays")
    }
    // The set-up code field showing and empty: nothing is sent, the line under the field says
    // so, and the keyboard goes there.
    function test_an_empty_set_up_code_is_not_sent() {
        make()
        store.showFace("create")
        store.typeEmail("riley@example.test")
        store.typePassword("quietfox1")
        store.createAccount()
        client.answerCreate(pressOut("createAccount"), { status: 403, code: "setup_code_required", message: "a set-up code is required" })
        client.deliver()
        compare(client.called("createAccount"), 1)
        focusLog = []
        store.typeSetupCode("   ")
        store.submit()
        compare(client.called("createAccount"), 1, "nothing sent")
        compare(store.busy, "")
        compare(store.setupCodeError, "Type the set-up code.")
        compare(store.problem, "")
        compare(focusLog, ["setupCode"])
        store.typeSetupCode("A")
        compare(store.setupCodeError, "", "typing clears it")
    }
    // Back, or another face, after the set-up code was asked for: the field is still there when
    // the person comes back to Create, with what was typed in it.
    function test_the_set_up_code_stays_through_back() {
        make()
        store.showFace("create")
        store.typeEmail("riley@example.test")
        store.typePassword("quietfox1")
        store.createAccount()
        client.answerCreate(pressOut("createAccount"), { status: 403, code: "setup_code_required", message: "a set-up code is required" })
        client.deliver()
        store.typeSetupCode("ABCD-EFGH-JKMN")
        store.back()
        compare(store.face, "signin")
        store.showFace("password")
        store.back()
        store.showFace("create")
        compare(store.setupCodeAsked, true)
        compare(store.setupCode, "ABCD-EFGH-JKMN")
        store.submit()
        compare(client.requestOf(pressOut("createAccount")).setupCodeSent, true)
        compare(client.lastCall("createAccount").args[2].length, 14)
    }
    // The online account's sign-in and new account refused for too many tries.
    function test_the_online_account_too_many_tries() {
        make()
        store.typeOnlineAddress("https://account.example.test")
        store.typeOnlineEmail("riley@example.test")
        store.typeOnlinePassword("quietfox1")
        store.onlineCreate()
        verify(online.onlineRefused(429, "too_many_tries", "too many tries"))
        compare(store.onlineProblem, "Too many tries. Wait a moment and try again.")
        compare(store.onlineEmailError, "")
        store.onlineSignIn()
        compare(store.busy, "online")
        verify(online.onlineRefused(429, "too_many_tries", "too many tries"))
        compare(store.onlineProblem, "Too many tries. Wait a moment and try again.")
        compare(store.onlinePasswordError, "")
    }
}
