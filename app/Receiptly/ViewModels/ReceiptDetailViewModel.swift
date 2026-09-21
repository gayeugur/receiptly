import Foundation
import UIKit

@Observable
final class ReceiptDetailViewModel {
    let receipt: Receipt

    var isEditing = false
    var isImagePresented = false
    var isDeleteConfirmationPresented = false

    private let store: ReceiptStoring
    private let reader: ReceiptReading
    private let reminders: WarrantyReminding

    init(receipt: Receipt, store: ReceiptStoring, reader: ReceiptReading, reminders: WarrantyReminding) {
        self.receipt = receipt
        self.store = store
        self.reader = reader
        self.reminders = reminders
    }

    var image: UIImage? { receipt.imageData.flatMap(UIImage.init(data:)) }

    var purchaseDateText: String { Format.date.string(from: receipt.purchaseDate) }
    var endDateText: String { Format.date.string(from: receipt.warrantyEndDate) }
    var amountText: String? { receipt.amount.map { Format.currency($0) } }
    /// Bitiş tarihi doğrudan seçildiyse süre gösterilmez.
    var durationText: String? {
        receipt.customEndDate == nil ? Format.duration(receipt.durationValue, receipt.durationUnit) : nil
    }

    /// Bildirimlerin hangi tarihlerde geleceği. Süresi dolmuş kayıtlarda hatırlatma kurulmaz.
    var reminderText: String? {
        guard receipt.daysLeft >= 0 else { return nil }
        let earlyDays = WarrantyReminder.earlyReminderDays(for: receipt)
        let end = Format.date.string(from: receipt.warrantyEndDate)
        guard let earlyDate = Calendar.current.date(byAdding: .day, value: -earlyDays, to: receipt.warrantyEndDate),
              earlyDate > .now else { return end }
        return String(localized: "\(Format.date.string(from: earlyDate)) ve \(end)")
    }

    var endMessage: String {
        switch (receipt.kind, receipt.daysLeft < 0) {
        case (.warranty, true): String(localized: "Garanti \(endDateText) tarihinde bitti.")
        case (.warranty, false): String(localized: "Garanti \(endDateText) tarihinde bitiyor.")
        case (.returnWindow, true): String(localized: "İade süresi \(endDateText) tarihinde bitti.")
        case (.returnWindow, false): String(localized: "İade süresi \(endDateText) tarihinde bitiyor.")
        }
    }

    func makeEditViewModel() -> ReceiptFormViewModel {
        ReceiptFormViewModel(receipt: receipt, store: store, reader: reader, reminders: reminders)
    }

    func delete() {
        reminders.cancel(for: receipt)
        store.delete(receipt)
    }
}
