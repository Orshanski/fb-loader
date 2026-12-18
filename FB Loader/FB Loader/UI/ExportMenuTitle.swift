import Foundation

/// Надписи пункта выгрузки — одни у меню таблицы и у меню окна поиска.
enum ExportMenuTitle {
    static func export(checkedCount: Int) -> String { "Выгрузить отмеченные (\(checkedCount))" }
    static let busy = "Выгрузка ещё идёт…"

    static func format(_ format: ExportFormat) -> String { format.fileExtension.uppercased() }
}
