import SwiftUI

struct ReceiptDetailView: View {
    @State private var viewModel: ReceiptDetailViewModel
    @Environment(\.dismiss) private var dismiss

    init(viewModel: ReceiptDetailViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    private var receipt: Receipt { viewModel.receipt }

    var body: some View {
        List {
            Section {
                WarrantySummary(receipt: receipt,
                                purchaseDateText: viewModel.purchaseDateText,
                                endDateText: viewModel.endDateText)
            }

            Section("Satın alma") {
                infoRow("Ürün", receipt.productName, icon: "shippingbox")
                if !receipt.storeName.isEmpty {
                    infoRow("Mağaza", receipt.storeName, icon: "storefront")
                }
                infoRow("Tarih", viewModel.purchaseDateText, icon: "calendar")
                if let amount = viewModel.amountText {
                    infoRow("Tutar", amount, icon: "turkishlirasign.circle")
                }
            }

            Section {
                if let duration = viewModel.durationText {
                    infoRow("Süre", duration, icon: receipt.kind.icon)
                }
                infoRow("Bitiş", viewModel.endDateText, icon: "flag.checkered")
                if let reminder = viewModel.reminderText {
                    infoRow("Hatırlatma", reminder, icon: "bell")
                }
            } header: {
                Text(receipt.kind.title)
            } footer: {
                Text("Süreler bilgilendirme amaçlıdır, hukuki tavsiye değildir. Belgeni ve satıcının koşullarını kontrol et. Bildirimler gecikebilir veya gelmeyebilir.")
            }

            if let image = viewModel.image {
                Section("Fiş") {
                    Button { viewModel.isImagePresented = true } label: {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: 280)
                    }
                    .buttonStyle(.plain)
                }
            }

            Section {
                Button(role: .destructive) {
                    viewModel.isDeleteConfirmationPresented = true
                } label: {
                    Label("Kaydı sil", systemImage: "trash")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity)
                }
                // Diyalog butona bağlı; iOS 26'da butonun yanında açılır, listenin üstünde değil.
                .confirmationDialog("Bu kayıt silinsin mi?",
                                    isPresented: $viewModel.isDeleteConfirmationPresented,
                                    titleVisibility: .visible) {
                    Button("Sil", role: .destructive) {
                        viewModel.delete()
                        dismiss()
                    }
                } message: {
                    Text("Fiş görseli ve hatırlatmalar da silinir.")
                }
            }
            .listRowBackground(Color.red.opacity(0.12))
        }
        .navigationTitle(receipt.productName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Düzenle") { viewModel.isEditing = true }
        }
        .sheet(isPresented: $viewModel.isEditing) {
            ReceiptFormView(viewModel: viewModel.makeEditViewModel())
        }
        .fullScreenCover(isPresented: $viewModel.isImagePresented) {
            if let image = viewModel.image {
                ReceiptImageViewer(image: image)
            }
        }
    }

    private func infoRow(_ title: LocalizedStringKey, _ value: String, icon: String) -> some View {
        LabeledContent {
            Text(value).multilineTextAlignment(.trailing)
        } label: {
            Label(title, systemImage: icon)
        }
    }
}
