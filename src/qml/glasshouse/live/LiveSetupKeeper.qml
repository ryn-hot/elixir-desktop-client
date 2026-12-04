import QtQuick

// What the Settings place keeps of Live TV set-up while it lives: the word of the row "Protect
// Live TV" (the rule for everyone, in the choice's own words, in the "needs you" tone while that
// rule, or a profile's own rule, needs a VPN the server says is not ready), whether Live TV was found switched
// off, and the "Set just now" notes of who can watch, which the set-up page writes here when a
// change's answer arrives. Not visual. The Settings page makes one and hands it to the set-up page.
//
// It has no tie to the Live connection. It reads the VPN rule through apiClient only, and only
// when the Settings part asks it to (read(): when the part is shown, at a new sign-in, at a change
// of the session), outside any ticket, as the part always read it. It never reads by itself. A
// client that has no such read is asked nothing.
//
// Whatever apiClient hands over is copied at once: a value kept from its property would read the
// next answer. The notes go at a sign-out, at another server and at another profile, not at a
// change of rights alone.
Item {
    id: root
    visible: false

    property bool isOwner: false
    property bool mayProtect: false
    // A copy of the VPN rule's status, taken at each change the client tells; {} when none.
    property var status: ({})
    // The rule for everyone as the server picks it: the stronger of its own default and the rule
    // saved for everyone, equally strong the saved one; "" with nothing known.
    readonly property string everyoneMode: everyoneOf(status)
    property bool reading: false
    property bool liveOff: false
    readonly property string protectWord: lookNow().word
    readonly property string protectTone: lookNow().tone
    readonly property string offText: offPanel().text
    readonly property string offLine: offPanel().line
    // { "<providerId>/<profileId>": { canBrowse, canPlay } }
    property var notes: ({})

    property string heldProfile: ""
    readonly property string egressPath: "/api/v1/live/admin/egress"
    // Reads this keeper asked for that have not ended, and whether a failure of the read was
    // told since the last of them was asked. The client has no number for this read, and tells
    // no change when an answer equals the one it holds, so the keeper hears its read's end by
    // the busy mark falling, and decides a turn later: the client lowers the mark before it
    // tells a refusal.
    property int asked: 0
    property bool failedSince: false

    LiveText { id: liveText }
    LiveSetupText { id: setupText }

    Component.onCompleted: {
        readPerson()
        heldProfile = profileNow()
        // A status read before this keeper was made: the client tells no change for an equal
        // answer, so it is taken here. A client without it has none.
        if (apiClient && apiClient.liveEgressStatus !== undefined) {
            status = deep(apiClient.liveEgressStatus) || {}
        }
    }

    function str(value) {
        return value === undefined || value === null ? "" : String(value)
    }
    function profileNow() {
        return apiClient ? str(apiClient.activeProfileId) : ""
    }
    function hasRight(name) {
        var rights = apiClient ? apiClient.capabilities : null
        return rights !== null && rights !== undefined && typeof rights.indexOf === "function" && rights.indexOf(name) >= 0
    }
    function readPerson() {
        isOwner = apiClient ? str(apiClient.homeRole) === "owner" : false
        mayProtect = isOwner && hasRight("live_manage") && hasRight("settings_manage")
    }
    // A plain copy, all the way down, of what the client handed over.
    function deep(value) {
        if (value === null || value === undefined) {
            return null
        }
        if (typeof value !== "object") {
            return value
        }
        if (value instanceof Array) {
            var list = []
            for (var i = 0; i < value.length; ++i) {
                list.push(deep(value[i]))
            }
            return list
        }
        var map = {}
        for (var key in value) {
            map[key] = deep(value[key])
        }
        return map
    }
    function everyoneOf(given) {
        if (given === null || given === undefined || Object.keys(given).length === 0) {
            return ""
        }
        return setupText.everyoneRuleOf(given).mode
    }
    function lookNow() {
        if (liveOff) {
            return { word: "", tone: "" }
        }
        if (everyoneMode === "") {
            return reading ? setupText.rowWord("keeper", "reading") : { word: "", tone: "" }
        }
        var look = setupText.rowWord("keeper", everyoneMode)
        if (needsVpnNow()) {
            return { word: look.word, tone: "attention" }
        }
        return look
    }
    // Whether the rule for everyone needs the VPN while the server says it is not ready: the
    // set-up page's orange line for everyone stands then, and the row's word takes the "needs you"
    // tone with it. A status that says nothing of it is not taken as not ready.
    // A profile's own rule that needs the VPN puts the orange line on the page too, under a rule
    // for everyone that does not.
    function needsVpnNow() {
        if (status === null || status === undefined || status.ready !== false) {
            return false
        }
        if (setupText.modeStrength(everyoneMode) > 0) {
            return true
        }
        var rows = setupText.listOf(status.assignments)
        for (var i = 0; i < rows.length; ++i) {
            var row = rows[i]
            if (row !== null && typeof row === "object" && str(row.scopeType) === "profile" && str(row.scopeKey) !== ""
                    && setupText.modeStrength(setupText.ruleInForceOf(status, "", str(row.scopeKey)).mode) > 0) {
                return true
            }
        }
        return false
    }
    function offPanel() {
        return liveText.panel("off", { isOwner: isOwner })
    }

    // The one way it reads: when the Settings part asks.
    function read() {
        if (!apiClient || typeof apiClient.fetchLiveEgressStatus !== "function") {
            return
        }
        reading = true
        asked += 1
        failedSince = false
        // Kept before the call: the client may refuse inside it.
        apiClient.fetchLiveEgressStatus()
    }
    // A turn after the busy mark fell: a read this keeper asked for ended. With no failure told
    // since, it ended well, and the client holds its answer, told or not.
    function readEnded() {
        if (asked <= 0) {
            return
        }
        asked = 0
        if (failedSince) {
            return
        }
        var held = apiClient ? deep(apiClient.liveEgressStatus) || {} : {}
        if (Object.keys(held).length === 0) {
            return
        }
        status = held
        liveOff = false
    }
    // The set-up page tells what it found.
    function liveFound(off) {
        liveOff = off === true
    }
    function setNote(providerId, profileId, canBrowse, canPlay) {
        var next = {}
        for (var key in notes) {
            next[key] = notes[key]
        }
        next[str(providerId) + "/" + str(profileId)] = { canBrowse: canBrowse === true, canPlay: canPlay === true }
        notes = next
    }
    // "", "watch", "browse" or "none": the choice a change here set.
    function noteOf(providerId, profileId) {
        var held = notes[str(providerId) + "/" + str(profileId)]
        if (held === undefined) {
            return ""
        }
        return held.canPlay ? "watch" : held.canBrowse ? "browse" : "none"
    }
    function forget() {
        notes = ({})
        status = ({})
        reading = false
        liveOff = false
        asked = 0
        failedSince = false
    }

    Connections {
        target: apiClient
        ignoreUnknownSignals: true
        function onLiveEgressChanged() {
            root.status = root.deep(apiClient.liveEgressStatus) || {}
            root.reading = false
            if (Object.keys(root.status).length > 0) {
                root.liveOff = false
            }
        }
        function onLiveEgressLoadingChanged() {
            if (apiClient.liveEgressLoading !== true) {
                root.reading = false
                if (root.asked > 0) {
                    Qt.callLater(root.readEnded)
                }
            }
        }
        function onRequestFailedDetailed(endpoint, error) {
            if (root.str(endpoint) === root.egressPath && error && root.str(error.code) === "LIVE_PROVIDER_NOT_FOUND") {
                root.liveOff = true
            }
        }
        function onRequestFailed(endpoint, message) {
            if (root.str(endpoint) === root.egressPath) {
                root.reading = false
                root.failedSince = true
            }
        }
        function onSessionStateChanged() {
            root.readPerson()
            var profile = root.profileNow()
            if (profile !== root.heldProfile) {
                root.heldProfile = profile
                root.forget()
            }
        }
        function onAuthTokenChanged() {
            if (root.str(apiClient.authToken) === "") {
                root.forget()
            }
        }
        function onBaseUrlChanged() {
            root.forget()
        }
    }
}
