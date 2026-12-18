// Копия ReaderEngine 1945ca1: Sources/FB2/FB2Encoding.swift.
import Foundation

// Своё правило кодировки, как в движке; у FB Loader своё (FB2DescriptionParser) — расхождение осознанное, решение 1а спеки.
/// Кодировка файла FB2. Объявление разбирается целиком: метка порядка байтов, обе формы кавычек;
/// неизвестное имя кодировки чтение не роняет.
nonisolated enum FB2Encoding {

    struct Declared {
        /// nil — незнакомое имя или объявления нет: файл читается как UTF-8.
        let name: String.Encoding?
        let bodyStart: Int

        var isASCIICompatible: Bool {
            guard let name else { return true }
            return ![.utf16, .utf16LittleEndian, .utf16BigEndian, .utf32, .utf32LittleEndian, .utf32BigEndian].contains(name)
        }
    }

    static func declared(in data: Data) -> Declared {
        let (name, bodyStart) = declaration(in: data)
        return Declared(name: name, bodyStart: bodyStart)
    }

    static func utf8(of data: Data, encoding: Declared) -> Data {
        let body = encoding.bodyStart > 0 ? data.subdata(in: encoding.bodyStart..<data.count) : data
        guard let name = encoding.name, name != .utf8 else { return body }
        guard let text = String(data: body, encoding: name), let recoded = text.data(using: .utf8) else { return body }
        return recoded
    }

    /// Объявленная кодировка и место, с которого начинается сам документ. Метка порядка байтов
    /// главнее объявления: она стоит в файле физически.
    private static func declaration(in data: Data) -> (String.Encoding?, Int) {
        if let mark = byteOrderMark(in: data) { return mark }
        return (declaredEncoding(in: data), 0)
    }

    private static func byteOrderMark(in data: Data) -> (String.Encoding, Int)? {
        let head = [UInt8](data.prefix(3))
        if head.count >= 3, head[0] == 0xEF, head[1] == 0xBB, head[2] == 0xBF {
            return (.utf8, 3)
        }
        if head.count >= 2, head[0] == 0xFF, head[1] == 0xFE { return (.utf16LittleEndian, 2) }
        if head.count >= 2, head[0] == 0xFE, head[1] == 0xFF { return (.utf16BigEndian, 2) }
        return nil
    }

    /// Имя кодировки из объявления XML: само объявление — ASCII в любой встречающейся кодировке.
    private static func declaredEncoding(in data: Data) -> String.Encoding? {
        let head = String(decoding: data.prefix(256), as: UTF8.self)
        guard head.hasPrefix("<?xml"), let close = head.range(of: "?>") else { return nil }
        let declaration = String(head[head.startIndex..<close.lowerBound])
        guard let name = FB2TagAttributes.parse(declaration)["encoding"] else { return nil }
        return encoding(named: name)
    }

    /// Имя кодировки — в кодировку системы. Незнакомое имя даёт nil: файл прочитается как UTF-8.
    private static func encoding(named name: String) -> String.Encoding? {
        if name.lowercased() == "utf-8" { return .utf8 }
        let identifier = CFStringConvertIANACharSetNameToEncoding(name as CFString)
        guard identifier != kCFStringEncodingInvalidId else { return nil }
        return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(identifier))
    }
}
