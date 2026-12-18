// Копия ReaderEngine 1945ca1: Sources/BookParts/XMLName.swift.

// Своё правило имени без приставки и выбора атрибута, как в движке; у FB Loader своё (FB2DescriptionParser) —
// расхождение осознанное, решение 1а спеки.
nonisolated public enum XMLName {
    /// Имя тега или атрибута без приставки пространства имён.
    public static func local(_ name: String) -> String {
        name.split(separator: ":").last.map(String.init) ?? name
    }

    /// Значение первого атрибута, чьё имя без приставки — `name`.
    public static func value<Attributes: Sequence>(
        of name: String, in attributes: Attributes
    ) -> String? where Attributes.Element == (key: String, value: String) {
        attributes.first { local($0.key) == name }?.value
    }
}
