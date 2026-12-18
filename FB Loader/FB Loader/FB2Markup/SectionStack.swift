// Копия ReaderEngine 1945ca1: Sources/PoemMarkup/SectionStack.swift.
import SwiftSoup

/// Стопка разделов — одно правило для FB2 и EPUB: раздел, в котором до следующего раздела только заголовки и
/// блоки, которые стоят между заголовками стопки (эпиграф, аннотация, картинка), сам страницы не начинает и едет со
/// следующим.
nonisolated public enum SectionStack {
    public enum Block: Equatable {
        case heading
        case betweenHeadings
        case blank
        case other
    }

    /// Вид блока по его признакам — одно правило для узлов разбора FB2 и элементов EPUB.
    public static func block(
        isBlank: Bool, isHeading: Bool, isEpigraph: Bool, isAnnotation: Bool, isPictureOnly: Bool
    ) -> Block {
        if isBlank { return .blank }
        if isHeading { return .heading }
        return isEpigraph || isAnnotation || isPictureOnly ? .betweenHeadings : .other
    }

    public static func block(of node: Node) -> Block {
        if VisibleMarkup.isBlank(node) { return .blank }
        guard let element = node as? Element else { return .other }
        return block(
            isBlank: false, isHeading: HeadingMarkup.isHeading(element),
            isEpigraph: EpigraphMarkup.isEpigraph(element), isAnnotation: QuoteMarkup.isAnnotation(hasClass: element.hasClass),
            isPictureOnly: VisibleMarkup.isPictureOnly(element)
        )
    }

    public static func isTitleOnly(_ blocks: [Block]) -> Bool {
        let shown = blocks.filter { $0 != .blank }
        guard shown.first == .heading else { return false }
        return shown.dropFirst().allSatisfy { $0 == .betweenHeadings || $0 == .heading }
    }
}
