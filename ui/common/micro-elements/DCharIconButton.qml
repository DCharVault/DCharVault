import QtQuick
import QtQuick.Controls
import DCharVault

ToolButton {
    id: control

    property string glyph: ""
    property int iconSize: 20
    property bool isActive: false
    property bool fillWhenActive: true
    property string tooltipText: ""
    property color idleColor: ThemeManager.textMain
    property color activeColor: ThemeManager.colorAccent
    property real iconRotation: 0

    implicitWidth: 36
    implicitHeight: 36
    padding: 0

    focusPolicy: Qt.NoFocus

    ToolTip.visible: hovered && tooltipText !== ""
    ToolTip.delay: 400
    ToolTip.text: tooltipText

    // Gives pointer cursor on hover without stealing clicks from ToolButton
    HoverHandler {
        enabled: control.enabled
        cursorShape: Qt.PointingHandCursor
    }

    contentItem: Text {
        text: control.glyph
        font.family: Icons.family
        font.pixelSize: control.iconSize
        font.variableAxes: ({
            "FILL": (control.isActive && control.fillWhenActive) ? 1.0 : 0.0,
            "wght": 400.0,
            "opsz": 20.0
        })
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        color: control.isActive ? control.activeColor : control.idleColor

        rotation: control.iconRotation
        Behavior on color {
            ColorAnimation { duration: 120 }
        }
    }

    background: Rectangle {
        radius: ThemeManager.radiusDefault
        color: control.isActive
            ? Qt.alpha(control.activeColor, 0.15)
            : (control.down
                ? ThemeManager.bgButtonHover
                : (control.hovered ? ThemeManager.surfaceElevated : "transparent"))

        Behavior on color {
            ColorAnimation { duration: 120 }
        }
    }
}