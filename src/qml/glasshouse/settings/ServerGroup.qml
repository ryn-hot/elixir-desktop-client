import QtQuick
import ".."

// The This server group: the server this app talks to, the others it can see, and what the
// server's own hardware can do. Its sections are parts with files of their own.
SettingsPane {
    groupId: "server"
    ServerConnectionPart {}         // the address, how to reach it, and other servers
    ServerAbilitiesPart {}          // the graphics card and the server's own anime matching
    ServerLivePart {}               // Live TV: its set-up page and its protection, both kept as they are
}
