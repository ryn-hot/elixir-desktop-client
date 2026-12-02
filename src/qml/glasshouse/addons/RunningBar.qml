import QtQuick
import ".."

// The thin bar of a step at work, with a runner that moves along it while it is shown: the
// server says what it is doing but never how far it has got, so there is no number to show. The
// kit's bar draws its runner still; this one moves it, and stops when it is hidden.
ProgressBar {
    id: root
    indeterminate: true
    width: 478
    NumberAnimation on sweep {
        from: 0; to: 1
        duration: 1400
        loops: Animation.Infinite
        running: root.visible
    }
}
