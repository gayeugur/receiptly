import Foundation
import UIKit

/// Kayıtları uygulamanın dışına çıkarır: yedek için CSV.
nonisolated enum ReceiptExport {
    /// Tüm kayıtları CSV olarak geçici bir dosyaya yazar ve dosyanın adresini döndürür.
    /// Ayırıcı olarak noktalı virgül kullanılır; Türkçe bölge ayarlı Excel virgülü ondalık ayırıcı sayar.
    @MainActor
    static func csvFile(for receipts: [Receipt]) -> URL? {
        let header = [
            String(localized: "Ürün"), String(localized: "Mağaza"), String(localized: "Tür"),
            String(localized: "Tarih"), String(localized: "Süre"), String(localized: "Bitiş"),
            String(localized: "Tutar"),
        ]
        var rows = [header.joined(separator: ";")]

        for receipt in receipts.sorted(by: { $0.warrantyEndDate < $1.warrantyEndDate }) {
            let duration = receipt.customEndDate == nil
                ? Format.duration(receipt.durationValue, receipt.durationUnit)
                : ""
            let fields = [
                receipt.productName,
                receipt.storeName,
                receipt.kind.title,
                Format.date.string(from: receipt.purchaseDate),
                duration,
                Format.date.string(from: receipt.warrantyEndDate),
                receipt.amount.map { Format.amountText($0) } ?? "",
            ]
            rows.append(fields.map(escaped).joined(separator: ";"))
        }

        // BOM, Excel'in Türkçe karakterleri doğru açması için
        let csv = "\u{FEFF}" + rows.joined(separator: "\n")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(String(localized: "Saklafiş")).csv")
        do {
            try csv.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }

    private static func escaped(_ field: String) -> String {
        let cleaned = field.replacingOccurrences(of: "\"", with: "\"\"")
        return cleaned.contains(where: { $0 == ";" || $0 == "\n" || $0 == "\"" }) ? "\"\(cleaned)\"" : cleaned
    }
}
