//
//  ReceiptlyApp.swift
//  Receiptly
//
//  Created by gayeugur on 19.09.2026.
//

import SwiftUI
import SwiftData
import TipKit

@main
struct ReceiptlyApp: App {
    /// Bağımlılıklar burada bir kez kurulur ve ViewModel'lere aktarılır.
    private let store: ReceiptStore = {
        do {
            return ReceiptStore(container: try ModelContainer(for: Receipt.self))
        } catch {
            fatalError("Veritabanı açılamadı: \(error)")
        }
    }()

    init() {
        #if DEBUG
        // Test için: "-resetTips" argümanıyla açılınca ipuçları yeniden gösterilir.
        if ProcessInfo.processInfo.arguments.contains("-resetTips") {
            try? Tips.resetDatastore()
        }
        #endif
        try? Tips.configure([.displayFrequency(.immediate)])
        ForegroundNotificationPresenter.install()
    }

    var body: some Scene {
        WindowGroup {
            ReceiptListView(viewModel: ReceiptListViewModel(store: store))
                .background(KeyboardDismissInstaller())
        }
    }
}
