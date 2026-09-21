import SwiftUI

extension WarrantyStatus {
    var color: Color {
        switch self {
        case .active: .green
        case .soon: .orange
        case .expiring: .red
        case .expired: .gray
        }
    }
}

/// Kalan sürenin ince göstergesi.
struct WarrantyBar: View {
    let fraction: Double
    let color: Color
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(.systemFill))
                Capsule().fill(color)
                    .frame(width: max(geo.size.width * fraction, fraction > 0 ? height : 0))
            }
        }
        .frame(height: height)
    }
}

/// Detay ekranının üst kartı: kalan süre, ince gösterge ve iki uç tarih.
struct WarrantySummary: View {
    let receipt: Receipt
    let purchaseDateText: String
    let endDateText: String

    var body: some View {
        let status = receipt.status
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label(receipt.kind.title, systemImage: receipt.kind.icon)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(statusText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(status.color)
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if receipt.daysLeft < 0 {
                    Text("Süresi doldu")
                        .font(.system(.title, design: .rounded, weight: .bold))
                } else {
                    Text(receipt.daysLeft, format: .number)
                        .font(.system(size: 52, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    if receipt.daysLeft == 1 {
                        Text("daysLeft.label.one").font(.title3).foregroundStyle(.secondary)
                    } else {
                        Text("daysLeft.label.other").font(.title3).foregroundStyle(.secondary)
                    }
                }
            }

            WarrantyBar(fraction: receipt.remainingFraction, color: status.color, height: 6)

            HStack {
                Text(purchaseDateText)
                Spacer()
                Text(endDateText)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
        .padding(.vertical, 4)
    }

    private var statusText: String {
        switch receipt.status {
        case .active: String(localized: "Sürüyor")
        case .soon, .expiring: String(localized: "Yakında bitiyor")
        case .expired: String(localized: "Bitti")
        }
    }
}
