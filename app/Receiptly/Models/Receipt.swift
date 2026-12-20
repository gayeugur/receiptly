import Foundation
import SwiftData

@Model
final class Receipt {
    var id: UUID
    var productName: String
    var storeName: String
    var purchaseDate: Date
    var amount: Double?
    /// Garanti mi, iade süresi mi? Bu alan eklenmeden önceki kayıtlar garanti sayılır.
    var kindRaw: String = ReceiptKind.warranty.rawValue
    /// Garanti/iade süresinin sayısı (ör. 2 yıl, 30 gün). Garanti belgesi zorunlu ürünlerde en az 2 yıldır.
    /// Eskiden yalnızca yıl tutulduğu için alanın veritabanındaki adı "warrantyYears";
    /// eski kayıtlar birim varsayılanıyla (yıl) aynen okunur.
    @Attribute(originalName: "warrantyYears") var durationValue: Int
    var durationUnitRaw: String = DurationUnit.year.rawValue
    /// Kullanıcı süre yerine doğrudan bitiş tarihi seçtiyse dolu olur.
    var customEndDate: Date? = nil
    @Attribute(.externalStorage) var imageData: Data?
    var createdAt: Date

    init(productName: String,
         storeName: String = "",
         purchaseDate: Date = .now,
         amount: Double? = nil,
         kind: ReceiptKind = .warranty,
         durationValue: Int = 2,
         durationUnit: DurationUnit = .year,
         customEndDate: Date? = nil,
         imageData: Data? = nil) {
        self.id = UUID()
        self.productName = productName
        self.storeName = storeName
        self.purchaseDate = purchaseDate
        self.amount = amount
        self.kindRaw = kind.rawValue
        self.durationValue = durationValue
        self.durationUnitRaw = durationUnit.rawValue
        self.customEndDate = customEndDate
        self.imageData = imageData
        self.createdAt = .now
    }

    var kind: ReceiptKind {
        get { ReceiptKind(rawValue: kindRaw) ?? .warranty }
        set { kindRaw = newValue.rawValue }
    }

    var durationUnit: DurationUnit {
        get { DurationUnit(rawValue: durationUnitRaw) ?? .year }
        set { durationUnitRaw = newValue.rawValue }
    }

    var warrantyEndDate: Date {
        customEndDate ?? Self.endDate(from: purchaseDate, value: durationValue, unit: durationUnit)
    }

    var daysLeft: Int {
        let cal = Calendar.current
        return cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: cal.startOfDay(for: warrantyEndDate)).day ?? 0
    }

    /// Garanti süresinin kalan oranı (1 = yeni alındı, 0 = bitti).
    var remainingFraction: Double {
        let total = warrantyEndDate.timeIntervalSince(purchaseDate)
        guard total > 0 else { return 0 }
        return min(max(warrantyEndDate.timeIntervalSinceNow / total, 0), 1)
    }

    var status: WarrantyStatus { WarrantyStatus(daysLeft: daysLeft) }

    static func endDate(from purchaseDate: Date, value: Int, unit: DurationUnit) -> Date {
        Calendar.current.date(byAdding: unit.calendarComponent, value: value, to: purchaseDate) ?? purchaseDate
    }
}

enum ReceiptKind: String, CaseIterable, Identifiable {
    case warranty
    case returnWindow = "return"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .warranty: String(localized: "Garanti")
        case .returnWindow: String(localized: "İade")
        }
    }

    var icon: String {
        switch self {
        case .warranty: "checkmark.shield"
        case .returnWindow: "arrow.uturn.backward"
        }
    }

    /// Garanti belgesi zorunlu ürünlerde en az 2 yıl; mesafeli satışta cayma hakkı 14 gün.
    /// İade için kısa süre seçilir ki hatırlatma yasal süre bittikten sonra gelmesin.
    var defaultDuration: (value: Int, unit: DurationUnit) {
        switch self {
        case .warranty: (2, .year)
        case .returnWindow: (14, .day)
        }
    }

    /// Bu tür için anlamlı birimler. Tür değişince bunlara uymayan süre varsayılana döner
    /// (iade için "3 yıl", garanti için "30 gün" gibi saçma değerler kalmasın).
    var typicalUnits: [DurationUnit] {
        switch self {
        case .warranty: [.month, .year]
        case .returnWindow: [.day]
        }
    }

    /// Formda tek dokunuşla seçilebilen yaygın süreler.
    var durationPresets: [(value: Int, unit: DurationUnit)] {
        switch self {
        case .warranty: [(6, .month), (1, .year), (2, .year), (3, .year)]
        case .returnWindow: [(7, .day), (14, .day), (30, .day), (60, .day)]
        }
    }
}

enum DurationUnit: String, CaseIterable, Identifiable {
    case day, month, year

    var id: String { rawValue }

    var calendarComponent: Calendar.Component {
        switch self {
        case .day: .day
        case .month: .month
        case .year: .year
        }
    }
}

enum WarrantyStatus {
    case active, soon, expiring, expired

    /// 30 gün ve altı "bitmek üzere", 90 gün ve altı "yakında".
    init(daysLeft: Int) {
        switch daysLeft {
        case ..<0: self = .expired
        case ...30: self = .expiring
        case ...90: self = .soon
        default: self = .active
        }
    }
}
