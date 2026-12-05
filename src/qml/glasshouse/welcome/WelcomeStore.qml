import QtQuick
import "../settings" as Settings

// The Welcome card's logic. Not visual: nothing here draws. It says which face shows, the
// servers offered, the address typed and its check, the four account requests by the number of
// their press, the online account, and what each field's error is. Everything a face shows is a
// property here and everything a face does is a function here, so no face reads apiClient or
// sessionManager itself. The words come from `text` (WelcomeText); Settings' own checks and
// words for addresses, rows and how to reach the server come from a settings/ServerStore that
// this store makes for itself and hands to `text` as its serverStore.
//
// The page hands in the app's objects (tests hand in stand-ins):
//     WelcomeStore { apiClient: page.api; sessionManager: page.session; serverDiscovery: …;
//                    controlPlaneClient: …; text: words; stackView: page.stackView;
//                    notice: page.notice; noticeKind: page.noticeKind }
// Not `apiClient: apiClient`: inside the store's own declaration that name is the store's
// property, so it would be bound to itself.
//
// The rules, and where each is kept:
//
//   rule                                                    kept in
//   S1  The address changes only at Continue. Typing        typeAddress (keeps the text, clears
//       writes nothing. A row is taken as it is; a typed    its error, drops a check out);
//       address passes Settings' check, then checkServer:   continueWithServer, typedAnswered,
//       Elixir -> written with its name; nothing answers    takeAddress (the one write of
//       and no port typed (http only) -> one more try at    sessionManager.baseUrl); hasPort
//       :44301; else the words under the field.
//   S2  Nothing changes the server by itself. On a first    rebuildRows (offer), firstStart in
//       start the server face shows first and the first     start(); nothing but takeAddress
//       row that answers is offered, taken only at          writes the address
//       Continue.
//   S3  After Continue, a sign-in kept for that server is   takeAddress -> beginRestore;
//       brought back by the card (busy "restore"); the      endRestore (refreshInFlight false,
//       frame opens the app on sessionRestored; unanswered  sessionRestored, sessionRestoreFailed);
//       -> the calm line (apiClient.signInKeptUnanswered).  noticeShown; restoreBegan (the app's
//       The same wait shows while the app's start brings    start asks just after the card is made)
//       a kept sign-in back.
//   S4  A press keeps its number and acts only on the       beginPress, finished; giveUpTimer
//       accountRequestFinished with it; the old signals     ("accountAuthGiveUp", 30 s) puts the
//       are not listened to. After 30 s the press gives     number in gaveUp: forgotten for
//       up; one press at a time. A sign-in pressed while    showing, not for signing in;
//       a renewal of the kept sign-in is out waits for it.  pressOrHold, renewalEnded, sendHeld
//   S5  A sign-in that worked: "Signed in" for a moment,    signedIn, signedInMoment, opened
//       then exactly the calls the classic sign-in page
//       made (views/ConnectServerView.qml,
//       onLoginSucceeded, lines 612-617 at client commit
//       9f9c81c).
//   S6  Empty fields are said, nothing sent; a new          filled, askReset, finishReset,
//       password under 8 characters is caught first.        onlineSend
//   S7  The email is written to sessionManager when a       keepEmail (only from a press);
//       request is sent, never at a key. The password is    clearSecrets, leave; show (selects
//       never kept, cleared when the page goes, selected    the password after a refusal)
//       after a refusal.
//   S8  The rows come from the two lists, read by count     rebuildRows, readList, stateFor,
//       and get(i); "This computer" when the saved address  rowChecks; lookAgain,
//       is this computer's and no row has it; each row is   lookAgainQuiet; homeLookingTimer;
//       checked with checkServer; "Look again"; "No         homeWords
//       servers found at home." after 4 s.
//   S9  The online account: one press, busy, 30 s give-up;  onlineSend, the controlPlaneClient
//       its raw answer read by WelcomeText.onlineSaid; its  Connections; giveUpTimer
//       address checked with Settings' online words and
//       written only when used.
//   S10 The notice by its kind, never its text; "Password   noticeShown, noticeWords,
//       changed" is the store's own.                        frameNoticeGone, ownNotice
//   S11 A reset in two steps; the code kept out of sight    askReset, finished (resetStart),
//       (resetCodeNotForShowing); a typed code in place of  finishReset, openCode, back;
//       the kept one; afterwards the sign-in face, the      askForCode, codeAsked
//       email filled in, and the note. No code handed
//       back: the Reset code field at once, with its line.
//   S12 The first account's set-up code: its field shows    show (field "setupCode"),
//       only once the server asks for it; what is typed     askForSetupCode; setupCodeToSend;
//       elsewhere stays; it is sent only once asked, never  createAccount (an empty field);
//       empty (said under its field); it goes with its      forgetSetupCode (takeAddress, show
//       server, when sign-up is closed, and once the        for signup_closed, opened)
//       account is made.
Item {
    id: root
    visible: false

    // ---- handed in ----
    property var apiClient: null
    property var sessionManager: null
    property var serverDiscovery: null
    property var controlPlaneClient: null
    property var text: null                     // WelcomeText
    property var stackView: null
    // A stack with no frame gets the rebuilt first start after a sign-in, the file the frame's
    // pageSources.setup names. That page needs a stack that knows the library page, so this is
    // only for stacks made in tests.
    property url setupPage: Qt.resolvedUrl("../addons/FirstStartPage.qml")
    // The frame's notice. Its text is never shown: only its kind ("signedOut", "online").
    property string notice: ""
    property string noticeKind: ""
    // A note the frame hands in while the card shows (the online account's sign-in ran out) is
    // said, also after a press that put an older one away.
    onNoticeChanged: if (notice !== "") frameNoticeGone = false
    onNoticeKindChanged: if (noticeKind !== "") frameNoticeGone = false

    // How long things are waited for. Plain values, so that a page or a test can read them.
    property int giveUpAfter: 30000
    property int checkGiveUpAfter: 9000         // the client's own limit is 8 s
    property int lookingFor: 4000
    property int signedInFor: 600
    property int lookAgainQuietFor: 2000

    // The address a fresh installation starts with (SessionManager's own default). No email kept
    // and the address still this one is a first start (S2).
    property string defaultAddress: "http://127.0.0.1:44301"

    // Settings' store, for its checks and words. Made when this store is complete, so that it
    // finds the objects handed in.
    property var serverStore: null
    property bool started: false

    // ---- the card ----
    property string face: "signin"              // "signin" | "server" | "create" | "password"
    property bool firstStart: false
    property string keptEmail: ""               // the email kept on this computer when the card was made
    readonly property string serverAddress: sessionManager ? String(sessionManager.baseUrl || "") : ""
    readonly property string serverAddressWords: text ? String(text.addressWords(serverAddress)) : serverAddress
    readonly property string serverName: {
        var given = names[tidyOf(serverAddress)]
        return given !== undefined && given !== "" ? given : inUseName
    }
    // While a kept sign-in is brought back the card is signing the person in: "Welcome back." alone.
    readonly property string line: !text ? "" : restoring ? String(text.welcomeBack)
        : String(text.faceLine(face, keptEmail, serverName, serverAddress, firstStart))
    readonly property bool canGoBack: face !== "signin" && !(face === "server" && firstStart)

    // ---- what the person typed ----
    property string email: ""
    property string password: ""
    property string emailError: ""
    property string emailErrorAction: ""        // "signInInstead" or ""
    readonly property string emailErrorActionWords: text ? String(text.actionWords(emailErrorAction)) : ""
    property string passwordError: ""

    // ---- the press under way ----
    property string busy: ""                    // "" | "signin" | "create" | "resetStart" | "resetComplete" | "online" | "check" | "restore"
    property string done: ""                    // "" | "signin" | "create": the button says it worked
    readonly property bool linksLive: busy === "" && done === ""
    readonly property bool restoring: busy === "restore"
    readonly property string restoringWords: text ? String(text.restoring(serverName, serverAddress)) : ""
    readonly property string buttonWords: {
        if (!text) return ""
        if (face === "server") return String(text.buttonWords("continue", busy === "check" ? "busy" : ""))
        if (face === "create") return String(text.buttonWords("create", stateOf("create")))
        if (face === "password") {
            var step = resetStep === 1 ? "resetStart" : "resetComplete"
            return String(text.buttonWords(step, stateOf(step)))
        }
        return String(text.buttonWords("signIn", stateOf("signin")))
    }

    // ---- the line that belongs to no field ----
    property string problem: ""
    property string problemAction: ""           // "tryAgain" | "differentServer" | "signInInstead" | ""
    readonly property string problemActionWords: text ? String(text.actionWords(problemAction)) : ""

    // ---- the calm note ----
    readonly property string noticeShown: face !== "signin" ? ""
        : apiClient && apiClient.signInKeptUnanswered === true && !pressAnswered ? "keptUnanswered"
        : ownNotice !== "" ? ownNotice
        : frameNoticeGone ? ""
        : noticeKind === "signedOut" || noticeKind === "online" ? noticeKind : ""
    readonly property string noticeWords: !text || noticeShown === "" ? ""
        : noticeShown === "keptUnanswered" ? String(text.keptUnanswered(serverName, serverAddress))
        : String(text.noticeWords(noticeShown))

    // ---- the servers ----
    property var homeRows: []                   // [{ key, name, detail, state, inUse, address }]
    property var accountRows: []
    property int homeFound: 0                   // rows found at home ("This computer" is not one)
    property bool lookingHome: false
    readonly property string homeWords: !text || homeFound > 0 ? ""
        : serverStore && serverStore.homeProblem !== "" ? String(serverStore.homeProblem)
        : lookingHome ? text.homeLooking : text.homeNone
    readonly property bool accountShown: onlineSignedIn
    readonly property string accountWords: serverStore && text && accountRows.length === 0 ? String(text.accountLine(serverStore.accountEmptyWords)) : ""
    property string chosenKey: ""
    property string addressTyped: ""
    property string addressError: ""
    readonly property bool canContinue: busy === "" && (chosenKey !== "" || addressTyped.trim() !== "")
    property bool moreOpen: false
    readonly property string reach: serverStore ? String(serverStore.reach) : "auto"
    readonly property var reachOptions: serverStore ? serverStore.reachOptions : []

    // ---- the online account ----
    property string onlineAddress: ""
    property string onlineEmail: ""
    property string onlinePassword: ""
    property string onlineAddressError: ""
    property string onlineEmailError: ""
    property string onlinePasswordError: ""
    property string onlineProblem: ""
    property string onlineAction: ""            // "signIn" | "create" while busy is "online"
    readonly property bool onlineSignedIn: serverStore ? serverStore.onlineSignedIn === true : false
    readonly property string onlineSignInWords: text ? String(text.buttonWords("onlineSignIn", busy === "online" && onlineAction === "signIn" ? "busy" : "")) : ""
    readonly property string onlineCreateWords: text ? String(text.buttonWords("onlineCreate", busy === "online" && onlineAction === "create" ? "busy" : "")) : ""

    // ---- a new password ----
    property int resetStep: 1
    property bool codeOpen: false
    property string code: ""                    // a code the person typed
    property string codeError: ""
    property string newPassword: ""
    property string newPasswordError: ""
    // The code the server handed back at step one. Never for showing: no face binds to it, and
    // nothing writes it anywhere.
    property string resetCodeNotForShowing: ""

    // A face moves the keyboard where the store says; `select` selects the field's text.
    signal focusWanted(string field, bool select)
    // The store emptied the password fields; a face empties its own.
    signal fieldsCleared()

    // ---- inside ----
    property double pressNumber: 0
    property string lastPress: ""
    property var gaveUp: ({})                   // number -> busy kind, presses that gave up
    property bool openedAlready: false
    property bool frameNoticeGone: false
    // The server has answered a press of the card's own (well or with a refusal): the calm line
    // that it isn't answering is not said, until a later renewal again ends without an answer.
    // Set in finished; let go at every renewal's end (refreshInFlight false: the client
    // tells it before it marks the sign-in kept unanswered, and signInKeptUnansweredChanged comes
    // only when the flag changes, not for a renewal that ends while it stays true) and when the
    // flag turns true.
    property bool pressAnswered: false
    property string ownNotice: ""
    property bool personChose: false
    property var names: ({})                    // tidy address -> the name its Elixir server gave
    property string inUseName: ""
    property var rowNames: ({})                 // row key -> its own name, "" when it has none
    property var rowChecks: ({})                // tidy address -> { state, number }
    property var checkNumbers: ({})             // number -> tidy address, for the rows' checks
    property double typedNumber: 0
    property var typedTry: null                 // { first, address, retry }
    // A sign-in or a new account pressed while a renewal of the kept sign-in is out: held, busy as
    // pressed, until that renewal ends. { kind, email, password }.
    property var held: null
    // The face opened from the sign-in face offers the server in use while the person has not
    // chosen.
    property bool offerInUse: false

    function stateOf(kind) { return busy === kind ? "busy" : done === kind ? "done" : "" }
    function tidyOf(address) {
        if (!serverStore) {
            return String(address || "")
        }
        var checked = serverStore.checkAddress(address)
        return checked.ok ? checked.address : ""
    }
    function withKey(map, key, value) {
        var out = ({})
        for (var k in map) {
            out[k] = map[k]
        }
        if (value === undefined) {
            delete out[key]
        } else {
            out[key] = value
        }
        return out
    }

    // ---- typing: kept here, written nowhere ----
    function typeEmail(value) { email = String(value); emailError = ""; emailErrorAction = "" }
    function typePassword(value) { password = String(value); passwordError = "" }
    function typeCode(value) { code = String(value); codeError = "" }
    function typeNewPassword(value) { newPassword = String(value); newPasswordError = "" }
    function typeOnlineAddress(value) { onlineAddress = String(value); onlineAddressError = "" }
    function typeOnlineEmail(value) { onlineEmail = String(value); onlineEmailError = "" }
    function typeOnlinePassword(value) { onlinePassword = String(value); onlinePasswordError = "" }
    function typeAddress(value) {
        dropTypedCheck()
        addressTyped = String(value)
        addressError = ""
        chosenKey = ""
        personChose = true
    }

    // ---- the faces ----
    function showFace(name) {
        if (!linksLive || (name !== "signin" && name !== "server" && name !== "create" && name !== "password")) {
            return
        }
        clearLines()
        var from = face
        face = name
        if (name === "server" && from !== "server" && !firstStart) {
            offerInUse = true
            offerServerInUse()
        }
    }
    // The server in use is offered as chosen when its row can be chosen as the face decides (it
    // has an address and answers or is being checked), never over the person's own choice.
    function offerServerInUse() {
        if (!offerInUse || face !== "server" || personChose || chosenKey !== "") {
            return
        }
        var shown = onlineSignedIn ? homeRows.concat(accountRows) : homeRows
        for (var i = 0; i < shown.length; ++i) {
            var row = shown[i]
            if (row.inUse && row.address !== "" && (row.state === "answers" || row.state === "checking")) {
                chosenKey = row.key
                return
            }
        }
    }
    // The reset is forgotten whenever the card leaves the new-password face, by any road.
    onFaceChanged: {
        if (face !== "password") forgetReset()
        if (face !== "server") offerInUse = false
    }
    function back() {
        if (!linksLive || !canGoBack) {
            return
        }
        if (face === "password") {
            forgetReset()
        }
        clearLines()
        face = "signin"
    }
    function clearLines() {
        problem = ""
        problemAction = ""
        emailError = ""
        emailErrorAction = ""
        passwordError = ""
        codeError = ""
        newPasswordError = ""
        setupCodeError = ""
    }
    function act(action) {
        if (action === "tryAgain") {
            tryAgain()
        } else if (action === "differentServer") {
            showFace("server")
        } else if (action === "signInInstead") {
            showFace("signin")
        }
    }
    // What the big button does; Enter in a field does the same.
    function submit() {
        if (face === "server") {
            continueWithServer()
        } else if (face === "create") {
            createAccount()
        } else if (face === "password") {
            if (resetStep === 1) askReset()
            else finishReset()
        } else {
            signIn()
        }
    }
    function tryAgain() {
        if (busy !== "") {
            return
        }
        problem = ""
        problemAction = ""
        if (lastPress === "restore" && apiClient.refreshInFlight === true) {
            // The renewal that gave up is still out: its wait again, nothing sent.
            beginRestore()
            return
        }
        var wanted = ""
        if (lastPress === "restore" && apiClient.hasRefreshToken && !apiClient.refreshInFlight) {
            beginRestore()
            apiClient.restoreSession()
        } else if (lastPress === "create") {
            createAccount()
            wanted = "password"
        } else if (lastPress === "resetStart") {
            askReset()
            wanted = "email"
        } else if (lastPress === "resetComplete") {
            finishReset()
            wanted = "newPassword"
        } else {
            signIn()
            wanted = "password"
        }
        // The line and its link are gone: the keyboard goes where the press belongs. A
        // press that did not go has already moved it to the field it needs.
        if (wanted !== "" && busy !== "") {
            focusWanted(wanted, false)
        }
    }

    // ---- the four account requests (S4, S6, S7) ----
    // True when both fields are filled; otherwise says so under each and moves the keyboard.
    function filled(newAccount) {
        emailError = email.trim() === "" ? text.enterEmail : ""
        passwordError = password === "" ? text.enterPassword
            : newAccount && password.length < 8 ? text.tooShort : ""
        if (emailError !== "") {
            focusWanted("email", false)
        } else if (passwordError !== "") {
            focusWanted("password", passwordError === text.tooShort)
        }
        return emailError === "" && passwordError === ""
    }
    function keepEmail(mail) {
        if (String(sessionManager.email || "") !== mail) {
            sessionManager.email = mail
        }
    }
    function beginPress(kind) {
        held = null                             // an older held press never goes with a new one
        clearLines()
        ownNotice = ""
        frameNoticeGone = true
        busy = kind
        lastPress = kind
        giveUpTimer.restart()
    }
    function signIn() {
        if (busy !== "" || done !== "" || !filled(false)) {
            return
        }
        pressOrHold("signin", email.trim(), password)
    }
    function createAccount() {
        if (busy !== "" || done !== "" || !filled(true)) {
            return
        }
        if (setupCodeAsked && setupCode.trim() === "") {
            // The set-up code was asked for and nothing is typed in its field: nothing is sent.
            setupCodeError = text.setupCodeEmpty
            focusWanted("setupCode", false)
            return
        }
        pressOrHold("create", email.trim(), password)
    }
    // A renewal of the kept sign-in is out: the press waits for it, so that two sign-ins never
    // race. Otherwise it is sent at once.
    function pressOrHold(kind, mail, secret) {
        beginPress(kind)
        if (apiClient.refreshInFlight === true && apiClient.hasRefreshToken) {
            held = { kind: kind, email: mail, password: secret }
            return
        }
        sendPress(kind, mail, secret)
    }
    function sendPress(kind, mail, secret) {
        keepEmail(mail)
        pressNumber = Number(kind === "create" ? apiClient.createAccount(mail, secret, setupCodeToSend()) : apiClient.signIn(mail, secret))
    }
    // The renewal under a held press ended. What became of it is judged a turn later, on what it
    // left: the client tells refreshInFlight before it lets a key go (finishRefreshFailure), and
    // a renewal can get its key and then fail its session check, so the key seen here is not to
    // be trusted.
    function renewalEnded() {
        if (held === null) {
            return
        }
        Qt.callLater(root.sendHeld)
    }
    // A key held: the renewal signed the person in; the press is dropped and whoever opens the
    // app today opens it (the frame on sessionRestored, the page's lookForSignIn otherwise). No
    // sign-in kept any more: the renewal was refused and the frame is building the sign-in page
    // again with its signed-out note; the press is dropped and never sent. Otherwise no answer
    // came and the sign-in is still kept: the press is sent. A page that has gone holds nothing
    // (leave and the store's end empty `held`).
    function sendHeld() {
        var press = held
        if (press === null || busy !== press.kind || apiClient.refreshInFlight === true) {
            return
        }
        held = null
        if (String(apiClient.authToken || "") !== "" || !apiClient.hasRefreshToken) {
            busy = ""
            giveUpTimer.stop()
            return
        }
        sendPress(press.kind, press.email, press.password)
    }
    function askReset() {
        if (busy !== "" || done !== "") {
            return
        }
        var mail = email.trim()
        emailError = mail === "" ? text.enterEmail : ""
        if (emailError !== "") {
            focusWanted("email", false)
            return
        }
        keepEmail(mail)
        beginPress("resetStart")
        pressNumber = Number(apiClient.askPasswordReset(mail))
    }
    function finishReset() {
        if (busy !== "" || done !== "") {
            return
        }
        var typed = codeOpen ? code.trim() : ""
        var useCode = typed !== "" ? typed : resetCodeNotForShowing
        newPasswordError = newPassword === "" ? text.enterPassword : newPassword.length < 8 ? text.tooShort : ""
        if (useCode === "") {
            codeOpen = true
            focusWanted("code", false)
            return
        }
        if (newPasswordError !== "") {
            focusWanted("newPassword", true)
            return
        }
        beginPress("resetComplete")
        pressNumber = Number(apiClient.finishPasswordReset(useCode, newPassword))
    }
    // "Have a reset code?": a field for a code in place of the kept one.
    function openCode() {
        if (!linksLive) {
            return
        }
        codeOpen = true
        resetStep = 2
        focusWanted("code", false)
    }
    function forgetReset() {
        resetStep = 1
        codeOpen = false
        code = ""
        codeError = ""
        newPassword = ""
        newPasswordError = ""
        resetCodeNotForShowing = ""
        codeAsked = false
    }

    // One accountRequestFinished per number. Only the press under way is shown; a press that
    // gave up still signs the person in if it worked (rule 3).
    function finished(id, ok, detail) {
        if (id === 0) {
            return
        }
        if ((id === pressNumber || gaveUp[id] !== undefined) && detail && detail.answered === true) {
            pressAnswered = true
        }
        if (id !== pressNumber) {
            var late = gaveUp[id]
            if (late !== undefined) {
                gaveUp = withKey(gaveUp, id, undefined)
                if (ok === true && (late === "signin" || late === "create")) {
                    signedIn(late)
                } else if (ok === true && late === "resetComplete" && (busy === "" || busy === "resetComplete")) {
                    // The password did change. It wins over a "Try again" that sent the
                    // same code meanwhile: that press's number is let go, so its own answer is
                    // not shown.
                    pressNumber = 0
                    busy = ""
                    giveUpTimer.stop()
                    resetDone()
                }
            }
            return
        }
        var kind = busy
        pressNumber = 0
        busy = ""
        giveUpTimer.stop()
        if (ok === true && (kind === "signin" || kind === "create")) {
            signedIn(kind)
            return
        }
        if (ok === true && kind === "resetStart") {
            resetCodeNotForShowing = String(detail.resetCode || "")
            codeError = ""
            resetStep = 2
            if (resetCodeNotForShowing === "") return askForCode()
            focusWanted("newPassword", false)
            return
        }
        if (ok === true && kind === "resetComplete") {
            resetDone()
            return
        }
        show(text.said(detail, serverName, serverAddress), kind)
    }
    // An answer, in words, where it belongs.
    function show(said, kind) {
        var field = String(said.field || "")
        if (field === "email") {
            emailError = said.words
            emailErrorAction = said.action
            focusWanted("email", true)
        } else if (field === "password") {
            passwordError = said.words
            focusWanted("password", true)
        } else if (field === "newPassword") {
            newPasswordError = said.words
            focusWanted("newPassword", true)
        } else if (field === "code" && codeOpen && code.trim() !== "") {
            codeError = said.words
            focusWanted("code", true)
        } else if (field === "setupCode") {
            askForSetupCode(said.words)
        } else if (field === "code") {
            // The kept code was refused: the person starts again from the first step. The faces
            // empty their new-password and code fields, and the keyboard leaves them.
            forgetReset()
            fieldsCleared()
            problem = said.words
            problemAction = ""
            focusWanted("email", false)
        } else {
            // A server that no longer takes new accounts asks for no set-up code either.
            if (kind === "create" && said.words === text.signupClosed) forgetSetupCode()
            problem = said.words
            problemAction = said.action
        }
    }
    function resetDone() {
        var mail = email
        forgetReset()
        password = ""
        fieldsCleared()
        email = mail
        clearLines()
        face = "signin"
        ownNotice = "passwordChanged"
        focusWanted("password", false)
    }
    // The press after 30 seconds without its answer: say that no answer came, nothing more.
    function giveUp() {
        var kind = busy
        if (kind === "" || kind === "check") {
            return
        }
        giveUpTimer.stop()
        busy = ""
        held = null                             // a held press is never sent after its give-up
        if (kind === "online") {
            onlineAction = ""
            onlineProblem = text.onlineNotAnswering
            return
        }
        if (pressNumber !== 0) {
            gaveUp = withKey(gaveUp, pressNumber, kind)
            pressNumber = 0
        }
        if (kind === "restore") {
            face = "signin"
        }
        var said = text.gaveUp(serverName, serverAddress)
        problem = said.words
        problemAction = said.action
    }

    // ---- signed in (S5) ----
    function signedIn(kind) {
        if (pressNumber !== 0) {
            gaveUp = withKey(gaveUp, pressNumber, busy)
            pressNumber = 0
        }
        // A typed address being checked is not taken under a sign-in just made.
        dropTypedCheck()
        held = null
        busy = ""
        giveUpTimer.stop()
        clearLines()
        done = kind
        signedInMoment.restart()
    }
    // What the classic page's onLoginSucceeded did (views/ConnectServerView.qml at client
    // commit 9f9c81c), in its order. The page calls it too
    // for a sign-in that appears by itself.
    function opened() {
        if (openedAlready) {
            return
        }
        openedAlready = true
        signedInMoment.stop()
        giveUpTimer.stop()
        busy = ""                                       // 612 endAccountAuth()
        if (done === "") {
            done = "signin"                             // 613 the line that says it worked
        }
        clearSecrets()
        forgetSetupCode()                               // the account is made: its field goes too
        apiClient.fetchLibrary()                        // 614
        var stack = stackView
        if (stack) {
            stack.clear()                               // 616
            // The frame decides what comes first after a sign-in: the first start for the person
            // who runs the server, else the library. A stack with no frame (made in tests) gets setupPage.
            var first = stack.frame && typeof stack.frame.firstPage === "function"
                ? stack.frame.firstPage("home", stack, true)
                : { source: setupPage, properties: { stackView: stack } }
            stack.push(first.source, first.properties)  // 617
        }
    }
    function clearSecrets() {
        password = ""
        newPassword = ""
        onlinePassword = ""
        code = ""
        resetCodeNotForShowing = ""
        setupCode = ""
        held = null
    }
    // The page is going: nothing secret stays.
    function leave() {
        clearSecrets()
        fieldsCleared()
    }

    // ---- choosing a server (S1, S2, S3) ----
    function chooseServer(key) {
        dropTypedCheck()
        chosenKey = String(key || "")
        personChose = true
        addressError = ""
    }
    function rowOf(key) {
        var all = homeRows.concat(accountRows)
        for (var i = 0; i < all.length; ++i) {
            if (all[i].key === key) {
                return all[i]
            }
        }
        return null
    }
    function continueWithServer() {
        if (busy !== "") {
            return
        }
        addressError = ""
        if (chosenKey !== "") {
            var row = rowOf(chosenKey)
            if (row !== null && row.address !== "") {
                var onAccount = accountRows.some(function(one) { return one.key === row.key })
                takeAddress(row.address, row.key === "thisComputer" ? "" : String(rowNames[row.key] || ""),
                            onAccount ? row.serverId : "")
            }
            return
        }
        var checked = serverStore.checkAddress(addressTyped)
        if (!checked.ok) {
            addressError = checked.problem
            focusWanted("address", true)
            return
        }
        typedTry = { first: checked.address, address: checked.address,
                     retry: !hasPort(checked.address) && checked.address.indexOf("http://") === 0 }
        askTyped(checked.address)
    }
    // Whether a tidy address names its port.
    function hasPort(address) {
        var rest = String(address).replace(/^[a-z]+:\/\//, "")
        return rest.charAt(0) === "[" ? /\]:\d+$/.test(rest) : rest.indexOf(":") >= 0
    }
    function askTyped(address) {
        busy = "check"
        typedTry.address = address
        checkGiveUp.restart()
        typedNumber = Number(apiClient.checkServer(address))
    }
    function dropTypedCheck() {
        if (typedNumber !== 0 || busy === "check") {
            typedNumber = 0
            typedTry = null
            checkGiveUp.stop()
            if (busy === "check") {
                busy = ""
            }
        }
    }
    function typedAnswered(result) {
        typedNumber = 0
        checkGiveUp.stop()
        var tried = typedTry
        if (result.isElixir === true) {
            busy = ""
            takeAddress(tried.address, String(result.name || ""), "")
            return
        }
        if (result.answered !== true && tried.retry) {
            tried.retry = false
            askTyped(tried.first + ":44301")
            return
        }
        busy = ""
        typedTry = null
        addressError = result.answered === true ? text.notElixir : text.nothingAnsweredAt(tried.first)
        focusWanted("address", true)
    }
    // The one place the server's address is written. `serverId` is the online account's id of
    // the row taken, "" for a row found at home and for a typed address: as the classic page's
    // "Use" wrote it (views/ConnectServerView.qml). The address already
    // saved writes nothing, unless the row taken carries an id of the online account that
    // differs from the saved one: then the id alone.
    function takeAddress(address, name, serverId) {
        var tidy = tidyOf(address)
        if (name !== "") {
            names = withKey(names, tidy, name)
        }
        forgetReset()
        var id = String(serverId || "")
        var moved = !serverStore.sameAddress(tidy, serverAddress)
        if (moved) {
            sessionManager.baseUrl = tidy
            forgetSetupCode()
            // A password typed for one server is not carried to another.
            password = ""
            fieldsCleared()
        }
        if ((moved || id !== "") && String(sessionManager.selectedServerId || "") !== id) {
            sessionManager.selectedServerId = id
        }
        firstStart = false
        chosenKey = ""
        personChose = false
        clearLines()
        face = "signin"
        if (apiClient.hasRefreshToken && !apiClient.refreshInFlight && String(apiClient.authToken || "") === "") {
            beginRestore()
            apiClient.restoreSession()
        }
    }
    function beginRestore() {
        busy = "restore"
        lastPress = "restore"
        face = "signin"
        giveUpTimer.restart()
    }
    // A kept sign-in is being brought back while the card shows and nothing of the card's own is
    // under way: the app's start, which asks for it just after the card is made. Not the frame's
    // half-minute check of a sign-in kept unanswered, which leaves the fields with the calm line.
    function restoreBegan() {
        if (busy !== "" || done !== "" || !apiClient.hasRefreshToken || String(apiClient.authToken || "") !== ""
                || apiClient.signInKeptUnanswered === true) {
            return
        }
        beginRestore()
    }
    function endRestore() {
        if (busy !== "restore") {
            return
        }
        busy = ""
        giveUpTimer.stop()
        face = "signin"
    }

    // ---- the servers' rows (S8) ----
    function isThisComputer(address) {
        var host = String(tidyOf(address)).replace(/^[a-z]+:\/\//, "").replace(/:\d+$/, "")
        return host === "127.0.0.1" || host === "localhost" || host === "[::1]"
    }
    // A row's state from the card's own check of its address; a check is asked for once.
    function stateFor(address) {
        if (address === "") {
            return "noAddress"
        }
        var check = rowChecks[address]
        if (check === undefined) {
            var number = Number(apiClient.checkServer(address))
            rowChecks = withKey(rowChecks, address, { state: "checking", number: number })
            checkNumbers = withKey(checkNumbers, number, address)
            return "checking"
        }
        return check.state
    }
    function readList(model, out, named) {
        for (var i = 0; model && i < model.count; ++i) {
            var row = model.get(i)
            if (!row) {
                continue
            }
            var endpoint = String(row.selectedEndpoint || "")
            var address = endpoint === "" ? "" : tidyOf(endpoint)
            var key = String(row.key || "")
            named[key] = String(row.name || "").trim()
            out.push({
                key: key,
                serverId: String(row.serverId || ""),   // the online account's id; Continue writes it
                name: String(serverStore.nameOf(row)),
                detail: String(text.rowDetail(endpoint, String(row.selectedNetwork || ""))),
                state: stateFor(address),
                inUse: address !== "" && serverStore.sameAddress(address, serverAddress),
                address: address
            })
        }
    }
    function rebuildRows() {
        if (!serverStore || !serverDiscovery || !text) {
            return
        }
        var named = ({})
        var home = []
        var account = []
        readList(serverDiscovery.mdnsModel, home, named)
        readList(serverDiscovery.registryModel, account, named)
        var found = home.length
        var saved = tidyOf(serverAddress)
        var listed = home.concat(account).some(function(row) { return row.inUse })
        if (saved !== "" && !listed && isThisComputer(saved)) {
            home.push({ key: "thisComputer", serverId: "", name: text.thisComputer, detail: String(text.rowDetail(saved, "")),
                        state: stateFor(saved), inUse: true, address: saved })
        } else if (saved !== "") {
            stateFor(saved)                     // the saved server's own check, for its name
        }
        var inUse = ""
        var shown = onlineSignedIn ? home.concat(account) : home
        for (var i = 0; i < shown.length && inUse === ""; ++i) {
            if (shown[i].inUse && named[shown[i].key]) {
                inUse = named[shown[i].key]
            }
        }
        rowNames = named
        inUseName = inUse
        homeFound = found
        homeRows = home
        accountRows = account
        // A choice whose row has gone is no choice.
        if (chosenKey !== "" && !shown.some(function(row) { return row.key === chosenKey })) {
            chosenKey = ""
            personChose = false
        }
        // A first start offers the first server that answers; it is taken only at Continue.
        if (firstStart && !personChose && chosenKey === "") {
            for (var j = 0; j < shown.length; ++j) {
                if (shown[j].state === "answers") {
                    chosenKey = shown[j].key
                    break
                }
            }
        }
        // The server in use, offered when the face opened, while it can be chosen.
        if (offerInUse && !personChose && chosenKey !== "") {
            var offered = shown.filter(function(row) { return row.key === chosenKey })[0]
            if (offered && offered.state !== "answers" && offered.state !== "checking") {
                chosenKey = ""
            }
        }
        offerServerInUse()
    }
    function rowChecked(id, result) {
        var address = checkNumbers[id]
        if (address === undefined) {
            return
        }
        checkNumbers = withKey(checkNumbers, id, undefined)
        var elixir = result.isElixir === true
        rowChecks = withKey(rowChecks, address, { state: elixir ? "answers" : "notAnswering", number: 0 })
        var name = String(result.name || "").trim()
        if (elixir && name !== "") {
            names = withKey(names, address, name)
        }
        rebuildRows()
    }
    // "Look again": look at home, ask the online account, check every row again. A second
    // press within two seconds does nothing more.
    function lookAgain() {
        if (lookAgainQuiet.running) {
            return
        }
        lookAgainQuiet.restart()
        var kept = ({})
        for (var address in rowChecks) {
            if (rowChecks[address].state === "checking") {
                kept[address] = rowChecks[address]
            }
        }
        rowChecks = kept
        lookHome()
        serverStore.askAccount()
        rebuildRows()
    }
    function lookHome() {
        lookingHome = true
        homeLookingTimer.restart()
        serverDiscovery.refreshMdns()
        // A message the same as the last one sends no word of its own, so it is read here.
        serverStore.take(String(serverDiscovery.statusMessage || ""), true)
    }
    function setReach(value) { serverStore.setReach(value) }
    function toggleMore() { moreOpen = !moreOpen }

    // ---- the online account (S9) ----
    function onlineSignIn() { onlineSend("signIn") }
    function onlineCreate() { onlineSend("create") }
    function onlineSend(action) {
        if (busy !== "") {
            return
        }
        onlineProblem = ""
        onlineAddressError = ""
        onlineEmailError = ""
        onlinePasswordError = ""
        var checked = serverStore.checkOnlineAddress(onlineAddress)
        if (!checked.ok) {
            onlineAddressError = checked.problem
            focusWanted("onlineAddress", true)
            return
        }
        var mail = onlineEmail.trim()
        onlineEmailError = mail === "" ? text.enterEmail : ""
        onlinePasswordError = onlinePassword === "" ? text.enterPassword
            : action === "create" && onlinePassword.length < 8 ? text.tooShort : ""
        if (onlineEmailError !== "") {
            focusWanted("onlineEmail", false)
            return
        }
        if (onlinePasswordError !== "") {
            focusWanted("onlinePassword", false)
            return
        }
        serverStore.setOnlineAddress(checked.address)      // written only when it differs
        if (String(sessionManager.controlPlaneEmail || "") !== mail) {
            sessionManager.controlPlaneEmail = mail
        }
        busy = "online"
        onlineAction = action
        giveUpTimer.restart()
        if (action === "create") {
            controlPlaneClient.signup(mail, onlinePassword)
        } else {
            controlPlaneClient.login(mail, onlinePassword)
        }
    }
    // The online account's calls give their answers no numbers, so an answer cannot be told
    // from another. A refusal is shown for the online press under way and not shown when none
    // is under way; a sign-in that worked always ends the press under way, whichever press it
    // answers, since the person is signed in either way. What is left: a late refusal of an
    // earlier press can be shown under a newer one until that one's own answer comes. A success
    // always wins.
    function onlineFailed(error) {
        if (busy !== "online") {
            return                              // no online press under way: nothing is shown
        }
        var action = onlineAction
        busy = ""
        onlineAction = ""
        giveUpTimer.stop()
        var said = text.onlineSaid(error, action)
        if (said.field === "password") {
            onlinePasswordError = said.words
            focusWanted("onlinePassword", true)
        } else if (said.field === "email") {
            onlineEmailError = said.words
            focusWanted("onlineEmail", true)
        } else {
            onlineProblem = said.words
        }
    }
    // A sign-in to the online account that worked, the press's own or a late one: the online
    // press under way ends, the online account's errors go, and its password goes.
    function onlineWorked() {
        if (busy === "online") {
            busy = ""
            onlineAction = ""
            giveUpTimer.stop()
        }
        onlineAddressError = ""
        onlineEmailError = ""
        onlinePasswordError = ""
        onlineProblem = ""
        onlinePassword = ""
        // Its field is only on the server face; another face's password field is not touched.
        if (face === "server") {
            fieldsCleared()
        }
        serverStore.askAccount()
    }

    // ---- the start ----
    // Once, when the store is complete; the page calls it too before it hands the store to the
    // card, so that the first face reads what the store started with whichever part completes
    // first.
    function start() {
        if (started) {
            return
        }
        started = true
        serverStore = serverStoreMaker.createObject(root)
        if (text && !text.serverStore) {
            text.serverStore = serverStore
        }
        begin()
    }
    // Reads what this computer keeps and says which face shows first.
    function begin() {
        email = String(sessionManager.email || "")
        keptEmail = email.trim()
        onlineAddress = String(sessionManager.registryUrl || "")
        onlineEmail = String(sessionManager.controlPlaneEmail || "")
        firstStart = keptEmail === "" && serverStore.sameAddress(serverAddress, defaultAddress)
        face = firstStart ? "server" : "signin"
        // The app's start may be bringing a kept sign-in back while the card is made.
        if (apiClient.refreshInFlight && apiClient.hasRefreshToken && String(apiClient.authToken || "") === "") {
            beginRestore()
        }
        // As the classic screen did at its start: look at home, and ask the online account when signed in to it.
        lookHome()
        serverStore.askAccount()
        rebuildRows()
    }
    Component.onCompleted: start()
    Component.onDestruction: clearSecrets()

    Component { id: serverStoreMaker; Settings.ServerStore {} }

    Connections {
        target: root.apiClient
        function onAccountRequestFinished(id, ok, detail) { root.finished(Number(id), ok, detail) }
        function onServerChecked(id, result) {
            var number = Number(id)
            if (number !== 0 && number === root.typedNumber) {
                root.typedAnswered(result)
            } else {
                root.rowChecked(number, result)
            }
        }
        function onRefreshInFlightChanged() {
            if (root.apiClient.refreshInFlight) {
                root.restoreBegan()
            } else {
                root.pressAnswered = false
                root.endRestore()
                root.renewalEnded()
            }
        }
        function onSignInKeptUnansweredChanged() {
            if (root.apiClient.signInKeptUnanswered === true) root.pressAnswered = false
        }
        function onSessionRestored() { root.endRestore() }
        function onSessionRestoreFailed(error) { root.endRestore() }
    }
    Connections {
        target: root.controlPlaneClient
        function onLoginSucceeded() { root.onlineWorked() }
        function onLoginFailed(error) { root.onlineFailed(error) }
    }
    Connections {
        target: root.sessionManager
        function onBaseUrlChanged() { root.rebuildRows() }
    }
    Connections {
        target: root.serverDiscovery ? root.serverDiscovery.mdnsModel : null
        function onCountChanged() { root.rebuildRows() }
        function onDataChanged() { root.rebuildRows() }
        function onModelReset() { root.rebuildRows() }
        function onRowsInserted() { root.rebuildRows() }
        function onRowsRemoved() { root.rebuildRows() }
    }
    Connections {
        target: root.serverDiscovery ? root.serverDiscovery.registryModel : null
        function onCountChanged() { root.rebuildRows() }
        function onDataChanged() { root.rebuildRows() }
        function onModelReset() { root.rebuildRows() }
        function onRowsInserted() { root.rebuildRows() }
        function onRowsRemoved() { root.rebuildRows() }
    }
    Connections {
        target: root.serverStore
        function onOnlineSignedInChanged() { root.rebuildRows() }
    }

    Timer {
        id: giveUpTimer
        objectName: "accountAuthGiveUp"
        interval: root.giveUpAfter
        onTriggered: root.giveUp()
    }
    Timer {
        id: checkGiveUp
        objectName: "serverCheckGiveUp"
        interval: root.checkGiveUpAfter
        onTriggered: if (root.typedNumber !== 0) root.typedAnswered({ answered: false, isElixir: false })
    }
    Timer {
        id: homeLookingTimer
        objectName: "homeLookingTimer"
        interval: root.lookingFor
        onTriggered: root.lookingHome = false
    }
    Timer {
        id: lookAgainQuiet
        objectName: "lookAgainQuiet"
        interval: root.lookAgainQuietFor
    }
    Timer {
        id: signedInMoment
        objectName: "signedInMoment"
        interval: root.signedInFor
        onTriggered: {
            if (String(root.apiClient.authToken || "") !== "") {
                root.opened()
            } else {
                root.done = ""
            }
        }
    }

    // ---- a reset started without a code, the set-up code (S11, S12) ----

    // A reset's start that handed back no code: the person who runs the server gives one, so the
    // field for it shows at once, with its line (text.resetCodeAsk), and takes the keyboard.
    property bool codeAsked: false
    function askForCode() {
        codeAsked = true
        codeOpen = true
        focusWanted("code", false)
    }

    // The first account's set-up code. Its field shows on the create face only once the server
    // has asked for it (setup_code_required); what is typed in the other fields stays. An empty
    // code is never sent. Back and a change of face keep the field and what is in it.
    property bool setupCodeAsked: false
    property string setupCode: ""
    property string setupCodeError: ""
    function typeSetupCode(value) { setupCode = String(value); setupCodeError = "" }
    function setupCodeToSend() { return setupCodeAsked ? setupCode.trim() : "" }
    // `words` is "" when the field is asked for, the error under it when the code was wrong.
    function askForSetupCode(words) {
        setupCodeAsked = true
        setupCodeError = String(words || "")
        focusWanted("setupCode", setupCodeError !== "")
    }
    // The code belongs to the server that asked for it, and to the first account only.
    function forgetSetupCode() {
        setupCodeAsked = false
        setupCode = ""
        setupCodeError = ""
    }
}
