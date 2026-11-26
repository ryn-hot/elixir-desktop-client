import QtQuick
import ".."

// This app, in Advanced: two things kept on this computer, so nothing here asks the server.
// The online account's address is saved only when "Save" is pressed, after it has been checked.
// The formats this computer can play are shown as they are saved, with a way back to the
// built-in list; the boxes that once changed them saved what was typed as one wrong item.
SettingsPart {
    id: root
    readonly property Item store: page !== null ? page.server : null

    SettingsSection {
        name: "this-app"
        Setting {
            id: addressRow
            name: "advanced.online-address"
            savesHere: true
            readonly property string saved: root.store !== null ? root.store.onlineAddress : ""
            // What the field showed as saved, so that a saved address that changes puts itself
            // in the field only when the person has not typed something else.
            property string shownSaved: ""
            readonly property var check: root.store !== null ? root.store.checkOnlineAddress(addressField.text)
                                                             : ({ ok: false, address: "", problem: "" })
            readonly property bool changed: addressField.text.trim() !== saved
            // Compared in the tidy form, so "HTTPS://Control.example.test/" is no change.
            readonly property var inUse: root.store !== null ? root.store.checkOnlineAddress(saved) : ({ ok: false, address: "" })
            readonly property bool canSave: root.store !== null && check.ok && !(inUse.ok && inUse.address === check.address)
            onSavedChanged: {
                if (addressField.text === shownSaved) {
                    addressField.text = saved
                }
                shownSaved = saved
            }
            Component.onCompleted: { addressField.text = saved; shownSaved = saved }
            Field {
                id: addressField
                objectName: "onlineAddressField"
                // Narrower when the page is, so the row's title keeps its room.
                width: Math.round(Math.max(180, Math.min(300, addressRow.width * 0.34)))
                label: ""
                name: addressRow.title
                placeholder: "https://"
                error: addressRow.changed && !addressRow.check.ok ? String(addressRow.check.problem || "") : ""
            }
            Btn {
                objectName: "onlineAddressSave"
                text: "Save"
                variant: "primary"
                enabled: addressRow.canSave
                onClicked: {
                    if (root.store.setOnlineAddress(addressField.text)) {
                        addressField.text = root.store.onlineAddress
                        addressRow.shownSaved = root.store.onlineAddress
                        addressRow.noteSaved()
                    }
                }
            }
        }
        Setting {
            id: formatsRow
            name: "advanced.formats"
            stacked: true
            readonly property var files: sessionManager.playbackSupportedContainers
            readonly property var picture: sessionManager.playbackSupportedVideoCodecs
            readonly property var sound: sessionManager.playbackSupportedAudioCodecs
            // A function, not a property: worked out again whenever one of the lists changes.
            readonly property bool builtIn: {
                files; picture; sound
                return sessionManager.playbackFormatsAreBuiltIn()
            }
            function words(list) {
                var names = []
                for (var i = 0; list && i < list.length; ++i) {
                    var one = String(list[i] || "").trim()
                    if (one !== "") {
                        names.push(one.toUpperCase())
                    }
                }
                return names.length > 0 ? names.join(", ") : "None"
            }
            detail: builtIn ? "" : "Changed from the built-in list. A wrong list can make videos play worse."
            detailTone: "attention"
            Column {
                width: formatsRow.innerWidth
                spacing: 4
                Txt {
                    objectName: "formatsFiles"
                    width: parent.width
                    text: "Files: " + formatsRow.words(formatsRow.files)
                    font.pixelSize: Tokens.fsControl; wrapMode: Text.WordWrap; elide: Text.ElideNone
                }
                Txt {
                    objectName: "formatsPicture"
                    width: parent.width
                    text: "Picture: " + formatsRow.words(formatsRow.picture)
                    font.pixelSize: Tokens.fsControl; wrapMode: Text.WordWrap; elide: Text.ElideNone
                }
                Txt {
                    objectName: "formatsSound"
                    width: parent.width
                    text: "Sound: " + formatsRow.words(formatsRow.sound)
                    font.pixelSize: Tokens.fsControl; wrapMode: Text.WordWrap; elide: Text.ElideNone
                }
                Item { width: 1; height: 6; visible: !formatsRow.builtIn }
                // Saved on this computer at once, with no request. It only goes back to the list
                // the app was built with, so it is not asked first.
                Btn {
                    objectName: "formatsRestore"
                    visible: !formatsRow.builtIn
                    text: "Put back the built-in list"
                    onClicked: {
                        sessionManager.restoreBuiltInPlaybackFormats()
                        formatsRow.noteSaved()
                    }
                }
            }
        }
    }
}
