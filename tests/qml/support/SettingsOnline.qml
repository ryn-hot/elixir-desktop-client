import QtQuick

// A stand-in for controlPlaneClient in the tests of the rebuilt Settings screen: the sign-in to
// the online account, which is all the screen reads of it. Declare it with the id
// controlPlaneClient.
QtObject {
    property string authToken: ""
}
