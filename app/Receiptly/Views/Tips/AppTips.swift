import SwiftUI
import TipKit

/// Uygulamadaki ipucu balonları (coachmark). TipKit her ipucunu bir kez gösterir,
/// kullanıcı kapattıktan ya da ilgili işlemi yaptıktan sonra bir daha göstermez.

/// "+" düğmesini tanıtır; ilk açılışta gösterilir.
struct AddReceiptTip: Tip {
    var title: Text { Text("Fişini ekle") }
    var message: Text? { Text("Fişi tara, galeriden seç ya da elle gir. Garantisi bitmeden sana hatırlatırız.") }
    var image: Image? { Image(systemName: "plus.circle.fill") }
}

/// Listedeki kayıtlarla neler yapılabileceğini anlatır; en az bir kayıt varken gösterilir.
struct ReceiptRowTip: Tip {
    @Parameter static var hasReceipts: Bool = false

    var title: Text { Text("Kayıtlarını yönet") }
    var message: Text? { Text("Kalan süreyi ve fişi görmek için bir ürüne dokun. Silmek için sola kaydır.") }
    var image: Image? { Image(systemName: "hand.tap") }

    var rules: [Rule] {
        #Rule(Self.$hasReceipts) { $0 == true }
    }
}

/// Fişten okunan alanların kontrol edilmesi gerektiğini hatırlatır.
struct ReadFieldsTip: Tip {
    var title: Text { Text("Okunanları kontrol et") }
    var message: Text? { Text("✨ işaretli alanlar fişten okundu. Yanlış olanı üzerine dokunup düzeltebilirsin.") }
    var image: Image? { Image(systemName: "sparkles") }
}
