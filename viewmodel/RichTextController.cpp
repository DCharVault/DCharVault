#include "RichTextController.h"

#include<utility>
#include <QTextDocument>
#include <QTextBlock>
#include <QTextList>
#include <QBrush>
#include <QFontDatabase>
#include <QUrl>
#include <QScopedValueRollback>

#ifdef QT_DEBUG
#include <QDebug>
#endif

//Construction & Document Binding

RichTextController::RichTextController(QObject *parent)
    : QObject(parent)
{
}

QQuickTextDocument* RichTextController::textDocument() const
{
    return m_textDocument;
}

void RichTextController::setTextDocument(QQuickTextDocument *doc)
{
    if (m_textDocument == doc)
        return;

    if (m_textDocument) {
        if (QTextDocument *oldDoc = m_textDocument->textDocument())
            disconnect(oldDoc, nullptr, this, nullptr);
        disconnect(m_textDocument, nullptr, this, nullptr);
    }

    clearPendingFormat();
    m_textDocument = doc;

    if (m_textDocument) {
        connect(m_textDocument, &QObject::destroyed, this, [this] {
            m_textDocument = nullptr;
            clearPendingFormat();
            emit textDocumentChanged();
        });

        // install resource guard to block remote tracking on paste
        QTextDocument *tdoc = m_textDocument->textDocument();
        if (tdoc) {
            installResourceGuard(tdoc);
            connect(tdoc, &QTextDocument::contentsChange,
                    this, &RichTextController::onDocumentContentsChange);
        }
    }

    emit textDocumentChanged();
}

void RichTextController::installResourceGuard(QTextDocument *doc)
{
    if (!doc)
        return;

    doc->setResourceProvider([this](const QUrl &url) -> QVariant {
        // when blocking is disabled, let Qt handle everything normally
        if (!m_blockRemoteResources)
            return QVariant();

        const QString scheme = url.scheme().toLower();

        // Allow Qt embedded resources (bundled with app)
        if (scheme == QLatin1String("qrc")) {
            return QVariant(); // pass-through to Qt default handling
        }

        // Allow inline data: URIs (base64 images) —> but cap size to prevent DoS
        if (scheme == QLatin1String("data")) {
            const QString uri = url.toString(QUrl::FullyEncoded);
            if (uri.size() > kMaxDataUriBytes) {
#ifdef QT_DEBUG
                qDebug() << "[SEC] Blocked oversized data: URI (" << uri.size() << " chars, limit:" << kMaxDataUriBytes << ")";
#endif
                return QVariant(QByteArray()); // blocked — too large
            }
            return QVariant(); // pass-through —> safe embedded data
        }

        // Block everything else: http, https, ftp, file, etc.
#ifdef QT_DEBUG
        qDebug() << "[SEC] Blocked remote resource load:" << url.toString();
#endif
        return QVariant(QByteArray()); // return non-null empty -> Qt skips the fetch
    });
    QObject::connect(this, &QObject::destroyed, doc, [doc] {
        doc->setResourceProvider({});
    });
}

bool RichTextController::blockRemoteResources() const
{
    return m_blockRemoteResources;
}

void RichTextController::setBlockRemoteResources(bool block)
{
    if (m_blockRemoteResources == block)
        return;
    m_blockRemoteResources = block;
    emit blockRemoteResourcesChanged();
}

QTextDocument* RichTextController::document() const
{
    if (!m_textDocument)
        return nullptr;
    return m_textDocument->textDocument();
}

QStringList RichTextController::availableFontFamilies() const
{
    static const QStringList families = QFontDatabase::families();
    return families;
}

void RichTextController::clearPendingFormat(bool emitSignal)
{
    if (!m_hasPendingFormat && m_pendingCursorPos == -1)
        return;

    m_hasPendingFormat = false;
    m_pendingFormat = QTextCharFormat();
    m_pendingCursorPos = -1;
    if (emitSignal)
        emit typingFormatChanged();
}

QTextCharFormat RichTextController::makeCleanCharFormat()
{
    QTextCharFormat cleanFmt;
    cleanFmt.setFontWeight(QFont::Normal);
    cleanFmt.setFontItalic(false);
    cleanFmt.setFontUnderline(false);
    cleanFmt.setFontStrikeOut(false);
    cleanFmt.setForeground(QBrush());
    cleanFmt.setBackground(Qt::NoBrush);
    cleanFmt.setAnchor(false);
    cleanFmt.setAnchorHref(QString());
    cleanFmt.clearProperty(QTextFormat::FontPointSize);
    cleanFmt.clearProperty(QTextFormat::FontFamilies);
    return cleanFmt;
}

template <typename Fn>
void RichTextController::applyOrQueueCharFormat(int selStart, int selEnd, Fn &&applyFn)
{
    QTextDocument *doc = document();
    if (!doc)
        return;

    const int maxPos = qMax(0, doc->characterCount() - 1);
    const int start = qBound(0, qMin(selStart, selEnd), maxPos);
    const int end = qBound(0, qMax(selStart, selEnd), maxPos);

    if (start != end) {
        QTextCursor cursor(doc);
        cursor.setPosition(start);
        cursor.setPosition(end, QTextCursor::KeepAnchor);

        QTextCharFormat fmt;
        applyFn(fmt);
        {
            QScopedValueRollback<bool> suppressGuard(m_suppressPendingTracking, true);
            cursor.mergeCharFormat(fmt);
        }
        clearPendingFormat();
        emit typingFormatChanged();
        return;
    }

    // Collapsed cursor: stage pending format so upcoming typed characters inherit it
    m_hasPendingFormat = true;
    m_pendingCursorPos = start;
    applyFn(m_pendingFormat);
    emit typingFormatChanged();
}

void RichTextController::syncCursorPosition(int cursorPos, int selStart, int selEnd)
{
    if (!m_hasPendingFormat)
        return;

    if (selStart != selEnd || cursorPos != m_pendingCursorPos) {
        clearPendingFormat();
    }
}

void RichTextController::onDocumentContentsChange(int position, int charsRemoved, int charsAdded)
{
    if (m_applyingPendingFormat || m_suppressPendingTracking || !m_hasPendingFormat)
        return;

    if (charsRemoved == 0 && charsAdded == 0)
        return;

    QTextDocument *doc = document();
    if (!doc)
        return;

    if (charsAdded > 0 && position == m_pendingCursorPos) {
        QScopedValueRollback<bool> applyingGuard(m_applyingPendingFormat, true);
        const int maxPos = qMax(0, doc->characterCount() - 1);
        const int applyEnd = qMin(position + charsAdded, maxPos);

        if (applyEnd > position) {
            QTextCursor cursor(doc);
            cursor.setPosition(position);
            cursor.setPosition(applyEnd, QTextCursor::KeepAnchor);
            // Join the user's typing edit block so Ctrl+Z undoes text and format together
            cursor.joinPreviousEditBlock();
            cursor.mergeCharFormat(m_pendingFormat);
            cursor.endEditBlock();
        }
        m_pendingCursorPos = position + charsAdded;
        return;
    }

    clearPendingFormat(true);
}

void RichTextController::setBold(int selStart, int selEnd, bool enable)
{
    applyOrQueueCharFormat(selStart, selEnd, [enable](QTextCharFormat &fmt) {
        fmt.setFontWeight(enable ? QFont::Bold : QFont::Normal);
    });
}

void RichTextController::setItalic(int selStart, int selEnd, bool enable)
{
    applyOrQueueCharFormat(selStart, selEnd, [enable](QTextCharFormat &fmt) {
        fmt.setFontItalic(enable);
    });
}

void RichTextController::setUnderline(int selStart, int selEnd, bool enable)
{
    applyOrQueueCharFormat(selStart, selEnd, [enable](QTextCharFormat &fmt) {
        fmt.setFontUnderline(enable);
    });
}

void RichTextController::setFontSize(int selStart, int selEnd, qreal pointSize)
{
    pointSize = qBound(6.0, pointSize, 88.0);
    applyOrQueueCharFormat(selStart, selEnd, [pointSize](QTextCharFormat &fmt) {
        fmt.setFontPointSize(pointSize);
    });
}

void RichTextController::setTextColor(int selStart, int selEnd, const QColor &color)
{
    applyOrQueueCharFormat(selStart, selEnd, [&color](QTextCharFormat &fmt) {
        fmt.setForeground(QBrush(color));
    });
}

// ─── Strikethrough ───────────────────────────────────────────────────────────

void RichTextController::toggleStrikethrough(int selStart, int selEnd)
{
    QTextDocument *doc = document();
    if (!doc)
        return;

    const bool currentlyStruck = currentCharFormat(selStart).value(QStringLiteral("strikethrough")).toBool();
    setStrikethrough(selStart, selEnd, !currentlyStruck);
}

void RichTextController::setStrikethrough(int selStart, int selEnd, bool enable)
{
    applyOrQueueCharFormat(selStart, selEnd, [enable](QTextCharFormat &fmt) {
        fmt.setFontStrikeOut(enable);
    });
}

// Headings

void RichTextController::setHeading(int selStart, int selEnd, int level)
{
    QTextDocument *doc = document();
    if (!doc)
        return;

    QScopedValueRollback<bool> suppressGuard(m_suppressPendingTracking, true);
    clearPendingFormat();

    // Clamp level: 0 = normal, 1-3 = headings
    level = qBound(0, level, 3);

    // Clamp inputs to prevent signed integer UB on selEnd - 1
    const int docLen = doc->characterCount();
    selStart = qBound(0, selStart, docLen);
    selEnd   = qBound(0, selEnd,   docLen);
    if (selStart > selEnd) std::swap(selStart, selEnd);

    QTextCursor cursor(doc);
    cursor.setPosition(selStart);
    if (selEnd > selStart)
        cursor.setPosition(selEnd, QTextCursor::KeepAnchor);

    cursor.beginEditBlock();

    // Iterate through all blocks in the selection
    QTextBlock startBlock = doc->findBlock(selStart);
    QTextBlock endBlock = doc->findBlock(qMax(selStart, selEnd - 1));
    if (!endBlock.isValid())
        endBlock = doc->lastBlock();

    for (QTextBlock block = startBlock; block.isValid(); block = block.next()) {
        QTextCursor blockCursor(doc);
        blockCursor.setPosition(block.position());
        blockCursor.movePosition(QTextCursor::EndOfBlock, QTextCursor::KeepAnchor);

        // Set block heading level
        QTextBlockFormat blockFmt = block.blockFormat();
        blockFmt.setHeadingLevel(level);
        blockCursor.setBlockFormat(blockFmt);

        // Set character format for heading style
        QTextCharFormat charFmt;
        if (level > 0 && level <= 3) {
            charFmt.setFontWeight(QFont::Bold);
            charFmt.setFontPointSize(kHeadingSizes[level]);
        } else {
            // Reset to normal: clear bold weight and font size
            charFmt.setFontWeight(QFont::Normal);
            charFmt.setFontPointSize(0.0);  // 0.0 = inherit document default; mergeCharFormat will push it through
        }
        blockCursor.mergeCharFormat(charFmt);

        if (block == endBlock)
            break;
    }

    cursor.endEditBlock();
}

//Bullet List

void RichTextController::toggleBulletList(int cursorPos)
{
    QTextDocument *doc = document();
    if (!doc)
        return;

    QScopedValueRollback<bool> suppressGuard(m_suppressPendingTracking, true);

    QTextCursor cursor(doc);
    cursor.setPosition(cursorPos);

    QTextList *currentList = cursor.currentList();

    cursor.beginEditBlock();

    if (currentList && currentList->format().style() == QTextListFormat::ListDisc) {
        // Already a bullet list — remove it
        QTextBlockFormat blockFmt = cursor.blockFormat();
        blockFmt.setIndent(0);
        cursor.setBlockFormat(blockFmt);
        currentList->remove(cursor.block());
    } else {
        // If in a different list type, remove from that first
        if (currentList) {
            currentList->remove(cursor.block());
        }
        // Create bullet list
        QTextListFormat listFmt;
        listFmt.setStyle(QTextListFormat::ListDisc);
        cursor.createList(listFmt);
    }

    cursor.endEditBlock();
}

// Numbered List

void RichTextController::toggleNumberedList(int cursorPos)
{
    QTextDocument *doc = document();
    if (!doc)
        return;

    QScopedValueRollback<bool> suppressGuard(m_suppressPendingTracking, true);

    QTextCursor cursor(doc);
    cursor.setPosition(cursorPos);

    QTextList *currentList = cursor.currentList();

    cursor.beginEditBlock();

    if (currentList && currentList->format().style() == QTextListFormat::ListDecimal) {
        // Already a numbered list — remove it
        QTextBlockFormat blockFmt = cursor.blockFormat();
        blockFmt.setIndent(0);
        cursor.setBlockFormat(blockFmt);
        currentList->remove(cursor.block());
    } else {
        // If in a different list type, remove from that first
        if (currentList) {
            currentList->remove(cursor.block());
        }
        // Create numbered list
        QTextListFormat listFmt;
        listFmt.setStyle(QTextListFormat::ListDecimal);
        cursor.createList(listFmt);
    }

    cursor.endEditBlock();
}

// Blockquote

void RichTextController::toggleBlockquote(int selStart, int selEnd)
{
    QTextDocument *doc = document();
    if (!doc)
        return;

    QScopedValueRollback<bool> suppressGuard(m_suppressPendingTracking, true);

    // Use selStart as the reference if no selection
    if (selEnd <= selStart)
        selEnd = selStart + 1;

    QTextCursor cursor(doc);
    cursor.beginEditBlock();

    QTextBlock startBlock = doc->findBlock(selStart);
    QTextBlock endBlock = doc->findBlock(selEnd - 1);
    if (!endBlock.isValid())
        endBlock = doc->lastBlock();

    // Check if the first block is already a blockquote (by margin heuristic)
    bool isBlockquote = (startBlock.blockFormat().leftMargin() >= kBlockquoteMargin);

    for (QTextBlock block = startBlock; block.isValid(); block = block.next()) {
        QTextCursor blockCursor(doc);
        blockCursor.setPosition(block.position());

        QTextBlockFormat blockFmt = block.blockFormat();

        if (isBlockquote) {
            // Remove blockquote styling
            blockFmt.setLeftMargin(0);
            blockFmt.clearProperty(QTextFormat::BlockLeftMargin);
        } else {
            // Apply blockquote: increased left margin
            blockFmt.setLeftMargin(kBlockquoteMargin);
        }

        blockCursor.setBlockFormat(blockFmt);

        if (block == endBlock)
            break;
    }

    cursor.endEditBlock();
}

//Horizontal Rule

void RichTextController::insertHorizontalRule(int cursorPos)
{
    QTextDocument *doc = document();
    if (!doc)
        return;

    QScopedValueRollback<bool> suppressGuard(m_suppressPendingTracking, true);
    clearPendingFormat();

    QTextCursor cursor(doc);
    cursor.setPosition(cursorPos);
    cursor.beginEditBlock();

    // Move to end of current block, then insert new block with HR
    cursor.movePosition(QTextCursor::EndOfBlock);
    cursor.insertBlock();
    cursor.insertHtml(QStringLiteral("<hr/>"));
    // Insert another block after the rule so the cursor has somewhere to go
    cursor.insertBlock();

    // Reset the new block to normal formatting
    QTextBlockFormat normalBlock;
    cursor.setBlockFormat(normalBlock);
    QTextCharFormat normalChar;
    normalChar.setFontWeight(QFont::Normal);
    normalChar.clearProperty(QTextFormat::FontPointSize);
    cursor.setCharFormat(normalChar);

    cursor.endEditBlock();
}

//Indent / Outdent

void RichTextController::indent(int cursorPos)
{
    QTextDocument *doc = document();
    if (!doc)
        return;

    QTextCursor cursor(doc);
    cursor.setPosition(cursorPos);

    QTextList *list = cursor.currentList();
    if (list) {
        // For list items, increase the list indent
        QTextListFormat listFmt = list->format();
        const int currentIndent = qMax(0, listFmt.indent() - 1);
        if (currentIndent < kMaxIndentLevel) {
            listFmt.setIndent(currentIndent + 2);
            list->setFormat(listFmt);
        }
    } else {
        // For normal blocks, increase text indent
        QTextBlockFormat blockFmt = cursor.blockFormat();
        const int currentIndent = blockFmt.indent();
        if (currentIndent < kMaxIndentLevel) {
            blockFmt.setIndent(currentIndent + 1);
            // Also set left margin for visual effect
            blockFmt.setLeftMargin((currentIndent + 1) * kIndentStep);
            cursor.setBlockFormat(blockFmt);
        }
    }
}

void RichTextController::outdent(int cursorPos)
{
    QTextDocument *doc = document();
    if (!doc)
        return;

    QTextCursor cursor(doc);
    cursor.setPosition(cursorPos);

    QTextList *list = cursor.currentList();
    if (list) {
        // For list items, decrease the list indent
        QTextListFormat listFmt = list->format();
        const int currentIndent = qMax(0, listFmt.indent() - 1);
        if (currentIndent > 0) {
            listFmt.setIndent(currentIndent);
            list->setFormat(listFmt);
        }
    } else {
        // For normal blocks, decrease text indent
        QTextBlockFormat blockFmt = cursor.blockFormat();
        const int currentIndent = blockFmt.indent();
        if (currentIndent > 0) {
            blockFmt.setIndent(currentIndent - 1);
            blockFmt.setLeftMargin(qMax(0.0, (currentIndent - 1) * kIndentStep));
            cursor.setBlockFormat(blockFmt);
        }
    }
}

//Font Family

void RichTextController::setFontFamily(int selStart, int selEnd, const QString &family)
{
    // Sec-TradeOff: Validate against system-installed fonts only
    // This prevents injection of external/network font references
    const QStringList systemFonts = availableFontFamilies();
    if (!systemFonts.contains(family, Qt::CaseInsensitive))
        return;

    applyOrQueueCharFormat(selStart, selEnd, [&family](QTextCharFormat &fmt) {
        fmt.setFontFamilies({family});
    });
}

//Hyperlinks

bool RichTextController::isUrlSchemeAllowed(const QString &url)
{
    // Only accept URLs up to 2048 characters.
    if (url.length() > 2048)
        return false;

    // Sec-TradeOff: Strict URL scheme whitelist.
    // Only http://, https://, and mailto: are allowed.
    // Blocks javascript:, file://, data:, vbscript:, etc.
    QUrl parsed(url, QUrl::StrictMode);

    if (!parsed.isValid())
        return false;

    const QString scheme = parsed.scheme().toLower();
    return (scheme == QLatin1String("http")
         || scheme == QLatin1String("https")
         || scheme == QLatin1String("mailto"));
}

bool RichTextController::insertHyperlink(int selStart, int selEnd, const QString &url)
{
    QTextDocument *doc = document();
    if (!doc || selStart == selEnd)
        return false;

    // SECURITY: Validate URL scheme
    if (!isUrlSchemeAllowed(url))
        return false;

    QTextCursor cursor(doc);
    cursor.setPosition(selStart);
    cursor.setPosition(selEnd, QTextCursor::KeepAnchor);

    QTextCharFormat fmt;
    fmt.setAnchor(true);
    fmt.setAnchorHref(url);
    fmt.setFontUnderline(true);
    fmt.setForeground(QBrush(QColor("#4A90D9"))); // Subtle link blue
    cursor.mergeCharFormat(fmt);

    return true;
}

void RichTextController::removeHyperlink(int selStart, int selEnd)
{
    QTextDocument *doc = document();
    if (!doc || selStart == selEnd)
        return;

    QTextCursor cursor(doc);
    cursor.setPosition(selStart);
    cursor.setPosition(selEnd, QTextCursor::KeepAnchor);

    QTextCharFormat fmt;
    fmt.setAnchor(false);
    fmt.setAnchorHref(QString());
    fmt.setFontUnderline(false);
    fmt.clearForeground();
    cursor.mergeCharFormat(fmt);
}

// Highlight (migrated from TextHighlighter)

void RichTextController::applyHighlight(int selStart, int selEnd, const QColor &color)
{
    applyOrQueueCharFormat(selStart, selEnd, [&color](QTextCharFormat &fmt) {
        fmt.setBackground(QBrush(color));
    });
}

void RichTextController::removeHighlight(int selStart, int selEnd)
{
    applyOrQueueCharFormat(selStart, selEnd, [](QTextCharFormat &fmt) {
        fmt.setBackground(Qt::NoBrush);
    });
}

// Clear Formatting

void RichTextController::clearCharFormatting(int selStart, int selEnd)
{
    QTextDocument *doc = document();
    if (!doc)
        return;

    const int maxPos = qMax(0, doc->characterCount() - 1);
    const int start = qBound(0, qMin(selStart, selEnd), maxPos);
    const int end = qBound(0, qMax(selStart, selEnd), maxPos);
    const QTextCharFormat cleanFmt = makeCleanCharFormat();

    if (start != end) {
        QTextCursor cursor(doc);
        cursor.setPosition(start);
        cursor.setPosition(end, QTextCursor::KeepAnchor);

        QScopedValueRollback<bool> suppressGuard(m_suppressPendingTracking, true);
        // Use setCharFormat (not merge) to replace completely
        cursor.setCharFormat(cleanFmt);
        clearPendingFormat();
        emit typingFormatChanged();
        return;
    }

    m_hasPendingFormat = true;
    m_pendingCursorPos = start;
    m_pendingFormat = cleanFmt;
    emit typingFormatChanged();
}

void RichTextController::clearBlockFormatting(int selStart, int selEnd)
{
    QTextDocument *doc = document();
    if (!doc)
        return;

    QScopedValueRollback<bool> suppressGuard(m_suppressPendingTracking, true);

    if (selEnd <= selStart)
        selEnd = selStart + 1;

    QTextCursor cursor(doc);
    cursor.beginEditBlock();

    QTextBlock startBlock = doc->findBlock(selStart);
    QTextBlock endBlock = doc->findBlock(selEnd - 1);
    if (!endBlock.isValid())
        endBlock = doc->lastBlock();

    for (QTextBlock block = startBlock; block.isValid(); block = block.next()) {
        QTextCursor blockCursor(doc);
        blockCursor.setPosition(block.position());

        // Remove from any list
        QTextList *list = block.textList();
        if (list) {
            list->remove(block);
        }

        // Reset block format to defaults
        QTextBlockFormat cleanBlock;
        cleanBlock.setHeadingLevel(0);
        cleanBlock.setIndent(0);
        cleanBlock.setLeftMargin(0);
        cleanBlock.setAlignment(Qt::AlignLeft);
        cleanBlock.setMarker(QTextBlockFormat::MarkerType::NoMarker);
        blockCursor.setBlockFormat(cleanBlock);

        if (block == endBlock)
            break;
    }

    cursor.endEditBlock();
}

void RichTextController::clearAllFormatting(int selStart, int selEnd)
{
    QTextDocument *doc = document();
    if (!doc)
        return;

    QTextCursor cursor(doc);
    cursor.beginEditBlock();

    clearBlockFormatting(selStart, selEnd);
    clearCharFormatting(selStart, selEnd);

    cursor.endEditBlock();
}

//Format Detection

QVariantMap RichTextController::currentCharFormat(int cursorPos)
{
    QVariantMap result;
    QTextDocument *doc = document();
    if (!doc) {
        // Return safe defaults
        result[QStringLiteral("bold")] = false;
        result[QStringLiteral("italic")] = false;
        result[QStringLiteral("underline")] = false;
        result[QStringLiteral("strikethrough")] = false;
        result[QStringLiteral("fontSize")] = 12.0;
        result[QStringLiteral("fontFamily")] = QStringLiteral("Open Sans");
        result[QStringLiteral("textColor")] = QString();
        result[QStringLiteral("highlightColor")] = QString();
        result[QStringLiteral("isLink")] = false;
        result[QStringLiteral("linkUrl")] = QString();
        return result;
    }

    const int maxPos = qMax(0, doc->characterCount() - 1);
    cursorPos = qBound(0, cursorPos, maxPos);

    QTextCursor cursor(doc);
    cursor.setPosition(cursorPos);
    QTextCharFormat fmt = cursor.charFormat();
    if (m_hasPendingFormat)
        fmt.merge(m_pendingFormat);

    result[QStringLiteral("bold")] = (fmt.fontWeight() >= QFont::Bold);
    result[QStringLiteral("italic")] = fmt.fontItalic();
    result[QStringLiteral("underline")] = fmt.fontUnderline();
    result[QStringLiteral("strikethrough")] = fmt.fontStrikeOut();

    double fontSize = fmt.fontPointSize();
    result[QStringLiteral("fontSize")] = (fontSize > 0) ? fontSize : 12.0;

    QStringList families = fmt.fontFamilies().toStringList();
    result[QStringLiteral("fontFamily")] = families.isEmpty()
        ? QStringLiteral("Open Sans")
        : families.first();

    // Text color
    if (fmt.foreground().style() != Qt::NoBrush) {
        result[QStringLiteral("textColor")] = fmt.foreground().color().name();
    } else {
        result[QStringLiteral("textColor")] = QString();
    }

    // Highlight color
    if (fmt.background().style() != Qt::NoBrush) {
        result[QStringLiteral("highlightColor")] = fmt.background().color().name();
    } else {
        result[QStringLiteral("highlightColor")] = QString();
    }

    // Hyperlink
    result[QStringLiteral("isLink")] = fmt.isAnchor();
    result[QStringLiteral("linkUrl")] = fmt.anchorHref();

    return result;
}

QString RichTextController::currentBlockType(int cursorPos)
{
    QTextDocument *doc = document();
    if (!doc)
        return QStringLiteral("normal");

    QTextCursor cursor(doc);
    cursor.setPosition(cursorPos);

    QTextBlock block = cursor.block();
    QTextBlockFormat blockFmt = block.blockFormat();

    // check checkboxes first
    QTextBlockFormat::MarkerType marker = blockFmt.marker();
    if (marker == QTextBlockFormat::MarkerType::Checked)
        return QStringLiteral("checkboxChecked");
    if (marker == QTextBlockFormat::MarkerType::Unchecked)
        return QStringLiteral("checkboxUnchecked");

    // Check heading level
    int headingLevel = blockFmt.headingLevel();
    if (headingLevel >= 1 && headingLevel <= 3)
        return QStringLiteral("heading%1").arg(headingLevel);

    // Check if in a list
    QTextList *list = block.textList();
    if (list) {
        QTextListFormat::Style style = list->format().style();
        if (style == QTextListFormat::ListDisc
            || style == QTextListFormat::ListCircle
            || style == QTextListFormat::ListSquare) {
            return QStringLiteral("bulletList");
        }
        if (style == QTextListFormat::ListDecimal
            || style == QTextListFormat::ListLowerAlpha
            || style == QTextListFormat::ListUpperAlpha
            || style == QTextListFormat::ListLowerRoman
            || style == QTextListFormat::ListUpperRoman) {
            return QStringLiteral("numberedList");
        }
    }

    // Check blockquote (by left margin heuristic)
    if (blockFmt.leftMargin() >= kBlockquoteMargin)
        return QStringLiteral("blockquote");

    return QStringLiteral("normal");
}

int RichTextController::currentIndentLevel(int cursorPos)
{
    QTextDocument *doc = document();
    if (!doc)
        return 0;

    QTextCursor cursor(doc);
    cursor.setPosition(cursorPos);

    QTextBlock block = cursor.block();

    // Check list indent first
    QTextList *list = block.textList();
    if (list)
        return qMax(0, list->format().indent() - 1);

    // Fall back to block indent
    return block.blockFormat().indent();
}

bool RichTextController::isBlockEmpty(int cursorPos)
{
    QTextDocument *doc = document();
    if(!doc)
        return true;

    QTextCursor cursor(doc);
    cursor.setPosition(cursorPos);
    return cursor.block().text().isEmpty();
}

void RichTextController::toggleCheckbox(int cursorPos){
    QTextDocument *doc = document();
    if(!doc) return;

    QScopedValueRollback<bool> suppressGuard(m_suppressPendingTracking, true);

    QTextCursor cursor(doc);
    cursor.setPosition(cursorPos);

    QTextBlock block = cursor.block();
    QTextBlockFormat blockFmt = block.blockFormat();
    QTextBlockFormat::MarkerType current = blockFmt.marker();
    cursor.beginEditBlock();

    if(current==QTextBlockFormat::MarkerType::NoMarker){
        blockFmt.setMarker(QTextBlockFormat::MarkerType::Unchecked);
    }else{
        blockFmt.setMarker(QTextBlockFormat::MarkerType::NoMarker);
    }

    cursor.setBlockFormat(blockFmt);
    cursor.endEditBlock();
}

bool RichTextController::toggleCheckboxAtPoint(int cursorPos){
    QTextDocument *doc = document();
    if(!doc) return false;

    QScopedValueRollback<bool> suppressGuard(m_suppressPendingTracking, true);

    QTextCursor cursor(doc);
    cursor.setPosition(cursorPos);

    QTextBlock block = cursor.block();
    QTextBlockFormat blockFmt = block.blockFormat();
    QTextBlockFormat::MarkerType current = blockFmt.marker();


    // Only act if this is already a checkbox block
    if (current == QTextBlockFormat::MarkerType::NoMarker)
        return false;

    cursor.beginEditBlock();
    if (current == QTextBlockFormat::MarkerType::Unchecked) {
        // Tick it: Unchecked → Checked + apply strikethrough to text
        blockFmt.setMarker(QTextBlockFormat::MarkerType::Checked);
        cursor.setBlockFormat(blockFmt);

        // Apply strikethrough to the entire block text
        cursor.movePosition(QTextCursor::StartOfBlock);
        cursor.movePosition(QTextCursor::EndOfBlock, QTextCursor::KeepAnchor);
        if (cursor.hasSelection()) {
            QTextCharFormat fmt;
            fmt.setFontStrikeOut(true);
            fmt.setForeground(QBrush(QColor("#888888")));
            cursor.mergeCharFormat(fmt);
        }
    } else {
        // Untick: Checked → Unchecked + remove strikethrough
        blockFmt.setMarker(QTextBlockFormat::MarkerType::Unchecked);
        cursor.setBlockFormat(blockFmt);

        cursor.movePosition(QTextCursor::StartOfBlock);
        cursor.movePosition(QTextCursor::EndOfBlock, QTextCursor::KeepAnchor);
        if (cursor.hasSelection()) {
            QTextCharFormat fmt;
            fmt.setFontStrikeOut(false);
            fmt.setForeground(QBrush()); // inherit default color
            cursor.mergeCharFormat(fmt);
        }
    }

    cursor.endEditBlock();
    return true;
}

bool RichTextController::isCheckbox(int cursorPos)
{
    QTextDocument *doc = document();
    if (!doc)
        return false;

    QTextCursor cursor(doc);
    cursor.setPosition(cursorPos);
    QTextBlockFormat blockFmt = cursor.block().blockFormat();
    return blockFmt.marker() != QTextBlockFormat::MarkerType::NoMarker;
}

bool RichTextController::isChecked(int cursorPos)
{
    QTextDocument *doc = document();
    if (!doc)
        return false;

    QTextCursor cursor(doc);
    cursor.setPosition(cursorPos);
    QTextBlockFormat blockFmt = cursor.block().blockFormat();
    return blockFmt.marker() == QTextBlockFormat::MarkerType::Checked;
}

void RichTextController::insertHtml(int cursorPos, const QString &html)
{
    QTextDocument *doc = document();
    if (!doc || html.isEmpty())
        return;

    QScopedValueRollback<bool> suppressGuard(m_suppressPendingTracking, true);
    clearPendingFormat();

    QTextCursor cursor(doc);
    cursor.setPosition(cursorPos);
    cursor.beginEditBlock();
    cursor.insertHtml(html);
    cursor.endEditBlock();
}

QString RichTextController::getDocumentHtml() const
{
    QTextDocument *doc = document();
    if (!doc) return {};

    QTextDocument *clone = doc->clone();

    // Inject zero-width markers to preserve checkbox state since toHtml() drops it
    for (QTextBlock block = clone->begin(); block != clone->end(); block = block.next()) {
        const QTextBlockFormat::MarkerType marker = block.blockFormat().marker();
        if (marker == QTextBlockFormat::MarkerType::Checked) {
            QTextCursor cursor(block);
            cursor.insertText(QStringLiteral("\u200BCB:1\u200B"));
        } else if (marker == QTextBlockFormat::MarkerType::Unchecked) {
            QTextCursor cursor(block);
            cursor.insertText(QStringLiteral("\u200BCB:0\u200B"));
        }
    }
    QString html = clone->toHtml();
    delete clone;
    return html;
}

void RichTextController::setDocumentHtml(const QString &html)
{
    QTextDocument *doc = document();
    if (!doc) return;

    QScopedValueRollback<bool> suppressGuard(m_suppressPendingTracking, true);
    clearPendingFormat();
    doc->setHtml(html);

    QTextCursor cursor(doc);
    cursor.beginEditBlock();

    // Use find() to safely locate and replace the hidden markers,
    // avoiding the iterator invalidation infinite loop that happens with QTextBlock.
    QTextCursor match = doc->find(QStringLiteral("\u200BCB:1\u200B"));
    while (!match.isNull()) {
        QTextBlockFormat fmt = match.blockFormat();
        fmt.setMarker(QTextBlockFormat::MarkerType::Checked);
        match.setBlockFormat(fmt);
        match.removeSelectedText();
        match = doc->find(QStringLiteral("\u200BCB:1\u200B"), match);
    }

    match = doc->find(QStringLiteral("\u200BCB:0\u200B"));
    while (!match.isNull()) {
        QTextBlockFormat fmt = match.blockFormat();
        fmt.setMarker(QTextBlockFormat::MarkerType::Unchecked);
        match.setBlockFormat(fmt);
        match.removeSelectedText();
        match = doc->find(QStringLiteral("\u200BCB:0\u200B"), match);
    }

    cursor.endEditBlock();
}

QVariantList RichTextController::checkboxBlockInfo() const
{
    QVariantList result;
    QTextDocument *doc = document();
    if (!doc)
        return result;

    for (QTextBlock block = doc->begin(); block != doc->end(); block = block.next()) {
        const QTextBlockFormat::MarkerType marker = block.blockFormat().marker();
        if (marker == QTextBlockFormat::MarkerType::Checked ||
            marker == QTextBlockFormat::MarkerType::Unchecked) {
            QVariantMap info;
            info[QStringLiteral("position")] = block.position();
            info[QStringLiteral("checked")]  = (marker == QTextBlockFormat::MarkerType::Checked);
            result.append(info);
        }
    }
    return result;
}
