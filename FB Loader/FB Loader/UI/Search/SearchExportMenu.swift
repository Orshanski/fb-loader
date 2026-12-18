import SwiftUI

struct SearchExportMenu: View {
    let checkedCount: Int
    let isBusy: Bool
    let onExport: (ExportFormat) -> Void

    var body: some View {
        if isBusy {
            Button(ExportMenuTitle.busy) {}.disabled(true)
        } else {
            Menu(ExportMenuTitle.export(checkedCount: checkedCount)) {
                ForEach(ExportFormat.all, id: \.self) { format in
                    Button(ExportMenuTitle.format(format)) { onExport(format) }
                }
            }
            .disabled(checkedCount == 0)
        }
    }
}
