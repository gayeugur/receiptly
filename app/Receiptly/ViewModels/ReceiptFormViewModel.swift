import Foundation
import UIKit

/// Yeni kayıt (manuel ya da fişten) ve mevcut kaydı düzenleme için ortak form mantığı.
/// Bir fişte birden fazla ürün olabilir; seçili her ürün ayrı kayıt olarak saklanır,
/// böylece her birinin garantisi ve hatırlatması ayrı takip edilir.
@Observable
final class ReceiptFormViewModel {
    enum Field { case store, date }

    /// Formdaki bir ürün satırı.
    struct ItemDraft: Identifiable {
        let id = UUID()
        var name: String = ""
        var amountText: String = ""
        var isSelected = true
        /// Fişten okunarak dolduruldu mu?
        var wasRead = false
    }

    var items: [ItemDraft] = [ItemDraft()]
    var storeName = ""
    var purchaseDate = Date.now

    private(set) var kind: ReceiptKind = .warranty

    /// Bitiş, süre (ör. 2 yıl, 30 gün) ya da doğrudan tarih olarak girilebilir.
    enum EndMode: Hashable { case duration, date }
    var endMode: EndMode = .duration
    var durationValue = 2
    var durationUnit: DurationUnit = .year
    /// Kullanıcı takvimden tarih seçtiyse dolu olur.
    private var chosenEndDate: Date?

    /// "Bitiş tarihi" sekmesindeki tarih. Kullanıcı seçmediyse seçili türün süresine göre hesaplanır:
    /// garanti 2 yıl, iade 14 gün sonrası. Böylece sekme değiştirince tarih bugüne düşmez.
    var customEndDate: Date {
        get { chosenEndDate ?? Receipt.endDate(from: purchaseDate, value: durationValue, unit: durationUnit) }
        set { chosenEndDate = newValue }
    }

    var durationPresets: [(value: Int, unit: DurationUnit)] { kind.durationPresets }

    private(set) var isReading = false
    /// Fişten okunan ham metin; okuma yapılmadıysa nil.
    private(set) var rawText: String?
    /// Okuma başarısız olduysa ya da fişte bilgi bulunamadıysa kullanıcıya gösterilen mesaj.
    private(set) var readProblem: String?
    private(set) var readFields: Set<Field> = []
    /// Fişin ödenen toplamı (bilgi amaçlı gösterilir).
    private(set) var receiptTotal: Double?

    let image: UIImage?
    /// Form açılmadan önce başlatılmış okuma varsa sonucu burada beklenir.
    private var pendingRead: Task<ReceiptScanResult, Error>?
    private let receipt: Receipt?
    private let store: ReceiptStoring
    private let reader: ReceiptReading
    private let reminders: WarrantyReminding

    init(image: UIImage? = nil,
         read: Task<ReceiptScanResult, Error>? = nil,
         receipt: Receipt? = nil,
         store: ReceiptStoring,
         reader: ReceiptReading,
         reminders: WarrantyReminding) {
        self.image = image
        self.pendingRead = read
        self.receipt = receipt
        self.store = store
        self.reader = reader
        self.reminders = reminders

        if let receipt {
            items = [ItemDraft(name: receipt.productName, amountText: receipt.amount.map { Format.amountText($0) } ?? "")]
            storeName = receipt.storeName
            purchaseDate = receipt.purchaseDate
            kind = receipt.kind
            durationValue = receipt.durationValue
            durationUnit = receipt.durationUnit
            if let end = receipt.customEndDate {
                endMode = .date
                chosenEndDate = end
            }
        }
    }

    // MARK: - Görünüm durumu

    var title: String {
        if receipt != nil { return String(localized: "Düzenle") }
        return image == nil ? String(localized: "Manuel ekle") : String(localized: "Fişten ekle")
    }

    /// Düzenlerken tek bir kayıt değiştirildiği için ürün eklenip çıkarılamaz.
    var allowsMultipleItems: Bool { receipt == nil }

    /// Yeni seçilen görsel, yoksa düzenlenen kaydın görseli.
    var displayImage: UIImage? {
        image ?? receipt?.imageData.flatMap(UIImage.init(data:))
    }

    var durationSectionTitle: String {
        switch kind {
        case .warranty: String(localized: "Garanti süresi")
        case .returnWindow: String(localized: "İade süresi")
        }
    }

    /// Tür değişince süre birimi yeni türe uymuyorsa varsayılana döner:
    /// garanti ay/yıl, iade gün. Böylece iadede "3 yıl" gibi bir süre kalmaz.
    func selectKind(_ newKind: ReceiptKind) {
        guard newKind != kind else { return }
        kind = newKind
        if !newKind.typicalUnits.contains(durationUnit) {
            // Sekme (süre / bitiş tarihi) kullanıcının bıraktığı gibi kalsın, yalnızca süre değişsin.
            let fallback = newKind.defaultDuration
            durationValue = fallback.value
            durationUnit = fallback.unit
        }
    }

    var endDate: Date {
        switch endMode {
        case .duration: Receipt.endDate(from: purchaseDate, value: durationValue, unit: durationUnit)
        case .date: max(customEndDate, purchaseDate)
        }
    }

    var endDateText: String { Format.date.string(from: endDate) }

    func isPresetSelected(_ preset: (value: Int, unit: DurationUnit)) -> Bool {
        endMode == .duration && durationValue == preset.value && durationUnit == preset.unit
    }

    func applyPreset(_ preset: (value: Int, unit: DurationUnit)) {
        endMode = .duration
        durationValue = preset.value
        durationUnit = preset.unit
    }

    private var selectedItems: [ItemDraft] { items.filter(\.isSelected) }

    var selectedCount: Int { selectedItems.count }

    var canSave: Bool {
        !isReading && !selectedItems.isEmpty
            && (endMode == .date || durationValue > 0)
            && selectedItems.allSatisfy { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    var saveTitle: String {
        selectedCount > 1 ? String(localized: "\(selectedCount) ürünü kaydet") : String(localized: "Kaydet")
    }

    var receiptTotalText: String? { receiptTotal.map { Format.currency($0) } }

    func wasRead(_ field: Field) -> Bool { readFields.contains(field) }

    // MARK: - Ürün listesi

    func addItem() {
        items.append(ItemDraft())
    }

    func removeItems(at offsets: IndexSet) {
        for index in offsets.sorted(by: >) { items.remove(at: index) }
        if items.isEmpty { items = [ItemDraft()] }
    }

    // MARK: - Eylemler

    /// Yeni görsel geldiyse bir kez okur ve alanları doldurur.
    func readImageIfNeeded() async {
        guard rawText == nil, readProblem == nil else { return }
        await readImage()
    }

    /// Okumayı (yeniden) başlatır. Hata olursa form kilitlenmez, kullanıcı bilgileri elle girebilir.
    func readImage() async {
        guard let image, !isReading else { return }
        isReading = true
        readProblem = nil
        defer { isReading = false }
        do {
            // Görsel seçilirken okuma başlatıldıysa onun sonucu beklenir, yeniden okunmaz.
            let result: ReceiptScanResult
            if let pendingRead {
                self.pendingRead = nil
                result = try await pendingRead.value
            } else {
                result = try await reader.read(image)
            }
            rawText = result.rawText
            receiptTotal = result.total
            if let name = result.storeName { storeName = name; readFields.insert(.store) }
            if let date = result.date { purchaseDate = date; readFields.insert(.date) }
            items = drafts(from: result)

            if result.rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                readProblem = String(localized: "Fotoğrafta yazı bulunamadı. Fişin tamamı görünecek şekilde, iyi ışıkta tekrar çekebilir ya da bilgileri elle girebilirsin.")
            } else if result.items.isEmpty && result.total == nil && result.date == nil {
                readProblem = String(localized: "Yazı okundu ama tarih, tutar ya da ürün bulunamadı. Bilgileri elle girebilirsin.")
            }
        } catch {
            let reason = (error as? LocalizedError)?.errorDescription ?? String(localized: "Fiş okunamadı.")
            readProblem = String(localized: "\(reason) Tekrar deneyebilir ya da bilgileri elle girebilirsin.")
        }
    }

    private func drafts(from result: ReceiptScanResult) -> [ItemDraft] {
        switch result.items.count {
        case 0:
            // Ürün bulunamadı: adı kullanıcı yazar, tutar olarak fiş toplamı önerilir.
            return [ItemDraft(amountText: result.total.map { Format.amountText($0) } ?? "", wasRead: result.total != nil)]
        case 1:
            // Tek ürünlü fişte ödenen tutar (indirimler düşülmüş) toplamdır.
            let item = result.items[0]
            return [ItemDraft(name: item.name, amountText: Format.amountText(result.total ?? item.price), wasRead: true)]
        default:
            return result.items.map { ItemDraft(name: $0.name, amountText: Format.amountText($0.price), wasRead: true) }
        }
    }

    func save() {
        let store = storeName.trimmingCharacters(in: .whitespaces)

        if let receipt, let item = items.first {
            receipt.productName = item.name.trimmingCharacters(in: .whitespaces)
            receipt.storeName = store
            receipt.purchaseDate = purchaseDate
            receipt.amount = Format.parseAmount(item.amountText)
            applyDuration(to: receipt)
            self.store.save()
            reminders.schedule(for: receipt)
            return
        }

        let imageData = image?.jpegData(compressionQuality: 0.7)
        let newReceipts = selectedItems.map { item in
            Receipt(productName: item.name.trimmingCharacters(in: .whitespaces),
                    storeName: store,
                    purchaseDate: purchaseDate,
                    amount: Format.parseAmount(item.amountText),
                    imageData: imageData)
        }
        newReceipts.forEach(applyDuration)
        self.store.add(newReceipts)
        newReceipts.forEach(reminders.schedule)
    }

    private func applyDuration(to receipt: Receipt) {
        receipt.kind = kind
        receipt.durationValue = max(durationValue, 1)
        receipt.durationUnit = durationUnit
        receipt.customEndDate = endMode == .date ? max(customEndDate, purchaseDate) : nil
    }
}
