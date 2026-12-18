// Копия ReaderEngine 1945ca1: Sources/PoemMarkup/SpaceCollapsing.swift.

/// Сжатие пробелов строки по CSS (css-text-3 § 4.1.1–4.1.2): подряд идущие дают один — первый; у края строки их нет.
/// Помнит, что стояло последним; строку собирает вызывающий.
nonisolated public struct SpaceCollapsing {
    private enum Last {
        case edge
        case space
        case content
    }

    private var last = Last.edge
    /// Текст, который сейчас входит в строку, стоит прямо в блоке: у края строки с него снимается неразрывный пробел.
    private var textInBlock = false
    private var endsWithNoBreakInBlock = false

    public init() {}

    /// Знаки текста, которые входят в строку: из невидимого текста — один пробел; у края строки снимается один
    /// неразрывный пробел текста, который стоит прямо в блоке, а не внутри строчного элемента (`inBlock`).
    public mutating func entering(_ text: String, inBlock: Bool) -> Substring.UnicodeScalarView {
        textInBlock = inBlock
        var scalars = Substring(VisibleMarkup.isBlank(text: text) ? " " : text).unicodeScalars
        if inBlock, last == .edge, scalars.first.flatMap(VisibleMarkup.space)?.isNoBreak == true { scalars.removeFirst() }
        return scalars
    }

    /// Знаки текста, у которого сохраняются переводы строк: неразрывные пробелы у края строки остаются.
    public mutating func enteringWithBreaks(_ text: String) -> Substring.UnicodeScalarView {
        textInBlock = false
        return Substring(text).unicodeScalars
    }

    /// Что поставить в строку вместо `scalar`; nil — ничего.
    public mutating func shown(_ scalar: Unicode.Scalar) -> Unicode.Scalar? {
        let space = VisibleMarkup.space(scalar)
        guard space?.collapses == true else {
            last = .content
            endsWithNoBreakInBlock = textInBlock && space?.isNoBreak == true
            return scalar
        }
        guard last == .content else { return nil }
        last = .space
        endsWithNoBreakInBlock = false
        return " "
    }

    /// В строке встало видимое, кроме знаков, которые проходят через `shown`.
    public mutating func passContent() {
        last = .content
        endsWithNoBreakInBlock = false
    }

    /// Строка кончилась; true — последний знак, поставленный через `shown`, надо снять.
    public mutating func endLine() -> Bool {
        defer {
            last = .edge
            endsWithNoBreakInBlock = false
        }
        return last == .space || endsWithNoBreakInBlock
    }
}
