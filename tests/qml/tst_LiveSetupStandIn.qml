import QtQuick
import QtTest
import "support" as Support

// The stand-in for the Live TV set-up page's tests (support/LiveSetupStandIn.qml): the
// administration calls of the Live client and the calls of apiClient the page uses, held to the
// ways of the real C++ its head lists. Each test pins one, so that a stand-in made kinder later
// fails here by itself.
TestCase {
    id: testCase
    name: "LiveSetupStandIn"

    Component { id: maker; Support.LiveSetupStandIn {} }

    readonly property double start: 1099511627776
    property var sb: null
    property var live: null
    property var log: []
    property var answers: []
    property var failures: []
    property var details: []
    property var finished: []
    property var received: []
    property var refusals: []

    function make(options) {
        sb = createTemporaryObject(maker, testCase, options || ({}))
        live = sb.live
        log = []
        answers = []
        failures = []
        details = []
        finished = []
        received = []
        refusals = []
        live.failWith = function(message) { testCase.refusals.push(message) }
        live.adminResponseReceived.connect(function(id, generation, operation, data) {
            testCase.log.push("answered " + id + " " + operation)
            testCase.answers.push({ id: id, generation: generation, operation: operation, data: data })
        })
        live.browseAnswered.connect(function(id, generation, kind, data) {
            testCase.log.push("browsed " + id)
            testCase.answers.push({ id: id, generation: generation, operation: kind, data: data })
        })
        live.requestFailed.connect(function(id, generation, endpoint, error) {
            testCase.log.push("failed " + id + " " + error.code)
            testCase.failures.push({ id: id, generation: generation, endpoint: endpoint, error: error })
        })
        live.requestCancelled.connect(function(id, generation) { testCase.log.push("cancelled " + id) })
        live.authContextInvalidated.connect(function() { testCase.log.push("invalidated") })
        live.signInEnding.connect(function() { testCase.log.push("live ending") })
        sb.requestFinished.connect(function(ticket, ok, result) {
            testCase.finished.push({ ticket: ticket, ok: ok, result: JSON.parse(JSON.stringify(result)) })
        })
        sb.requestFailedDetailed.connect(function(endpoint, error) {
            testCase.log.push("detailed " + endpoint)
            testCase.details.push({ endpoint: endpoint, error: JSON.parse(JSON.stringify(error)) })
        })
        sb.requestFailed.connect(function(endpoint, words) { testCase.log.push("apiFailed " + endpoint + " " + words) })
        sb.profilesChanged.connect(function() { testCase.log.push("profilesChanged " + sb.profiles.length) })
        sb.profilesReceived.connect(function(list) {
            testCase.log.push("profilesReceived " + list.length)
            testCase.received.push(list)
        })
        sb.liveEgressChanged.connect(function() { testCase.log.push("egressChanged") })
        sb.liveEgressLoadingChanged.connect(function() { testCase.log.push("loading " + sb.liveEgressLoading) })
        return sb
    }
    function cleanup() {
        sb = null
        live = null
    }
    function only(prefix) {
        return log.filter(function(one) { return one.indexOf(prefix) === 0 })
    }
    function answerOf(id) {
        for (var i = 0; i < answers.length; ++i) {
            if (answers[i].id === id) {
                return answers[i]
            }
        }
        return null
    }
    function failureOf(id) {
        for (var i = 0; i < failures.length; ++i) {
            if (failures[i].id === id) {
                return failures[i]
            }
        }
        return null
    }
    function read(call, args) {
        var id = live[call].apply(live, (args || []).concat([start]))
        verify(live.answerAdmin(id), call + " answered from the world")
        return answerOf(id).data
    }
    function providers() { return read("listAdminProviders") }
    function sessions() { return read("listAdminSessions") }
    function providerRow(list, providerId) {
        for (var i = 0; i < list.length; ++i) {
            if (list[i].providerId === providerId) {
                return list[i]
            }
        }
        return null
    }
    function sessionRow(list, sessionId) {
        for (var i = 0; i < list.length; ++i) {
            if (list[i].sessionId === sessionId) {
                return list[i]
            }
        }
        return null
    }
    function draft(extra) {
        var rule = { scheme: "https", host: "cdn.example.net", port: 443, path: "/live", networkScope: "public",
                     allowFetch: true, allowCredentials: false, allowClientDisclosure: false }
        for (var name in extra) {
            rule[name] = extra[name]
        }
        return rule
    }

    // ---------------- what the C++ hands out ----------------

    function test_admin_lists_are_not_arrays() {
        make()
        sb.world = sb.sampleWorld({ twoAddOns: true, watching: 2, rules: 1 })
        var list = providers()
        verify(!Array.isArray(list), "a list in an answer is not a JavaScript array")
        verify(list instanceof Array)
        compare(list.length, 2)
        verify(!Array.isArray(list[0].effectiveProtocols), "nor a list inside an item")
        verify(Array.isArray(list.slice()))
        verify(Array.isArray(list.map(function(one) { return one.providerId })))
        compare([].concat(list).length, 2)
        var playing = sessions()
        verify(!Array.isArray(playing))
        compare(playing.length, 2)
        var rules = read("listAdminDestinationRules", [live.ids.localChannels])
        verify(!Array.isArray(rules))
        compare(rules.length, 1)
        sb.fetchProfiles()
        sb.profileListArrives()
        verify(!Array.isArray(sb.profiles))
        verify(!Array.isArray(received[0]))
        compare(sb.profiles.length, 2)
    }

    function test_each_admin_read_is_a_fresh_object() {
        make()
        var list = providers()
        verify(list[0] !== list[0], "an item cannot be found again by identity")
        compare(list[0].providerId, list[0].providerId)
        verify(list[0].effectiveProtocols !== list[0].effectiveProtocols)
        sb.fetchProfiles()
        sb.profileListArrives()
        verify(sb.profiles[0] !== sb.profiles[0])
        // A value kept from the property reads the next answer.
        var kept = sb.profiles
        sb.fetchProfiles()
        sb.profileListArrives([{ id: sb.setupIds.ownerProfile, display_name: "Sam (home)", profile_type: "account",
                                 has_pin: false, role: "owner", avatar_color: null }])
        compare(kept.length, 1)
        compare(kept[0].display_name, "Sam (home)")
    }

    function test_a_write_into_an_answer_is_lost() {
        make()
        var list = providers()
        var row = list[0]
        try { row.enabled = false } catch (refused) {}
        compare(row.enabled, true, "a write into an item is lost")
        try { row.mine = true } catch (refusedToo) {}
        verify(row.mine === undefined)
        try { list.push({}) } catch (refusedAgain) {}
        compare(list.length, 1)
        sb.fetchProfiles()
        sb.profileListArrives()
        try { sb.profiles[0].display_name = "x" } catch (refusedOnceMore) {}
        compare(sb.profiles[0].display_name, "Sam")
    }

    function test_times_are_texts() {
        make()
        sb.world = sb.sampleWorld({ watching: 1, faults: 1, rules: 1 })
        var playing = sessions()
        compare(typeof playing[0].createdAt, "string")
        verify(/Z$/.test(playing[0].createdAt))
        verify(!(playing[0].createdAt instanceof Date))
        compare(playing[0].endedAt, null, "a null comes as null")
        compare(playing[0].errorCode, null)
        compare(typeof playing[1].endedAt, "string")
        compare(playing[1].state, "failed")
        var rules = read("listAdminDestinationRules", [live.ids.localChannels])
        compare(typeof rules[0].updatedAt, "string")
        // Given by hand, a Date is the test's mistake: the client is never handed one.
        var id = live.listAdminSessions(start)
        var given = sb.world.sessions[0]
        var row = JSON.parse(JSON.stringify(given))
        row.createdAt = new Date()
        verify(!live.answerAdmin(id, [row]))
        live.turn()
        compare(failureOf(id).error.code, "LIVE_CLIENT_CONTRACT_INVALID")
    }

    function test_an_admin_answer_comes_only_on_its_own_number() {
        make()
        var a = live.listAdminProviders(start)
        var b = live.listAdminSessions(start + 1)
        var c = live.browseProviders(start)
        verify(a > 0 && b === a + 1 && c === b + 1, "one counter for every call")
        compare(log.length, 0, "nothing comes until the test says so")
        verify(live.answerAdmin(b))
        compare(log.join("|"), "answered " + b + " adminSessions")
        compare(answerOf(b).generation, start + 1)
        verify(!live.answerAdmin(b), "a number is answered once")
        verify(!live.answerAdmin(c), "a browse request is not an administration request")
        verify(live.answerLatestAdmin("adminProviders"))
        compare(answerOf(a).operation, "adminProviders")
        verify(!live.fail(a, live.unavailable()), "never both for one number")
        var note = live.lastSent("admin")
        compare(note.operation, "adminSessions")
        compare(note.endpoint, "/api/v1/live/admin/sessions")
        compare(note.method, "GET")
        compare(note.wire, true)
    }

    function test_a_failure_comes_one_turn_later() {
        make()
        var id = live.listAdminProviders(start)
        verify(live.failAdmin(id, live.unavailable()))
        compare(log.length, 0, "a failure never comes inside the call that makes it")
        wait(0)
        compare(log.join("|"), "failed " + id + " LIVE_PROVIDER_UNAVAILABLE")
        compare(failureOf(id).endpoint, "/api/v1/live/admin/providers")
        compare(Object.keys(failureOf(id).error).sort().join(","), "code,message,retryable")
        // From the world, a refusal comes a turn later too.
        sb.liveOff = true
        var off = live.listAdminSessions(start)
        verify(!live.answerAdmin(off))
        compare(failureOf(off), null)
        live.turn()
        compare(failureOf(off).error.code, "LIVE_PROVIDER_NOT_FOUND")
    }

    function test_bad_input_fails_one_turn_later_with_the_cpps_words() {
        make()
        var p = live.ids.localChannels
        var cases = [
            { id: live.listAdminDestinationRules("x", start), words: "Live provider id is invalid.", where: "/api/v1/live/admin/providers" },
            { id: live.createAdminDestinationRule("x", 1, draft(), start), words: "Live destination rule is invalid.", where: "/api/v1/live/admin/providers" },
            { id: live.createAdminDestinationRule(p, 0, draft(), start), words: "Live destination rule is invalid.", where: "/api/v1/live/admin/providers" },
            { id: live.createAdminDestinationRule(p, 1, draft({ port: "443" }), start), words: "Live destination rule is invalid.", where: "/api/v1/live/admin/providers" },
            { id: live.createAdminDestinationRule(p, 1, draft({ extra: true }), start), words: "Live destination rule is invalid.", where: "/api/v1/live/admin/providers" },
            { id: live.createAdminDestinationRule(p, 1, draft({ host: " cdn.example.net" }), start), words: "Live destination rule is invalid.", where: "/api/v1/live/admin/providers" },
            { id: live.createAdminDestinationRule(p, 1, draft({ host: "a/b" }), start), words: "Live destination rule is invalid.", where: "/api/v1/live/admin/providers" },
            { id: live.createAdminDestinationRule(p, 1, draft({ path: "/a?b" }), start), words: "Live destination rule is invalid.", where: "/api/v1/live/admin/providers" },
            { id: live.createAdminDestinationRule(p, 1, draft({ path: "live" }), start), words: "Live destination rule is invalid.", where: "/api/v1/live/admin/providers" },
            { id: live.createAdminDestinationRule(p, 1, draft({ port: 70000 }), start), words: "Live destination rule is invalid.", where: "/api/v1/live/admin/providers" },
            { id: live.createAdminDestinationRule(p, 1, draft({ scheme: "http", allowCredentials: true }), start), words: "Live destination rule is invalid.", where: "/api/v1/live/admin/providers" },
            { id: live.createAdminDestinationRule(p, 1, draft({ scheme: "rtmp", allowFetch: false }), start), words: "Live destination rule is invalid.", where: "/api/v1/live/admin/providers" },
            { id: live.createAdminDestinationRule(p, 1, draft({ networkScope: "private_lan", allowClientDisclosure: true }), start), words: "Live destination rule is invalid.", where: "/api/v1/live/admin/providers" },
            { id: live.updateAdminDestinationRule(p, "x", 1, draft(), start), words: "Live destination rule is invalid.", where: "/api/v1/live/admin/providers" },
            { id: live.deleteAdminDestinationRule(p, sb.setupIds.ruleOne, 0, start), words: "Live destination rule identity is invalid.", where: "/api/v1/live/admin/providers" },
            { id: live.disableAdminProvider("x", 1, start), words: "Live provider is invalid.", where: "/api/v1/live/admin/providers" },
            { id: live.disableAdminProvider(p, 0, start), words: "Live provider is invalid.", where: "/api/v1/live/admin/providers" },
            { id: live.setAdminProviderGrant(p, sb.setupIds.kidsProfile, false, true, 1, start), words: "Live provider grant is invalid.", where: "/api/v1/live/admin/providers" },
            { id: live.setAdminProviderGrant(p, "x", true, true, 1, start), words: "Live provider grant is invalid.", where: "/api/v1/live/admin/providers" },
            { id: live.revokeAdminProviderGrant(p, sb.setupIds.kidsProfile, 0, start), words: "Live provider grant identity is invalid.", where: "/api/v1/live/admin/providers" },
            { id: live.terminateAdminSession("x", 1, start), words: "Live session identity is invalid.", where: "/api/v1/live/admin/sessions" },
            { id: live.rotateAdminKey("token-hash", "tok-2", 1, start), words: "Live key rotation is invalid.", where: "/api/v1/live/admin/keys" },
            { id: live.rotateAdminKey("envelope", " env-2", 1, start), words: "Live key rotation is invalid.", where: "/api/v1/live/admin/keys" },
            { id: live.rotateAdminKey("envelope", "env/2", 1, start), words: "Live key rotation is invalid.", where: "/api/v1/live/admin/keys" },
            { id: live.rotateAdminKey("audit", "aud-2", 0, start), words: "Live key rotation is invalid.", where: "/api/v1/live/admin/keys" }
        ]
        compare(log.length, 0, "nothing comes inside the calls")
        for (var i = 0; i < cases.length; ++i) {
            verify(cases[i].id > 0, "a number is returned at once")
            verify(!live.answerAdmin(cases[i].id), "nothing was sent, so nothing is answered")
        }
        compare(live.sentOf("admin").filter(function(one) { return one.wire }).length, 0)
        live.turn()
        for (var c = 0; c < cases.length; ++c) {
            var failure = failureOf(cases[c].id)
            verify(failure !== null, "case " + c)
            compare(failure.error.code, "LIVE_CLIENT_INVALID_REQUEST", "case " + c)
            compare(failure.error.message, cases[c].words, "case " + c)
            compare(failure.error.retryable, false)
            compare(failure.endpoint, cases[c].where, "case " + c)
        }
        // The key's domain with an underscore is the C++'s; the address takes a hyphen.
        var good = live.rotateAdminKey("token_hash", "tok-2", 4, start)
        compare(live.lastSent("admin").endpoint, "/api/v1/live/admin/keys/token-hash/rotate")
        compare(live.lastSent("admin").operation, "keyRotate:token_hash")
        verify(live.isOut(good))
        // Bad input wins over no sign-in; with no sign-in a good call fails as the C++ says.
        sb.forgetSignIn()
        var bad = live.disableAdminProvider("x", 1, start)
        var unsigned = live.listAdminProviders(start)
        live.turn()
        compare(failureOf(bad).error.code, "LIVE_CLIENT_INVALID_REQUEST")
        compare(failureOf(unsigned).error.code, "LIVE_AUTH_REQUIRED")
        compare(failureOf(unsigned).error.message, "Sign in to browse Live content.")
    }

    function test_a_shape_the_client_refuses_is_refused() {
        make()
        var row = sb.adminProviderSample()
        var cases = [
            { call: "listAdminProviders", args: [], data: [Object.assign({}, row, { readiness: "needs_account" })] },
            { call: "listAdminProviders", args: [], data: [Object.assign({}, row, { providerRevision: 0 })] },
            { call: "listAdminProviders", args: [], data: ({ providers: [] }) },
            { call: "getAdminKeyState", args: [], data: { envelopePrimaryKeyId: "env 1", tokenHashPrimaryKeyId: "t", auditPrimaryKeyId: "a", revision: 1 } },
            { call: "disableAdminProvider", args: [live.ids.localChannels, 3],
              data: { operationId: sb.newUuid(), status: "done", revision: 4, providerId: live.ids.localChannels, audit: sb.auditSample() } },
            { call: "disableAdminProvider", args: [live.ids.localChannels, 3],
              data: { operationId: sb.newUuid(), status: "accepted", revision: 4, providerId: live.ids.nightSports, audit: sb.auditSample() } },
            { call: "terminateAdminSession", args: [sb.setupIds.sessionOne, 1],
              data: { status: "completed", revision: 2, sessionId: sb.setupIds.sessionOne, state: "playing", audit: sb.auditSample() } }
        ]
        for (var i = 0; i < cases.length; ++i) {
            var id = live[cases[i].call].apply(live, cases[i].args.concat([start]))
            verify(!live.answerAdmin(id, cases[i].data), "case " + i)
        }
        // A field named like a secret anywhere refuses the whole answer.
        var secret = live.listAdminProviders(start)
        verify(!live.answerAdmin(secret, [Object.assign({}, row, { sourceUrl: "x" })]))
        live.turn()
        compare(answers.length, 0)
        compare(failures.length, cases.length + 1)
        for (var f = 0; f < cases.length; ++f) {
            compare(failures[f].error.code, "LIVE_CLIENT_CONTRACT_INVALID")
            compare(failures[f].error.message, "Live admin response data is invalid.")
            compare(failures[f].error.retryable, false)
        }
        compare(failureOf(secret).error.message, "Live admin response contained sensitive fields.")
    }

    function test_an_unknown_code_comes_as_an_answer_the_client_does_not_understand() {
        make()
        var id = live.disableAdminProvider(live.ids.localChannels, 3, start)
        live.failAdmin(id, live.serverError("LIVE_SOMETHING_NEW", "  Something new.  ", false, { status: 409 }))
        live.turn()
        var error = failureOf(id).error
        compare(Object.keys(error).sort().join(","), "code,message,retryable,serverCode,serverMessage,status")
        compare(error.code, "LIVE_CLIENT_UNKNOWN_ANSWER")
        compare(error.message, "The server answered in a way Elixir doesn't understand.")
        compare(error.retryable, true, "the mark stays as the client sets it, whatever the server said")
        compare(error.status, 409)
        compare(error.serverCode, "LIVE_SOMETHING_NEW")
        compare(error.serverMessage, "Something new.")
        // On apiClient's roads the code arrives as itself.
        sb.updateLiveEgressPolicy("server_default", "", "off", "", false, 0)
        sb.egressPolicyFail("Something new.", undefined, { status: 409, code: "LIVE_SOMETHING_NEW", retryable: false })
        compare(details[0].error.code, "LIVE_SOMETHING_NEW")
        compare(details[0].error.status, 409)
    }

    function test_no_answer_is_the_network_failure() {
        make()
        var a = live.listAdminProviders(start)
        var b = live.listAdminSessions(start)
        var c = live.listAdminSessions(start)
        verify(live.failNoAnswer(a))
        verify(live.failAdmin(b, live.refusedWithStatus(502)))
        verify(live.failAdmin(c, live.refusedWithStatus(302)))
        live.turn()
        compare(failureOf(a).error.code, "LIVE_CLIENT_NETWORK")
        compare(failureOf(a).error.message, "The Live request could not be completed.")
        compare(failureOf(a).error.retryable, true)
        compare(failureOf(b).error.message, "The Live request could not be completed.",
                "a page not in Live's form of 400 and over is never 'failed with HTTP'")
        compare(failureOf(c).error.message, "The Live request failed with HTTP 302.")
    }

    function test_cancel_tells_and_swallows() {
        make()
        var id = live.listAdminProviders(start + 5)
        live.cancel(id)
        compare(log.join("|"), "cancelled " + id)
        verify(!live.answerAdmin(id))
        verify(!live.failAdmin(id, live.noAnswer()))
        var bad = live.disableAdminProvider("x", 1, start)
        live.cancel(bad)
        live.turn()
        compare(failureOf(bad), null, "a refusal not yet told is swallowed by its cancel")
        compare(only("cancelled ").length, 2)
    }

    function test_context_change_cancels_then_tells() {
        make()
        var a = live.listAdminProviders(start)
        var b = live.terminateAdminSession(sb.setupIds.sessionOne, 1, start)
        sb.changeRights(sb.rightsOf("liveAdmin"))
        compare(log[0], "live ending")
        compare(log.slice(1, 3).sort().join("|"), ["cancelled " + a, "cancelled " + b].sort().join("|"))
        compare(log[3], "invalidated")
        verify(!live.answerAdmin(a))
        // A change of profile: the account's ending, the VPN rule emptied, then the session's
        // change: the Live client's ending, the cancels, then the change told. The profiles stay.
        make()
        sb.fetchLiveEgressStatus()
        sb.egressAnswer()
        sb.fetchProfiles()
        sb.profileListArrives()
        log = []
        var c = live.listAdminSessions(start)
        verify(sb.changeProfile(sb.setupIds.kidsProfile))
        var cancelAt = log.indexOf("cancelled " + c)
        verify(log.indexOf("egressChanged") >= 0 && log.indexOf("egressChanged") < cancelAt, log.join("|"))
        compare(log[log.length - 1], "invalidated")
        compare(only("profilesChanged").length, 0, "a change of profile keeps the profiles")
        compare(sb.profiles.length, 2)
        compare(sb.activeProfileId, sb.setupIds.kidsProfile)
        // Another server: everything cancelled and the change told.
        log = []
        var d = live.listAdminSessions(start)
        sb.changeServer("http://192.168.1.30:44301")
        verify(log.indexOf("cancelled " + d) >= 0)
        compare(log[log.length - 1], "invalidated")
    }

    function test_a_generation_below_the_start_is_refused() {
        make()
        compare(live.listAdminProviders(5), 0)
        compare(live.disableAdminProvider(live.ids.localChannels, 3, 0), 0)
        compare(refusals.length, 2)
        compare(live.sentOf("admin").length, 0)
        verify(live.listAdminProviders(start) > 0)
    }

    // ---------------- apiClient's calls ----------------

    function test_the_rule_change_is_checked_inside_the_call() {
        make()
        var ticket = sb.beginRequestTicket()
        sb.updateLiveEgressPolicy("server_default", "x", "off", "", false, 0)
        compare(only("apiFailed").join("|"), "apiFailed /api/v1/live/admin/egress Live egress policy selection is invalid.")
        compare(only("detailed").length, 0, "the check inside the call tells requestFailed alone")
        compare(only("loading").length, 0, "the busy flag is never raised")
        sb.updateLiveEgressPolicy("profile", "", "off", "", false, 0)
        sb.updateLiveEgressPolicy("server_default", "", "require_protected", "warp", true, 0)
        sb.updateLiveEgressPolicy("server_default", "", "off", "warp", false, 0)
        sb.updateLiveEgressPolicy("server_default", "", "prefer_protected", "", true, 0)
        sb.updateLiveEgressPolicy("server_default", "", "sometimes", "", false, 0)
        sb.updateLiveEgressPolicy("server_default", "", "off", "", false, -1)
        sb.endRequestTicket(ticket)
        compare(sb.sentTo("/api/v1/live/admin/egress"), 0)
        compare(only("apiFailed").length, 7)
        wait(0)
        compare(finished.length, 1)
        compare(finished[0].ok, false)
        compare(finished[0].result.requests, 0)
        compare(finished[0].result.failed, 7)
        // Trimmed, a good one is sent.
        sb.updateLiveEgressPolicy(" profile ", " " + sb.setupIds.kidsProfile + " ", "prefer_protected", "warp", true, 0)
        var body = sb.lastRequest("egressPolicy").body
        compare(body.scopeType, "profile")
        compare(body.scopeId, sb.setupIds.kidsProfile)
        compare(body.policyId, "warp")
        compare(body.expectedRevision, 0)
    }

    function test_the_rule_change_drops_its_answer_and_reads_again_in_the_same_ticket() {
        make()
        var ticket = sb.beginRequestTicket()
        sb.updateLiveEgressPolicy("server_default", "", "require_protected", "warp", false, 0)
        sb.endRequestTicket(ticket)
        compare(log.join("|"), "loading true")
        log = []
        sb.egressPolicyAnswer()
        compare(log.join("|"), "loading false|loading true", "busy down, then the C++'s own read raises it again")
        compare(sb.lastRequest("egress").ticket, ticket)
        compare(sb.lastRequest("egress").followUp, true)
        wait(0)
        compare(finished.length, 0, "the ticket waits for its follow-up")
        sb.egressAnswer()
        wait(0)
        compare(finished.length, 1)
        compare(finished[0].result.requests, 2)
        compare(finished[0].ok, true)
        compare(sb.liveEgressStatus.assignments.length, 1)
        compare(sb.liveEgressStatus.assignments[0].mode, "require_protected")
        compare(sb.liveEgressStatus.assignments[0].revision, 1)
        // The answer itself is dropped: a shape that is no object is the C++'s own refusal.
        sb.updateLiveEgressPolicy("server_default", "", "off", "", false, 1)
        log = []
        sb.egressPolicyAnswer("saved")
        compare(log.join("|"), "loading false|apiFailed /api/v1/live/admin/egress Live egress policy response was invalid.")
    }

    function test_the_ticket_carries_no_code_and_detailed_comes_first() {
        make()
        var ticket = sb.beginRequestTicket()
        sb.updateLiveEgressPolicy("server_default", "", "off", "", false, 3)
        sb.endRequestTicket(ticket)
        log = []
        sb.egressPolicyAnswer()
        compare(log.join("|"), "loading false|detailed /api/v1/live/admin/egress|apiFailed /api/v1/live/admin/egress "
                + "The Live egress policy changed. Refresh and retry.", "a stale number: the busy flag, the detail, then the words")
        compare(details[0].error.code, "LIVE_SESSION_CONFLICT")
        compare(details[0].error.status, 409)
        compare(details[0].error.retryable, true)
        wait(0)
        compare(finished.length, 1)
        compare(finished[0].ok, false)
        compare(JSON.stringify(finished[0].result.failures[0]), JSON.stringify({ endpoint: "/api/v1/live/admin/egress",
                message: "The Live egress policy changed. Refresh and retry.", followUp: false }))
    }

    function test_profiles_are_told_at_every_answer_and_kept_at_a_profile_change() {
        make()
        var ticket = sb.beginRequestTicket()
        sb.fetchProfiles()
        sb.endRequestTicket(ticket)
        compare(sb.sentTo("/api/v1/profiles"), 1)
        sb.profileListArrives()
        compare(log.join("|"), "profilesChanged 2|profilesReceived 2")
        compare(sb.profiles[0].display_name, "Sam")
        compare(sb.profiles[0].role, "owner")
        compare(sb.profiles[1].display_name, "Kids")
        compare(sb.profiles[1].profile_type, "managed")
        compare(sb.profiles[1].role, "viewer")
        verify(sb.profiles[0].user === undefined, "only the server's own keys")
        sb.fetchProfiles()
        log = []
        sb.profileListArrives()
        compare(log.join("|"), "profilesChanged 2|profilesReceived 2", "told again with the same list")
        // A wrong shape: requestFailed alone.
        sb.fetchProfiles()
        log = []
        sb.profileListArrives({ profiles: "no" })
        compare(log.join("|"), "apiFailed /api/v1/profiles Unexpected profiles response.")
        sb.fetchProfiles()
        log = []
        sb.profilesFail("Server error.", undefined, { status: 500 })
        compare(log.join("|"), "detailed /api/v1/profiles|apiFailed /api/v1/profiles Server error.")
        // An admin is listed with their own profile and the managed ones.
        sb.person("liveAdmin")
        sb.fetchProfiles()
        sb.profileListArrives()
        compare(sb.profiles.length, 2)
        compare(sb.profiles[0].display_name, "Riley")
        compare(sb.profiles[0].role, "admin")
    }

    function test_turning_on_reads_twice_in_the_same_ticket() {
        make()
        sb.world = sb.sampleWorld({ copyOff: true })
        var ticket = sb.beginRequestTicket()
        sb.setExtensionInstanceEnabled(live.ids.localChannelsInstance, true)
        sb.endRequestTicket(ticket)
        compare(sb.lastRequest("instanceEnabled").path, "/api/v1/extensions/instances/" + live.ids.localChannelsInstance)
        compare(sb.lastRequest("instanceEnabled").body.enabled, true)
        sb.instanceEnabledAnswers()
        compare(sb.lastRequest("instances").ticket, ticket)
        compare(sb.lastRequest("instances").followUp, true)
        compare(sb.lastRequest("preferences").ticket, ticket)
        compare(sb.lastRequest("preferences").followUp, true)
        sb.instancesArrive([])
        wait(0)
        compare(finished.length, 0, "the ticket waits for both reads")
        sb.preferencesFail("Server error.", undefined, { status: 500 })
        wait(0)
        compare(finished.length, 1)
        compare(finished[0].result.failures[0].followUp, true, "a failure of a read after it is a follow-up")
        // An empty id is refused inside the call.
        log = []
        sb.setExtensionInstanceEnabled(" ", true)
        compare(log.join("|"), "apiFailed /api/v1/extensions/instances/:id Instance id is required.")
        // A copy that lacks its key: the server's refusal, not in Live's form.
        sb.world = sb.sampleWorld({ copyOff: true, missingKey: true })
        sb.setExtensionInstanceEnabled(live.ids.localChannelsInstance, true)
        sb.instanceEnabledAnswers()
        compare(details[details.length - 1].error.code, "bad_request")
        compare(details[details.length - 1].error.status, 400)
        compare(details[details.length - 1].endpoint, "/api/v1/extensions/instances/" + live.ids.localChannelsInstance)
    }

    function test_turning_on_is_the_owners_only() {
        make()
        sb.world = sb.sampleWorld({ copyOff: true })
        sb.person("liveAdmin")
        sb.setExtensionInstanceEnabled(live.ids.localChannelsInstance, true)
        sb.instanceEnabledAnswers()
        compare(details[0].error.code, "owner_only")
        compare(details[0].error.status, 403)
        compare(only("apiFailed")[0], "apiFailed /api/v1/extensions/instances/" + live.ids.localChannelsInstance
                + " Only the person who runs this server can do that.")
        compare(sb.lastRequest("instances"), null, "nothing is read after a refusal")
        sb.person("owner")
        sb.forget()
        compare(providerRow(providers(), live.ids.localChannels).readiness, "disabled", "nothing changed")
    }

    function test_changes_have_effects_on_the_next_read() {
        make()
        sb.world = sb.sampleWorld({ twoAddOns: true, watching: 2, rules: 1 })
        var p = live.ids.localChannels
        // Turning off: the copy off, the number moved, its playbacks failed, both lists say so.
        var before = providerRow(providers(), p)
        var off = live.disableAdminProvider(p, before.providerRevision, start)
        verify(live.answerAdmin(off))
        compare(answerOf(off).data.revision, before.providerRevision + 1)
        var after = providerRow(providers(), p)
        compare(after.enabled, false)
        compare(after.readiness, "disabled")
        compare(after.disabledReason, "instance_disabled")
        compare(after.providerRevision, before.providerRevision + 1)
        compare(after.activeSessions, 0)
        var played = sessions()
        compare(played[0].state, "failed")
        compare(played[0].errorCode, "LIVE_PROVIDER_UNAVAILABLE")
        var browse = live.browseProviders(start)
        verify(live.answerWorld(browse))
        compare(answerOf(browse).data.providers[0].readiness, "disabled")
        compare(answerOf(browse).data.providers[0].disabledReason, "instance_disabled")
        // Turned on through apiClient: ready again in both lists.
        sb.setExtensionInstanceEnabled(live.ids.localChannelsInstance, true)
        sb.instanceEnabledAnswers()
        compare(providerRow(providers(), p).readiness, "ready")
        var again = live.browseProviders(start)
        live.answerWorld(again)
        compare(answerOf(again).data.providers[0].readiness, "ready")
        // A grant: nothing changed keeps the number (Kids, watching, may watch already); a
        // narrowing moves it and fails the managed profile's playbacks of that add-on.
        sb.world = sb.sampleWorld({ watching: 2 })
        var g0 = providerRow(providers(), p).grantRevision
        var same = live.setAdminProviderGrant(p, sb.setupIds.kidsProfile, true, true, g0, start)
        live.answerAdmin(same)
        compare(answerOf(same).data.revision, g0, "nothing changed: the same number")
        compare(answerOf(same).data.canPlay, true)
        var narrow = live.setAdminProviderGrant(p, sb.setupIds.kidsProfile, true, false, g0, start)
        live.answerAdmin(narrow)
        compare(answerOf(narrow).data.revision, g0 + 1)
        compare(answerOf(narrow).data.canPlay, false)
        var afterNarrow = sessions()
        compare(sessionRow(afterNarrow, sb.setupIds.sessionOne).state, "failed", "the managed profile's playback")
        compare(sessionRow(afterNarrow, sb.setupIds.sessionOne).errorCode, "LIVE_PROVIDER_GRANT_REVOKED")
        compare(sessionRow(afterNarrow, sb.setupIds.sessionTwo).state, "playing", "the owner's own may always watch")
        var widen = live.setAdminProviderGrant(p, sb.setupIds.kidsProfile, true, true, g0 + 1, start)
        live.answerAdmin(widen)
        compare(answerOf(widen).data.revision, g0 + 2)
        compare(answerOf(widen).data.canPlay, true)
        var revoke = live.revokeAdminProviderGrant(p, sb.setupIds.kidsProfile, g0 + 2, start)
        live.answerAdmin(revoke)
        compare(answerOf(revoke).data.canBrowse, false)
        compare(answerOf(revoke).data.revision, g0 + 3)
        // A stop: the row gone, the count down.
        var row = sessionRow(sessions(), sb.setupIds.sessionTwo)
        var stop = live.terminateAdminSession(row.sessionId, row.revision, start)
        live.answerAdmin(stop)
        compare(answerOf(stop).data.state, "ended")
        compare(sessionRow(sessions(), sb.setupIds.sessionTwo), null)
        compare(providerRow(providers(), p).activeSessions, 0)
        // A stop of a failed playback is answered, and it stays failed.
        var failed = sessionRow(sessions(), sb.setupIds.sessionOne)
        var stopFailed = live.terminateAdminSession(failed.sessionId, failed.revision, start)
        verify(live.answerAdmin(stopFailed))
        compare(sessionRow(sessions(), sb.setupIds.sessionOne).state, "failed")
        // Addresses: added moves the add-on's number; changed or removed moves both and fails
        // the add-on's playbacks.
        sb.world = sb.sampleWorld({ watching: 1 })
        var r0 = providerRow(providers(), p).providerRevision
        var add = live.createAdminDestinationRule(p, r0, draft(), start)
        live.answerAdmin(add)
        compare(answerOf(add).data.revision, 1)
        compare(answerOf(add).data.rule.host, "cdn.example.net", "echoed as sent")
        compare(providerRow(providers(), p).providerRevision, r0 + 1)
        compare(sessions()[0].state, "playing", "adding ends nothing")
        var ruleId = answerOf(add).data.ruleId
        var edit = live.updateAdminDestinationRule(p, ruleId, 1, draft({ host: "cdn2.example.net" }), start)
        live.answerAdmin(edit)
        compare(answerOf(edit).data.revision, 2)
        compare(providerRow(providers(), p).providerRevision, r0 + 2)
        compare(sessions()[0].state, "failed")
        compare(sessions()[0].errorCode, "LIVE_DESTINATION_POLICY_CHANGED")
        var remove = live.deleteAdminDestinationRule(p, ruleId, 2, start)
        live.answerAdmin(remove)
        compare(answerOf(remove).data.deleted, true)
        compare(answerOf(remove).data.rule, null)
        compare(read("listAdminDestinationRules", [p]).length, 0)
        // Keys: the name in use; the number moves only when it changed; the sign-in links' key
        // stops what the server delivers itself and counts it.
        sb.world = sb.sampleWorld({ watching: 2, relayed: true })
        var keys = read("getAdminKeyState")
        var kept = live.rotateAdminKey("envelope", keys.envelopePrimaryKeyId, keys.revision, start)
        live.answerAdmin(kept)
        compare(answerOf(kept).data.revision, keys.revision)
        compare(answerOf(kept).data.previousPrimaryKeyId, keys.envelopePrimaryKeyId)
        var links = live.rotateAdminKey("token_hash", "tok-2", keys.revision, start)
        live.answerAdmin(links)
        compare(answerOf(links).data.revision, keys.revision + 1)
        compare(answerOf(links).data.terminatedSessions, 2)
        compare(read("getAdminKeyState").tokenHashPrimaryKeyId, "tok-2")
        compare(sessions()[0].errorCode, "LIVE_TOKEN_KEY_ROTATED")
        // The VPN rule: a row saved, and read again.
        sb.updateLiveEgressPolicy("profile", sb.setupIds.kidsProfile, "require_protected", "warp", false, 0)
        sb.egressPolicyAnswer()
        sb.egressAnswer()
        compare(sb.liveEgressStatus.assignments[0].scopeKey, sb.setupIds.kidsProfile)
        // With effects off the world answers and stays as it was.
        sb.effects = false
        var still = providerRow(providers(), p)
        var noEffect = live.disableAdminProvider(p, still.providerRevision, start)
        live.answerAdmin(noEffect)
        compare(providerRow(providers(), p).enabled, true)
    }

    // A real server has no playback of a managed profile without that profile's right to watch
    // the add-on: wherever the sample shows Kids watching, Kids may watch it, so a narrowing is a
    // narrowing from the start and "may watch" changes nothing. Without Kids watching, no right.
    function test_kids_may_watch_wherever_the_sample_shows_kids_watching() {
        make()
        var p = live.ids.localChannels
        var kids = sb.setupIds.kidsProfile
        var shapes = [{ watching: 1 }, { watching: 2 }, { watching: 3, relayed: true }, { twoAddOns: true, watching: 1, faults: 1 }]
        for (var i = 0; i < shapes.length; ++i) {
            sb.world = sb.sampleWorld(shapes[i])
            var granted = (sb.world.grants[p] || {})[kids]
            verify(granted !== undefined, "Kids may watch in " + JSON.stringify(shapes[i]))
            compare(granted.canBrowse, true)
            compare(granted.canPlay, true)
            var g0 = providerRow(providers(), p).grantRevision
            var same = live.setAdminProviderGrant(p, kids, true, true, g0, start)
            verify(live.answerAdmin(same))
            compare(answerOf(same).data.revision, g0, "may watch already: nothing changed")
            var narrow = live.setAdminProviderGrant(p, kids, true, false, g0, start)
            verify(live.answerAdmin(narrow))
            compare(answerOf(narrow).data.revision, g0 + 1)
            compare(sessionRow(sessions(), sb.setupIds.sessionOne).state, "failed", "the narrowing ends Kids' playback")
            compare(sessionRow(sessions(), sb.setupIds.sessionOne).errorCode, "LIVE_PROVIDER_GRANT_REVOKED")
        }
        var still = [{}, { rules: 1 }, { copyOff: true }]
        for (var j = 0; j < still.length; ++j) {
            sb.world = sb.sampleWorld(still[j])
            compare((sb.world.grants[p] || {})[kids], undefined, "nobody watching: no right given")
        }
    }

    function test_a_heartbeat_moves_a_playbacks_number() {
        make()
        sb.world = sb.sampleWorld({ watching: 1, faults: 1 })
        var before = sessions()
        live.beat()
        var after = sessions()
        compare(sessionRow(after, before[0].sessionId).revision, before[0].revision + 1)
        compare(sessionRow(after, before[1].sessionId).revision, before[1].revision, "a failed playback beats no more")
    }

    function test_a_stale_number_is_refused() {
        make()
        sb.world = sb.sampleWorld({ watching: 1, rules: 1 })
        var p = live.ids.localChannels
        var row = sessions()[0]
        live.beat()
        var stop = live.terminateAdminSession(row.sessionId, row.revision, start)
        verify(!live.answerAdmin(stop))
        var provider = providerRow(providers(), p)
        var off = live.disableAdminProvider(p, provider.providerRevision - 1, start)
        live.answerAdmin(off)
        var grant = live.setAdminProviderGrant(p, sb.setupIds.kidsProfile, true, true, provider.grantRevision + 1, start)
        live.answerAdmin(grant)
        var rule = read("listAdminDestinationRules", [p])[0]
        var edit = live.updateAdminDestinationRule(p, rule.ruleId, rule.revision + 1, draft(), start)
        live.answerAdmin(edit)
        var key = live.rotateAdminKey("audit", "aud-2", 99, start)
        live.answerAdmin(key)
        live.turn()
        var each = [stop, off, grant, edit, key]
        for (var i = 0; i < each.length; ++i) {
            compare(failureOf(each[i]).error.code, "LIVE_REVISION_CONFLICT", "case " + i)
            compare(failureOf(each[i]).error.retryable, false)
        }
        compare(failureOf(stop).error.message, "The Live session administrative revision changed.")
        compare(failureOf(key).error.message, "The Live key configuration revision changed.")
        // A key the server does not hold.
        var unknownKey = live.rotateAdminKey("audit", "aud-9", read("getAdminKeyState").revision, start)
        live.answerAdmin(unknownKey)
        live.turn()
        compare(failureOf(unknownKey).error.code, "LIVE_KEY_NOT_CONFIGURED")
        // The VPN rule: 0 for a scope with no row, the row's number otherwise.
        sb.updateLiveEgressPolicy("server_default", "", "off", "", false, 1)
        sb.egressPolicyAnswer()
        compare(details[details.length - 1].error.code, "LIVE_SESSION_CONFLICT")
    }

    function test_the_server_refuses_by_person() {
        make()
        var p = live.ids.localChannels
        function refusal(kind, call, args) {
            sb.person(kind)
            var id = live[call].apply(live, args.concat([start]))
            live.answerAdmin(id)
            live.turn()
            var failure = failureOf(id)
            return failure === null ? "answered" : failure.error.code + " " + failure.error.message
        }
        var administer = "LIVE_CAPABILITY_REQUIRED The active profile cannot administer Live providers."
        var disable = "LIVE_CAPABILITY_REQUIRED The active profile cannot disable Live providers."
        var sharing = "LIVE_CAPABILITY_REQUIRED The active profile cannot manage Live provider sharing."
        var keys = "LIVE_CAPABILITY_REQUIRED The active profile cannot rotate Live cryptographic keys."
        var owner = "LIVE_CAPABILITY_REQUIRED Only an authorized home owner may manage Live destination rules."
        compare(refusal("liveAdmin", "listAdminProviders", []), "answered")
        compare(refusal("liveAdmin", "getAdminKeyState", []), keys)
        compare(refusal("liveAdmin", "listAdminDestinationRules", [p]), owner)
        compare(refusal("liveOnly", "listAdminSessions", []), "answered")
        compare(refusal("liveOnly", "disableAdminProvider", [p, 3]), disable)
        compare(refusal("liveOnly", "setAdminProviderGrant", [p, sb.setupIds.kidsProfile, true, true, 2]), sharing)
        compare(refusal("admin", "listAdminProviders", []), administer)
        compare(refusal("admin", "setAdminProviderGrant", [p, sb.setupIds.kidsProfile, true, true, 2]), "answered",
                "the server lets an admin change who can watch, with the number")
        compare(refusal("secretsOnly", "getAdminKeyState", []), "answered")
        compare(refusal("secretsOnly", "listAdminSessions", []), administer)
        compare(refusal("viewer", "terminateAdminSession", [sb.setupIds.sessionOne, 1]), administer)
        compare(refusal("viewer", "rotateAdminKey", ["audit", "aud-2", 4]), keys)
        // The VPN rule is the owner's.
        sb.person("liveAdmin")
        sb.fetchLiveEgressStatus()
        sb.egressAnswer()
        compare(details[details.length - 1].error.status, 403)
        compare(details[details.length - 1].error.message, "Only an authorized home owner may manage Live destination rules.")
        // Only persons a real server can make: a viewer can never be given the Live right.
        verify(!sb.person("member"))
        verify(refusals.length > 0)
    }

    function test_live_off_answers_not_found_before_rights() {
        make()
        sb.liveOff = true
        sb.person("viewer")
        var id = live.listAdminProviders(start)
        live.answerAdmin(id)
        sb.fetchLiveEgressStatus()
        sb.egressAnswer()
        live.turn()
        compare(failureOf(id).error.code, "LIVE_PROVIDER_NOT_FOUND")
        compare(failureOf(id).error.message, "The Live resource was not found.")
        compare(details[0].error.code, "LIVE_PROVIDER_NOT_FOUND")
        compare(details[0].error.status, 404)
        // Live on with its lists off: the watching pages' list refused, the administration
        // answered.
        make()
        sb.listsOff = true
        var browse = live.browseProviders(start)
        var admin = live.listAdminProviders(start)
        live.answerWorld(browse)
        live.answerAdmin(admin)
        live.turn()
        compare(failureOf(browse).error.code, "LIVE_PROVIDER_NOT_FOUND")
        verify(answerOf(admin) !== null)
    }

    // A server out of reach answers no read from the world: each fails as no answer, on its own
    // road; an answer the test gives itself still comes.
    function test_an_unreachable_server_answers_no_read() {
        make()
        sb.unreachable = true
        var browse = live.browseProviders(start)
        var admin = live.listAdminProviders(start)
        var given = live.listAdminProviders(start)
        live.answerWorld(browse)
        verify(!live.answerAdmin(admin))
        verify(live.answerAdmin(given, []), "an answer the test gives still comes")
        sb.fetchLiveEgressStatus()
        sb.egressAnswer()
        sb.fetchProfiles()
        sb.profileListArrives()
        live.turn()
        sb.turn()
        compare(failureOf(browse).error.code, "LIVE_CLIENT_NETWORK")
        compare(failureOf(admin).error.code, "LIVE_CLIENT_NETWORK")
        compare(failureOf(admin).error.message, "The Live request could not be completed.")
        compare(only("egressChanged"), [], "no status read")
        compare(only("profilesReceived"), [], "no profiles read")
        compare(details.filter(function(one) { return one.endpoint === "/api/v1/live/admin/egress" })
                       .map(function(one) { return one.error.code === undefined && one.error.status === undefined }), [true],
                "the status's read fails with no status and no code")
        compare(only("apiFailed /api/v1/profiles").length, 1)
        sb.unreachable = false
        var again = live.browseProviders(start)
        verify(live.answerWorld(again), "answered again once the server is back")
    }

    function test_signing_out_empties_profiles_and_a_profile_change_does_not() {
        make()
        sb.fetchProfiles()
        sb.profileListArrives()
        sb.fetchLiveEgressStatus()
        sb.egressAnswer()
        var a = live.listAdminProviders(start)
        log = []
        sb.signOut()
        compare(sb.profiles.length, 0)
        compare(only("profilesChanged").join("|"), "profilesChanged 0", "told once, when it held something")
        verify(log.indexOf("egressChanged") < log.indexOf("profilesChanged 0"))
        verify(log.indexOf("cancelled " + a) >= 0)
        // As clearAuthenticationState: the sign-in, then the session (the Live client's change of
        // context), and the profiles last.
        verify(log.indexOf("invalidated") >= 0 && log.indexOf("invalidated") < log.indexOf("profilesChanged 0"), log.join("|"))
        compare(log[log.length - 1], "profilesChanged 0")
        // Nothing held: nothing told.
        make()
        sb.signOut()
        compare(only("profilesChanged").length, 0)
        // A change of server empties them as well.
        make()
        sb.fetchProfiles()
        sb.profileListArrives()
        log = []
        sb.changeServer("http://192.168.1.30:44301")
        compare(sb.profiles.length, 0)
        compare(only("profilesChanged").length, 1)
    }

    // The C++'s fail() in enqueue and dispatch ends a request inside the call that sends it:
    // the end is told with the number before the call returns it, and nothing reaches the server.
    function test_an_end_told_inside_the_call() {
        make()
        var told = []
        live.requestFailed.connect(function(id) { told.push("failed " + id) })
        live.requestCancelled.connect(function(id) { told.push("cancelled " + id) })
        live.refuseInsideCall(undefined, ["providerDisable"], 1)
        var other = live.listAdminProviders(start)
        compare(told.length, 0, "another operation is not touched")
        var id = live.disableAdminProvider(live.ids.localChannels, 3, start)
        verify(id > 0, "the number is still given")
        compare(told, ["failed " + id], "told inside the call")
        compare(failureOf(id).error.code, "LIVE_CLIENT_AUTH_QUEUE_FULL")
        compare(failureOf(id).error.message, "Too many Live requests are waiting for authentication.")
        compare(failureOf(id).error.retryable, true)
        compare(failureOf(id).generation, start)
        verify(!live.isOut(id))
        verify(!live.answerAdmin(id), "never answered after")
        verify(!live.failAdmin(id, live.noAnswer()))
        compare(live.lastSent("admin").wire, false, "nothing sent")
        compare(live.insideCall, null, "the switch was for one call")
        var again = live.disableAdminProvider(live.ids.localChannels, 3, start)
        compare(told.length, 1, "the next call goes as usual")
        verify(live.isOut(again) && live.isOut(other))
        // A cancel told inside the call, for every operation until switched off; any error given.
        live.cancelInsideCall()
        var read = live.listAdminSessions(start)
        compare(told[told.length - 1], "cancelled " + read)
        live.refuseInsideCall({ code: "LIVE_CLIENT_BASE_URL_INVALID", message: "The server URL is invalid.", retryable: false })
        var key = live.getAdminKeyState(start)
        compare(failureOf(key).error.code, "LIVE_CLIENT_BASE_URL_INVALID")
        var two = live.getAdminKeyState(start)
        compare(failureOf(two).error.code, "LIVE_CLIENT_BASE_URL_INVALID", "until switched off")
        live.insideCallOff()
        var three = live.getAdminKeyState(start)
        verify(live.isOut(three))
        // Bad input and no sign-in still fail a turn later, as before.
        live.refuseInsideCall()
        var bad = live.disableAdminProvider("x", 1, start)
        compare(failureOf(bad), null)
        live.turn()
        compare(failureOf(bad).error.code, "LIVE_CLIENT_INVALID_REQUEST")
    }

    // A change of profile in two halves, as the C++ plays it: selectProfile cancels apiClient's
    // requests and empties the VPN rule's status at once; the Live client's context changes only
    // when the new session arrives.
    function test_a_change_of_profile_in_two_halves() {
        make()
        sb.fetchLiveEgressStatus()
        sb.egressAnswer()
        sb.fetchProfiles()
        sb.profileListArrives()
        var a = live.listAdminSessions(start)
        var ticket = sb.beginRequestTicket()
        sb.fetchProfiles()
        sb.endRequestTicket(ticket)
        log = []
        verify(sb.beginProfileChange(sb.setupIds.kidsProfile))
        verify(log.indexOf("egressChanged") >= 0, "the status emptied at once: " + log.join("|"))
        compare(only("cancelled ").length, 0, "the Live client's requests go on")
        compare(only("invalidated").length, 0)
        verify(live.isOut(a))
        compare(sb.activeProfileId, sb.setupIds.ownerProfile, "the session is the old one")
        wait(0)
        verify(finished.length > 0 && finished[finished.length - 1].ticket === ticket, "the profiles read's ticket ends")
        compare(finished[finished.length - 1].result.cancelled, true, "cancelled")
        verify(live.answerAdmin(a), "a Live answer still comes in the window")
        var b = live.listAdminSessions(start)
        verify(sb.profileChangeArrives())
        compare(sb.activeProfileId, sb.setupIds.kidsProfile)
        verify(log.indexOf("cancelled " + b) >= 0)
        compare(log[log.length - 1], "invalidated")
        verify(!sb.profileChangeArrives(), "once")
    }

    // What a server may say that the sample did not give: an add-on it does not trust (the
    // administration list does not look at trust; the watching pages' list calls it off), one
    // still starting, and its own default for everyone stronger than the row saved for everyone.
    function test_the_world_holds_trust_starting_and_the_servers_own_default() {
        make()
        sb.world = sb.sampleWorld({ untrusted: true })
        var admin = providerRow(providers(), live.ids.localChannels)
        compare([admin.readiness, admin.disabledReason], ["ready", null])
        var browsed = sb.worldBrowseProviders().providers[0]
        compare([browsed.readiness, browsed.disabledReason], ["disabled", "provider_untrusted"])
        sb.world = sb.sampleWorld({ starting: true })
        admin = providerRow(providers(), live.ids.localChannels)
        compare([admin.readiness, admin.disabledReason], ["unavailable", "driver_not_ready"])
        compare(refusals, [], "answers the client takes")
        sb.world = sb.sampleWorld({ serverAsks: "require_protected", everyone: "off" })
        compare(sb.world.egress.defaultPolicy, { mode: "require_protected", policyId: "warp", allowFallback: false })
        compare(sb.world.egress.assignments.length, 1)
        var row = sb.world.egress.assignments[0]
        compare([row.scopeType, row.scopeKey, row.mode, row.policyId, row.allowFallback, row.revision],
                ["server_default", "server", "off", null, false, 1])
        sb.world = sb.sampleWorld({ serverAsks: "off" })
        compare(sb.world.egress.defaultPolicy, { mode: "off", policyId: null, allowFallback: false })
        sb.world = sb.sampleWorld({})
        compare(sb.world.egress.defaultPolicy, { mode: "prefer_protected", policyId: "warp", allowFallback: true }, "as before")
        compare(sb.world.egress.assignments.length, 0)
    }
}
