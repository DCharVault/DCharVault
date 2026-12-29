import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import DCharVault

Popup {
    id: root

    property var controller: null
    property bool replaceMode: false
    property int maxWidth: 0

    readonly property int preferredPopupWidth: 440
    readonly property int controlHeight: 30
    readonly property int innerRadius: ThemeManager.radiusDefault - 4

    width: maxWidth > 0 ? Math.min(preferredPopupWidth, maxWidth) : preferredPopupWidth
    padding: 8
    closePolicy: Popup.NoAutoClose

    background: Rectangle {
        color: ThemeManager.bgCard
        border.color: ThemeManager.lineBorder
        border.width: 1
        radius: ThemeManager.radiusDefault

        // Subtle drop shadow effect using border layering
        Rectangle {
            anchors.fill: parent
            anchors.margins: -1
            z: -1
            color: "transparent"
            border.color: ThemeManager.isDark ? "#20000000" : "#15000000"
            border.width: 2
            radius: ThemeManager.radiusDefault + 1
        }
    }

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 140; easing.type: Easing.OutQuad }
    }

    exit: Transition {
        NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: 100; easing.type: Easing.InQuad }
    }

    function openFind() {
        replaceMode = false
        root.open()
        findField.forceActiveFocus()
        findField.selectAll()
        if (findField.text.length > 0 && root.controller) {
            root.controller.findAll(findField.text)
        }
    }

    function openReplace() {
        replaceMode = true
        root.open()
        replaceField.forceActiveFocus()
        replaceField.selectAll()
        if (findField.text.length > 0 && root.controller) {
            root.controller.findAll(findField.text)
        }
    }

    function closeAndPurge() {
        root.close()
        if (root.controller) {
            root.controller.purge()
        }
    }

    function toggle() {
        if (root.visible) {
            closeAndPurge()
        } else {
            openFind()
        }
    }

    Timer {
        id: searchDebounceTimer
        interval: 150
        repeat: false
        onTriggered: {
            if (root.controller) {
                root.controller.findAll(findField.text)
            }
        }
    }

    ColumnLayout {
        id: contentLayout
        width: root.availableWidth
        spacing: 6

        // ── Row 1: Find Controls ──
        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            // Search input field
            TextField {
                id: findField
                Layout.fillWidth: true
                Layout.minimumWidth: 88
                Layout.preferredWidth: 164
                Layout.preferredHeight: root.controlHeight
                placeholderText: qsTr("Find...")
                color: ThemeManager.textMain
                placeholderTextColor: ThemeManager.textMuted
                font.pixelSize: 13
                leftPadding: 30
                rightPadding: findField.text.length > 0 ? 28 : 8
                verticalAlignment: TextInput.AlignVCenter
                selectByMouse: true

                background: Rectangle {
                    color: ThemeManager.bgInput
                    border.color: findField.activeFocus ? ThemeManager.colorAccent : ThemeManager.lineBorder
                    border.width: findField.activeFocus ? 2 : 1
                    radius: root.innerRadius
                    Behavior on border.color { ColorAnimation { duration: 130 } }

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: Icons.search
                        font.family: Icons.family
                        font.pixelSize: 16
                        color: findField.activeFocus ? ThemeManager.colorAccent : ThemeManager.textMuted
                        Behavior on color { ColorAnimation { duration: 130 } }
                    }
                }

                DCharIconButton {
                    visible: findField.text.length > 0
                    anchors.right: parent.right
                    anchors.rightMargin: 3
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: 22
                    implicitHeight: 22
                    iconSize: 14
                    glyph: Icons.close
                    idleColor: ThemeManager.textMuted
                    tooltipText: qsTr("Clear")
                    onClicked: {
                        findField.clear()
                        searchDebounceTimer.stop()
                        if (root.controller) {
                            root.controller.findAll("")
                        }
                        findField.forceActiveFocus()
                    }
                }

                onTextChanged: searchDebounceTimer.restart()

                Keys.onReturnPressed: function(event) {
                    if (event.modifiers & Qt.ShiftModifier) {
                        if (root.controller) root.controller.findPrevious()
                    } else {
                        if (root.controller) root.controller.findNext()
                    }
                }
                Keys.onEnterPressed: function(event) {
                    if (event.modifiers & Qt.ShiftModifier) {
                        if (root.controller) root.controller.findPrevious()
                    } else {
                        if (root.controller) root.controller.findNext()
                    }
                }
                Keys.onEscapePressed: root.closeAndPurge()
            }

            // Match counter pill (e.g., "2 / 14")
            Rectangle {
                Layout.preferredWidth: Math.max(36, matchCountText.implicitWidth + 12)
                Layout.preferredHeight: root.controlHeight
                radius: root.innerRadius
                color: ThemeManager.bgInput
                border.color: ThemeManager.lineBorder
                border.width: 1

                Text {
                    id: matchCountText
                    anchors.centerIn: parent
                    text: {
                        if (!root.controller) return "0 / 0"
                        if (findField.text.length === 0) return "—"
                        if (!root.controller.hasMatches) return "0 / 0"
                        return root.controller.currentMatch + " / " + root.controller.matchCount
                    }
                    font.pixelSize: 11
                    font.bold: true
                    color: (root.controller && root.controller.hasMatches)
                        ? ThemeManager.colorAccent
                        : ThemeManager.textMuted
                }
            }

            // Previous match button
            DCharIconButton {
                id: prevBtn
                Layout.preferredWidth: 26
                Layout.preferredHeight: root.controlHeight
                iconSize: 18
                glyph: Icons.arrowUp
                enabled: root.controller && root.controller.hasMatches
                opacity: enabled ? 1.0 : 0.4
                tooltipText: qsTr("Previous Match (Shift+Enter)")
                onClicked: if (root.controller) root.controller.findPrevious()
            }

            // Next match button
            DCharIconButton {
                id: nextBtn
                Layout.preferredWidth: 26
                Layout.preferredHeight: root.controlHeight
                iconSize: 18
                glyph: Icons.arrowDown
                enabled: root.controller && root.controller.hasMatches
                opacity: enabled ? 1.0 : 0.4
                tooltipText: qsTr("Next Match (Enter)")
                onClicked: if (root.controller) root.controller.findNext()
            }

            // Case Sensitivity Toggle [Aa]
            ToolButton {
                id: caseBtn
                Layout.preferredWidth: 26
                Layout.preferredHeight: root.controlHeight
                padding: 0
                focusPolicy: Qt.NoFocus
                checkable: true
                checked: root.controller ? root.controller.caseSensitive : false
                ToolTip.visible: hovered
                ToolTip.text: qsTr("Match Case (Case Sensitive)")
                ToolTip.delay: 400

                HoverHandler { cursorShape: Qt.PointingHandCursor }

                background: Rectangle {
                    color: caseBtn.checked
                        ? Qt.alpha(ThemeManager.colorAccent, 0.15)
                        : (caseBtn.hovered ? ThemeManager.surfaceElevated : "transparent")
                    radius: root.innerRadius
                    border.color: caseBtn.checked ? ThemeManager.colorAccent : ThemeManager.lineBorder
                    border.width: 1
                    Behavior on color { ColorAnimation { duration: 120 } }
                }
                contentItem: Text {
                    text: "Aa"
                    font.bold: caseBtn.checked
                    font.pixelSize: 11
                    color: caseBtn.checked ? ThemeManager.colorAccent : ThemeManager.textMain
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                onClicked: {
                    if (root.controller) {
                        root.controller.caseSensitive = !root.controller.caseSensitive
                    }
                }
            }

            // Whole Word Toggle [W]
            ToolButton {
                id: wholeWordBtn
                Layout.preferredWidth: 26
                Layout.preferredHeight: root.controlHeight
                padding: 0
                focusPolicy: Qt.NoFocus
                checkable: true
                checked: root.controller ? root.controller.wholeWord : false
                ToolTip.visible: hovered
                ToolTip.text: qsTr("Match Whole Word")
                ToolTip.delay: 400

                HoverHandler { cursorShape: Qt.PointingHandCursor }

                background: Rectangle {
                    color: wholeWordBtn.checked
                        ? Qt.alpha(ThemeManager.colorAccent, 0.15)
                        : (wholeWordBtn.hovered ? ThemeManager.surfaceElevated : "transparent")
                    radius: root.innerRadius
                    border.color: wholeWordBtn.checked ? ThemeManager.colorAccent : ThemeManager.lineBorder
                    border.width: 1
                    Behavior on color { ColorAnimation { duration: 120 } }
                }
                contentItem: Text {
                    text: "W"
                    font.bold: wholeWordBtn.checked
                    font.pixelSize: 11
                    color: wholeWordBtn.checked ? ThemeManager.colorAccent : ThemeManager.textMain
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                onClicked: {
                    if (root.controller) {
                        root.controller.wholeWord = !root.controller.wholeWord
                    }
                }
            }

            // Toggle Replace Drawer
            DCharIconButton {
                id: toggleReplaceBtn
                Layout.preferredWidth: 28
                Layout.preferredHeight: root.controlHeight
                iconSize: 18
                glyph: Icons.findReplace
                isActive: root.replaceMode
                tooltipText: qsTr("Toggle Replace Mode (Ctrl+H)")
                onClicked: {
                    root.replaceMode = !root.replaceMode
                    if (root.replaceMode) {
                        replaceField.forceActiveFocus()
                    }
                }
            }

            // Close Button
            DCharIconButton {
                id: closeBtn
                Layout.preferredWidth: 26
                Layout.preferredHeight: root.controlHeight
                iconSize: 17
                glyph: Icons.close
                idleColor: hovered ? "#EF4444" : ThemeManager.textMuted
                tooltipText: qsTr("Close (Esc)")
                onClicked: root.closeAndPurge()
            }
        }

        // ── Row 2: Replace Controls (Expands when replaceMode is true) ──
        RowLayout {
            visible: root.replaceMode
            Layout.fillWidth: true
            spacing: 4

            // Replace input field
            TextField {
                id: replaceField
                Layout.fillWidth: true
                Layout.minimumWidth: 88
                Layout.preferredHeight: root.controlHeight
                placeholderText: qsTr("Replace with...")
                color: ThemeManager.textMain
                placeholderTextColor: ThemeManager.textMuted
                font.pixelSize: 13
                leftPadding: 30
                rightPadding: 8
                verticalAlignment: TextInput.AlignVCenter
                selectByMouse: true

                background: Rectangle {
                    color: ThemeManager.bgInput
                    border.color: replaceField.activeFocus ? ThemeManager.colorAccent : ThemeManager.lineBorder
                    border.width: replaceField.activeFocus ? 2 : 1
                    radius: root.innerRadius
                    Behavior on border.color { ColorAnimation { duration: 130 } }

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: Icons.edit
                        font.family: Icons.family
                        font.pixelSize: 15
                        color: replaceField.activeFocus ? ThemeManager.colorAccent : ThemeManager.textMuted
                        Behavior on color { ColorAnimation { duration: 130 } }
                    }
                }

                Keys.onReturnPressed: {
                    if (root.controller) root.controller.replaceCurrent(replaceField.text)
                }
                Keys.onEnterPressed: {
                    if (root.controller) root.controller.replaceCurrent(replaceField.text)
                }
                Keys.onEscapePressed: root.closeAndPurge()
            }

            // Replace Current Button
            Button {
                id: replaceOneBtn
                Layout.preferredWidth: 68
                Layout.preferredHeight: root.controlHeight
                padding: 0
                focusPolicy: Qt.NoFocus
                enabled: root.controller && root.controller.hasMatches
                ToolTip.visible: hovered
                ToolTip.text: qsTr("Replace Selected Match")
                ToolTip.delay: 400

                HoverHandler {
                    enabled: replaceOneBtn.enabled
                    cursorShape: Qt.PointingHandCursor
                }

                background: Rectangle {
                    color: !replaceOneBtn.enabled
                        ? ThemeManager.surfaceElevated
                        : (replaceOneBtn.down
                            ? ThemeManager.bgPrimaryActionPressed
                            : (replaceOneBtn.hovered ? ThemeManager.bgPrimaryActionHover : ThemeManager.bgPrimaryAction))
                    radius: root.innerRadius
                    border.color: replaceOneBtn.enabled ? ThemeManager.borderPrimaryAction : ThemeManager.lineBorder
                    border.width: 1
                    Behavior on color { ColorAnimation { duration: 120 } }
                }
                contentItem: Text {
                    text: qsTr("Replace")
                    font.pixelSize: 11
                    font.bold: true
                    color: replaceOneBtn.enabled ? "#FFFFFF" : ThemeManager.textMuted
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                onClicked: {
                    if (root.controller) {
                        root.controller.replaceCurrent(replaceField.text)
                    }
                }
            }

            // Replace All Button
            Button {
                id: replaceAllBtn
                Layout.preferredWidth: 44
                Layout.preferredHeight: root.controlHeight
                padding: 0
                focusPolicy: Qt.NoFocus
                enabled: root.controller && root.controller.hasMatches
                ToolTip.visible: hovered
                ToolTip.text: qsTr("Replace All Matches in Document")
                ToolTip.delay: 400

                HoverHandler {
                    enabled: replaceAllBtn.enabled
                    cursorShape: Qt.PointingHandCursor
                }

                background: Rectangle {
                    color: !replaceAllBtn.enabled
                        ? ThemeManager.bgInput
                        : (replaceAllBtn.down
                            ? ThemeManager.bgPrimaryActionPressed
                            : (replaceAllBtn.hovered ? ThemeManager.surfaceElevated : ThemeManager.bgCard))
                    radius: root.innerRadius
                    border.color: ThemeManager.lineBorder
                    border.width: 1
                    Behavior on color { ColorAnimation { duration: 120 } }
                }
                contentItem: Text {
                    text: qsTr("All")
                    font.pixelSize: 11
                    font.bold: true
                    color: replaceAllBtn.enabled ? ThemeManager.textMain : ThemeManager.textMuted
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                onClicked: {
                    if (root.controller) {
                        root.controller.replaceAll(replaceField.text)
                    }
                }
            }
        }
    }
}
