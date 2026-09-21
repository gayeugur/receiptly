import SwiftUI

struct SummaryCard: View {
    let protectedAmount: Double
    let protectedCount: Int
    /// Bitişi en yakın kayıt: adı ve kalan günü.
    let nextName: String?
    let nextDaysLeft: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Label("Güvencede", systemImage: "checkmark.shield.fill")
                    .font(.caption.weight(.medium))
                    .opacity(0.75)
                Spacer()
                Text("\(protectedCount) ürün")
                    .font(.caption.weight(.medium))
                    .opacity(0.75)
            }

            Text(Format.currency(protectedAmount))
                .font(.system(size: 34, weight: .semibold, design: .rounded))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .padding(.top, 10)

            if let nextName, let nextDaysLeft {
                Divider()
                    .overlay(.white.opacity(0.18))
                    .padding(.vertical, 14)

                HStack(spacing: 8) {
                    Image(systemName: "bell")
                        .font(.caption)
                        .opacity(0.75)
                    Text("Sıradaki")
                        .opacity(0.75)
                    Text(nextName)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text("\(nextDaysLeft) gün")
                        .monospacedDigit()
                }
                .font(.caption.weight(.medium))
            }
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            // Uygulama ikonuyla aynı antrasit tonları
            LinearGradient(colors: [Color(red: 0.067, green: 0.094, blue: 0.153), Color(red: 0.204, green: 0.255, blue: 0.333)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        // Koyu temada kart siyah zeminde eriyor; ince çerçeve sınırını belli ediyor
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(.white.opacity(0.12), lineWidth: 1))
        .padding(.vertical, 6)
    }
}
