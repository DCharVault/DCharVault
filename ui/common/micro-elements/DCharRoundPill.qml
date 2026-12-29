import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import DCharVault

Rectangle {
    id: root
    property string icon: ""
    property string iconFamily: Icons.family
    property int iconSize: 15
    property string label: "Metric"
    property string value: "0"
    property string tooltipText: ""
    property bool interactive: false
    property bool isActive: false
    property bool labelFirst: false
    property bool secondaryBold: false

    // theming
    property int cornerRadius: ThemeManager.radiusDefault - 4
    property color activeColor: ThemeManager.colorAccent
    property color bgColor: root.isActive
        ? Qt.alpha(root.activeColor, 0.14)
        : (mouseArea.containsMouse && root.interactive
            ? ThemeManager.bgButtonHover
            : ThemeManager.bgInput)
    property color borderColor: root.isActive
        ? root.activeColor
        : (mouseArea.containsMouse && root.interactive
            ? ThemeManager.textMuted
            : ThemeManager.lineBorder)
    property color valueColor: ThemeManager.textMain
    property color labelColor: ThemeManager.textMuted

    readonly property string primaryText: root.labelFirst ? root.label : root.value
    readonly property string secondaryText: root.labelFirst ? root.value : root.label

    signal clicked()

    // geometry
    implicitWidth: contentRow.implicitWidth + 20
    implicitHeight: 30
    radius: root.cornerRadius
    color: root.bgColor
    border.color: root.borderColor
    border.width: 1

    Behavior on color { ColorAnimation { duration: 130 } }
    Behavior on border.color { ColorAnimation { duration: 130 } }

    RowLayout {
        id: contentRow
        anchors.centerIn: parent
        spacing: 6

        Text {
            visible: root.icon !== ""
            text: root.icon
            font.family: root.iconFamily
            font.pixelSize: root.iconSize
            color: root.isActive ? root.activeColor : ThemeManager.textMuted
            verticalAlignment: Text.AlignVCenter
            Behavior on color { ColorAnimation { duration: 130 } }
        }

        Text {
            visible: root.primaryText !== ""
            text: root.primaryText
            font.pixelSize: 12
            font.bold: true
            color: root.isActive ? root.activeColor : root.valueColor
            verticalAlignment: Text.AlignVCenter
            Behavior on color { ColorAnimation { duration: 130 } }
        }

        Rectangle {
            visible: root.labelFirst && root.secondaryText !== ""
            Layout.preferredWidth: 1
            Layout.preferredHeight: 12
            color: root.isActive ? Qt.alpha(root.activeColor, 0.4) : ThemeManager.lineBorder
            Behavior on color { ColorAnimation { duration: 130 } }
        }

        Text {
            visible: root.secondaryText !== ""
            text: root.secondaryText
            font.pixelSize: root.labelFirst ? 11 : 12
            font.bold: root.labelFirst && root.secondaryBold
            color: root.labelColor
            verticalAlignment: Text.AlignVCenter
            Behavior on color { ColorAnimation { duration: 130 } }
        }
    }

    ToolTip.visible: root.tooltipText !== "" && mouseArea.containsMouse
    ToolTip.text: root.tooltipText
    ToolTip.delay: 400

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: root.interactive ? Qt.LeftButton : Qt.NoButton
        cursorShape: root.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            if (root.interactive)
                root.clicked()
        }
    }
}