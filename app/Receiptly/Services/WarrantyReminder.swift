import Foundation
import UserNotifications

protocol WarrantyReminding {
    func requestPermission()
    func schedule(for receipt: Receipt)
    func cancel(for receipt: Receipt)
    /// Tüm hatırlatmaları baştan kurar.
    func refreshAll(for receipts: [Receipt])
}

/// Garanti ya da iade süresi bitmeden önce ve bitiş gününde, saat 10:00'da yerel bildirim planlar.
/// Uzun sürelerde (garanti) 30 gün önce, kısa sürelerde (ör. 30 günlük iade) 3 gün önce hatırlatır.
struct WarrantyReminder: WarrantyReminding {
    func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// Süre 90 günden kısaysa "30 gün önce" hatırlatması satın alma gününe denk gelir; 3 gün önce daha anlamlı.
    static func earlyReminderDays(for receipt: Receipt) -> Int {
        let total = Calendar.current.dateComponents([.day], from: receipt.purchaseDate, to: receipt.warrantyEndDate).day ?? 0
        return total >= 90 ? 30 : 3
    }

    func schedule(for receipt: Receipt) {
        cancel(for: receipt)
        let center = UNUserNotificationCenter.current()
        let early = Self.earlyReminderDays(for: receipt)
        let name = receipt.productName
        let title: String
        let reminders: [(id: String, daysBefore: Int, body: String)]
        switch receipt.kind {
        case .warranty:
            title = String(localized: "Garanti hatırlatması")
            reminders = [
                ("early", early, String(localized: "\(name) ürününün garantisi \(early) gün sonra bitiyor.")),
                ("end", 0, String(localized: "\(name) ürününün garantisi bugün bitiyor.")),
            ]
        case .returnWindow:
            title = String(localized: "İade hatırlatması")
            reminders = [
                ("early", early, String(localized: "\(name) için iade süresi \(early) gün sonra bitiyor.")),
                ("end", 0, String(localized: "\(name) için iade süresinin son günü bugün.")),
            ]
        }

        let calendar = Calendar.current
        for reminder in reminders {
            guard let day = calendar.date(byAdding: .day, value: -reminder.daysBefore, to: receipt.warrantyEndDate) else { continue }
            var comps = calendar.dateComponents([.year, .month, .day], from: day)
            comps.hour = 10
            guard let fireDate = calendar.date(from: comps), fireDate > .now else { continue }

            let content = UNMutableNotificationContent()
            content.title = title
            content.body = reminder.body
            content.sound = .default
            // Odak modu ve "Zamanlanmış Özet" bildirimi geciktirmesin
            content.interruptionLevel = .timeSensitive

            let request = UNNotificationRequest(
                identifier: "\(receipt.id.uuidString)-\(reminder.id)",
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
            center.add(request)
        }
    }

    /// Uygulama her açıldığında çağrılır. Bekleyen bildirimlerin hepsi silinip yeniden kurulur; böylece:
    /// - silinmiş kayıtlardan kalan bildirimler temizlenir,
    /// - metinler uygulamanın güncel diline göre yenilenir,
    /// - iOS'un 64 bildirim sınırı aşılmaz (bitişi en yakın kayıtlar önceliklidir).
    func refreshAll(for receipts: [Receipt]) {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        let upcoming = receipts
            .filter { $0.daysLeft >= 0 }
            .sorted { $0.warrantyEndDate < $1.warrantyEndDate }
            .prefix(Self.maxTrackedReceipts)
        upcoming.forEach(schedule)
    }

    /// Kayıt başına 2 bildirim kurulduğu için sınır 64/2'nin altında tutulur.
    private static let maxTrackedReceipts = 30

    func cancel(for receipt: Receipt) {
        let id = receipt.id.uuidString
        // "-30" ve "-0" önceki sürümün kimlikleri; eski kayıtların hatırlatmaları da temizlensin.
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: ["\(id)-early", "\(id)-end", "\(id)-30", "\(id)-0"])
    }
}
