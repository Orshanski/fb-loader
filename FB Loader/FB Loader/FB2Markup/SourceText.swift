// Копия ReaderEngine 1945ca1: Sources/PoemMarkup/SourceText.swift; убраны места чтения (scalars, byte, bytes(ofCounted:),
// index, number, TextOrigin, SectionTextPlaces).
import SwiftSoup

nonisolated public struct SourceText: Sendable {
    public let bytes: [UInt8]

    public init(bytes: [UInt8]) {
        self.bytes = bytes
    }

    public enum Event {
        case text(start: Int, end: Int)
        case cdata(start: Int, end: Int)
        case open(start: Int, nameStart: Int, nameEnd: Int, end: Int, selfClosing: Bool)
        case close(start: Int, nameStart: Int, nameEnd: Int, end: Int)
        case other
        /// Разметка, после которой узла нет (`</>`): текст до и после неё — один текстовый узел.
        case swallowed
    }

    private static let lt = UInt8(ascii: "<"), gt = UInt8(ascii: ">"), slash = UInt8(ascii: "/")
    private static let bang = UInt8(ascii: "!"), question = UInt8(ascii: "?"), ampersand = UInt8(ascii: "&")
    private static let quote = UInt8(ascii: "\""), apostrophe = UInt8(ascii: "'"), semicolon = UInt8(ascii: ";")
    private static let commentStart = Array("<!--".utf8), commentEnd = Array("-->".utf8)
    private static let cdataStart = Array("<![CDATA[".utf8), cdataEnd = Array("]]>".utf8)

    public func scan(from: Int = 0, to end: Int? = nil, _ visit: (Event) -> Void) {
        let limit = end ?? bytes.count
        var index = from
        var textStart = from
        while index < limit {
            guard bytes[index] == Self.lt, let (event, next) = markup(at: index) else {
                index += 1
                continue
            }
            if index > textStart { visit(.text(start: textStart, end: index)) }
            visit(event)
            index = next
            textStart = next
        }
        if limit > textStart { visit(.text(start: textStart, end: limit)) }
    }

    /// Разметка, начатая `<` на `index`, и байт за ней; nil — этот `<` остаётся в тексте знаком. Границы разметки —
    /// как у разбора XML в SwiftSoup: TokeniserState.swift.
    public func markup(at index: Int) -> (Event, Int)? {
        let count = bytes.count
        guard index + 1 < count else { return nil }
        let next = bytes[index + 1]
        if next == Self.bang {
            if hasPrefix(Self.commentStart, at: index) {
                return (.other, find(Self.commentEnd, from: index + Self.commentStart.count).map { $0 + Self.commentEnd.count } ?? count)
            }
            if hasPrefix(Self.cdataStart, at: index) {
                let start = index + Self.cdataStart.count
                let close = find(Self.cdataEnd, from: start) ?? count
                return (.cdata(start: start, end: close), min(count, close + Self.cdataEnd.count))
            }
            return (.other, closingBracket(from: index + 2))
        }
        if next == Self.question { return (.other, closingBracket(from: index + 2)) }
        if next == Self.slash {
            guard index + 2 < count else { return nil }
            if bytes[index + 2] == Self.gt { return (.swallowed, index + 3) }
            guard isTagStart(at: index + 2) else { return (.other, closingBracket(from: index + 2)) }
            let (nameEnd, end) = tagBounds(nameStart: index + 2)
            return (.close(start: index, nameStart: index + 2, nameEnd: nameEnd, end: end), end)
        }
        guard isTagStart(at: index + 1) else { return nil }
        let (nameEnd, end) = tagBounds(nameStart: index + 1)
        let selfClosing = end - 2 >= nameEnd && bytes[end - 2] == Self.slash && bytes[end - 1] == Self.gt
        return (.open(start: index, nameStart: index + 1, nameEnd: nameEnd, end: end, selfClosing: selfClosing), end)
    }

    // Своё правило конца тега, как в движке; у FB Loader своё (FB2DescriptionParser) — расхождение осознанное, решение 1а спеки.
    /// Конец имени и байт за `>` тега; кавычки атрибутов `>` не закрывают.
    private func tagBounds(nameStart: Int) -> (nameEnd: Int, end: Int) {
        let count = bytes.count
        var cursor = nameStart
        while cursor < count, !Self.endsName(bytes[cursor]) { cursor += 1 }
        let nameEnd = cursor
        var quote: UInt8 = 0
        while cursor < count {
            let byte = bytes[cursor]
            if quote != 0 {
                if byte == quote { quote = 0 }
            } else if byte == Self.quote || byte == Self.apostrophe {
                quote = byte
            } else if byte == Self.gt {
                break
            }
            cursor += 1
        }
        return (nameEnd, min(count, cursor + 1))
    }

    private func closingBracket(from start: Int) -> Int {
        var cursor = start
        while cursor < bytes.count, bytes[cursor] != Self.gt { cursor += 1 }
        return min(bytes.count, cursor + 1)
    }

    /// Начало имени тега XML (Tokeniser.matchesTagStart).
    private func isTagStart(at index: Int) -> Bool {
        let byte = bytes[index]
        if (byte >= 0x41 && byte <= 0x5A) || (byte >= 0x61 && byte <= 0x7A) || byte == 0x3A || byte == 0x5F { return true }
        guard byte >= 0x80 else { return false }
        switch decode(at: index).0.value {
        case 0xC0...0xD6, 0xD8...0xF6, 0xF8...0x2FF, 0x370...0x37D,
             0x37F...0x1FFF, 0x200C...0x200D, 0x2070...0x218F, 0x2C00...0x2FEF,
             0x3001...0xD7FF, 0xF900...0xFDCF, 0xFDF0...0xFFFD, 0x10000...0xEFFFF:
            return true
        default:
            return false
        }
    }

    public func string(_ start: Int, _ end: Int) -> String {
        String(decoding: bytes[start..<end], as: UTF8.self)
    }

    // MARK: - Знаки

    // Своё правило ссылок на знаки, как в движке; у FB Loader своё (FB2DescriptionParser) — расхождение осознанное, решение 1а спеки.
    /// Ссылка на знак на `index`: её знаки и длина в байтах; nil — `&` здесь просто знак. Ссылка кончается на `;` или
    /// сразу за именем или цифрами; раскрывает её SwiftSoup — так же, как при разборе.
    public func entity(at index: Int) -> ([Unicode.Scalar], Int)? {
        let count = bytes.count
        var end = index + 1
        func isDigit(_ byte: UInt8, hex: Bool) -> Bool {
            (byte >= 0x30 && byte <= 0x39) || (hex && ((byte >= 0x41 && byte <= 0x46) || (byte >= 0x61 && byte <= 0x66)))
        }
        func isLetter(_ byte: UInt8) -> Bool { (byte >= 0x41 && byte <= 0x5A) || (byte >= 0x61 && byte <= 0x7A) }
        if end < count, bytes[end] == 0x23 {
            end += 1
            let hex = end < count && (bytes[end] == 0x78 || bytes[end] == 0x58)
            if hex { end += 1 }
            let digits = end
            while end < count, isDigit(bytes[end], hex: hex) { end += 1 }
            guard end > digits else { return nil }
        } else {
            let letters = end
            while end < count, isLetter(bytes[end]) { end += 1 }
            guard end > letters else { return nil }
            while end < count, isDigit(bytes[end], hex: false) { end += 1 }
        }
        if end < count, bytes[end] == Self.semicolon { end += 1 }
        // Раскрыта ли ссылка, зависит и от знака за ней: «&amp» перед кириллицей остаётся текстом.
        let following = end < count ? String(decode(at: end).0) : ""
        let raw = string(index, end) + following
        guard let text = try? Entities.unescape(raw), text != raw, text.hasSuffix(following) else { return nil }
        return (Array(text.dropLast(following.count).unicodeScalars), end - index)
    }

    public func decode(at index: Int) -> (Unicode.Scalar, Int) {
        let first = bytes[index]
        if first < 0x80 { return (Unicode.Scalar(first), 1) }
        let width: Int
        var value: UInt32
        if first & 0xE0 == 0xC0 {
            width = 2
            value = UInt32(first & 0x1F)
        } else if first & 0xF0 == 0xE0 {
            width = 3
            value = UInt32(first & 0x0F)
        } else {
            width = 4
            value = UInt32(first & 0x07)
        }
        for offset in 1..<width where index + offset < bytes.count {
            value = (value << 6) | UInt32(bytes[index + offset] & 0x3F)
        }
        return (Unicode.Scalar(value) ?? "\u{FFFD}", width)
    }

    // MARK: - Помощники прохода

    private func hasPrefix(_ pattern: [UInt8], at index: Int) -> Bool {
        guard index + pattern.count <= bytes.count else { return false }
        for offset in 0..<pattern.count where bytes[index + offset] != pattern[offset] { return false }
        return true
    }

    private func find(_ pattern: [UInt8], from start: Int) -> Int? {
        guard let first = pattern.first, pattern.count <= bytes.count else { return nil }
        var index = start
        let last = bytes.count - pattern.count
        while index <= last {
            if bytes[index] == first, hasPrefix(pattern, at: index) { return index }
            index += 1
        }
        return nil
    }

    private static func endsName(_ byte: UInt8) -> Bool {
        byte == gt || byte == slash || byte == 0x20 || byte == 0x09 || byte == 0x0A || byte == 0x0D
    }
}
