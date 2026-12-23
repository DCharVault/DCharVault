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
            implicitWidth: 2
            color: ThemeManager.lineBorder
        }

        SidebarView {
            SplitView.preferredWidth: 230
            SplitView.minimumWidth: 0
            SplitView.maximumWidth: parent.width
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
        }
    }

    SettingsOverlay {
        id: settingsOverlay
        anchors.centerIn: parent
    }
}
