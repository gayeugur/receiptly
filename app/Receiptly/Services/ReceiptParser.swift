import Foundation
import CoreGraphics

/// OCR'ın bulduğu bir metin parçası. `box` Vision'ın normalize koordinatlarıdır (0-1, orijin sol alt).
nonisolated struct OCRLine {
    let text: String
    let box: CGRect
    /// Satırın eğimi (normalize koordinatlarda dy/dx). Vision kısa parçalarda çoğu zaman 0 döndürür.
    var slope: Double = 0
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
        let total = findAmount(in: rows)
        var items = findItems(in: rows)
        // Tek ürünün fiyatı OCR'da bozulduysa adı yine de önerilir; fiyatı fiş toplamıdır.
        if items.isEmpty, let total, let name = loneProductName(in: rows) {
            items = [Item(name: name, price: total)]
        }
        return Fields(rows: rows,
                      storeName: findStore(in: rows),
                      items: items,
                      date: findDate(in: rows),
                      total: total)
    }

    // MARK: - Satırları birleştirme

    /// Vision fişteki sol sütunu ("TOPLAM") ve sağ sütunu ("*24.999,00") çoğu zaman ayrı parçalar
    /// olarak döndürür. Aynı yükseklikteki parçaları soldan sağa birleştirip gerçek fiş satırlarını kurar.
    /// Eğik çekilmiş fotoğrafta sağ sütun aşağı/yukarı kayar; yükseklikler fişin eğimine göre düzeltilir.
    static func rows(from lines: [OCRLine]) -> [String] {
        let skew = skew(of: lines)
        let placed = lines.map { line in
            // Eğik satırın kutusu metinden yüksektir; gerçek yazı yüksekliği kutudan eğim payı düşülerek bulunur.
            (line: line,
             y: line.box.midY - skew * (line.box.midX - 0.5),
             height: max(line.box.height - line.box.width * abs(line.slope), line.box.height * 0.3))
        }
        var rows: [(y: Double, height: Double, lines: [OCRLine])] = []
        for item in placed.sorted(by: { $0.y > $1.y }) {
            if let last = rows.last, abs(last.y - item.y) < min(last.height, item.height) * 0.6 {
                let count = Double(last.lines.count)
                rows[rows.count - 1] = ((last.y * count + item.y) / (count + 1), max(last.height, item.height),
                                        last.lines + [item.line])
            } else {
                rows.append((item.y, item.height, [item.line]))
            }
        }
        return rows.map { row in
            row.lines.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: "  ")
        }
    }

    /// Fişin eğimi: uzun satırların (kısa parçaların eğimi güvenilmez) genişlikle ağırlıklı medyanı.
    static func skew(of lines: [OCRLine]) -> Double {
        let measured = lines.filter { $0.box.width >= 0.15 && abs($0.slope) > 0.001 && abs($0.slope) < 0.5 }
            .sorted { $0.slope < $1.slope }
        guard measured.count >= 2 else { return 0 }
        let half = measured.reduce(0) { $0 + $1.box.width } / 2
        var sum = 0.0
        for line in measured {
            sum += line.box.width
            if sum >= half { return line.slope }
        }
        return 0
    }

    // MARK: - Alanlar

    private static let tr = Locale(identifier: "tr_TR")

    /// Ürün satırı olamayacak satırlarda alt dizgi olarak aranan kelimeler (aksansız yazılır).
    /// Bunlar ürün adının içinde geçmeyecek kadar özgündür.
    private static let nonItemWords = ["TOPLAM", "KDV", "NAKIT", "KREDI", "PARA USTU", "PARAUSTU",
                                       "INDIRIM", "ODENECEK", "TOTAL", "TARIH",
                                       "Z NO", "MERSIS", "VERGI", "V.D", "VKN", "TCKN", "FATURA"]

    /// Kısa ve ürün adının parçası olabilen kelimeler yalnızca TAM KELİME olarak aranır:
    /// "KART" satırı elenir ama "KARTON", "KARTUŞ" ürün kalır; "FIS" elenir ama "FISTIK" kalır.
    private static let nonItemWholeWords = wordPattern(["KART", "KARTLA", "BANKA", "FIS", "EKU", "DATE", "CASH", "TUTAR", "TUTARI"])

    /// Adres satırı belirten kısaltmalar; "SOKET", "MAHMUR", "CADIR" gibi ürün adlarına takılmasın diye tam kelime.
    private static let addressWholeWords = wordPattern(["CAD", "CAD.", "CADDESI", "SOK", "SOK.", "SOKAK", "SOKAGI", "SK.",
                                                        "MAH", "MAH.", "MAHALLESI", "SUBE", "SUBESI", "MAGAZA", "MAGAZASI"])

    /// Harf olmayan karakterlerle çevrili kelime deseni: harflerin arasındaki eşleşmeyi engeller.
    private static func wordPattern(_ words: [String]) -> String {
        let alternatives = words.map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|")
        return #"(?<!\p{L})(?:"# + alternatives + #")(?!\p{L})"#
    }

    private static func matches(_ u: String, pattern: String) -> Bool {
        u.range(of: pattern, options: .regularExpression) != nil
    }

    /// "14:32" gibi saat içeren satırlar (SAAT etiketi ürün adı olabilir: "AKILLI SAAT" bir üründür).
    private static func hasClockTime(_ u: String) -> Bool {
        u.range(of: #"\d{1,2}:\d{2}"#, options: .regularExpression) != nil
    }

    /// Satır ürün olamaz: toplam, vergi, ödeme, tarih, fiş bilgisi satırı.
    /// `u` `upper(_:)` ile büyütülmüş satırdır.
    private static func isNonItem(_ u: String) -> Bool {
        nonItemWords.contains(where: u.contains) || matches(u, pattern: nonItemWholeWords) || hasClockTime(u)
    }

    /// Karşılaştırma için büyük harfe çevirip aksanları atar: "Hoş Geldiniz" → "HOS GELDINIZ".
    /// Fişlerde ve OCR çıktısında Türkçe karakterler bazen eksik olduğu için gerekli.
    /// OCR'ın harf arasında okuduğu sıfır da O'ya çevrilir: "T0PLAM" → "TOPLAM".
    private static func upper(_ s: String) -> String {
        s.uppercased(with: tr).folding(options: .diacriticInsensitive, locale: tr)
            .replacingOccurrences(of: #"(?<=\p{L})0(?=\p{L})"#, with: "O", options: .regularExpression)
    }

    /// Rakamlar arasında O okunan harfi sıfıra çevirir: "21.O9.2025" → "21.09.2025".
    private static func normalizeDigits(_ s: String) -> String {
        s.replacingOccurrences(of: #"(?<=\d)[Oo](?=[\d.,/])|(?<=[\d.,/])[Oo](?=\d)"#, with: "0", options: .regularExpression)
    }

    /// En üstteki anlamlı satır; "HOŞ GELDİNİZ", "e-Arşiv Fatura" gibi satırlar atlanır.
    static func findStore(in rows: [String]) -> String? {
        let skipped = ["HOS GELDINIZ", "HOSGELDINIZ", "WELCOME", "E-ARSIV", "FATURA", "BILGI FISI"]
        return rows.first { row in
            let u = upper(row)
            return letterCount(row) >= 3 && !skipped.contains(where: u.contains)
        }?.trimmingCharacters(in: .whitespaces)
    }

    /// Mağaza adresi/unvanı gibi satırlar ürün adına karışmasın diye ayıklanır.
    /// Eğik çizgi yalnızca harflerin arasındaysa adres sayılır ("KADIKOY/ISTANBUL"); "1/2", "3/4" ürün adı olabilir.
    private static let addressSubstrings = ["NO:", "A.S.", "LTD", "SAN.", "TIC.", "V.D", "VD."]

    private static func looksLikeAddress(_ row: String) -> Bool {
        let u = upper(row)
        return addressSubstrings.contains(where: u.contains)
            || matches(u, pattern: addressWholeWords)
            || row.range(of: #"\p{L}\s?/\s?\p{L}"#, options: .regularExpression) != nil
    }

    /// Ürün listesinin bittiği satır: ara toplam, KDV toplamı ya da toplam.
    private static func endsItems(_ row: String) -> Bool {
        let u = upper(row)
        return ["TOPLAM", "TOTAL", "ODENECEK", "TOPKDV"].contains(where: u.contains)
    }

    /// Mağaza adından sonra, toplamdan önceki satırlar.
    private static func itemRows(_ rows: [String]) -> ArraySlice<String> {
        let end = rows.firstIndex(where: endsItems) ?? rows.count
        return rows[..<end].dropFirst()   // ilk satır mağaza adı
    }

    /// Toplam satırından önceki ürün satırları (fişteki sırasıyla).
    ///
    /// Fişlerde yerleşim tek tip değil; üç durum da desteklenir:
    /// - isim ve fiyat aynı satırda
    /// - isim bir satırda, fiyat hemen altındaki satırda
    /// - isim iki satıra bölünmüş, fiyat ikinci satırda
    static func findItems(in rows: [String]) -> [Item] {
        let body = Array(itemRows(rows))
        var items: [Item] = []
        /// Fiyatını bekleyen ya da devamı gelebilecek isim satırı ve sırası
        var pending: (name: String, index: Int)?

        for (index, row) in body.enumerated() {
            let u = upper(row)
            if isNonItem(u) {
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

    /// Fiyatı okunamamış tek ürün satırı: "SAMSUNG 55 QLED 9204.999, 00" gibi sonu rakamla biten,
    /// adres ya da bilgi satırı olmayan satır. Birden fazla aday varsa hangisi olduğu bilinemez.
    static func loneProductName(in rows: [String]) -> String? {
        let candidates = itemRows(rows).filter { row in
            let u = upper(row)
            return row.last?.isNumber == true && !looksLikeAddress(row) && !isNonItem(u)
                && letterCount(cleanProductName(row)) >= 3
        }
        return candidates.count == 1 ? cleanProductName(candidates[candidates.startIndex]) : nil
    }

    /// "8690632 SAMSUNG 55 QLED %20 *24.999,00" → "SAMSUNG 55 QLED"
    /// Barkod/ürün kodu gibi uzun sayılar atılır; "55", "V15" gibi model bilgisi korunur.
    /// Harf büyüklüğü değiştirilmez: "AIRPODS" Türkçe kuralla "Aırpods" olurdu.
    static func cleanProductName(_ row: String) -> String {
        var s = row
        for pattern in [#"[*$₺]?\d[\d.,]*\s?[.,]\s?\d{2}(?!\d)"#, #"\b\d[\d.]*\s?(TL|₺)"#, #"\bTL\b|₺"#,
                        #"%\s?\d+"#, #"\b\d+\s*(AD|ADET|KG|X)\b"#, #"\b[Xx]\b"#, #"[*#]"#, #"\b\d{5,}\b"#] {
            s = s.replacingOccurrences(of: pattern, with: " ", options: [.regularExpression, .caseInsensitive])
        }
        return s.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Tarih; "TARİH"/"DATE" yazan satırlar önce denenir, fiş ve sicil numaraları tarihe benzeyebilir.
    static func findDate(in rows: [String]) -> Date? {
        let labeled = rows.filter { row in
            let u = upper(row)
            return u.contains("TARIH") || u.contains("DATE")
        }
        for row in labeled + rows {
            if let date = date(in: normalizeDigits(row)) { return date }
        }
        return nil
    }

    /// 12.03.2025, 12/03/25, 2025-03-12, 03/14/2025 (ABD), 3 Mart 2025, March 3, 2025 gibi biçimler.
    static func date(in row: String) -> Date? {
        for match in row.matches(of: /(\d{4})[.\/-](\d{1,2})[.\/-](\d{1,2})(?!\d)/) {
            if let date = makeDate(Int(match.1), Int(match.2), Int(match.3)) { return date }
        }
        for match in row.matches(of: /(?:^|\D)(\d{1,2})[.\/-](\d{1,2})[.\/-](\d{4}|\d{2})(?!\d)/) {
            // Gün.ay önceliklidir; ay yerine 12'den büyük sayı varsa ABD biçimidir (ay/gün).
            if let date = makeDate(Int(match.3), Int(match.2), Int(match.1))
                ?? makeDate(Int(match.3), Int(match.1), Int(match.2)) { return date }
        }
        for match in row.matches(of: /(\d{1,2})\.?\s+(\p{L}{3,})\.?,?\s+(\d{4})/) {
            if let date = makeDate(Int(match.3), month(named: String(match.2)), Int(match.1)) { return date }
        }
        for match in row.matches(of: /(\p{L}{3,})\.?\s+(\d{1,2}),?\s+(\d{4})/) {
            if let date = makeDate(Int(match.3), month(named: String(match.1)), Int(match.2)) { return date }
        }
        return nil
    }

    /// Türkçe ve İngilizce ay adları (ilk üç harf; aksansız): "Şubat" → 2, "Sept" → 9.
    private static func month(named name: String) -> Int? {
        let prefixes = [["OCA", "JAN"], ["SUB", "FEB"], ["MAR"], ["NIS", "APR"], ["MAY"], ["HAZ", "JUN"],
                        ["TEM", "JUL"], ["AGU", "AUG"], ["EYL", "SEP"], ["EKI", "OCT"], ["KAS", "NOV"], ["ARA", "DEC"]]
        let prefix = String(upper(name).prefix(3))
        return prefixes.firstIndex { $0.contains(prefix) }.map { $0 + 1 }
    }

    /// Geçerli ve gelecekte olmayan tarih; iki haneli yıl 2000'lere tamamlanır.
    private static func makeDate(_ year: Int?, _ month: Int?, _ day: Int?) -> Date? {
        guard var year, let month, let day else { return nil }
        if year < 100 { year += 2000 }
        guard year >= 2000 else { return nil }
        var comps = DateComponents(year: year, month: month, day: day)
        comps.calendar = Calendar(identifier: .gregorian)
        guard comps.isValidDate, let date = comps.date, date <= .now.addingTimeInterval(86_400) else { return nil }
        return date
    }

    /// Toplam sayılmayan ama toplam kelimesi geçen satırlar.
    private static func isPartialTotal(_ u: String) -> Bool {
        ["ARA TOPLAM", "SUBTOTAL", "SUB TOTAL", "TAKSIT", "INDIRIM", "MAL HIZMET", "TOPKDV"].contains(where: u.contains)
            || (u.contains("KDV") && !u.contains("DAHIL"))
    }

    /// Öncelik sırasıyla "GENEL TOPLAM", "ÖDENECEK", "TOPLAM"... satırındaki tutar.
    /// Tutar etiketin sağında ya da hemen altındaki satırda olabilir. Ara toplam, KDV, taksit satırları atlanır.
    /// Hiçbiri yoksa kartla ödenen tutar, o da yoksa fişteki en büyük tutar alınır.
    static func findAmount(in rows: [String]) -> Double? {
        let keywords = ["GENEL TOPLAM", "GRAND TOTAL", "ODENECEK", "AMOUNT DUE", "VERGILER DAHIL",
                        "TOPLAM", "TOTAL", "TUTAR", "KREDI KARTI", "KART", "CARD"]
        for keyword in keywords {
            for index in rows.indices.reversed() {
                let u = upper(rows[index])
                guard rowMatches(u, keyword: keyword), !isPartialTotal(u) else { continue }
                if let value = amounts(in: rows[index]).last { return value }
                // Etiket bir satırda, tutar alt satırda
                if index + 1 < rows.count, letterCount(rows[index + 1]) == 0,
                   let value = amounts(in: rows[index + 1]).last { return value }
            }
        }
        return rows.flatMap(amounts(in:)).max()
    }

    /// "KART", "CARD", "TUTAR" ürün adlarının içinde de geçebilir ("KARTON"); bunlar tam kelime aranır.
    private static let wholeWordKeywords = ["TUTAR": wordPattern(["TUTAR", "TUTARI"]),
                                            "KART": wordPattern(["KART", "KARTI"]),
                                            "CARD": wordPattern(["CARD"])]

    private static func rowMatches(_ u: String, keyword: String) -> Bool {
        if let pattern = wholeWordKeywords[keyword] { return matches(u, pattern: pattern) }
        return u.contains(keyword)
    }

    /// "24.999,00", "*123,45", "18.999, 00" (OCR boşluğu), "$1,099.00", "1.250 TL" gibi tutarlar, satırdaki sırasıyla.
    /// Kuruşsuz sayılar yalnızca TL/₺ ile yazılmışsa tutar sayılır; yoksa adet, kod ya da model numarası olabilir.
    static func amounts(in text: String) -> [Double] {
        let s = normalizeDigits(text)
        var found: [(position: String.Index, value: Double)] = []
        for match in s.matches(of: /(?:^|[^\d.,])(\d{1,3}(?:[.,]\d{3})+|\d+)\s?[.,]\s?(\d{2})(?!\d)(?![.,]\d)/) {
            let whole = match.1.filter(\.isNumber)
            if let value = Double("\(whole).\(match.2)") { found.append((match.1.startIndex, value)) }
        }
        for match in s.matches(of: /(?:^|[^\d.,])(\d{1,3}(?:\.\d{3})+|\d+)\s?(?:TL|₺)(?!\p{L})/.ignoresCase()) {
            if let value = Double(match.1.filter(\.isNumber)) { found.append((match.1.startIndex, value)) }
        }
        for match in s.matches(of: /₺\s?(\d{1,3}(?:\.\d{3})+|\d+)(?![\d.,])/) {
            if let value = Double(match.1.filter(\.isNumber)) { found.append((match.1.startIndex, value)) }
        }
        return found.sorted { $0.position < $1.position }.map(\.value)
    }

    private static func letterCount(_ s: String) -> Int { s.filter(\.isLetter).count }
}
