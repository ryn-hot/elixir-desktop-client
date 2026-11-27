import QtQuick
import ".."

// A plain poster-shaped tile with a film or TV mark: the server sends no picture for a download
// that waits, and its title may not be in the library yet.
Rectangle {
    id: root
    property string kind: "tv"              // "tv" | "film"
    property real w: 28
    width: w; height: Math.round(w * 1.42)
    radius: Math.max(4, Math.round(w * 0.12))
    gradient: Gradient {
        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.11) }
        GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.05) }
    }
    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14)
    Icon {
        anchors.centerIn: parent
        name: root.kind === "film" ? "film" : "tv"
        size: Math.round(root.w * 0.5); strokeWidth: 1.8; color: Tokens.text3
    }
}
