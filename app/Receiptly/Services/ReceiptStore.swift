import Foundation
import SwiftData

/// Kayıtlara erişimin tek noktası. ViewModel'ler SwiftData'yı doğrudan bilmez.
protocol ReceiptStoring: AnyObject {
    var receipts: [Receipt] { get }
    /// Bir fişteki birden fazla ürün tek seferde eklenebilir.
    func add(_ receipts: [Receipt])
    func delete(_ receipt: Receipt)
    /// Mevcut bir kayıt üzerinde yapılan değişiklikleri kalıcı hale getirir.
    func save()
}

@Observable
final class ReceiptStore: ReceiptStoring {
    private(set) var receipts: [Receipt] = []
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init(container: ModelContainer) {
        self.container = container
        reload()
    }

    func add(_ receipts: [Receipt]) {
        receipts.forEach(context.insert)
        save()
        reload()
    }

    func delete(_ receipt: Receipt) {
        context.delete(receipt)
        save()
        reload()
    }

    func save() {
        try? context.save()
    }

    private func reload() {
        let descriptor = FetchDescriptor<Receipt>(sortBy: [SortDescriptor(\.purchaseDate, order: .reverse)])
        receipts = (try? context.fetch(descriptor)) ?? []
    }
}

extension ReceiptStore {
    /// Önizlemeler için bellekte çalışan boş depo.
    static func inMemory() -> ReceiptStore {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return ReceiptStore(container: try! ModelContainer(for: Receipt.self, configurations: config))
    }
}
