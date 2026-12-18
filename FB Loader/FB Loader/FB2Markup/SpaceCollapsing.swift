// Копия ReaderEngine 1945ca1: Sources/PoemMarkup/SpaceCollapsing.swift; убраны entering, enteringWithBreaks,
// passContent и снятие неразрывного пробела у края, которое шло только через entering: копия сжимает пробелы
// одной строки (VisibleMarkup.collapsingSpaces).

/// Сжатие пробелов строки по CSS (css-text-3 § 4.1.1–4.1.2): подряд идущие дают один — первый; у края строки их нет.
/// Помнит, что стояло последним; строку собирает вызывающий.
nonisolated public struct SpaceCollapsing {
    private enum Last {
        case edge
        case space
        case content
    }

    private var last = Last.edge

    public init() {}

    /// Что поставить в строку вместо `scalar`; nil — ничего.
    public mutating func shown(_ scalar: Unicode.Scalar) -> Unicode.Scalar? {
        guard VisibleMarkup.space(scalar)?.collapses == true else {
            last = .content
            return scalar
        }
        guard last == .content else { return nil }
        last = .space
        return " "
    }

    /// Строка кончилась; true — последний знак, поставленный через `shown`, надо снять.
    public mutating func endLine() -> Bool {
        defer { last = .edge }
        return last == .space
    }
}
