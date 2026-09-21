import Foundation
import CoreGraphics

/// OCR'ın bulduğu bir metin parçası. `box` Vision'ın normalize koordinatlarıdır (0-1, orijin sol alt).
nonisolated struct OCRLine {
    let text: String
    let box: CGRect
}

/// OCR sonucundan mağaza, ürün, tarih ve tutarı kurallarla çıkarır.
nonisolated enum ReceiptParser {
    struct Item: Equatable {
        var name: String
        var price: Double
    }

    struct Fields {
        var rows: [String] = []
        var storeName: String?
        var items: [Item] = []
        var date: Date?
        var total: Double?
    }

    static func parse(_ lines: [OCRLine]) -> Fields {
        let rows = rows(from: lines)
        return Fields(rows: rows,
                      storeName: findStore(in: rows),
                      items: findItems(in: rows),
                      date: findDate(in: rows),
                      total: findAmount(in: rows))
    }

    // MARK: - Satırları birleştirme

    /// Vision fişteki sol sütunu ("TOPLAM") ve sağ sütunu ("*24.999,00") çoğu zaman ayrı parçalar
    /// olarak döndürür. Aynı yükseklikteki parçaları soldan sağa birleştirip gerçek fiş satırlarını kurar.
    static func rows(from lines: [OCRLine]) -> [String] {
        var rows: [[OCRLine]] = []
        for line in lines.sorted(by: { $0.box.midY > $1.box.midY }) {
            if let last = rows.last?.last,
               abs(last.box.midY - line.box.midY) < min(last.box.height, line.box.height) * 0.6 {
                rows[rows.count - 1].append(line)
            } else {
                rows.append([line])
            }
        }
        return rows.map { row in
            row.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: "  ")
        }
    }

    // MARK: - Alanlar

    private static let tr = Locale(identifier: "tr_TR")

    /// Ürün satırı olamayacak ya da toplam sayılmaması gereken satırlar (aksansız yazılır).
    private static let nonItemWords = ["TOPLAM", "KDV", "NAKIT", "KART", "KREDI", "PARA USTU", "PARAUSTU",
                                       "INDIRIM", "TUTAR", "ODENECEK", "TOTAL", "FIS", "TARIH", "SAAT",
                                       "EKU", "Z NO", "MERSIS", "VERGI", "V.D", "VKN", "TCKN"]

    /// Karşılaştırma için büyük harfe çevirip aksanları atar: "Hoş Geldiniz" → "HOS GELDINIZ".
    /// Fişlerde ve OCR çıktısında Türkçe karakterler bazen eksik olduğu için gerekli.
    private static func upper(_ s: String) -> String {
        s.uppercased(with: tr).folding(options: .diacriticInsensitive, locale: tr)
    }

    /// En üstteki anlamlı satır; "HOŞ GELDİNİZ" gibi satırlar atlanır.
    static func findStore(in rows: [String]) -> String? {
        rows.first { row in
            let u = upper(row)
            return letterCount(row) >= 3 && !u.contains("HOS GELDINIZ") && !u.contains("HOSGELDINIZ")
        }?.trimmingCharacters(in: .whitespaces)
    }

    /// Mağaza adresi/unvanı gibi satırlar ürün adına karışmasın diye ayıklanır.
    private static let addressWords = ["CAD", "SOK", "MAH", "NO:", "SUBE", "MAGAZA", "A.S.", "LTD", "SAN.", "TIC.", "V.D", "VD."]

    private static func looksLikeAddress(_ row: String) -> Bool {
        let u = upper(row)
        return row.contains("/") || addressWords.contains(where: u.contains)
    }

    /// Toplam satırından önceki ürün satırları (fişteki sırasıyla).
    ///
    /// Fişlerde yerleşim tek tip değil; üç durum da desteklenir:
    /// - isim ve fiyat aynı satırda
    /// - isim bir satırda, fiyat hemen altındaki satırda
    /// - isim iki satıra bölünmüş, fiyat ikinci satırda
    static func findItems(in rows: [String]) -> [Item] {
        let end = rows.firstIndex { isTotalRow($0) } ?? rows.count
        let body = Array(rows[..<end].dropFirst())   // ilk satır mağaza adı
        var items: [Item] = []
        /// Fiyatını bekleyen ya da devamı gelebilecek isim satırı ve sırası
        var pending: (name: String, index: Int)?

        for (index, row) in body.enumerated() {
            let u = upper(row)
            if nonItemWords.contains(where: u.contains) {
                pending = nil                       // tarih, KDV, ödeme satırı: araya girdiyse isim bağlantısı kopar
                continue
            }
            let price = amounts(in: row).last
            let name = cleanProductName(row)
            let hasName = letterCount(name) >= 3
            /// Yalnızca bir önceki satırsa ve adres gibi durmuyorsa ismin devamı sayılır
            let continuation = pending.flatMap { $0.index == index - 1 && !looksLikeAddress($0.name) ? $0.name : nil }

            switch (hasName, price) {
            case (true, .some(let price)):
                let fullName = continuation.map { "\($0) \(name)" } ?? name
                items.append(Item(name: fullName, price: price))
                pending = nil
            case (true, .none):
                pending = (continuation.map { "\($0) \(name)" } ?? name, index)
            case (false, .some(let price)):
                if let continuation {               // fiyat, ismin alt satırında
                    items.append(Item(name: continuation, price: price))
                }
                pending = nil
            case (false, .none):
                pending = nil                       // "2 AD X 624,50" gibi miktar satırları
            }
        }
        return items
    }

    /// "8690632 SAMSUNG 55 QLED %20 *24.999,00" → "SAMSUNG 55 QLED"
    /// Barkod/ürün kodu gibi uzun sayılar atılır; "55", "V15" gibi model bilgisi korunur.
    /// Harf büyüklüğü değiştirilmez: "AIRPODS" Türkçe kuralla "Aırpods" olurdu.
    static func cleanProductName(_ row: String) -> String {
        var s = row
        for pattern in [#"\*?\d[\d.]*,\d{2}"#, #"%\s?\d+"#, #"\b\d+\s*(AD|ADET|KG|X)\b"#, #"\b[Xx]\b"#, #"[*#]"#, #"\b\d{5,}\b"#] {
            s = s.replacingOccurrences(of: pattern, with: " ", options: [.regularExpression, .caseInsensitive])
        }
        return s.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// 12.03.2025, 12/03/2025, 12-03-25 gibi formatları yakalar.
    static func findDate(in rows: [String]) -> Date? {
        let regex = /(\d{1,2})[.\/-](\d{1,2})[.\/-](\d{2,4})/
        for row in rows {
            for match in row.matches(of: regex) {
                guard let d = Int(match.1), let m = Int(match.2), var y = Int(match.3) else { continue }
                if y < 100 { y += 2000 }
                var comps = DateComponents(year: y, month: m, day: d)
                comps.calendar = Calendar(identifier: .gregorian)
                if let date = comps.date, comps.isValidDate, date <= .now.addingTimeInterval(86_400) {
                    return date
                }
            }
        }
        return nil
    }

    private static func isTotalRow(_ row: String) -> Bool {
        let u = upper(row)
        return ["TOPLAM", "ODENECEK", "TOTAL"].contains(where: u.contains)
            && !u.contains("ARA TOPLAM") && !u.contains("KDV")
    }

    /// Öncelik sırasıyla "GENEL TOPLAM", "ÖDENECEK", "TOPLAM"... satırındaki tutar.
    /// "ARA TOPLAM" ve KDV satırları atlanır. Hiçbiri yoksa fişteki en büyük tutar alınır.
    static func findAmount(in rows: [String]) -> Double? {
        let keywords = ["GENEL TOPLAM", "ODENECEK", "TOPLAM", "TUTAR", "TOTAL"]
        for keyword in keywords {
            for row in rows.reversed() {
                let u = upper(row)
                guard u.contains(keyword), !u.contains("ARA TOPLAM"), !u.contains("KDV") else { continue }
                if let value = amounts(in: row).last { return value }
            }
        }
        return rows.flatMap(amounts(in:)).max()
    }

    /// "24.999,00", "*123,45" gibi Türkçe formatlı tutarlar.
    static func amounts(in text: String) -> [Double] {
        let regex = /(?:^|[^\d.,])(\d{1,3}(?:\.\d{3})+|\d+),(\d{2})(?!\d)/
        return text.matches(of: regex).compactMap { match in
            Double("\(match.1.replacingOccurrences(of: ".", with: "")).\(match.2)")
        }
    }

    private static func letterCount(_ s: String) -> Int { s.filter(\.isLetter).count }
}
