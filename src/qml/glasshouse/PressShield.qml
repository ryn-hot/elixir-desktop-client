import QtQuick

// Takes every press that lands on it and does nothing with it, so that what lies under a menu
// or a panel cannot be pressed through it.
//
// It has to be a handler that takes the press for itself. Qt goes on offering a press to the
// handlers of everything under the pointer even after an item above has accepted it, so an
// opaque item (or a MouseArea) on top does not stop a button below from being pressed. What
// does stop it: the buttons of this look only react to a press they can take for themselves,
// and this takes it first and does not give it up.
Item {
    id: root
    signal pressed()
    TapHandler {
        acceptedButtons: Qt.AllButtons
        gesturePolicy: TapHandler.WithinBounds
        grabPermissions: PointerHandler.TakeOverForbidden
        onPressedChanged: if (pressed) root.pressed()
    }
}
