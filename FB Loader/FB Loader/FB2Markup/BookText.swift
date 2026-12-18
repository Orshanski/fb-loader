// Копия ReaderEngine 1945ca1: Sources/PoemMarkup/BookText.swift; убраны счёт знаков для места чтения (TextNumber, count,
// counts, starts, countedNodes, total, skippedTags) — остался мягкий перенос, его спрашивает VisibleMarkup.

nonisolated public enum BookText {
    /// Мягкий перенос: в тексте книги невидим и знаком не считается.
    public static let softHyphen: Unicode.Scalar = "\u{00AD}"
}
