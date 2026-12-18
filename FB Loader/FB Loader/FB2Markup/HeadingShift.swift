// Копия ReaderEngine 1945ca1: Sources/ReaderBook/LoadedBook.swift — headingShift и его подсчёт для FB2 из makeFB2.
import SwiftSoup

nonisolated enum HeadingShift {
    /// `top` — первый пункт нового верхнего уровня из `BookTocEntry.meaningful`.
    static func of(_ book: FB2Book, top: BookTocEntry?) -> Int {
        let body = top.flatMap { try? book.markup(ofSection: $0.section) }
        return headingShift(top: top, body: { _ in body }, anchorAttribute: FB2Book.tocAnchorAttribute)
    }

    /// На сколько уровней тег заголовка книги глубже его уровня в строении книги: уровень первого заголовка, на
    /// который ведёт новый верхний пункт оглавления, минус один. `top` нет — корни не снимались. `body` — тело
    /// файла, в который ведёт пункт (в склеенной секции — только его файла).
    private static func headingShift(
        top: BookTocEntry?, body: (BookTocEntry) -> Element?, anchorAttribute: String?
    ) -> Int {
        guard let top, let body = body(top), let elements = try? body.getAllElements().array() else { return 0 }
        let start = top.anchor.flatMap { TocAnchor.target($0, in: body, anchorAttribute: anchorAttribute) }
            .flatMap { target in elements.firstIndex { $0 === target } } ?? 0
        guard let level = elements[start...].lazy.compactMap({ HeadingMarkup.level(tag: $0.tagName()) }).first
        else { return 0 }
        return level - 1
    }
}
