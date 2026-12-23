import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import DCharVault
Page {
    id: root
    background: Rectangle {
        color: ThemeManager.bgVault
    }

    SplitView {
        anchors.fill: parent
        orientation: Qt.Horizontal

        handle: Rectangle {
            implicitWidth: 6
            color: "transparent"

            HoverHandler {
                cursorShape: Qt.SplitHCursor
            }

            Rectangle {
                anchors.centerIn: parent
                width: (SplitHandle.pressed || SplitHandle.hovered) ? 2 : 1
                height: parent.height
                color: (SplitHandle.pressed || SplitHandle.hovered)
                    ? ThemeManager.colorAccent
                    : ThemeManager.lineBorder
                Behavior on color { ColorAnimation { duration: 120 } }
            }
        }

        SidebarView {
            SplitView.preferredWidth: 260
            SplitView.minimumWidth: 210
            SplitView.maximumWidth: Math.max(210, Math.min(420, parent.width * 0.45))
            settingsOpen: settingsOverlay.visible
            activeEntryId: mainEditor.currentEntryId

            onEntrySelected: function (entryId, entryTitle) {
                console.log("QML: User clicked entry ID:", entryId)
                mainEditor.tryNavigateTo(entryId, entryTitle)
            }
            onCreateClicked: {
                console.log("QML: Preparing empty editor for new note")
                mainEditor.currentEntryId = -1
                mainEditor.entryTitle = ""
                mainEditor.entryContent = ""
            }
            onSettingsClicked: {
                settingsOverlay.open()
            }
        }

        EditorView {
            id: mainEditor
            SplitView.fillWidth: true
            SplitView.minimumWidth: 360
        }
    }

    SettingsOverlay {
        id: settingsOverlay
        anchors.centerIn: parent
    }
}
