import SwiftUI

/// Belge tarayıcısı açılmadan önce gösterilen kısa kullanım ipucu.
/// Tarayıcı kendiliğinden çekebilir ve çok sayfalı olduğu için çekimden sonra kapanmaz;
/// kullanıcı bunu bilmezse "takıldı" sanıyor.
struct ScanTipView: View {
    @Binding var hideNextTime: Bool
    var onStart: () -> Void
    var onCancel: () -> Void

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 22) {
                step(1, "doc.viewfinder",
                     "Fişi düz bir yere koy",
                     "Fişin tamamı kadrajda olsun. Tarayıcı kenarları bulunca fotoğrafı kendiliğinden çekebilir.")
                step(2, "hand.tap",
                     "Kendin çekmek istersen",
                     "Üstteki \"Otomatik\" düğmesine dokunup manuel moda geç, sonra deklanşöre bas.")
                step(3, "checkmark.circle",
                     "Çektikten sonra Kaydet'e bas",
                     "Tarayıcı başka sayfa bekler, kendiliğinden kapanmaz. Sağ alttaki \"Kaydet\" ile devam et.")

                Spacer(minLength: 0)

                Toggle("Bir daha gösterme", isOn: $hideNextTime)
                    .font(.subheadline)

                Button(action: onStart) {
                    Text("Taramaya başla")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(24)
            .navigationTitle("Fiş nasıl taranır?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Vazgeç", action: onCancel)
                }
            }
        }
        .presentationDetents([.fraction(0.72)])
    }

    private func step(_ number: Int, _ icon: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 44, height: 44)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text("\(number). \(Text(title))").font(.headline)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
