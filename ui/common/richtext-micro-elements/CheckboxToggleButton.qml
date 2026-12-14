import QtQuick
import DCharVault

DCharIconButton {
    id: root
    signal actionToggled()

    glyph: Icons.checkbox
    tooltipText: root.isActive ? "Remove Checkbox" : "Add Checkbox (To-Do)"
    onClicked: root.actionToggled()
}