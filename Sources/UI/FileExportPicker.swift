import SwiftUI
import UIKit

/// Временная копия файла для экспорта в системное приложение «Файлы».
struct ExportCopy: Identifiable {
    let id = UUID()
    let url: URL
    let directory: URL
}

/// Системный диалог сохранения файла в «Файлы» на iPhone (кнопка «Скачать»).
struct FileExportPicker: UIViewControllerRepresentable {
    let urls: [URL]
    let onFinish: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forExporting: urls, asCopy: true)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {
        context.coordinator.parent = self
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        var parent: FileExportPicker

        init(_ parent: FileExportPicker) {
            self.parent = parent
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            DispatchQueue.main.async {
                self.parent.onFinish()
            }
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            DispatchQueue.main.async {
                self.parent.onFinish()
            }
        }
    }
}
