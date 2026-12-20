import Foundation
import UIKit
import VisionKit

@Observable
final class ReceiptListViewModel {
    /// Formun hangi kaynakla açıldığını tutar (manuel ya da görselden).
    struct FormRoute: Identifiable {
        let id = UUID()
        var image: UIImage?
        /// Görsel hazır olur olmaz başlatılan okuma; form açıldığında sonucu hazır olabilir.
        var read: Task<ReceiptScanResult, Error>?
    }

    var formRoute: FormRoute?
    var isScannerPresented = false
    var isScanTipPresented = false
    var isLanguageInfoPresented = false
    var searchText = ""
    /// İpucu ekranındaki "Bir daha gösterme" seçimi.
    var hideScanTipNextTime = false
    /// İpucu kapanınca tarayıcı açılacak mı?
    private var startScanAfterTip = false
    var isPhotoPickerPresented = false
    /// Galeriden seçilen fotoğraf yüklenirken (ör. iCloud'dan inerken) gösterilir.
    private(set) var isLoadingPhoto = false
    var isPDFImporterPresented = false
    var isPDFProblemPresented = false
    /// Tarayıcı kapanınca açılacak form için bekleyen görsel ve okuması.
    private var scannedImage: UIImage?
    private var scannedRead: Task<ReceiptScanResult, Error>?
    let canScanDocuments: Bool

    private let store: ReceiptStoring
    private let reader: ReceiptReading
    private let reminders: WarrantyReminding
    private let defaults: UserDefaults
    private static let hideScanTipKey = "hideScanTip"

    init(store: ReceiptStoring,
         reader: ReceiptReading = VisionReceiptReader(),
         reminders: WarrantyReminding = WarrantyReminder(),
         canScanDocuments: Bool = VNDocumentCameraViewController.isSupported,
         defaults: UserDefaults = .standard) {
        self.store = store
        self.reader = reader
        self.reminders = reminders
        self.canScanDocuments = canScanDocuments
        self.defaults = defaults
    }

    // MARK: - Liste

    var isEmpty: Bool { store.receipts.isEmpty }

    /// Bitişe en yakın olan en üstte; arama yazıldıysa ada ve mağazaya göre süzülür.
    private var sorted: [Receipt] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        let key = Format.searchKey(query)
        let matching = query.isEmpty ? store.receipts : store.receipts.filter { receipt in
            [receipt.productName, receipt.storeName].contains {
                Format.searchKey($0).contains(key)
            }
        }
        return matching.sorted { $0.warrantyEndDate < $1.warrantyEndDate }
    }

    /// Arama sonucu boşsa liste yerine "sonuç yok" gösterilir.
    var hasNoSearchResults: Bool {
        !searchText.trimmingCharacters(in: .whitespaces).isEmpty && sorted.isEmpty
    }

    /// Tüm kayıtların yedeği (CSV). Paylaşım penceresinde kullanılır.
    var exportFile: URL? { ReceiptExport.csvFile(for: store.receipts) }
    var endingSoon: [Receipt] { sorted.filter { (0...90).contains($0.daysLeft) } }
    var active: [Receipt] { sorted.filter { $0.daysLeft > 90 } }
    var expired: [Receipt] { sorted.filter { $0.daysLeft < 0 }.reversed() }

    // MARK: - Özet

    private var underWarranty: [Receipt] { store.receipts.filter { $0.daysLeft >= 0 } }
    var protectedAmount: Double { underWarranty.compactMap(\.amount).reduce(0, +) }
    var protectedCount: Int { underWarranty.count }
    /// Bitişi en yakın, süresi dolmamış kayıt.
    var nextExpiring: Receipt? { underWarranty.min { $0.warrantyEndDate < $1.warrantyEndDate } }

    // MARK: - Dil

    /// Uygulamanın şu an gösterildiği dil, kendi dilinde (ör. "Türkçe", "English").
    var currentLanguageName: String {
        let code = Bundle.main.preferredLocalizations.first ?? "en"
        let locale = Locale(identifier: code)
        return locale.localizedString(forLanguageCode: code)?.capitalized(with: locale) ?? code
    }

    /// Dil, iOS'un uygulamaya özel dil ayarından değiştirilir (Ayarlar > Saklafiş > Dil).
    /// Uygulama içinde ayrı bir dil seçimi tutmak yerine sistemin ayarını kullanmak
    /// tarih, para biçimi ve bildirimlerin de doğru dile geçmesini sağlar.
    var appSettingsURL: URL? { URL(string: UIApplication.openSettingsURLString) }

    func showLanguageInfo() { isLanguageInfoPresented = true }

    // MARK: - Eylemler

    func onAppear() {
        reminders.requestPermission()
        reminders.refreshAll(for: store.receipts)
    }

    /// Kullanıcı ipucunu kapatmadıysa önce ipucu, sonra tarayıcı açılır.
    func startScan() {
        if defaults.bool(forKey: Self.hideScanTipKey) {
            isScannerPresented = true
        } else {
            hideScanTipNextTime = false
            isScanTipPresented = true
        }
    }

    func confirmScanTip() {
        if hideScanTipNextTime { defaults.set(true, forKey: Self.hideScanTipKey) }
        startScanAfterTip = true
        isScanTipPresented = false
    }

    func cancelScanTip() {
        startScanAfterTip = false
        isScanTipPresented = false
    }

    /// Bir ekran kapanmadan diğeri açılamadığı için tarayıcı ipucu kapandıktan sonra açılır.
    func scanTipDidDismiss() {
        guard startScanAfterTip else { return }
        startScanAfterTip = false
        isScannerPresented = true
    }
    func startPhotoPick() { isPhotoPickerPresented = true }
    func startManualEntry() { formRoute = FormRoute() }
    
    func startPDFPick() { isPDFImporterPresented = true }

    func didPickPDF(_ data: Data?) {
        guard let data else { isPDFProblemPresented = true; return }
        isLoadingPhoto = true
        Task {
            let image = await PDFPageRenderer.firstPageImage(from: data)
            isLoadingPhoto = false
            if let image {
                formRoute = FormRoute(image: image, read: startReading(image))
            } else {
                isPDFProblemPresented = true
            }
        }
    }

    /// Tarama bitti: önce tarayıcı kapatılır, form `scannerDidDismiss` içinde açılır.
    /// Tarayıcı kapanmadan yeni bir ekran açmaya çalışmak sessizce başarısız olur.
    func didScan(_ image: UIImage) {
        scannedImage = image
        // Tarayıcıda onaylandığı anda okumaya başla; form açılana kadar geçen süre boşa gitmesin.
        scannedRead = startReading(image)
        isScannerPresented = false
    }

    func didCancelScan() {
        scannedImage = nil
        scannedRead?.cancel()
        scannedRead = nil
        isScannerPresented = false
    }

    func scannerDidDismiss() {
        guard let image = scannedImage else { return }
        let read = scannedRead
        scannedImage = nil
        scannedRead = nil
        formRoute = FormRoute(image: image, read: read)
    }

    private func startReading(_ image: UIImage) -> Task<ReceiptScanResult, Error> {
        let reader = reader
        return Task { try await reader.read(image) }
    }

    func willLoadPhoto() {
        isLoadingPhoto = true
    }

    func didPickPhoto(_ data: Data?) {
        isLoadingPhoto = false
        if let data, let image = UIImage(data: data) {
            formRoute = FormRoute(image: image, read: startReading(image))
        }
    }

    func delete(_ receipt: Receipt) {
        reminders.cancel(for: receipt)
        store.delete(receipt)
    }

    // MARK: - Alt ekranlar

    func makeFormViewModel(for route: FormRoute) -> ReceiptFormViewModel {
        ReceiptFormViewModel(image: route.image, read: route.read, store: store, reader: reader, reminders: reminders)
    }

    func makeDetailViewModel(for receipt: Receipt) -> ReceiptDetailViewModel {
        ReceiptDetailViewModel(receipt: receipt, store: store, reader: reader, reminders: reminders)
    }
}
