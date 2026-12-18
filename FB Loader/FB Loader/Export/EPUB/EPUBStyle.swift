/// Стиль читалки движка для EPUB. Копия ReaderEngine 1945ca1: Resources/tag-defaults.css, reader.css, reader-always.css,
/// ReaderStyle.swift (tagDefaults, ruled); правила разрыва — по CoreText/PageBreakJoints.swift и BreakRules.swift.
/// Убрано то, что выбирает читатель: шрифт, кегль, междустрочие, выравнивание, отбивка абзацев, цвета (приглушённое —
/// прозрачностью 0.62, как в пробе); служебные метки вёрстки движка (--reader-gap) и списки — их в FB2 нет.
nonisolated enum EPUBStyle {
    /// Класс обёртки, которую конвертер ставит вокруг блока из wrappedWithNext и следующего и вокруг краёв строфы.
    static let keepTogetherClass = "keep"
    /// Класс блока, с которого движок начинает новую страницу (секция движка), — кроме первого в файле.
    static let pageStartClass = "page-start"
    /// Собственная высота картинки в строке — в её стиле; значок ли она, стиль решает при показе.
    static let naturalHeightVariable = "--natural-height"

    /// Блоки, которые не отрываются от следующего (PageBreakJoints.keepWithNext): по списку ставятся и
    /// `break-after: avoid`, и обёртки.
    static let keptWithNext: [ReaderRole] = [.heading, .tableHead, .subtitle, .stanzaTitle, .picture]
    /// Шапка таблицы — строка `tr`, обёртку вокруг неё XHTML не допускает: её держат только стиль и `break-inside` таблицы.
    static let wrappedWithNext = keptWithNext.filter { $0 != .tableHead }
    private static let keptWithNextSelector = keptWithNext.map { "." + $0.className }.joined(separator: ", ")

    static let css = """
    @namespace epub "http://www.idpf.org/2007/ops";

    body { margin-left: 0; margin-right: 0; padding-left: 0; padding-right: 0; }
    body, aside { overflow-wrap: break-word; }
    p, blockquote, h1, h2, h3, h4, h5, h6 { margin: 0; }
    blockquote { margin-left: 2em; }
    h1, h2, h3, h4, h5, h6 { font-weight: 700; text-indent: 0; }
    h1 { font-size: 2em; }
    h2 { font-size: 1.5em; }
    h3 { font-size: 1.17em; }
    strong, b { font-weight: 700; }
    em, i, cite { font-style: italic; }
    sup { font-size: 0.8333em; vertical-align: super; }
    sub { font-size: 0.8333em; vertical-align: sub; }
    s, strike, del { text-decoration: line-through; }
    code { font-family: monospace; font-size: 0.8125em; }
    img { max-width: 100%; }
    table { text-indent: 0; border-spacing: 2px; margin-top: 0.5rlh; margin-bottom: 0.5rlh; }
    thead, tbody, tfoot, tr { vertical-align: middle; }
    td, th { font-size: 80%; vertical-align: inherit; }
    th { font-weight: bold; text-align: center; }

    .reader-paragraph { margin-top: 0; margin-bottom: 0; text-indent: 2em; }
    a.reader-noteref { color: inherit; text-decoration: none; }
    sup a.reader-noteref { font-size: .75em; vertical-align: super; }

    .reader-picture { text-align: center; margin-top: 1.2em; margin-bottom: 1.2em; }
    img.reader-picture { display: block; margin-left: auto; margin-right: auto; }
    img.reader-lead-picture { float: left; max-width: 60%; margin-right: 1em; margin-bottom: 0.3em; }
    /* Значок — не выше трёх строк (ImageMetrics.iconLines): ростом 1.2em, иначе своей высотой. */
    img.reader-icon {
        --icon: calc((sign(3rlh - var(\(naturalHeightVariable)) + 0.01px) + 1) / 2);
        height: calc(1.2em * var(--icon) + var(\(naturalHeightVariable)) * (1 - var(--icon)));
    }

    .reader-heading { text-align: center; font-weight: 700; text-indent: 0; }
    .reader-level-1, .reader-level-2 { margin: 1rlh 0 1rlh; }
    .reader-level-3, .reader-level-4, .reader-level-5, .reader-level-6, .reader-subtitle { margin: 1rlh 0 0.5rlh; }
    .reader-level-1 { font-size: 1.6em; }
    .reader-level-2 { font-size: 1.45em; }
    .reader-level-3 { font-size: 1.3em; }
    .reader-level-4, .reader-level-5, .reader-level-6 { font-size: 1.15em; opacity: 0.62; font-style: italic; }
    :is(.reader-heading, .reader-subtitle) + :is(.reader-heading, .reader-subtitle) { margin-top: 0; }
    :is(.reader-heading, .reader-subtitle) + section > .reader-heading:first-child,
    :is(.reader-heading, .reader-subtitle) + section > section:first-child > .reader-heading:first-child,
    :is(.reader-heading, .reader-subtitle) + section > .\(keepTogetherClass):first-child > .reader-heading:first-child,
    .\(keepTogetherClass):has(> :is(.reader-heading, .reader-subtitle):last-child) + section > .reader-heading:first-child,
    .\(keepTogetherClass):has(> :is(.reader-heading, .reader-subtitle):last-child) + section > .\(keepTogetherClass):first-child > .reader-heading:first-child {
        margin-top: 0;
    }
    .reader-level-1:has(+ .reader-level-1), .reader-level-2:has(+ .reader-level-2), .reader-level-3:has(+ .reader-level-3),
    .reader-level-4:has(+ .reader-level-4), .reader-level-5:has(+ .reader-level-5), .reader-level-6:has(+ .reader-level-6) {
        margin-bottom: 0;
    }
    .reader-note-title { text-align: start; margin: 0.5rlh 0; }
    .reader-book-title { margin: 2rlh 0 0.5rlh; }
    aside[epub|type~="footnote"] .reader-heading { font-size: 1em; text-align: start; }

    .reader-subtitle { text-align: center; font-size: 1em; font-style: italic; font-weight: 600; opacity: 0.62; text-indent: 0; }
    .reader-cite, .reader-poem, .reader-epigraph { font-style: italic; font-size: 0.94em; }
    .reader-cite { margin: 0.5rlh 2.6em; }
    .reader-poem { margin: 0.5rlh 0; }
    .reader-quote:not(.reader-poem) .reader-paragraph { text-indent: 0; }
    .reader-quote .reader-quote { font-size: 1em; }
    .reader-epigraph .reader-cite { margin: 0; }
    .reader-poem .reader-heading { font-style: normal; }
    .reader-stanza-title { font-weight: 700; }
    .reader-stanza { margin: 0.5rlh 0; text-indent: 0; }
    .reader-poem .reader-stanza, .reader-poem.reader-stanza { margin-left: 2.6em; }
    .reader-quote:not(.reader-poem) .reader-stanza { margin-left: 0; }
    .reader-verse-line { display: block; margin-top: 0; margin-bottom: 0; padding-left: 1em; text-indent: -1em; }
    .reader-epigraph { margin: 0.5rlh 0 0.5rlh 20%; }
    .reader-book-epigraph { margin-top: 2rlh; }
    .reader-annotation { opacity: 0.62; font-size: 0.95em; margin: 1rlh 1.6em; }
    .reader-text-author { text-align: end; opacity: 0.62; font-weight: 650; margin-top: 0.25rlh; }
    .reader-date { text-align: end; opacity: 0.62; font-size: 0.92em; margin-top: 0.5rlh; }

    .reader-data-table { border-collapse: collapse; }
    .reader-data-table, .reader-data-table td, .reader-data-table th { border: 1px solid currentColor; }
    .reader-data-table td, .reader-data-table th { padding: .25em; }

    .\(pageStartClass) { break-before: page; page-break-before: always; -webkit-column-break-before: always; }
    \(keptWithNextSelector) {
        break-after: avoid; page-break-after: avoid; -webkit-column-break-after: avoid;
        break-inside: avoid; page-break-inside: avoid; -webkit-column-break-inside: avoid;
    }
    .reader-text-author, .reader-date { break-before: avoid; page-break-before: avoid; -webkit-column-break-before: avoid; }
    .\(keepTogetherClass), table, tr, .reader-verse-line {
        break-inside: avoid; page-break-inside: avoid; -webkit-column-break-inside: avoid;
    }
    .reader-paragraph { orphans: 2; widows: 2; }
    .reader-picture + .reader-paragraph { orphans: 3; }
    """
}
