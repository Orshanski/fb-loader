// Копия ReaderEngine 1945ca1: Sources/ReaderEngine/ReaderRoles.swift; убраны подписи к картинкам (markCaptions,
// captionElements, isCaption). В pictureKind нет сравнения высоты: значок ли картинка (ImageMetrics.isIcon), решает
// стиль EPUB при показе, а буквица обтекается всегда (ImageMetrics.isFloated снят — решение лида по спеке).
import Foundation
import SwiftSoup

/// Метки смысла на общей разметке секции — один проход до стилей, одинаково для FB2 и EPUB; по классам `reader-…`
/// оформляет стиль читалки.
nonisolated enum ReaderRoles {
    /// Заголовок получает уровень в строении книги: уровень тега минус `headingShift`, не меньше первого.
    static func mark(in body: Element, headingShift: Int) {
        for element in markable(in: body) {
            for role in roles(of: element) {
                _ = try? element.addClass(role.className)
            }
            if let level = HeadingMarkup.level(tag: element.tagName()) {
                _ = try? element.addClass(ReaderRole.levelClassName(max(1, level - headingShift)))
            }
        }
        for image in ((try? body.getAllElements().array()) ?? []) where VisibleMarkup.isImage(tag: image.tagName().lowercased()) {
            if !VisibleMarkup.standsInText(picture: image), image.parent().map(isPicture) != true {
                _ = try? image.addClass(ReaderRole.picture.className)
            }
        }
    }

    private static func markable(in body: Element) -> [Element] {
        ((try? body.getAllElements().array()) ?? []).filter { !VisibleMarkup.isImage(tag: $0.tagName().lowercased()) }
    }

    static func roles(of element: Element) -> [ReaderRole] {
        let tag = element.tagName().lowercased()
        var result: [ReaderRole] = PoemMarkup.holdsVerses(element) ? [.verseText] : []
        if tag == "a", FootnoteReference.isReference(element) { return result + [.noteref] }
        if isNotes(element) { result.append(.notes) }
        if TableMarkup.isTable(tag: tag), MarkupRole.has("table", in: element) { result.append(.dataTable) }
        if HeadingMarkup.isHeading(element) {
            result.append(.heading)
            if EpubType.has("fulltitle", in: element) { result.append(.bookTitle) }
            if let parent = element.parent(), !isNotes(parent), isInsideNotes(parent) { result.append(.noteTitle) }
        }
        if isTableHeadRow(element) { result.append(.tableHead) }
        if EpigraphMarkup.isEpigraph(element), isInFrontmatter(element) { result.append(.bookEpigraph) }
        result += blockRoles(of: element)
        if isPicture(element) {
            result.append(.picture)
        } else if isTextParagraph(element) {
            result.append(.paragraph)
        }
        return result
    }

    private static let notesTypes = ["footnotes", "endnotes", "rearnotes"]

    /// Ряд шапки — по раскладке рядов его таблицы (`TableRows`), той же, что у модели таблицы.
    private static func isTableHeadRow(_ element: Element) -> Bool {
        guard TableMarkup.part(tag: element.tagName()) == .row,
              let table = TableMarkup.table(around: element),
              let found = TableRows.rows(
                  in: table.children().array(), part: { TableMarkup.part(tag: $0.tagName()) },
                  children: { $0.children().array() }, hasContent: { !VisibleMarkup.isBlank($0) }
              ).first(where: { $0.row === element })
        else { return false }
        return TableRows.isHead(found, tag: { $0.tagName() })
    }

    private static func blockRoles(of element: Element) -> [ReaderRole] {
        if QuoteMarkup.isTextAuthor(element) { return [.author] }
        if QuoteMarkup.isDate(element) { return [.date] }
        if PoemMarkup.isStanzaTitle(element) { return [.stanzaTitle] }
        if PoemMarkup.isVerseLine(element) { return [.verse] }
        switch QuoteMarkup.block(of: element) {
        case .epigraph: return [.quote, .epigraph]
        // Стихотворение одним абзацем — и строфа.
        case .poem: return [.quote, .poem] + (PoemMarkup.isStanza(element) ? [.stanza] : [])
        case .stanza: return [.stanza]
        case .annotation: return [.quote, .annotation]
        case .cite: return [.quote, .cite]
        case nil: return HeadingMarkup.isSubtitle(element) ? [.subtitle] : []
        }
    }

    /// Блок, в котором только картинки: стоит своей строкой.
    private static func isPicture(_ element: Element) -> Bool {
        VisibleMarkup.hasOwnLines(tag: element.tagName()) && VisibleMarkup.isPictureOnly(element)
    }

    /// Абзац текста: блок, который сам несёт строки текста, — не обёртка вокруг блоков, не заголовок и не внутри
    /// заголовка, не стихи, не подзаголовок, не подпись автора. Ячейку таблицы задаёт стиль, и в ней роль абзаца
    /// снимает расчёт стиля.
    static func isTextParagraph(_ element: Element) -> Bool {
        EmptyLines.paragraphTags.contains(element.tagName().lowercased())
            && !PoemMarkup.isInsidePoem(element)
            && !HeadingMarkup.isSubtitle(element) && !QuoteMarkup.isTextAuthor(element)
            && carriesOwnLines(element) && !HeadingMarkup.isInHeading(element)
    }

    /// Свой текст в строках блока есть, а вложенных блоков с текстом нет.
    private static func carriesOwnLines(_ element: Element) -> Bool {
        let nestedText = element.children().array().contains {
            VisibleMarkup.hasOwnLines(tag: $0.tagName()) && VisibleMarkup.hasText($0)
        }
        return !nestedText && VisibleMarkup.lineRuns(of: element).joined().contains(where: VisibleMarkup.hasText)
    }

    /// Вид картинки в строке с текстом по таблице 3.12 спеки Librique `2026-11-28-спека-единый-механизм-стилей.md`.
    /// `opensSection` — стоит ли картинка раньше текста главы или раздела.
    static func pictureKind(of image: Element, opensSection: () -> Bool) -> ReaderRole? {
        if !VisibleMarkup.textAround(picture: image).before {
            return opensSection() && !QuoteMarkup.isInsideQuote(image) ? .leadPicture : nil
        }
        return .icon
    }

    private static func isNotes(_ element: Element) -> Bool {
        notesTypes.contains { EpubType.has($0, in: element) }
    }

    private static func isInsideNotes(_ element: Element) -> Bool {
        Ancestry.nearest(from: element, where: isNotes) != nil
    }

    /// Эпиграф книги: стоит в её вступительной части — помечен сам или его раздел.
    private static func isInFrontmatter(_ element: Element) -> Bool {
        Ancestry.nearest(from: element) { EpubType.has("frontmatter", in: $0) } != nil
    }
}
