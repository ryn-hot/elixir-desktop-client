import QtQuick
import QtTest
import "support" as Support

// The stand-in for the Live client of the Live TV pages' tests (support/LiveBrowseStandIn.qml)
// and the small client that reads Live's network settings (support/LiveAccountClient.qml), held
// to the ways of the real C++ their heads list: each test pins one, so that a stand-in made kinder
// later fails here by itself.
TestCase {
    id: testCase
    name: "LiveBrowseStandIn"

    Component { id: liveMaker; Support.LiveBrowseStandIn {} }
    Component { id: accountMaker; Support.LiveAccountClient {} }

    readonly property double start: 1099511627776
    readonly property string keyPattern: "^[A-Za-z0-9._~-]{16,2048}$"
    property var live: null
    property var account: null
    property var log: []
    property var answers: []
    property var failures: []
    property var refusals: []

    function make(withAccount) {
        live = createTemporaryObject(liveMaker, testCase)
        account = null
        log = []
        answers = []
        failures = []
        refusals = []
        live.failWith = function(message) { testCase.refusals.push(message) }
        // "follow": the client follows the account's sign-in and context, as the real one does.
        if (withAccount === true || withAccount === "follow") {
            account = createTemporaryObject(accountMaker, testCase)
        }
        if (withAccount === "follow") {
            live.account = account
        }
        live.browseAnswered.connect(function(id, generation, kind, data) {
            testCase.log.push("answered " + id)
            testCase.answers.push({ id: id, generation: generation, kind: kind, data: data })
        })
        live.requestFailed.connect(function(id, generation, endpoint, error) {
            testCase.log.push("failed " + id + " " + error.code)
            testCase.failures.push({ id: id, generation: generation, endpoint: endpoint, error: error })
        })
        live.requestCancelled.connect(function(id, generation) { testCase.log.push("cancelled " + id + " " + generation) })
        live.authContextInvalidated.connect(function() { testCase.log.push("invalidated") })
        live.signInEnding.connect(function() { testCase.log.push("signInEnding") })
    }
    function cleanup() {
        live = null
        account = null
    }
    function only(prefix) {
        return log.filter(function(one) { return one.indexOf(prefix) === 0 })
    }
    function failureOf(id) {
        for (var i = 0; i < failures.length; ++i) {
            if (failures[i].id === id) {
                return failures[i]
            }
        }
        return null
    }
    function answerOf(id) {
        for (var i = 0; i < answers.length; ++i) {
            if (answers[i].id === id) {
                return answers[i]
            }
        }
        return null
    }
    function sportsPage() {
        var id = live.browseCatalogItems(live.ids.localChannels, "sports", ({}), "", 40, start)
        live.answer(id, live.samplePage("sports"))
        return answerOf(id).data
    }

    // ---------------- the samples ----------------

    function test_the_samples() {
        make()
        live.now = Date.UTC(2026, 11, 2, 18, 0, 0)
        var providers = live.sampleProviders().providers
        compare(providers.length, 1)
        compare(providers[0].providerId, live.ids.localChannels)
        compare(providers[0].name, "Local Channels")
        compare(providers[0].readiness, "ready")
        compare(providers[0].accountState, "not_required")
        compare(providers[0].disabledReason, "")
        var two = live.sampleTwoProviders().providers
        compare(two.length, 2)
        compare(two[1].providerId, live.ids.nightSports)
        compare(two[1].readiness, "needs_account")
        compare(two[1].disabledReason, "account_required")
        var catalogs = live.sampleCatalogs()
        compare(catalogs.catalogs.map(function(one) { return one.catalogId }).join(","), "sports,news,movies")
        compare(catalogs.catalogs[0].filters.map(function(one) { return one.id + ":" + one.type }).join(","),
                "sport:single_select,live_now:toggle")
        compare(live.sampleCatalogsPartial().errors[0].code, "LIVE_PROVIDER_TIMEOUT")
        var withAccount = live.sampleCatalogsNeedingAccount()
        compare(withAccount.partial, true)
        compare(withAccount.errors[0].code, "LIVE_ACCOUNT_REQUIRED")
        compare(withAccount.errors[0].providerId, live.ids.nightSports)
        var sports = live.samplePage("sports")
        compare(sports.items.map(function(one) { return one.status }).join(","), "live,live,scheduled,ended")
        compare(sports.items[0].title, "Harbor City FC vs Northgate United")
        compare(sports.items[0].startsAt, live.now - 2100 * 1000, "times count from the stand-in's now")
        compare(sports.cursor, "")
        compare(live.samplePage("sports", { liveNow: true }).items.length, 2)
        compare(live.samplePage("news").items.length, 2)
        compare(live.samplePage("movies").items.length, 2)
        var longPage = live.sampleLongPage("sports", 0, 40, "more-1")
        compare(longPage.items.length, 40)
        compare(longPage.cursor, "more-1")
        compare(longPage.items[39].title, "Match 40")
        var item = live.sampleItem("Evening Bulletin")
        compare(item.item.status, "live")
        compare(item.streams.length, 2)
        compare(item.streams[0].label, "Main feed")
        compare(live.sampleItem("The Weather Hour").streams.length, 0)
        compare(live.sampleItem(sports.items[3].itemKey).item.title, "City Marathon Highlights")
        // Each call gives fresh plain data a test may change.
        var mine = live.samplePage("sports")
        mine.items.push({})
        verify(Array.isArray(mine.items))
        compare(live.samplePage("sports").items.length, 4)
    }

    // ---------------- the four measured facts ----------------

    function test_lists_are_not_arrays() {
        make()
        var id = live.browseCatalogs(start)
        live.answer(id, live.sampleCatalogs())
        var data = answerOf(id).data
        verify(!Array.isArray(data.catalogs), "a list in an answer is not a JavaScript array")
        verify(data.catalogs instanceof Array)
        compare(data.catalogs.length, 3)
        verify(!Array.isArray(data.catalogs[0].filters), "nor a list inside an item")
        verify(!Array.isArray(data.catalogs[0].filters[0].options))
        verify(!Array.isArray(data.errors))
        verify(Array.isArray(data.catalogs.slice()))
        verify(Array.isArray(data.catalogs.map(function(one) { return one.catalogId })))
        compare([].concat(data.catalogs).length, 3)
        compare(JSON.parse(JSON.stringify(data.catalogs)).length, 3)
        var page = sportsPage()
        verify(!Array.isArray(page.items))
        verify(!Array.isArray(page.items[0].badges))
        verify(!Array.isArray(page.items[0].facts))
        var item = live.browseItem(live.ids.localChannels, page.items[0].itemKey, start)
        live.answer(item, live.sampleItem("Harbor City FC vs Northgate United"))
        verify(!Array.isArray(answerOf(item).data.streams))
        compare(answerOf(item).data.streams.length, 2)
    }

    function test_each_read_is_a_fresh_object() {
        make()
        var page = sportsPage()
        verify(page.items !== page.items, "a list read twice is two objects")
        verify(page.items[0] !== page.items[0], "an item cannot be found again by identity")
        compare(page.items[0].itemKey, page.items[0].itemKey)
        verify(page.items[0].facts[0] !== page.items[0].facts[0])
        verify(page.items[0].startsAt !== page.items[0].startsAt, "a time read twice is two dates")
        compare(page.items[0].startsAt.getTime(), page.items[0].startsAt.getTime())
    }

    function test_a_write_is_lost() {
        make()
        var page = sportsPage()
        var item = page.items[0]
        try { item.title = "Changed" } catch (refused) {}
        compare(item.title, "Harbor City FC vs Northgate United", "a write into an item is lost")
        try { item.mine = true } catch (refusedToo) {}
        verify(item.mine === undefined)
        var list = page.items
        try { list.push({ title: "more" }) } catch (refusedAgain) {}
        compare(list.length, 4, "a push does not make the list longer")
        try { page.stale = true } catch (refusedOnceMore) {}
        compare(page.stale, false)
        var when = item.startsAt
        var was = when.getTime()
        when.setTime(0)
        compare(item.startsAt.getTime(), was, "changing a date that was read changes nothing in the answer")
    }

    function test_times_are_dates_under_six_names_or_nothing() {
        make()
        live.now = Date.UTC(2026, 11, 2, 18, 0, 0)
        var answer = live.samplePage("sports")
        answer.items[1].endsAt = null
        answer.items[2].startsAt = new Date(live.now + 60000)
        var id = live.browseCatalogItems(live.ids.localChannels, "sports", ({}), "", 40, start)
        live.answer(id, answer)
        var items = answerOf(id).data.items
        verify(items[0].startsAt instanceof Date)
        compare(items[0].startsAt.getTime(), live.now - 2100 * 1000)
        ;["startsAtUtc", "startsAtLocal"].forEach(function(name) {
            verify(items[0][name] instanceof Date, name)
            compare(items[0][name].getTime(), items[0].startsAt.getTime(), name)
        })
        ;["endsAtUtc", "endsAtLocal"].forEach(function(name) {
            compare(items[0][name].getTime(), items[0].endsAt.getTime(), name)
        })
        verify(Object.keys(items[1]).indexOf("endsAt") >= 0, "a time not sent is still named")
        verify(items[1].endsAt === undefined, "and reads undefined, as an empty value of the C++ does")
        verify(items[1].endsAtLocal === undefined)
        compare(items[2].startsAt.getTime(), live.now + 60000)
        compare(Object.keys(items[0]).sort().join(","),
                "background,badges,categories,description,endsAt,endsAtLocal,endsAtUtc,facts,itemKey,itemType,"
                + "logo,poster,providerId,startsAt,startsAtLocal,startsAtUtc,status,subtitle,title")
        verify(items[0].logo === undefined, "no logo reads undefined")
        compare(items[0].poster.url.indexOf("/api/v1/live/artwork/"), 0)
    }

    // ---------------- requests and their answers ----------------

    function test_an_answer_comes_only_on_its_own_number() {
        make()
        var providers = live.browseProviders(start)
        var catalogs = live.browseCatalogs(start + 5)
        var page = live.browseCatalogItems(live.ids.localChannels, "sports", ({}), "", 40, start + 5)
        var item = live.browseItem(live.ids.localChannels, "standin-item-b0dd198a-c35e-5d79-8405-a361b34f2695", start + 6)
        verify(providers > 0, "a request's number is never 0")
        verify(catalogs > providers && page > catalogs && item > page)
        compare(live.sent.map(function(one) { return one.kind }).join(","), "providers,catalogs,page,item")
        compare(live.sent[0].endpoint, "/api/v1/live/providers")
        compare(live.sent[1].endpoint, "/api/v1/live/catalogs")
        compare(live.sent[2].endpoint, "/api/v1/live/catalogs/" + live.ids.localChannels + "/sports/items?limit=40")
        compare(live.sent[3].endpoint, "/api/v1/live/items/" + live.ids.localChannels
                + "/standin-item-b0dd198a-c35e-5d79-8405-a361b34f2695")
        compare(live.sent[1].generation, start + 5)
        wait(0)
        compare(log.length, 0, "nothing answers until the test says so")
        // The other order: the newer one first.
        verify(live.answer(catalogs, live.sampleCatalogs()))
        compare(log.join("|"), "answered " + catalogs)
        compare(answers[0].generation, start + 5)
        compare(answers[0].kind, "catalogs")
        verify(live.answer(providers, live.sampleProviders()))
        compare(answers[1].id, providers)
        compare(answers[1].kind, "providers")
        compare(answers[1].generation, start)
        verify(live.answer(page, live.samplePage("sports")))
        compare(answers[2].kind, "page")
        compare(answers[2].data.providerId, live.ids.localChannels)
        compare(answers[2].data.catalogId, "sports")
        compare(answers[2].data.hasMore, false)
        verify(live.answer(item, live.sampleItem("Harbor City FC vs Northgate United")))
        compare(answers[3].kind, "item")
        compare(Object.keys(answers[3].data).sort().join(","), "errors,item,stale,streams")
        // An answer is told once; a number never sent is never answered.
        verify(!live.answer(catalogs, live.sampleCatalogs()))
        verify(!live.answer(item + 100, live.sampleCatalogs()))
        compare(answers.length, 4)
        compare(failures.length, 0)
        // The page's own names, filled as the C++ fills them.
        var more = live.browseCatalogItems(live.ids.localChannels, "sports", ({}), "", 40, start)
        live.answer(more, live.sampleLongPage("sports", 0, 40, "more-1"))
        compare(answerOf(more).data.cursor, "more-1")
        compare(answerOf(more).data.hasMore, true)
        compare(answerOf(more).data.partial, false)
        compare(answerOf(more).data.stale, false)
    }

    function test_a_failure_comes_one_turn_later() {
        make()
        var id = live.browseProviders(start)
        verify(live.fail(id, live.unavailable()))
        compare(log.length, 0, "a failure never comes inside the call that makes it")
        verify(!live.answer(id, live.sampleProviders()), "never both for one number")
        wait(0)
        compare(log.join("|"), "failed " + id + " LIVE_PROVIDER_UNAVAILABLE")
        var failure = failureOf(id)
        compare(failure.endpoint, "/api/v1/live/providers")
        compare(failure.generation, start)
        compare(Object.keys(failure.error).sort().join(","), "code,message,retryable")
        compare(failure.error.retryable, true)
        verify(!Array.isArray(failure.error) && failure.error.code === failure.error.code)
        // The server's own words come with its notes; a code the client does not know, in Live's
        // own form, comes as the client's answer it does not understand: six keys, marked worth
        // trying again whatever the server said, with the status and the server's own code and
        // words kept beside them.
        var limited = live.browseCatalogs(start)
        live.fail(limited, live.rateLimited(30))
        var unknown = live.browseCatalogs(start)
        live.fail(unknown, live.serverError("LIVE_SOMETHING_NEW", "Something new.", false, { status: 418 }))
        var needs = live.browseCatalogItems(live.ids.nightSports, "late", ({}), "", 40, start)
        live.fail(needs, live.accountRequired(live.ids.nightSports))
        // A refusal not in Live's form: Qt reports an error for every status of 400 and over, so
        // the client says it could not complete the request; only below 400 does it name the
        // status.
        var proxied = live.browseCatalogs(start)
        live.fail(proxied, live.refusedWithStatus(502))
        var redirected = live.browseCatalogs(start)
        live.fail(redirected, live.refusedWithStatus(302))
        live.turn()
        compare(failureOf(limited).error.retryAfterSeconds, 30)
        compare(Object.keys(failureOf(unknown).error).sort().join(","),
                "code,message,retryable,serverCode,serverMessage,status")
        compare(failureOf(unknown).error.code, "LIVE_CLIENT_UNKNOWN_ANSWER")
        compare(failureOf(unknown).error.message, "The server answered in a way Elixir doesn't understand.")
        compare(failureOf(unknown).error.retryable, true)
        compare(failureOf(unknown).error.status, 418)
        compare(failureOf(unknown).error.serverCode, "LIVE_SOMETHING_NEW")
        compare(failureOf(unknown).error.serverMessage, "Something new.")
        compare(failureOf(proxied).error.code, "LIVE_CLIENT_NETWORK")
        compare(failureOf(proxied).error.message, "The Live request could not be completed.")
        compare(failureOf(proxied).error.retryable, true)
        compare(failureOf(redirected).error.code, "LIVE_CLIENT_NETWORK")
        compare(failureOf(redirected).error.message, "The Live request failed with HTTP 302.")
        compare(failureOf(redirected).error.retryable, true)
        compare(failureOf(needs).error.providerId, live.ids.nightSports)
        compare(failureOf(needs).endpoint.indexOf("/api/v1/live/catalogs/" + live.ids.nightSports + "/late/items"), 0)
        // A failure given and then cancelled before its turn is a cancellation, never a failure.
        var cut = live.browseCatalogs(start)
        live.fail(cut, live.noAnswer())
        live.cancel(cut)
        live.turn()
        verify(failureOf(cut) === null)
        compare(only("cancelled " + cut).length, 1)
    }

    function test_bad_input_fails_one_turn_later() {
        make()
        var uuid = live.ids.localChannels
        var tooLong = new Array(514).join("x")
        var thirteen = ({})
        for (var i = 0; i < 13; ++i) {
            thirteen["f" + i] = "x"
        }
        var cases = [
            { id: live.browseCatalogItems("x", "sports", ({}), "", 40, start), words: "Provider id is invalid.", where: "/api/v1/live/catalogs" },
            { id: live.browseCatalogItems(uuid, "-x", ({}), "", 40, start), words: "Catalog id is invalid.", where: "/api/v1/live/catalogs" },
            { id: live.browseCatalogItems(uuid, "sports", thirteen, "", 40, start), words: "Catalog query bounds are invalid.", where: "/api/v1/live/catalogs" },
            { id: live.browseCatalogItems(uuid, "sports", ({}), "", 0, start), words: "Catalog query bounds are invalid.", where: "/api/v1/live/catalogs" },
            { id: live.browseCatalogItems(uuid, "sports", ({}), "", 101, start), words: "Catalog query bounds are invalid.", where: "/api/v1/live/catalogs" },
            { id: live.browseCatalogItems(uuid, "sports", ({ "bad id": "x" }), "", 40, start), words: "A filter id is invalid.", where: "/api/v1/live/catalogs" },
            { id: live.browseCatalogItems(uuid, "sports", ({ sport: 3 }), "", 40, start), words: "A filter has an unsupported value type.", where: "/api/v1/live/catalogs" },
            { id: live.browseCatalogItems(uuid, "sports", ({ tags: ["a", 1] }), "", 40, start), words: "A filter list contains an unsupported value.", where: "/api/v1/live/catalogs" },
            { id: live.browseCatalogItems(uuid, "sports", ({ sport: tooLong }), "", 40, start), words: "A filter value is too long.", where: "/api/v1/live/catalogs" },
            { id: live.browseItem(uuid, "abc", start), words: "Item key is invalid.", where: "/api/v1/live/items" },
            { id: live.browseItem("x", "standin-item-b0dd198a-c35e-5d79-8405-a361b34f2695", start), words: "Provider id is invalid.", where: "/api/v1/live/items" }
        ]
        cases.forEach(function(one) { verify(one.id > 0, one.words) })
        compare(live.sent.filter(function(one) { return one.wire }).length, 0, "nothing is sent")
        compare(log.length, 0, "and nothing is said inside the call")
        live.turn()
        cases.forEach(function(one) {
            var failure = testCase.failureOf(one.id)
            verify(failure !== null, one.words)
            compare(failure.error.code, "LIVE_CLIENT_INVALID_REQUEST")
            compare(failure.error.message, one.words)
            compare(failure.error.retryable, false)
            compare(failure.endpoint, one.where)
        })
        // A good page's address: the keys sorted, a bool as true or false, a list as repeated
        // keys, a plus sign kept as %2B.
        live.browseCatalogItems(uuid, "sports", ({ tags: ["x", "y"], sport: "a+b c", live_now: true }), "c-1", 40, start)
        compare(live.sent[live.sent.length - 1].endpoint, "/api/v1/live/catalogs/" + uuid + "/sports/items?limit=40&cursor=c-1"
                + "&filters[live_now]=true&filters[sport]=a%2Bb%20c&filters[tags]=x&filters[tags]=y")
        verify(live.sent[live.sent.length - 1].wire)
        // A call refused for its input is cancelled inside the call, and its failure never comes.
        var refused = live.browseItem(uuid, "abc", start)
        live.cancel(refused)
        compare(log[log.length - 1], "cancelled " + refused + " " + start)
        live.turn()
        verify(failureOf(refused) === null)
        // Bad input wins over no sign-in, as in the C++.
        live.signedIn = false
        var both = live.browseItem(uuid, "abc", start)
        live.turn()
        compare(failureOf(both).error.code, "LIVE_CLIENT_INVALID_REQUEST")
    }

    function test_no_sign_in_fails_one_turn_later() {
        make()
        live.signedIn = false
        var id = live.browseProviders(start)
        var page = live.browseCatalogItems(live.ids.localChannels, "news", ({}), "", 40, start)
        compare(log.length, 0)
        verify(!live.answer(id, live.sampleProviders()), "a request never sent is never answered")
        live.turn()
        compare(failureOf(id).error.code, "LIVE_AUTH_REQUIRED")
        compare(failureOf(id).error.message, "Sign in to browse Live content.")
        compare(failureOf(id).error.retryable, false)
        compare(failureOf(id).endpoint, "/api/v1/live/providers")
        compare(failureOf(page).endpoint, "/api/v1/live/catalogs/" + live.ids.localChannels + "/news/items?limit=40")
        // So too when the client follows the account's sign-in.
        make("follow")
        account.forgetSignIn()
        var later = live.browseCatalogs(start)
        live.turn()
        compare(failureOf(later).error.code, "LIVE_AUTH_REQUIRED")
    }

    function test_cancel_tells_cancelled_and_swallows_the_late_answer() {
        make()
        var id = live.browseCatalogs(start + 3)
        live.cancel(id)
        compare(log.join("|"), "cancelled " + id + " " + (start + 3), "told inside the call, with its generation")
        verify(!live.isOut(id))
        verify(!live.answer(id, live.sampleCatalogs()), "the late answer is swallowed")
        verify(!live.fail(id, live.noAnswer()))
        live.cancel(id)
        live.turn()
        compare(log.length, 1, "nothing more is ever said of it")
        // On the wire, an abort tells when the aborted reply finishes.
        live.abortsFinishLater = true
        var wire = live.browseProviders(start)
        live.cancel(wire)
        compare(only("cancelled " + wire).length, 0, "not yet")
        verify(live.finishAborted(wire))
        compare(only("cancelled " + wire).length, 1)
        var raced = live.browseProviders(start)
        live.cancel(raced)
        verify(!live.answer(raced, live.sampleProviders()), "an answer racing the abort is not told")
        compare(only("cancelled " + raced).length, 1, "the reply that finished tells the cancellation")
        compare(only("answered").length, 0)
        // cancelAll cancels each; the order is not promised.
        live.abortsFinishLater = false
        var a = live.browseProviders(start), b = live.browseCatalogs(start), c = live.browseCatalogs(start)
        log = []
        live.cancelAll()
        compare(log.slice().sort().join("|"), ["cancelled " + a + " " + start, "cancelled " + b + " " + start,
                                               "cancelled " + c + " " + start].sort().join("|"))
        compare(live.outIds().length, 0)
    }

    // The real client can refuse a request inside the very call that sends it, before the call
    // returns its number: a line of requests waiting for a renewed sign-in that is full, a server
    // address it cannot use, a sign-in it cannot renew. A renewal that fails at once can also
    // cancel everything inside the call. The switch is off unless a test sets it.
    function test_a_refusal_inside_the_call_only_when_switched_on() {
        make()
        compare(live.refuseInside, null, "off by default")
        var plain = live.browseProviders(start)
        compare(log.length, 0, "nothing is told inside the call by default")
        verify(live.isOut(plain))

        live.refuseInside = live.authQueueFull()
        log = []
        var seenInside = []
        var inCall = true
        live.requestFailed.connect(function(id, generation, endpoint, error) {
            if (inCall) {
                seenInside.push(id)
            }
        })
        inCall = true
        var refused = live.browseCatalogs(start + 1)
        inCall = false
        compare(seenInside, [refused], "told inside the call, under the number the call then returns")
        compare(log.join("|"), "failed " + refused + " LIVE_CLIENT_AUTH_QUEUE_FULL")
        var told = failureOf(refused)
        compare(told.generation, start + 1)
        compare(told.endpoint, "/api/v1/live/catalogs")
        compare(told.error.message, "Too many Live requests are waiting for authentication.")
        compare(told.error.retryable, true)
        verify(!live.isOut(refused))
        compare(live.lastSent("catalogs").wire, false, "nothing reached the server")
        compare(live.lastSent("catalogs").inside, true)
        verify(!live.answer(refused, live.sampleCatalogs()), "never an answer after it")
        verify(!live.fail(refused, live.noAnswer()))
        live.turn()
        compare(only("failed " + refused).length, 1, "told once")

        // Only the kinds named, when some are.
        live.refuseInside = live.baseUrlInvalid()
        live.refuseInsideKinds = ["item"]
        log = []
        var page = live.browseCatalogItems(live.ids.localChannels, "sports", ({}), "", 40, start)
        compare(log.length, 0, "a page is sent as usual")
        verify(live.isOut(page))
        var item = live.browseItem(live.ids.localChannels, "standin-item-0000000001", start)
        compare(log.join("|"), "failed " + item + " LIVE_CLIENT_BASE_URL_INVALID")
        compare(failureOf(item).error.message, "The server URL is invalid.")
        compare(failureOf(item).error.retryable, false)

        // Bad input still fails a turn later, as the C++ (nothing is sent for it).
        log = []
        live.refuseInsideKinds = []
        var bad = live.browseItem("not-a-uuid", "standin-item-0000000001", start)
        compare(log.length, 0)
        live.turn()
        compare(failureOf(bad).error.code, "LIVE_CLIENT_INVALID_REQUEST")

        // A cancellation inside the call: told once, with its generation; nothing after it.
        live.refuseInside = "cancel"
        log = []
        var cut = live.browseProviders(start + 2)
        compare(log.join("|"), "cancelled " + cut + " " + (start + 2))
        verify(!live.isOut(cut))
        verify(!live.answer(cut, live.sampleProviders()))
        live.turn()
        compare(log.length, 1)

        live.refuseInside = null
        log = []
        var again = live.browseProviders(start)
        compare(log.length, 0, "off again")
        verify(live.isOut(again))
    }

    // The client's map for a refusal it cannot take as Live's own: a blank code, or any code with
    // a status below 400, is the client's network failure, as LiveApiClient's complete() and
    // unreadRefusal() decide.
    function test_the_failure_map_is_the_clients_for_a_blank_code_and_a_status_below_400() {
        make()
        var blank = live.browseCatalogs(start)
        live.fail(blank, live.serverError("", "Nothing.", false, { status: 503 }))
        var spaces = live.browseCatalogs(start)
        live.fail(spaces, live.serverError("   ", "Nothing.", false))
        var blankLow = live.browseCatalogs(start)
        live.fail(blankLow, live.serverError("", "Nothing.", false, { status: 302 }))
        var unknownLow = live.browseCatalogs(start)
        live.fail(unknownLow, live.serverError("LIVE_SOMETHING_NEW", "Something new.", false, { status: 302 }))
        var unknownHigh = live.browseCatalogs(start)
        live.fail(unknownHigh, live.unknownTo(409))
        live.turn()
        var network = { code: "LIVE_CLIENT_NETWORK", message: "The Live request could not be completed.", retryable: true }
        compare(JSON.stringify(failureOf(blank).error), JSON.stringify(network), "a blank code")
        compare(JSON.stringify(failureOf(spaces).error), JSON.stringify(network), "a code of spaces, no status given")
        compare(JSON.stringify(failureOf(blankLow).error),
                JSON.stringify({ code: "LIVE_CLIENT_NETWORK", message: "The Live request failed with HTTP 302.", retryable: true }))
        compare(JSON.stringify(failureOf(unknownLow).error),
                JSON.stringify({ code: "LIVE_CLIENT_NETWORK", message: "The Live request failed with HTTP 302.", retryable: true }),
                "a code it does not know below 400 is not read as Live's own")
        compare(failureOf(unknownHigh).error.code, "LIVE_CLIENT_UNKNOWN_ANSWER", "as before from 400 up")
        compare(failureOf(unknownHigh).error.status, 409)
    }

    function test_context_change_cancels_everything_then_tells() {
        make()
        var a = live.browseProviders(start)
        var b = live.browseCatalogs(start + 1)
        var c = live.browseCatalogs(start + 1)
        live.fail(c, live.noAnswer())
        live.changeContext()
        compare(log[0], "signInEnding", "the ending is told before anything of the change is cancelled")
        compare(log[log.length - 1], "invalidated", "and the change is told after everything was cancelled")
        compare(log.slice(1, 4).sort().join("|"), ["cancelled " + a + " " + start, "cancelled " + b + " " + (start + 1),
                                                   "cancelled " + c + " " + (start + 1)].sort().join("|"))
        compare(log.length, 5)
        verify(!live.answer(a, live.sampleProviders()))
        live.turn()
        compare(failures.length, 0, "a failure given before the change never comes")
        compare(answers.length, 0)
        // A new request after the change is answered as any other.
        var d = live.browseProviders(start + 2)
        verify(live.answer(d, live.sampleProviders()))
    }

    // A sign-out empties the sign-in first and the session after it: the ending and the
    // cancellations for the sign-in, then the ending again, the cancellations and the change of
    // context for the session.
    function test_dropping_the_sign_in_replays_the_cpps_order() {
        make()
        var a = live.browseProviders(start)
        var b = live.browseCatalogs(start)
        live.dropSignIn()
        compare(log[0], "signInEnding")
        compare(log.slice(1, 3).sort().join("|"), ["cancelled " + a + " " + start, "cancelled " + b + " " + start].sort().join("|"))
        compare(log.slice(3).join("|"), "signInEnding|invalidated", "then the session goes: told again, then the change of context")
        compare(live.signedIn, false)
        // A request asked for from inside the first cancellation, once the sign-in is gone, is
        // cancelled by the second round.
        make()
        live.browseCatalogs(start)
        var asked = 0
        live.requestCancelled.connect(function() {
            if (asked === 0) {
                asked = live.browseProviders(start + 1)
            }
        })
        live.dropSignIn()
        verify(asked > 0)
        compare(only("cancelled " + asked).length, 1, log.join("|"))
        verify(log.indexOf("cancelled " + asked + " " + (start + 1)) > log.indexOf("signInEnding", 1), log.join("|"))
        live.turn()
        compare(failureOf(asked), null, "its failure never comes")
        // Nobody signed in: nothing is told.
        log = []
        live.dropSignIn()
        compare(log.length, 0)
        var c = live.browseProviders(start)
        live.turn()
        compare(failureOf(c).error.code, "LIVE_AUTH_REQUIRED")
    }

    // The C++ cancels everything when the account tells that its sign-in ran out, whatever else
    // that signal comes with.
    function test_a_sign_in_that_ran_out_cancels_everything() {
        make("follow")
        var a = live.browseProviders(start)
        var b = live.browseCatalogs(start)
        account.authExpired("Session expired. Please sign in again.")
        compare(only("cancelled ").length, 2, log.join("|"))
        verify(!live.isOut(a) && !live.isOut(b))
    }

    function test_the_account_drives_the_client() {
        make("follow")
        var a = live.browseProviders(start)
        // A sign-out: the ending first, then everything cancelled as the sign-in goes; then the
        // session goes: the ending again, and the change of context.
        account.signOut()
        compare(log.join("|"), "signInEnding|cancelled " + a + " " + start + "|signInEnding|invalidated")
        // Another server: the change of context told, nothing left to cancel.
        log = []
        account.changeServer("http://192.168.1.30:44301")
        compare(log.join("|"), "signInEnding|invalidated")
        // Signed in again; another profile in the session's keys: cancelled, then told once.
        account.authToken = "token-2"
        log = []
        var b = live.browseCatalogs(start)
        account.changeSession({ session_id: "s-2", home_id: "h-1", active_profile_id: "p-2", role: "owner",
                                active_profile_type: "account", capabilities: ["live_manage"], capability_revision: 1 })
        compare(log.join("|"), "signInEnding|cancelled " + b + " " + start + "|invalidated")
        // The same keys again change nothing.
        log = []
        account.changeSession({ session_id: "s-2", home_id: "h-1", active_profile_id: "p-2", role: "owner",
                                active_profile_type: "account", capabilities: ["live_manage"], capability_revision: 1 })
        compare(log.length, 0)
        // A new rights number is a change of context.
        account.changeSession({ session_id: "s-2", home_id: "h-1", active_profile_id: "p-2", role: "owner",
                                active_profile_type: "account", capabilities: ["live_manage"], capability_revision: 2 })
        compare(log.join("|"), "signInEnding|invalidated")
    }

    // The account forgetting its sign-in replays the C++'s order (clearAuthenticationState): the
    // sign-in goes (its ending, then everything cancelled), then the session goes, told once with
    // every key already empty (the ending again, everything cancelled, the change of context).
    function test_a_forgotten_sign_in_replays_the_cpps_order() {
        make("follow")
        verify(account.sessionId !== "", "a person signed in has a session")
        var a = live.browseProviders(start)
        var keys = []
        live.authContextInvalidated.connect(function() { keys.push(live.contextKey) })
        account.forgetSignIn()
        compare(log.join("|"), "signInEnding|cancelled " + a + " " + start + "|signInEnding|invalidated")
        compare(keys.join("|"), live.keyOf(account), "the change is told with the whole session gone")
        // Told again with nothing held: nothing more.
        log = []
        account.forgetSignIn()
        compare(log.length, 0, log.join("|"))
        // Another server while signed in: the sign-in and the session go, then the server changes.
        make("follow")
        var b = live.browseCatalogs(start)
        account.changeServer("http://192.168.1.30:44301")
        compare(log.join("|"), "signInEnding|cancelled " + b + " " + start + "|signInEnding|invalidated|signInEnding|invalidated")
    }

    // The client takes the new context as its own before it tells the ending (authContextChanged
    // sets the key first): a change told again from inside the ending is no change.
    function test_the_new_context_is_in_force_when_its_ending_is_told() {
        make("follow")
        account.authToken = "token-2"
        var keys = []
        var again = false
        live.signInEnding.connect(function() {
            keys.push(live.contextKey)
            if (!again) {
                again = true
                account.sessionStateChanged()
            }
        })
        account.changeSession({ session_id: "s-2", home_id: "h-1", active_profile_id: "p-2", role: "owner",
                                active_profile_type: "account", capabilities: ["live_manage"], capability_revision: 1 })
        compare(keys.length, 1, "the same change told again from inside its ending is not told twice")
        compare(keys[0], live.keyOf(account), "the new context is in force when its ending is told")
        compare(only("invalidated").length, 1)
    }

    // logout() and selectProfile() tell signInEnding first, while the sign-in still holds and
    // before anything is cancelled or emptied; nothing when nobody is signed in.
    function test_sign_in_ending_comes_first_at_a_sign_out_and_a_change_of_profile() {
        make("follow")
        accountLog()
        account.fetchLiveEgressStatus()
        account.egressAnswer(account.sampleEgress())
        var a = live.browseProviders(start)
        log = []
        account.beginLogout()
        compare(log[0], "signInEnding", log.join("|"))
        verify(log.indexOf("egressChanged 0 loading false") > 0, "the settings are emptied after it")
        verify(live.isOut(a), "the Live client cancels nothing until the sign-in goes")
        log = []
        account.logoutAnswered()
        compare(log[0], "signInEnding", "told again when the answer forgets the sign-in")
        verify(log.indexOf("cancelled " + a + " " + start) > 0)
        // Nobody signed in: nothing is told.
        log = []
        account.beginLogout()
        compare(only("signInEnding").length, 0)
        // Another profile: first, before the settings are emptied.
        account.authToken = "token-3"
        account.fetchLiveEgressStatus()
        account.egressAnswer(account.sampleEgress())
        log = []
        account.selectProfile("p-2", "")
        compare(log[0], "signInEnding", log.join("|"))
        verify(log.indexOf("egressChanged 0 loading false") > 0)
        // A profile id that is not one: refused before anything, nothing told.
        log = []
        account.selectProfile(" ", "")
        compare(only("signInEnding").length, 0)
    }

    function test_an_answer_the_client_cannot_read_is_refused() {
        make()
        var other = live.samplePage("sports")
        other.items[1].providerId = live.ids.nightSports
        var badStatus = live.samplePage("news")
        badStatus.items[0].status = "paused"
        var unknownError = live.sampleCatalogsPartial()
        unknownError.errors[0].code = "LIVE_SOMETHING_NEW"
        var badKey = live.sampleItem("Evening Bulletin")
        badKey.item.itemKey = "not a key!"
        var givens = [other, badStatus, unknownError, badKey]
        var ids = [live.browseCatalogItems(live.ids.localChannels, "sports", ({}), "", 40, start),
                   live.browseCatalogItems(live.ids.localChannels, "news", ({}), "", 40, start),
                   live.browseCatalogs(start),
                   live.browseItem(live.ids.localChannels, "standin-item-a6d4e40b-1a81-56df-92cd-e52bf14dbf96", start)]
        for (var i = 0; i < ids.length; ++i) {
            live.answer(ids[i], givens[i])
            var failure = failureOf(ids[i])
            verify(failure !== null, "answer " + i + " is refused as the C++ refuses it")
            compare(failure.error.code, "LIVE_CLIENT_CONTRACT_INVALID")
            compare(failure.error.retryable, false)
            verify(failure.error.message.indexOf("$.") === 0, failure.error.message)
        }
        compare(answers.length, 0)
    }

    // ---------------- keys and generations ----------------

    function test_keys_are_sealed_afresh_at_every_answer() {
        make()
        var first = sportsPage()
        var second = sportsPage()
        compare(first.items[0].title, second.items[0].title)
        verify(first.items[0].itemKey !== second.items[0].itemKey, "the same programme comes with a new key at every answer")
        verify(new RegExp(keyPattern).test(first.items[0].itemKey))
        verify(new RegExp(keyPattern).test(second.items[0].itemKey))
        verify(first.items[0].itemKey !== live.samplePage("sports").items[0].itemKey, "never the key it was given")
        verify(first.items[0].poster.artworkId !== second.items[0].poster.artworkId, "and new picture ids")
        verify(first.items[0].poster.artworkId !== first.items[0].background.artworkId)
        compare(first.items[0].poster.url, "/api/v1/live/artwork/" + first.items[0].poster.artworkId)
        // What was handed out can be read back, as a plain copy.
        var id = live.browseItem(live.ids.localChannels, first.items[0].itemKey, start)
        live.answer(id, live.sampleItem("Harbor City FC vs Northgate United"))
        var again = live.browseItem(live.ids.localChannels, second.items[0].itemKey, start)
        live.answer(again, live.sampleItem("Harbor City FC vs Northgate United"))
        var handed = live.handed(id)
        verify(Array.isArray(handed.streams), "a test's own copy is plain")
        compare(handed.item.itemKey, answerOf(id).data.item.itemKey)
        verify(handed.streams[0].streamOptionKey !== live.handed(again).streams[0].streamOptionKey, "pictures' keys too")
        verify(new RegExp(keyPattern).test(handed.streams[0].streamOptionKey))
        // seal() gives a new key each time it is asked.
        var plain = live.samplePage("sports").items[0]
        verify(live.seal(plain).itemKey !== live.seal(plain).itemKey)
        // A test that needs the same key twice says so.
        var fixed = live.sealFixed(live.samplePage("sports").items[0])
        var page = live.samplePage("sports")
        page.items[0] = fixed
        var one = live.browseCatalogItems(live.ids.localChannels, "sports", ({}), "", 40, start)
        live.answer(one, page)
        var two = live.browseCatalogItems(live.ids.localChannels, "sports", ({}), "", 40, start)
        live.answer(two, page)
        compare(answerOf(one).data.items[0].itemKey, fixed.itemKey)
        compare(answerOf(two).data.items[0].itemKey, fixed.itemKey)
        verify(answerOf(one).data.items[1].itemKey !== answerOf(two).data.items[1].itemKey)
        // And with fresh keys turned off, every key is as given.
        live.freshKeys = false
        var three = live.browseCatalogItems(live.ids.localChannels, "sports", ({}), "", 40, start)
        live.answer(three, live.samplePage("sports"))
        compare(answerOf(three).data.items[1].itemKey, live.samplePage("sports").items[1].itemKey)
    }

    function test_a_generation_below_the_start_is_refused() {
        make()
        compare(live.browseGenerationStart, start)
        verify(live.browseProviders(start - 1) === 0)
        verify(live.browseCatalogs(1) === 0)
        verify(live.browseCatalogItems(live.ids.localChannels, "sports", ({}), "", 40, 7) === 0)
        verify(live.browseItem(live.ids.localChannels, "standin-item-b0dd198a-c35e-5d79-8405-a361b34f2695", NaN) === 0)
        compare(refusals.length, 4, "each call fails the test")
        verify(refusals[0].indexOf("generation") >= 0, refusals[0])
        compare(live.sent.length, 0, "and sends nothing")
        live.turn()
        compare(log.length, 0)
        verify(live.browseProviders(start) > 0, "the start itself is the first a page may use")
        compare(refusals.length, 4)
    }

    // ---------------- Live's network settings (LiveAccountClient) ----------------

    function accountLog() {
        account.liveEgressChanged.connect(function() {
            testCase.log.push("egressChanged " + Object.keys(account.liveEgressStatus).length + " loading " + account.liveEgressLoading)
        })
        account.liveEgressLoadingChanged.connect(function() { testCase.log.push("loading " + account.liveEgressLoading) })
        account.requestFailedDetailed.connect(function(endpoint, error) {
            testCase.log.push("detailed " + endpoint + " " + (error.code || "") + " " + (error.status === undefined ? "-" : error.status)
                              + (error.rawText === undefined ? "" : " raw"))
        })
        account.requestFailed.connect(function(endpoint, words) { testCase.log.push("failed " + endpoint + " " + words) })
        account.authTokenChanged.connect(function() { testCase.log.push("authTokenChanged") })
    }

    function test_egress_order_is_the_cpps() {
        make(true)
        accountLog()
        log = []
        var path = "/api/v1/live/admin/egress"
        account.fetchLiveEgressStatus()
        compare(log.join("|"), "loading true")
        compare(account.sent("fetchLiveEgressStatus"), 1)
        compare(account.sentTo(path), 1)
        // A good answer: the busy mark lowered first, then the value told, only when it differs.
        log = []
        verify(account.egressAnswer(account.sampleEgress()) >= 0)
        compare(log.join("|"), "loading false|egressChanged 7 loading false")
        compare(account.liveEgressStatus.defaultPolicy.mode, "off")
        verify(!Array.isArray(account.liveEgressStatus.assignments))
        var kept = account.liveEgressStatus
        account.fetchLiveEgressStatus()
        log = []
        account.egressAnswer(account.sampleEgress())
        compare(log.join("|"), "loading false", "the same answer tells nothing more")
        // A value kept from the property is a window onto it.
        account.fetchLiveEgressStatus()
        account.egressAnswer(account.sampleEgress({ ready: false, mode: "require_protected" }))
        compare(kept.ready, false)
        compare(kept.defaultPolicy.mode, "require_protected")
        // A refusal in Live's form: the busy mark first, then the two failure signals with the
        // server's code and sentence, and never the raw answer.
        account.fetchLiveEgressStatus()
        log = []
        account.egressFail("The Live resource was not found.", path, { status: 404, code: "LIVE_PROVIDER_NOT_FOUND" })
        compare(log.join("|"), "loading false|detailed " + path + " LIVE_PROVIDER_NOT_FOUND 404|failed " + path
                + " The Live resource was not found.")
        compare(account.liveEgressStatus.defaultPolicy.mode, "require_protected", "a failure keeps what was held")
        // An answer of the wrong shape: the busy mark, then requestFailed alone.
        account.fetchLiveEgressStatus()
        log = []
        account.egressAnswer({ enabled: true })
        compare(log.join("|"), "loading false|failed " + path + " Live egress status response was invalid.")
        // Asked twice: one busy mark, two requests.
        log = []
        account.fetchLiveEgressStatus()
        account.fetchLiveEgressStatus()
        compare(log.join("|"), "loading true")
        compare(account.sentTo(path), 7)
    }

    // A refusal carries the server's retryable and its wait only when the server sent them
    // (parseApiErrorPayload); the server's Live refusals always send retryable.
    function test_a_refused_egress_read_carries_what_the_server_sent() {
        make(true)
        var path = "/api/v1/live/admin/egress"
        var details = []
        account.requestFailedDetailed.connect(function(endpoint, error) { details.push(error) })
        account.fetchLiveEgressStatus()
        account.egressFail("The Live egress service is unavailable.", path, { status: 503, code: "LIVE_EGRESS_UNAVAILABLE" })
        compare(details.length, 1)
        verify(!("retryable" in details[0]), "no retryable when the server sent none")
        verify(!("retryAfterSeconds" in details[0]))
        verify(!("rawText" in details[0]))
        compare(details[0].code, "LIVE_EGRESS_UNAVAILABLE")
        compare(details[0].status, 503)
        compare(details[0].message, "The Live egress service is unavailable.")
        compare(details[0].endpoint, path)
        account.fetchLiveEgressStatus()
        account.egressFail("Too many requests.", path, { status: 429, code: "LIVE_RATE_LIMITED", retryable: true,
                                                         retryAfterSeconds: 5 })
        compare(details[1].retryable, true)
        compare(details[1].retryAfterSeconds, 5)
        // The default is the server's answer while Live is switched off, retryable sent as false.
        account.fetchLiveEgressStatus()
        account.egressFail("", path)
        compare(details[2].code, "LIVE_PROVIDER_NOT_FOUND")
        compare(details[2].status, 404)
        compare(details[2].retryable, false)
        compare(details[2].message, "The Live resource was not found.")
    }

    function test_egress_is_emptied_at_a_change_of_person() {
        make(true)
        accountLog()
        account.fetchLiveEgressStatus()
        account.egressAnswer(account.sampleEgress())
        account.fetchLiveEgressStatus()
        log = []
        account.signOut()
        var egress = log.filter(function(one) { return one.indexOf("egress") === 0 || one.indexOf("loading") === 0 })
        compare(egress.join("|"), "egressChanged 0 loading true|loading false",
                "the value read empty at its signal; the busy mark told after it (it still reads up there, as a property here)")
        verify(log.indexOf("loading false") < log.indexOf("authTokenChanged"), "both before the sign-in goes")
        compare(Object.keys(account.liveEgressStatus).length, 0)
        compare(account.liveEgressLoading, false)
        verify(account.egressAnswer(account.sampleEgress()) === 0, "the dropped read's late answer is never taken")
        compare(Object.keys(account.liveEgressStatus).length, 0)
        // Nothing held: nothing told.
        log = []
        account.authToken = "token"
        account.changeServer("http://192.168.1.31:44301")
        compare(log.filter(function(one) { return one.indexOf("egress") === 0 || one.indexOf("loading") === 0 }).length, 0)
        // A change of server with only a read out: the busy mark alone, before the sign-in goes.
        account.authToken = "token"
        account.fetchLiveEgressStatus()
        log = []
        account.changeServer("http://192.168.1.32:44301")
        compare(log.filter(function(one) { return one.indexOf("egress") === 0 || one.indexOf("loading") === 0 }).join("|"), "loading false")
        verify(log.indexOf("loading false") < log.indexOf("authTokenChanged"))
        // Another profile.
        account.authToken = "token"
        account.fetchLiveEgressStatus()
        account.egressAnswer(account.sampleEgress())
        log = []
        account.selectProfile("p-2", "")
        compare(log.filter(function(one) { return one.indexOf("egress") === 0 }).join("|"), "egressChanged 0 loading false")
        // The sign-in forgotten on its own.
        account.profileSelectAnswers("token-3", "owner")
        account.fetchLiveEgressStatus()
        account.egressAnswer(account.sampleEgress())
        log = []
        account.forgetSignIn()
        compare(log.join("|"), "egressChanged 0 loading false|authTokenChanged")
        // A read asked for from inside the emptying is turned away: nothing is sent.
        account.authToken = "token"
        account.fetchLiveEgressStatus()
        account.egressAnswer(account.sampleEgress())
        var asked = false
        account.liveEgressChanged.connect(function() {
            if (!asked) {
                asked = true
                account.fetchLiveEgressStatus()
            }
        })
        var sentBefore = account.sentTo("/api/v1/live/admin/egress")
        log = []
        account.forgetSignIn()
        verify(asked)
        compare(account.sentTo("/api/v1/live/admin/egress"), sentBefore, "nothing reaches the server")
        verify(log.indexOf("failed /api/v1/live/admin/egress Signed out.") >= 0, log.join("|"))
        compare(account.liveEgressLoading, false)
    }
}
