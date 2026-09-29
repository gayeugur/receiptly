import Foundation
import UIKit
import Vision

/// Fişten okunan ve kullanıcıya önerilecek alanlar.
nonisolated struct ReceiptScanResult: Sendable {
    struct Item: Sendable {
        var name: String
        var price: Double
    }

    var rawText: String
    var storeName: String?
    var items: [Item] = []
    var date: Date?
    /// Fişin ödenen toplamı.
    var total: Double?
}

enum ReceiptReadError: LocalizedError {
    case invalidImage
    case timeout

    var errorDescription: String? {
        switch self {
        case .invalidImage: String(localized: "Fotoğraf açılamadı.")
        case .timeout: String(localized: "Fiş okuma çok uzun sürdü.")
        }
    }
}

protocol ReceiptReading {
    func read(_ image: UIImage) async throws -> ReceiptScanResult
}

/// Fiş/fatura görselindeki metni Vision ile cihaz üzerinde okur, alanları `ReceiptParser` ile çıkarır.
struct VisionReceiptReader: ReceiptReading {
    /// Bu süreyi aşan okuma iptal edilir; kullanıcı formda takılı kalmaz.
    var timeout: Duration = .seconds(20)

    func read(_ image: UIImage) async throws -> ReceiptScanResult {
        guard let cgImage = image.cgImage else { throw ReceiptReadError.invalidImage }
        let orientation = image.cgOrientation
        return try await Self.withTimeout(timeout) {
            try await Self.recognize(cgImage, orientation: orientation)
        }
    }

    /// Ağır iş ana iş parçacığının dışında yapılır, arayüz donmaz.
    @concurrent
    private static func recognize(_ cgImage: CGImage, orientation: CGImagePropertyOrientation) async throws -> ReceiptScanResult {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = [Locale.Language(identifier: "tr-TR"), Locale.Language(identifier: "en-US")]
        request.usesLanguageCorrection = true

        let observations = try await request.perform(on: downscaled(cgImage), orientation: orientation)
        let lines = observations.compactMap { observation in
            observation.topCandidates(1).first.map { candidate in
                // Eğik fotoğrafta satırları doğru eşlemek için satırın eğimi
                let dx = observation.topRight.x - observation.topLeft.x
                let slope = dx > 0 ? (observation.topRight.y - observation.topLeft.y) / dx : 0
                return OCRLine(text: candidate.string, box: observation.boundingBox.cgRect, slope: slope)
            }
        }

        let fields = ReceiptParser.parse(lines)
        return ReceiptScanResult(rawText: fields.rows.joined(separator: "\n"),
                                 storeName: fields.storeName,
                                 items: fields.items.map { .init(name: $0.name, price: $0.price) },
                                 date: fields.date,
                                 total: fields.total)
    }

    /// Kamera fotoğrafları 12 MP'ye kadar çıkabiliyor; fiş yazısı için ~3000 piksel yeterli ve çok daha hızlı.
    private nonisolated static func downscaled(_ image: CGImage, maxSide: Int = 3000) -> CGImage {
        let longest = max(image.width, image.height)
        guard longest > maxSide else { return image }
        let scale = Double(maxSide) / Double(longest)
        let width = Int(Double(image.width) * scale)
        let height = Int(Double(image.height) * scale)
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return image }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage() ?? image
    }

    /// İşlem süreyi aşarsa `ReceiptReadError.timeout` fırlatır. İşlem iptale yanıt vermese bile beklemeden döner.
    private static func withTimeout<T: Sendable>(_ timeout: Duration,
                                                 _ operation: @escaping @Sendable () async throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            let gate = ResumeOnce(continuation)
            let work = Task {
                do { gate.resume(with: .success(try await operation())) } catch { gate.resume(with: .failure(error)) }
            }
            Task {
                try? await Task.sleep(for: timeout)
                work.cancel()
                gate.resume(with: .failure(ReceiptReadError.timeout))
            }
        }
    }
}

/// Bir continuation'ın yalnızca bir kez devam ettirilmesini garanti eder.
private nonisolated final class ResumeOnce<T: Sendable>: @unchecked Sendable {
    private var continuation: CheckedContinuation<T, Error>?
    private let lock = NSLock()

    init(_ continuation: CheckedContinuation<T, Error>) { self.continuation = continuation }

    func resume(with result: Result<T, Error>) {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(with: result)
    }
}

private extension UIImage {
    var cgOrientation: CGImagePropertyOrientation {
        switch imageOrientation {
        case .up: .up
        case .down: .down
        case .left: .left
        case .right: .right
        case .upMirrored: .upMirrored
        case .downMirrored: .downMirrored
        case .leftMirrored: .leftMirrored
        case .rightMirrored: .rightMirrored
        @unknown default: .up
        }
    }
}
