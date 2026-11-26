import QtQuick
import ".."

// The connection half of This server: the address this app uses, how it reaches the server, and
// the other servers it can see.
//
// All of it is kept on this computer, so nothing here waits for an answer: a change takes effect
// at once and the row says "Saved". Switching servers is the one drastic thing, and it asks
// first; the frame then takes the person to the sign-in page by itself.
SettingsPart {
    id: root
    readonly property Item store: page !== null ? page.server : null
    // The lists look for servers by themselves each time the group comes into sight. The store
    // is reached through the pane itself: when the page is handed to the pane, `shown()` can come
    // before `page` and `store` above have caught up.
    onShown: {
        var now = pane !== null && pane.page !== null ? pane.page.server : null
        if (now !== null) {
            now.load()
        }
    }

    // One server in either list. The roles it shows are read through the store, which turns a
    // row into words; a press works from the facts as they were when it was pressed.
    component ServerLine: SubRow {
        id: line
        required property var model
        required property int index
        required property string name
        required property string selectedEndpoint
        required property string selectedNetwork
        required property bool selectedReachable
        required property string selectedDetail
        required property string wanEndpoint
        property string list: "home"
        property Item row: null                    // the setting the list is in, for "Saved"
        readonly property var facts: ({
            name: name, selectedEndpoint: selectedEndpoint, selectedNetwork: selectedNetwork,
            selectedReachable: selectedReachable, selectedDetail: selectedDetail, wanEndpoint: wanEndpoint,
            lanAddresses: model.lanAddresses
        })
        readonly property bool current: root.store !== null && root.store.isCurrent(facts)
        readonly property var answer: root.store !== null ? root.store.answerOf(facts) : ({ words: "", tone: "quiet" })
        objectName: list + "Server:" + index
        width: parent ? parent.width : 0
        first: index === 0
        title: root.store !== null ? root.store.nameOf(facts) : ""
        detail: {
            if (root.store === null) {
                return ""
            }
            var parts = [root.store.addressOf(facts), root.store.whereOf(facts)].filter(function(part) { return part !== "" })
            return parts.join(" · ")
        }
        StatusWord {
            objectName: "serverAnswer"
            anchors.verticalCenter: parent.verticalCenter
            text: line.answer.words
            tone: line.answer.tone
        }
        Txt {
            objectName: "thisServer"
            visible: line.current
            anchors.verticalCenter: parent.verticalCenter
            text: "This server"; font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2
        }
        Btn {
            objectName: "useServer"
            visible: !line.current && root.store !== null && root.store.canUse(line.facts)
            anchors.verticalCenter: parent.verticalCenter
            size: "small"
            text: "Use…"
            onClicked: {
                var asked = Object.assign({}, line.facts)
                var name = root.store.nameOf(asked), where = root.store.addressOf(asked)
                var owner = line.row
                root.page.confirm({
                    title: "Switch to " + name + "?",
                    message: "This app will use " + name + (where !== "" ? " at " + where : "") + " instead of "
                             + root.store.addressWords + ". You may need to sign in again. To come back, type the old address on the sign-in page.",
                    confirmText: "Switch",
                    destructive: false,
                    accepted: function() {
                        if (root.store.useServer(asked) && owner !== null) {
                            owner.noteSaved()
                        }
                    }
                })
            }
        }
    }

    SettingsSection {
        name: "connection"
        Setting {
            id: addressRow
            name: "server.address"
            savesHere: true
            // Set once the person has typed; the check's problem is shown only after that.
            property bool touched: false
            readonly property string inUse: root.store !== null ? root.store.address : ""
            readonly property var checked: root.store !== null ? root.store.checkAddress(addressField.text) : ({ ok: false, address: "", problem: "" })
            readonly property bool canConnect: root.store !== null && checked.ok && !root.store.sameAddress(checked.address, inUse)
            // The server changed (here or elsewhere): the field shows it, as it was never typed in.
            onInUseChanged: touched = false
            function goBack() {
                addressField.text = Qt.binding(function() { return addressRow.inUse })
                touched = false
            }
            function connect() {
                if (!canConnect) {
                    return
                }
                var wanted = checked.address
                root.page.confirm({
                    title: "Switch to " + root.store.hostWords(wanted) + "?",
                    message: "This app will use the server at " + root.store.hostWords(wanted) + " instead of "
                             + root.store.addressWords + ". You may need to sign in again. To come back, type the old address on the sign-in page.",
                    confirmText: "Switch",
                    destructive: false,
                    accepted: function() {
                        if (root.store.connectTo(wanted)) {
                            addressRow.goBack()
                            addressRow.noteSaved()
                        }
                    }
                })
            }
            Field {
                id: addressField
                objectName: "serverAddress"
                // Narrower in a narrow window, so the row's words keep room to be read.
                width: Math.max(180, Math.min(260, addressRow.width * 0.30))
                placeholder: "http://192.168.1.10:44301"
                text: addressRow.inUse
                error: addressRow.touched && !addressRow.checked.ok ? addressRow.checked.problem : ""
                name: addressRow.title
                onEdited: addressRow.touched = true
                onCancelled: addressRow.goBack()
                onAccepted: addressRow.connect()
            }
            Btn {
                objectName: "serverConnect"
                text: "Connect…"
                enabled: addressRow.canConnect
                onClicked: addressRow.connect()
            }
        }
        Setting {
            id: reachRow
            name: "server.reach"
            savesHere: true
            Select {
                objectName: "reachChoice"
                width: 230
                label: reachRow.title
                options: root.store !== null ? root.store.reachOptions : []
                value: root.store !== null ? root.store.reach : "auto"
                onPicked: function(wanted) { root.store.setReach(wanted); reachRow.noteSaved() }
            }
        }
    }

    SettingsSection {
        name: "other-servers"
        Setting {
            id: homeRow
            name: "server.home"
            stacked: true
            actions: [
                Btn {
                    objectName: "lookAgain"
                    size: "small"
                    text: "Look again"
                    sizeFor: "Look again"              // keeps its width while the spinner shows
                    busy: root.store !== null && (root.store.homeLooking || root.store.accountAsking)
                    onClicked: root.store.lookAgain()
                }
            ]
            Column {
                objectName: "homeList"
                width: homeRow.innerWidth
                Repeater {
                    model: root.store !== null ? root.store.homeServers : null
                    delegate: ServerLine { list: "home"; row: homeRow }
                }
                Txt {
                    objectName: "homeEmpty"
                    visible: text !== ""
                    width: parent.width
                    height: 40; verticalAlignment: Text.AlignVCenter
                    text: root.store !== null ? root.store.homeEmptyWords : ""
                    font.pixelSize: Tokens.fsControl; color: Tokens.text2
                }
            }
        }
        Setting {
            id: accountRow
            name: "server.account"
            stacked: true
            // A problem with the list that is already shown; with no list, the empty line says it.
            detail: root.store !== null && root.store.accountShowsServers ? root.store.accountProblem : ""
            detailTone: "bad"
            Column {
                objectName: "accountList"
                width: accountRow.innerWidth
                Column {
                    width: parent.width
                    visible: root.store !== null && root.store.accountShowsServers
                    Repeater {
                        model: root.store !== null ? root.store.accountServers : null
                        delegate: ServerLine { list: "account"; row: accountRow }
                    }
                }
                Txt {
                    objectName: "accountEmpty"
                    visible: text !== ""
                    width: parent.width
                    height: 40; verticalAlignment: Text.AlignVCenter
                    text: root.store !== null ? root.store.accountEmptyWords : ""
                    font.pixelSize: Tokens.fsControl; color: Tokens.text2
                }
            }
        }
    }
}
