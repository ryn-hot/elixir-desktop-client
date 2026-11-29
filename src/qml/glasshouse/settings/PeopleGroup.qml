import QtQuick
import ".."

// The People & profiles group. The server gives this app no way to add or remove people, so for
// now the group holds signing out: of this server, and of the online account that finds your
// servers when you are away from home.
//
// Both sign-outs ask first. This computer forgets the sign-in at once, and for this server the
// frame then goes to the sign-in page by itself; the server is told in the background, and the
// frame says so if it could not be. The online account has no way to be told.
SettingsPane {
    id: root
    groupId: "people"
    readonly property Item store: page !== null ? page.server : null
    // Signing out happens at once, whatever else the app is doing: it is the person's way out
    // when the server has stopped answering. The store also stops a renewal of the sign-in that
    // may be under way, so that its answer cannot sign the person in again, and tells the server
    // without waiting for it.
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
                    message: "This computer forgets your sign-in, and the server is told to end it. You will need to sign in again to use Elixir here.",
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
                    message: "This computer forgets your online account. You stay signed in to this server. To see the servers on your account again, sign in to it on the sign-in page, under More options.",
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
