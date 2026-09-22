import SwiftUI

/// Fiş görselini tam ekran, yakınlaştırılabilir gösterir.
struct ReceiptImageViewer: View {
    let image: UIImage
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1

    var body: some View {
        NavigationStack {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .scaleEffect(scale)
                .gesture(MagnifyGesture()
                    .onChanged { scale = max(1, $0.magnification) }
                    .onEnded { _ in withAnimation(.spring) { scale = 1 } })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Kapat") { dismiss() }
                    }
                    // Paylaşım menüsü "Resmi Kaydet" ve "Dosyalara Kaydet" seçeneklerini de içerir.
                    ToolbarItem(placement: .topBarTrailing) {
                        ShareLink(item: Image(uiImage: image),
                                  preview: SharePreview("Fiş", image: Image(uiImage: image))) {
                            Label("Paylaş", systemImage: "square.and.arrow.up")
                        }
                    }
                }
                .toolbarBackground(.hidden, for: .navigationBar)
        }
    }
}
