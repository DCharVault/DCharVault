import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Controls.Material
import QtQuick.Dialogs
import DCharVault

Page {
    id: root

    background: Rectangle {
        color: ThemeManager.bgVault
    }

    function refreshCursor() {
        let start = editorArea.selectionStart
        let end = editorArea.selectionEnd
        editorArea.deselect()
        editorArea.select(start, end)
        editorArea.forceActiveFocus()
    }

    property bool isDirtyState: false
    property bool isPendingNavigation: false
    property int colorMode: 0 // 0 == text color, 1 == highlight color
    property int currentEntryId: -1
    property string originalTitle: ""
    property var checkboxOverlayModel: []

    function refreshCheckboxOverlay() {
        checkboxOverlayModel = richTextController.checkboxBlockInfo()
    }

    function syncToolbarCharFormat() {
        const probePos = (editorArea.selectionStart !== editorArea.selectionEnd)
            ? Math.min(editorArea.selectionStart, editorArea.selectionEnd) + 1
            : editorArea.cursorPosition
        const format = richTextController.currentCharFormat(probePos)
        if (format.fontSize !== undefined && format.fontSize > 0) {
            toolbar.currentFontSize = Math.round(format.fontSize).toString()
        }

        boldAction.checked = format.bold === true
        italicAction.checked = format.italic === true
        underlineAction.checked = format.underline === true
        strikethroughAction.checked = format.strikethrough === true
    }
    function syncToolbarBlockState() {
        toolbar.currentBlockType = richTextController.currentBlockType(editorArea.cursorPosition)
        toolbar.isCheckbox = richTextController.isCheckbox(editorArea.cursorPosition)
    }

    function syncToolbarState() {
        root.syncToolbarCharFormat()
        root.syncToolbarBlockState()
    }

    function handleCursorOrSelectionUpdate() {
        if (editorArea.inputMethodComposing)
            return

        richTextController.syncCursorPosition(
            editorArea.cursorPosition,
            editorArea.selectionStart,
            editorArea.selectionEnd)
        root.syncToolbarState()
    }

    property alias entryTitle: titleField.text
    property string entryContent: ""
    onEntryContentChanged: {
        richTextController.setDocumentHtml(entryContent)
        root.refreshCheckboxOverlay()
        textAnalyzer.calculateCount(editorArea.textDocument)
    }

    property alias readOnly: editorArea.readOnly

    function tryNavigateTo(entryId, entryTitle) {
        if (isDirtyState) {
            unsavedChangesDialog.pendingTargetId = entryId
            unsavedChangesDialog.pendingTargetTitle = entryTitle
            unsavedChangesDialog.open()
        } else {
            loadEntry(entryId, entryTitle)
        }
    }

    function loadEntry(entryId, entryTitle) {
        if (typeof findReplaceBar !== "undefined" && findReplaceBar) {
            findReplaceBar.closeAndPurge()
        }
        root.currentEntryId = entryId
        root.entryTitle = entryTitle
        root.entryContent = ""
        root.entryContent = diaryViewModel.loadEntryContent(entryId)
        editorArea.textDocument.modified = false
        root.isDirtyState = false
        root.refreshCheckboxOverlay()
        root.syncToolbarState()
    }

    Connections {
        target: diarySessionModel
        function onSessionLocked() {
            if (typeof findReplaceBar !== "undefined" && findReplaceBar) {
                findReplaceBar.closeAndPurge()
            }
        }
    }

    Connections {
        target: diaryViewModel
        function onEntrySavedSuccessfully(savedId, finalizeTitle) {
            console.log("QML: Success! Entry locked and saved in SQLite.")
            diaryListModel.loadEntries()
            root.currentEntryId = savedId
            editorArea.textDocument.modified = false
            titleField.text = finalizeTitle
            originalTitle = finalizeTitle
            root.isDirtyState = false
            if (root.isPendingNavigation) {
                root.isPendingNavigation = false
                loadEntry(unsavedChangesDialog.pendingTargetId,
                    unsavedChangesDialog.pendingTargetTitle)
            }
        }
        function onEntrySaveFailed(errorMessage) {
            console.error("QML Error: " + errorMessage)
        }
        function onEntryDeletedSuccessfully(deletedId) {
            console.log("QML: Entry deleted! Clearing editor.")
            diaryListModel.loadEntries()
            root.currentEntryId = -1
            titleField.text = ""
            richTextController.setDocumentHtml("")
            editorArea.textDocument.modified = false
            root.isDirtyState = false
            textAnalyzer.calculateCount(editorArea.textDocument)
            root.syncToolbarState()
        }
    }

    Action {
        id: saveAction
        text: "Save"
        shortcut: StandardKey.Save // ctrl+S
        enabled: editorArea.textDocument.modified
            || titleField.text !== originalTitle
        onTriggered: {
            console.log("QML: Sending entry to viewModel: diaryViewModel.cpp")
            console.log("CRITICAL DEBUG -> Hitting Save! currentEntryId is:",
                root.currentEntryId)
            diaryViewModel.saveNewEntry(root.currentEntryId, titleField.text,
                richTextController.getDocumentHtml())
            originalTitle = titleField.text
            editorArea.textDocument.modified = false
            root.isDirtyState = false
        }
    }
    Action {
        id: deleteAction
        text: "delete"
        shortcut: StandardKey.Delete
        enabled: root.currentEntryId != -1
            && editorArea.text !== "[[encryption failed]]" // only when we have a entry not blanked and text is [[encryption failed]]

        onTriggered: {
            console.log("QML: Requesting deletion of ID:", root.currentEntryId)
            deleteConfirmDialog.open()
        }
    }
    Action {
        id: reloadAction
        text: "Reload From Disk"
        shortcut: "Ctrl+Shift+R"
        onTriggered: console.log("Reload Triggered! Currently in Development!!")
    }
    Action {
        id: findAction
        text: "Find"
        shortcut: StandardKey.Find // Ctrl+F
        onTriggered: findReplaceBar.openFind()
    }
    Action {
        id: replaceAction
        text: "Replace"
        shortcut: StandardKey.Replace // Ctrl+H
        onTriggered: findReplaceBar.openReplace()
    }
    Action {
        id: undoAction
        text: "Undo"
        shortcut: StandardKey.Undo // ctrl+Z
        enabled: editorArea.canUndo
        onTriggered: editorArea.undo()
    }
    Action {
        id: redoAction
        text: "Redo"
        shortcut: StandardKey.Redo // ctrl+Y or ctrl+shift+Z
        enabled: editorArea.canRedo
        onTriggered: editorArea.redo()
    }
    Action {
        id: cutAction
        text: "Cut"
        shortcut: StandardKey.Cut // ctrl+X
        enabled: editorArea.selectionEnd !== editorArea.selectionStart
        onTriggered: editorArea.cut()
    }
    Action {
        id: copyAction
        text: "Copy"
        shortcut: StandardKey.Copy // ctrl+C
        enabled: editorArea.selectionEnd !== editorArea.selectionStart
        onTriggered: editorArea.copy()
    }
    Action {
        id: pasteAction
        text: "Paste"
        shortcut: StandardKey.Paste // ctrl+V
        enabled: true
        onTriggered: editorArea.paste()
    }

    ActionGroup {
        id: alignnmentGroup
    }
    Action {
        id: alignLeftAction
        text: "Align Left"
        shortcut: "Ctrl+L"
        checkable: true
        ActionGroup.group: alignnmentGroup
        checked: editorArea.cursorSelection.alignment === Qt.AlignLeft
        onTriggered: {
            editorArea.cursorSelection.alignment = Qt.AlignLeft
            root.refreshCursor()
        }
    }
    Action {
        id: alignCentreAction
        text: "Align Centre"
        shortcut: "Ctrl+E"
        checkable: true
        ActionGroup.group: alignnmentGroup
        checked: editorArea.cursorSelection.alignment === Qt.AlignCenter
        onTriggered: {
            editorArea.cursorSelection.alignment = Qt.AlignCenter
            root.refreshCursor()
        }
    }
    Action {
        id: alignRightAction
        text: "Align Right"
        shortcut: "Ctrl+R"
        checkable: true
        ActionGroup.group: alignnmentGroup
        checked: editorArea.cursorSelection.alignment === Qt.AlignRight
        onTriggered: {
            editorArea.cursorSelection.alignment = Qt.AlignRight
            root.refreshCursor()
        }
    }

    Action {
        id: boldAction
        text: "Bold"
        shortcut: StandardKey.Bold
        onTriggered: {
            const nextBold = !boldAction.checked
            richTextController.setBold(editorArea.selectionStart,
                editorArea.selectionEnd,
                nextBold)
            editorArea.forceActiveFocus()
        }
    }
    Action {
        id: italicAction
        text: "Italic"
        shortcut: StandardKey.Italic
        onTriggered:{
            const nextItalic = !italicAction.checked
            richTextController.setItalic(editorArea.selectionStart,
                editorArea.selectionEnd,
                nextItalic)
            editorArea.forceActiveFocus()
        }
    }
    Action {
        id: underlineAction
        text: "Underline"
        shortcut: StandardKey.Underline
        onTriggered:{
            const nextUnderline = !underlineAction.checked
            richTextController.setUnderline(editorArea.selectionStart,
                editorArea.selectionEnd,
                nextUnderline)
            editorArea.forceActiveFocus()
        }
    }
    Action {
        id: bulletListAction
        text: "Bullet List"
        onTriggered: {
            richTextController.toggleBulletList(editorArea.cursorPosition)
            root.syncToolbarBlockState()
            editorArea.forceActiveFocus()
        }
    }

    Action {
        id: numberedListAction
        text: "Numbered List"
        onTriggered: {
            richTextController.toggleNumberedList(editorArea.cursorPosition)
            root.syncToolbarBlockState()
            editorArea.forceActiveFocus()
        }
    }

    Action {
        id: blockquoteAction
        text: "Blockquote"
        onTriggered: {
            richTextController.toggleBlockquote(editorArea.selectionStart,
                editorArea.selectionEnd)
            root.syncToolbarBlockState()
            editorArea.forceActiveFocus()
        }
    }

    Action {
        id: strikethroughAction
        text: "Strikethrough"
        onTriggered:{
            const nextStrikethrough = !strikethroughAction.checked
            richTextController.setStrikethrough(editorArea.selectionStart,
                editorArea.selectionEnd,
                nextStrikethrough)
            editorArea.forceActiveFocus()
        }
    }

    Action {
        id: clearFormattingAction
        text: "Clear Formatting"
        onTriggered: {
            richTextController.clearAllFormatting(editorArea.selectionStart, editorArea.selectionEnd)
            root.syncToolbarState()
            editorArea.forceActiveFocus()
        }
    }

    RichTextController {
        id: richTextController
        textDocument: editorArea.textDocument
        onTypingFormatChanged: root.syncToolbarCharFormat()
    }
    TextAnalyzer{
        id: textAnalyzer
    }
    Timer{
        id: countDebounceTimer
        interval: 60
        repeat: false
        onTriggered: textAnalyzer.calculateCount(editorArea.textDocument)
    }

    FindReplaceController {
        id: findReplaceController
        textDocument: editorArea.textDocument

        onScrollToPosition: function(pos) {
            editorArea.cursorPosition = pos
            let rect = editorArea.positionToRectangle(pos)
            let targetY = rect.y - (editorFlickable.height / 2)
            editorFlickable.contentY = Math.max(0, Math.min(targetY, editorFlickable.contentHeight - editorFlickable.height))
        }

        onTextModified: {
            root.isDirtyState = true
            countDebounceTimer.restart()
            root.refreshCheckboxOverlay()
        }
    }

    ColorDialog {
        id: colorPickerDialog
        title: root.colorMode === 0 ? "Select Text Color" : "Select Highlighter Color"
        selectedColor: root.colorMode === 0 ? editorArea.cursorSelection.color : "#FFFF00"
        onAccepted: {
            if (colorMode == 0) {
                richTextController.setTextColor(editorArea.selectionStart,
                    editorArea.selectionEnd,
                    selectedColor)
            } else {
                richTextController.applyHighlight(editorArea.selectionStart,
                    editorArea.selectionEnd,
                    selectedColor)
            }
            editorArea.forceActiveFocus()
        }
    }
    MessageDialog {
        id: unsavedChangesDialog
        title: "Unsavd Changes"
        text: "You have unsaved Changes in this page!"
        informativeText: "Do you want to save them before leaving"
        buttons: MessageDialog.Save | MessageDialog.Discard | MessageDialog.Cancel

        // for remembering of user click on sidebar
        property int pendingTargetId: -1
        property string pendingTargetTitle: ""
        onButtonClicked: function (button, role) {
            if (button === MessageDialog.Save) {
                console.log("QML: User chose to SAVE before navigating.")
                root.isPendingNavigation = true
                saveAction.trigger()
            } else if (button === MessageDialog.Discard) {
                console.log("QML: User chose to DISCARD changes.")
                root.isDirtyState = false
                loadEntry(pendingTargetId, pendingTargetTitle)
            } else if (button === MessageDialog.Cancel) {
                console.log("QML: User canceled navigation.")
                // do nothing close this dialog
                pendingTargetId = -1
                pendingTargetTitle = ""
            }
        }
    }

    MessageDialog {
        id: deleteConfirmDialog
        title: "Delete Entry"
        text: "Are you sure you want to permanently delete this page?"
        informativeText: "This action cannot be undone. The encrypted data will be wiped from the vault."
        buttons: MessageDialog.Yes | MessageDialog.No
        onButtonClicked: function (button, role) {
            if (button === MessageDialog.Yes) {
                console.log("QML: User confirmed. Requesting deletion of ID:",
                    root.currentEntryId)
                diaryViewModel.deleteEntry(root.currentEntryId)
            }
        }
    }

    // Toolbar Header
    header: EditorToolbar {
        id: toolbar
        isBold: boldAction.checked
        isItalic: italicAction.checked
        isUnderline: underlineAction.checked
        isStrikethrough: strikethroughAction.checked
        isCheckbox: richTextController.isCheckbox(editorArea.cursorPosition)

        onBoldClicked: boldAction.trigger()
        onItalicClicked: italicAction.trigger()
        onUnderlineClicked: underlineAction.trigger()

        onBulletListClicked: bulletListAction.trigger()
        onNumberedListClicked: numberedListAction.trigger()
        onBlockquoteClicked: blockquoteAction.trigger()
        onStrikethroughClicked: strikethroughAction.trigger()
        onClearFormattingClicked: clearFormattingAction.trigger()

        onCheckboxClicked: {
            richTextController.toggleCheckbox(editorArea.cursorPosition)
            root.syncToolbarBlockState()
            root.refreshCheckboxOverlay()
            editorArea.forceActiveFocus()
        }

        onPriorityLabelInserted: function(name, color) {
            richTextController.insertHtml(
                editorArea.cursorPosition,
                priorityViewModel.buildLabelHtml(name, color)
            )
            editorArea.forceActiveFocus()
        }

        onBlockTypeSelected: function (blockType) {
            // Clear existing block format if switching to something specific or normal
            richTextController.clearBlockFormatting(editorArea.selectionStart,
                editorArea.selectionEnd)
            if (blockType === "heading1") {
                richTextController.setHeading(editorArea.selectionStart,
                    editorArea.selectionEnd, 1)
            } else if (blockType === "heading2") {
                richTextController.setHeading(editorArea.selectionStart,
                    editorArea.selectionEnd, 2)
            } else if (blockType === "heading3") {
                richTextController.setHeading(editorArea.selectionStart,
                    editorArea.selectionEnd, 3)
            }
            // if "normal", clearing was enough
            root.syncToolbarState()
            editorArea.forceActiveFocus()
        }

        onFontSizeSelected: function (size) {
            richTextController.setFontSize(editorArea.selectionStart,
                editorArea.selectionEnd, size)
            editorArea.forceActiveFocus()
        }

        onColorClicked: {
            root.colorMode = 0
            colorPickerDialog.open()
        }
        onHighlighterClicked: {
            root.colorMode = 1
            colorPickerDialog.open()
        }
        onDeleteEntryClicked: deleteAction.trigger()
        onDoneClicked: Qt.inputMethod.hide()
        visible: true
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16 // MATCHED TO SIDEBAR MARGIN
        spacing: 12 // Slightly more breathing room

        ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: implicitHeight
            spacing: 8 // Unified spacing between title, line, and date

            // --- HEADER ---
            TextField {
                id: titleField
                Layout.fillWidth: true
                font.pixelSize: 22
                font.bold: true
                color: ThemeManager.textMain
                background: null
                selectByMouse: true
                padding: 0
                Keys.onReturnPressed: moveFocusEditor()
                Keys.onEnterPressed: moveFocusEditor()
                function moveFocusEditor() {
                    editorArea.focus = true
                }
                onTextChanged: root.isDirtyState = true
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: ThemeManager.lineBorder
            }

            // date label
            Text {
                id: dateLabel
                text: Qt.formatDateTime(new Date(), "dddd, MMMM d • h:mm AP")
                color: ThemeManager.textMuted
                font.pixelSize: 13 // Matched to sidebar metadata size
            }
        }

        // --- CONTENT EDITOR ---
        Flickable {
            id: editorFlickable
            Layout.fillWidth: true
            Layout.fillHeight: true
            flickableDirection: Flickable.VerticalFlick
            clip: true

            ScrollBar.vertical: ScrollBar {
                width: 9
            }

            TextArea.flickable: TextArea {
                id: editorArea
                topPadding: 8
                // Left padding for checkbox marker zone (Qt renders markers here)
                leftPadding: 28
                textFormat: TextEdit.RichText

                font.pointSize: 12
                font.family: "Open Sans"
                wrapMode: Text.Wrap
                background: null
                persistentSelection: true
                color: ThemeManager.textMain

                hoverEnabled: true

                ToolTip {
                    id: priorityToolTip
                    visible: false
                    text: ""
                    delay: 200
                }

                onLinkHovered: function(link) {
                    if (link.startsWith("priority:")) {
                        let parts = link.substring(9).split(":");
                        // parts[0] is color, parts[1] is name
                        priorityToolTip.text = parts[1];
                        priorityToolTip.visible = true;
                    } else {
                        priorityToolTip.visible = false;
                    }
                }

                onTextChanged: {
                    root.isDirtyState = true
                    // Refresh checkbox overlay in case the user pressed Enter or deleted a block
                    root.refreshCheckboxOverlay()
                    countDebounceTimer.restart()
                }
                onCursorPositionChanged: root.handleCursorOrSelectionUpdate()
                onSelectionStartChanged: root.handleCursorOrSelectionUpdate()
                onSelectionEndChanged: root.handleCursorOrSelectionUpdate()
            }

            // Captures mouse presses in the left 28px zone where Qt renders
            // checkbox markers. Toggles checked ↔ unchecked without stealing
            // focus or interfering with normal text selection elsewhere.
            MouseArea {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                width: 28
                acceptedButtons: Qt.LeftButton
                propagateComposedEvents: true

                onPressed: function(mouse) {
                    // Map the click to a document cursor position
                    let clickedPos = editorArea.positionAt(mouse.x, mouse.y)
                    let toggled = richTextController.toggleCheckboxAtPoint(clickedPos)
                    if (toggled) {
                        root.isDirtyState = true
                        toolbar.isCheckbox = richTextController.isCheckbox(editorArea.cursorPosition)
                        root.refreshCheckboxOverlay()
                        mouse.accepted = true
                    } else {
                        mouse.accepted = false
                    }
                }
            }

            // ── Checkbox visual overlay ──────────────────────────────────
            // QML TextArea (Basic style) does NOT render QTextBlockFormat
            // checkbox markers. We draw them ourselves as Text items
            // positioned at each checkbox block's y-coordinate.
            Repeater {
                model: root.checkboxOverlayModel
                delegate: Text {
                    required property var modelData
                    property rect blockRect: editorArea.positionToRectangle(modelData.position)
                    x: 6
                    y: blockRect.y
                    width: 20
                    height: blockRect.height
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData.checked ? "☑" : "☐"
                    font.pixelSize: 15
                    color: modelData.checked ? ThemeManager.colorAccent : ThemeManager.textMuted

                    // Click to toggle: handled by the MouseArea above,
                    // this item is purely visual (no mouse interaction).
                }
            }

        }

        // bottom bar
        Rectangle {
            id: floatingFooterBar
            Layout.fillWidth: true
            Layout.preferredHeight: 44
            color: ThemeManager.bgCard
            border.color: ThemeManager.lineBorder
            border.width: 1
            radius: ThemeManager.radiusDefault

            // Popup anchored to expand ABOVE floatingFooterBar
            FindReplaceBar {
                id: findReplaceBar
                controller: findReplaceController
                parent: floatingFooterBar
                x: 0
                y: -height - 8
                maxWidth: floatingFooterBar.width
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                spacing: 8

                // Find trigger pill on the left of the footer bar
                DCharRoundPill {
                    id: findTriggerBtn
                    interactive: true
                    isActive: findReplaceBar.visible
                    labelFirst: true
                    icon: Icons.search
                    label: "Find"
                    value: findReplaceController.hasMatches
                        ? (findReplaceController.currentMatch + "/" + findReplaceController.matchCount)
                        : "Ctrl+F"
                    secondaryBold: findReplaceController.hasMatches
                    labelColor: findReplaceController.hasMatches
                        ? ThemeManager.colorAccent
                        : ThemeManager.textMuted
                    tooltipText: "Find & Replace (Ctrl+F / Ctrl+H)"
                    onClicked: findReplaceBar.toggle()
                }

                //right-aligned
                Item {
                    Layout.fillWidth: true
                }

                DCharRoundPill {
                    label: "Words"
                    value: textAnalyzer.wordsCount.toString()
                    tooltipText: "Total words in this entry"
                }
                DCharRoundPill {
                    label: "Chars"
                    value: textAnalyzer.charsCount.toString()
                    tooltipText: "Total characters in this entry"
                }
            }
        }

    }
}
