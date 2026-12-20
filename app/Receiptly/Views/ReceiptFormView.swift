import SwiftUI
import TipKit

/// Hem manuel giriş hem de OCR sonucunu kullanıcıya gösterip onaylatmak için kullanılan form.
struct ReceiptFormView: View {
    @State private var viewModel: ReceiptFormViewModel
    @Environment(\.dismiss) private var dismiss

    init(viewModel: ReceiptFormViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let image = viewModel.displayImage {
                    Section {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 220)
                            .frame(maxWidth: .infinity)
                        if viewModel.isReading {
                            HStack {
                                ProgressView()
                                Text("Fiş okunuyor…").foregroundStyle(.secondary)
                            }
                        } else if let problem = viewModel.readProblem {
                            Label(problem, systemImage: "exclamationmark.triangle.fill")
                                .font(.footnote)
                                .foregroundStyle(.orange)
                            Button("Tekrar oku", systemImage: "arrow.clockwise") {
                                Task { await viewModel.readImage() }
                            }
                        } else if viewModel.rawText != nil {
                            Label("Okunan bilgileri kontrol edip düzeltebilirsin.", systemImage: "text.viewfinder")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            TipView(ReadFieldsTip())
                        }
                    }
                }

                itemsSection

                Section("Satın alma") {
                    HStack {
                        TextField("Mağaza", text: $viewModel.storeName)
                        readMark(viewModel.wasRead(.store))
                    }
                    DatePicker(selection: $viewModel.purchaseDate, in: ...Date.now, displayedComponents: .date) {
                        HStack(spacing: 4) {
                            Text("Tarih")
                            readMark(viewModel.wasRead(.date))
                        }
                    }
                }

                kindSection
                durationSection

            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(viewModel.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Vazgeç") { dismiss() }
                }
                // Sayı klavyesinde "Return" tuşu olmadığı için klavyenin üstünde kapatma düğmesi
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Tamam") { UIApplication.shared.dismissKeyboard() }
                        .fontWeight(.semibold)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(viewModel.saveTitle) {
                        viewModel.save()
                        dismiss()
                    }
                    .disabled(!viewModel.canSave)
                }
            }
            .task { await viewModel.readImageIfNeeded() }
        }
    }

    private var kindSection: some View {
        Section("Tür") {
            Picker("Tür", selection: Binding(get: { viewModel.kind }, set: { viewModel.selectKind($0) })) {
                ForEach(ReceiptKind.allCases) { kind in
                    Label(kind.title, systemImage: kind.icon).tag(kind)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private var durationSection: some View {
        Section {
            Picker("Bitiş", selection: $viewModel.endMode) {
                Text("Süre").tag(ReceiptFormViewModel.EndMode.duration)
                Text("Bitiş tarihi").tag(ReceiptFormViewModel.EndMode.date)
            }
            .pickerStyle(.segmented)

            switch viewModel.endMode {
            case .duration:
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(viewModel.durationPresets, id: \.value) { preset in
                            PresetChip(title: Format.duration(preset.value, preset.unit),
                                       isSelected: viewModel.isPresetSelected(preset)) {
                                viewModel.applyPreset(preset)
                            }
                        }
                    }
                }
                HStack {
                    Text("Süre")
                    Spacer()
                    TextField("", value: $viewModel.durationValue, format: .number)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 64)
                    Picker("Birim", selection: $viewModel.durationUnit) {
                        Text("gün").tag(DurationUnit.day)
                        Text("ay").tag(DurationUnit.month)
                        Text("yıl").tag(DurationUnit.year)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                LabeledContent("Bitiş tarihi", value: viewModel.endDateText)
            case .date:
                DatePicker("Bitiş tarihi", selection: $viewModel.customEndDate,
                           in: viewModel.purchaseDate..., displayedComponents: .date)
            }
        } header: {
            Text(viewModel.durationSectionTitle)
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                switch viewModel.kind {
                case .warranty:
                    Text("Garanti belgesi zorunlu ürünlerde garanti Türkiye'de en az 2 yıldır. Belgende daha uzun bir süre yazıyorsa onu seç. Tamirde geçen süre garantiye eklenir.")
                case .returnWindow:
                    Text("İnternetten alışverişte cayma hakkı genelde teslimden itibaren 14 gündür; bazı ürünlerde yoktur. Mağazadan alışverişte iade süresini mağazanın koşulları belirler.")
                }
                Text("Süreler bilgilendirme amaçlıdır, hukuki tavsiye değildir. Belgeni ve satıcının koşullarını kontrol et. Bildirimler gecikebilir veya gelmeyebilir.")
            }
        }
    }

    private var itemsSection: some View {
        Section {
            ForEach($viewModel.items) { $item in
                ItemDraftRow(item: $item,
                             showsCheckbox: viewModel.allowsMultipleItems && viewModel.items.count > 1)
            }
            .onDelete { viewModel.removeItems(at: $0) }
            .deleteDisabled(!viewModel.allowsMultipleItems)

            if viewModel.allowsMultipleItems {
                Button("Ürün ekle", systemImage: "plus.circle.fill") { viewModel.addItem() }
            }
        } header: {
            if viewModel.allowsMultipleItems {
                Text("Ürünler")
            } else {
                Text("Ürün")
            }
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if let total = viewModel.receiptTotalText {
                    Text("Fiş toplamı: \(total)")
                }
                if viewModel.items.count > 1 {
                    Text("Seçili her ürün ayrı kaydedilir, garantisi ayrı takip edilir. Garantisi olmayanları (poşet, kılıf vb.) işaretten çıkarabilirsin.")
                }
            }
        }
    }

    private func readMark(_ read: Bool) -> some View {
        ReadMark(isRead: read)
    }
}

/// Formdaki tek bir ürün satırı: seçim kutusu, ad ve tutar.
private struct ItemDraftRow: View {
    @Binding var item: ReceiptFormViewModel.ItemDraft
    let showsCheckbox: Bool

    var body: some View {
        HStack(spacing: 12) {
            if showsCheckbox {
                Button {
                    item.isSelected.toggle()
                } label: {
                    Image(systemName: item.isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(item.isSelected ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    TextField("Ürün adı (ör. Buzdolabı)", text: $item.name)
                        .font(.body.weight(.medium))
                    ReadMark(isRead: item.wasRead)
                }
                HStack {
                    Text("Tutar").foregroundStyle(.secondary)
                    TextField("0,00", text: $item.amountText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                    Text("₺").foregroundStyle(.secondary)
                }
                .font(.subheadline)
            }
        }
        .opacity(item.isSelected ? 1 : 0.45)
        .padding(.vertical, 2)
    }
}

/// Hazır süre seçeneği (ör. "30 gün").
private struct PresetChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        // Liste satırında birden fazla buton olduğu için .borderless dışı bir stil şart;
        // yoksa satıra dokunmak hepsini birden tetikler.
        if isSelected {
            Button(title, action: action).buttonStyle(.borderedProminent)
        } else {
            Button(title, action: action).buttonStyle(.bordered)
        }
    }
}

/// Fişten okunarak doldurulan alanları işaretler.
private struct ReadMark: View {
    let isRead: Bool

    var body: some View {
        if isRead {
            Image(systemName: "sparkles").foregroundStyle(.tint).font(.caption)
        }
    }
}
