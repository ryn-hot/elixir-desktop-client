import QtQuick
import ".."

// The People & profiles group. The server gives this app no way to add or remove people, so for
// now the group holds signing out: of this server, and of the online account that finds your
// servers when you are away from home.
//
// Both sign-outs ask first and send nothing: this computer forgets the sign-in, and for this
// server the frame then goes to the sign-in page by itself. The server is not told, so the
// sign-in stays valid there until it runs out; the question says so.
SettingsPane {
    id: root
    groupId: "people"
    readonly property Item store: page !== null ? page.server : null
    // Signing out happens at once, whatever else the app is doing: it is the person's way out
    // when the server has stopped answering. The store also stops a renewal of the sign-in that
    // may be under way, so that its answer cannot sign the person in again.
    function signOutNow() {
        root.store.signOut()
        signOutRow.noteSaved()
    }

    SettingsSection {
        name: "signing-in"
        Setting {
            id: signOutRow
            name: "people.sign-out"
            savedWords: "Signed out"
            savesHere: true
            Btn {
                objectName: "signOut"
                variant: "destructive"
                text: "Sign out…"
                onClicked: root.page.confirm({
                    title: "Sign out of this server?",
                    message: "This computer forgets your sign-in. The server is not told, so that sign-in still works there until it runs out. You will need to sign in again to use Elixir here.",
                    confirmText: "Sign out",
                    destructive: true,
                    accepted: function() { root.signOutNow() }
                })
            }
        }
        Setting {
            id: onlineRow
            name: "people.online"
            savedWords: "Signed out"
            savesHere: true
            StatusWord {
                objectName: "onlineStatus"
                text: root.store !== null ? root.store.onlineWords : ""
                tone: root.store !== null && root.store.onlineSignedIn ? "good" : "quiet"
            }
        }
        Setting {
            id: onlineSignOutRow
            name: "people.online-sign-out"
            when: root.store !== null && root.store.onlineSignedIn
            Btn {
                objectName: "onlineSignOut"
                text: "Sign out…"
                onClicked: root.page.confirm({
                    title: "Sign out of your online account?",
                    message: "This computer forgets your online account. You stay signed in to this server. To see the servers on your account again, sign in to it on the Connect screen.",
                    confirmText: "Sign out",
                    destructive: false,
                    accepted: function() {
                        root.store.signOutOnline()
                        onlineRow.noteSaved()
                    }
                })
            }
        }
    }
}
