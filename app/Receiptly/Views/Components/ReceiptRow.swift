import SwiftUI

struct ReceiptRow: View {
    let receipt: Receipt

    var body: some View {
        HStack(spacing: 12) {
            ReceiptThumbnail(data: receipt.imageData, kind: receipt.kind, size: 44)

            VStack(alignment: .leading, spacing: 3) {
                Text(receipt.productName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Label(subtitle, systemImage: receipt.kind.icon)
                    .labelStyle(CompactLabelStyle())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 12)
            Countdown(daysLeft: receipt.daysLeft)
        }
        .padding(.vertical, 6)
    }

    private var subtitle: String {
        [receipt.storeName, Format.date.string(from: receipt.purchaseDate)]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }
}

/// Simgeyi metne yakın ve küçük gösterir; satır altyazısında türü belirtmek için.
private struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.imageScale(.small)
            configuration.title
        }
    }
}

/// Sağdaki kalan süre. Renk yalnızca aciliyet varken kullanılır; normal kayıtlar sakin durur.
private struct Countdown: View {
    let daysLeft: Int

    var body: some View {
        let status = WarrantyStatus(daysLeft: daysLeft)
        VStack(alignment: .trailing, spacing: 1) {
            if daysLeft < 0 {
                Text("Bitti")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            } else {
                Text(daysLeft, format: .number)
                    .font(.system(.title3, design: .rounded, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(color(for: status))
                Text("gün")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func color(for status: WarrantyStatus) -> Color {
        switch status {
        case .expiring, .expired: status.color
        default: .primary
        }
    }
}

/// Fiş görselinin küçük önizlemesi; görsel yoksa türün simgesi gösterilir.
struct ReceiptThumbnail: View {
    let data: Data?
    var kind: ReceiptKind = .warranty
    var size: CGFloat

    var body: some View {
        Group {
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: kind.icon)
                    .font(.system(size: size * 0.38, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.tertiarySystemFill))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
    }
}
