import SwiftUI
import UIKit

extension UIApplication {
    /// Hangi alan açık olursa olsun klavyeyi kapatır.
    func dismissKeyboard() {
        sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

/// Pencereye, metin alanı dışında bir yere dokunulunca klavyeyi kapatan bir dokunma algılayıcısı ekler.
/// Sheet'ler de aynı pencerede açıldığı için tüm ekranlarda çalışır.
/// Dokunmayı "yutmaz": butonlar, seçiciler ve liste satırları normal çalışmaya devam eder.
struct KeyboardDismissInstaller: UIViewRepresentable {
    func makeUIView(context: Context) -> InstallerView { InstallerView() }
    func updateUIView(_ uiView: InstallerView, context: Context) {}

    final class InstallerView: UIView, UIGestureRecognizerDelegate {
        private weak var installedWindow: UIWindow?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let window, window !== installedWindow else { return }
            let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
            tap.cancelsTouchesInView = false
            tap.delegate = self
            window.addGestureRecognizer(tap)
            installedWindow = window
        }

        @objc private func handleTap() {
            UIApplication.shared.dismissKeyboard()
        }

        /// Başka bir metin alanına dokunulduysa klavye kapanmasın; odak o alana geçsin.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            var view = touch.view
            while let current = view {
                if current is UITextField || current is UITextView { return false }
                view = current.superview
            }
            return true
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }
    }
}
