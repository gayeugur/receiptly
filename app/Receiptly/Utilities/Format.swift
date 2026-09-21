import Foundation

/// Ekranda gösterilen tarih ve tutarlar kullanıcının dil/bölge ayarına göre biçimlenir.
/// (Fişin kendisini okuma kuralları Türkçe kalır; bkz. `ReceiptParser`.)
nonisolated enum Format {
    static let date: DateFormatter = {
        let f = DateFormatter()
        f.locale = .autoupdatingCurrent
        f.dateStyle = .medium
        return f
    }()

    /// Tutarlar her zaman Türk lirası; yalnızca yazım biçimi dile göre değişir.
    /// tr: "₺24.999,00", en: "TRY 24,999.00"
    static func currency(_ value: Double, locale: Locale = .autoupdatingCurrent) -> String {
        value.formatted(.currency(code: "TRY").locale(locale))
    }

    /// Form alanı için, para birimi simgesi olmadan. tr: "24.999,00", en: "24,999.00"
    static func amountText(_ value: Double, locale: Locale = .autoupdatingCurrent) -> String {
        value.formatted(.number.precision(.fractionLength(2)).locale(locale))
    }

    /// 2 yıl, 30 gün, 6 ay (İngilizcede tekil/çoğul doğru)
    static func duration(_ value: Int, _ unit: DurationUnit) -> String {
        switch unit {
        case .day: String(localized: "\(value) gün")
        case .month: String(localized: "\(value) ay")
        case .year: String(localized: "\(value) yıl")
        }
    }

    /// Aramada büyük/küçük harf ve Türkçe karakter farkını yok sayar.
    /// Türkçe'de "ARCELIK" küçültülünce "arcelık" olur; bu yüzden sabit bir kural (POSIX) kullanılır,
    /// böylece "sarj" yazınca "Şarj", "arcelik" yazınca "ARÇELİK" de bulunur.
    static func searchKey(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }

    /// Kullanıcının yazdığı tutarı okur; ondalık ve binlik ayırıcılar dile göre yorumlanır.
    /// tr: "1.234,56" → 1234.56, en: "1,234.56" → 1234.56
    static func parseAmount(_ text: String, locale: Locale = .autoupdatingCurrent) -> Double? {
        let decimal = locale.decimalSeparator ?? "."
        let grouping = locale.groupingSeparator ?? ","
        var cleaned = text
        for symbol in ["₺", "TRY", "TL"] {
            cleaned = cleaned.replacingOccurrences(of: symbol, with: "")
        }
        cleaned = String(cleaned.filter { !$0.isWhitespace })
            .replacingOccurrences(of: grouping, with: "")
            .replacingOccurrences(of: decimal, with: ".")
        return cleaned.isEmpty ? nil : Double(cleaned)
    }
}
