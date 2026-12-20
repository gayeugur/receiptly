import SwiftUI
import PhotosUI
import TipKit
import UniformTypeIdentifiers

struct ReceiptListView: View {
    @State private var viewModel: ReceiptListViewModel
    @State private var photoItem: PhotosPickerItem?
    @Environment(\.openURL) private var openURL
    @State private var isSearchActive = false
    @FocusState private var isSearchFocused: Bool
    /// İpuçları sırayla gösterilir: önce "+" düğmesi, sonra liste.
    @State private var tips = TipGroup(.ordered) {
        AddReceiptTip()
        ReceiptRowTip()
    }

    init(viewModel: ReceiptListViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            List {
                if !viewModel.isEmpty {
                    SummaryCard(protectedAmount: viewModel.protectedAmount,
                                protectedCount: viewModel.protectedCount,
                                nextName: viewModel.nextExpiring?.productName,
                                nextDaysLeft: viewModel.nextExpiring?.daysLeft)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                if let tip = tips.currentTip as? ReceiptRowTip {
                    TipView(tip)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                section("Yakında bitiyor", viewModel.endingSoon)
                section("Aktif", viewModel.active)
                section("Süresi dolanlar", viewModel.expired)
                // Satır olarak kartın altında durur; overlay olsaydı klavye açılınca kartın arkasına kayardı.
                if viewModel.hasNoSearchResults {
                    ContentUnavailableView.search(text: viewModel.searchText)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }
            .searchable(text: $viewModel.searchText, isPresented: $isSearchActive,
                        prompt: Text("Ürün ya da mağaza ara"))
            .searchFocused($isSearchFocused)
            .onChange(of: isSearchFocused) { closeSearchIfIdle() }
            .onChange(of: viewModel.searchText) { old, new in
                // iOS 18-25: alandaki ⊗ metnin tamamını birden siler; bunu tek harf silmekten ayırıp aramayı kapatıyoruz.
                // iOS 26'da ayrı bir X düğmesi var; onun için aşağıdaki closeSearchIfIdle devreye girer.
                if #unavailable(iOS 26.0), new.isEmpty && old.count > 1 { isSearchActive = false }
                closeSearchIfIdle()
            }
            .overlay {
                if viewModel.isEmpty {
                    emptyState
                }
            }
            .overlay {
                if viewModel.isLoadingPhoto {
                    ProgressView("Fotoğraf hazırlanıyor…")
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            .navigationTitle("Saklafiş")
            .navigationDestination(for: Receipt.self) { receipt in
                ReceiptDetailView(viewModel: viewModel.makeDetailViewModel(for: receipt))
                    .onAppear { ReceiptRowTip().invalidate(reason: .actionPerformed) }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        if let file = viewModel.exportFile {
                            ShareLink(item: file) {
                                Label("Kayıtları dışa aktar", systemImage: "square.and.arrow.up")
                            }
                        }
                        Button("Dil", systemImage: "globe", action: viewModel.showLanguageInfo)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            // iOS 26'da alt çubuk, daha eski sürümlerde sağ üstte "+" menüsü
            .modifier(AddToolbar(addMenu: addMenu))
            .sheet(isPresented: $viewModel.isScanTipPresented, onDismiss: viewModel.scanTipDidDismiss) {
                ScanTipView(hideNextTime: $viewModel.hideScanTipNextTime,
                            onStart: viewModel.confirmScanTip,
                            onCancel: viewModel.cancelScanTip)
            }
            .fullScreenCover(isPresented: $viewModel.isScannerPresented, onDismiss: viewModel.scannerDidDismiss) {
                DocumentScanner(onScan: viewModel.didScan, onCancel: viewModel.didCancelScan)
                    .ignoresSafeArea()
            }
            .photosPicker(isPresented: $viewModel.isPhotoPickerPresented, selection: $photoItem, matching: .images)
            .fileImporter(isPresented: $viewModel.isPDFImporterPresented, allowedContentTypes: [.pdf]) { result in
                guard case .success(let url) = result else { return }
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                viewModel.didPickPDF(try? Data(contentsOf: url))
            }
            .alert("PDF açılamadı", isPresented: $viewModel.isPDFProblemPresented) {
                Button("Tamam", role: .cancel) {}
            } message: {
                Text("Dosya bozuk ya da parola korumalı olabilir.")
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                viewModel.willLoadPhoto()
                Task {
                    viewModel.didPickPhoto(try? await item.loadTransferable(type: Data.self))
                    photoItem = nil
                }
            }
            .sheet(item: $viewModel.formRoute) { route in
                ReceiptFormView(viewModel: viewModel.makeFormViewModel(for: route))
            }
            .alert("Uygulama dili", isPresented: $viewModel.isLanguageInfoPresented) {
                if let url = viewModel.appSettingsURL {
                    Button("Ayarları aç") { openURL(url) }
                }
                Button("Vazgeç", role: .cancel) {}
            } message: {
                Text("Şu an: \(viewModel.currentLanguageName)\n\nDili Ayarlar > Saklafiş > Dil bölümünden değiştirebilirsin. Bu seçenek görünmüyorsa önce Ayarlar > Genel > Dil ve Bölge'ye İngilizceyi ya da Türkçeyi ekle.")
            }
            .onAppear(perform: viewModel.onAppear)
            .task(id: viewModel.isEmpty) { ReceiptRowTip.hasReceipts = !viewModel.isEmpty }
        }
    }

    @ViewBuilder
    private func section(_ title: LocalizedStringKey, _ items: [Receipt]) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(items) { receipt in
                    NavigationLink(value: receipt) {
                        ReceiptRow(receipt: receipt)
                    }
                    .swipeActions {
                        Button("Sil", systemImage: "trash", role: .destructive) { viewModel.delete(receipt) }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var addButtons: some View {
        if viewModel.canScanDocuments {
            Button("Fişi tara", systemImage: "doc.viewfinder") { add(viewModel.startScan) }
        }
        Button("Fotoğraftan oku", systemImage: "photo") { add(viewModel.startPhotoPick) }
        Button("PDF'den oku", systemImage: "doc.richtext") { add(viewModel.startPDFPick) }
        Button("Manuel ekle", systemImage: "square.and.pencil") { add(viewModel.startManualEntry) }
    }

    /// Klavye kapanmış ve arama boşsa aramayı tamamen kapatır. Aksi halde X'e ilk basış yalnızca
    /// klavyeyi indirip aramayı "açık ama odaksız" bırakıyor, ikinci basış gerekiyordu.
    private func closeSearchIfIdle() {
        if !isSearchFocused && viewModel.searchText.isEmpty { isSearchActive = false }
    }

    private var addMenu: some View {
        Menu {
            addButtons
        } label: {
            Label("Fiş ekle", systemImage: "plus")
        }
        .popoverTip(tips.currentTip as? AddReceiptTip)
    }

    /// Kullanıcı ekleme yolunu bulduysa "+" ipucuna gerek kalmaz.
    private func add(_ action: () -> Void) {
        AddReceiptTip().invalidate(reason: .actionPerformed)
        action()
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Henüz kayıt yok", systemImage: "doc.text.viewfinder")
        } description: {
            Text("Fişini ya da faturanı ekle, garantisi bitmeden hatırlatalım.")
        }
    }
}

/// Hedef iOS 18.6 olduğu için iOS 26 API'leri burada tek yerde `#available` ile ayrılır.
/// iOS 26+: arama alt çubukta cam bir hap, yanında yuvarlak "+" düğmesi. Daha eski: sağ üstte "+".
private struct AddToolbar<AddMenu: View>: ViewModifier {
    let addMenu: AddMenu

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .toolbar {
                    DefaultToolbarItem(kind: .search, placement: .bottomBar)
                    ToolbarSpacer(.flexible, placement: .bottomBar)
                    ToolbarItem(placement: .bottomBar) { addMenu }
                }
                .searchToolbarBehavior(.minimize)
        } else {
            content
                .toolbar {
                    ToolbarItem(placement: .primaryAction) { addMenu }
                }
        }
    }
}

#Preview {
    ReceiptListView(viewModel: ReceiptListViewModel(store: ReceiptStore.inMemory()))
}
