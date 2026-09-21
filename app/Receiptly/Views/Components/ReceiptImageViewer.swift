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
                    Button("Kapat") { dismiss() }
                }
                .toolbarBackground(.hidden, for: .navigationBar)
        }
    }
}
