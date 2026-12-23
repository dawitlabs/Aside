import AsideCore
import SwiftUI
import Vision
import VisionKit

/// Apple's document camera, which finds the paper and straightens it.
struct ReceiptCamera: UIViewControllerRepresentable {
    let onDone: (UIImage?) -> Void

    static var isSupported: Bool { VNDocumentCameraViewController.isSupported }

    func makeCoordinator() -> Coordinator { Coordinator(onDone: onDone) }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let camera = VNDocumentCameraViewController()
        camera.delegate = context.coordinator
        return camera
    }

    func updateUIViewController(_ camera: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        private let onDone: (UIImage?) -> Void

        init(onDone: @escaping (UIImage?) -> Void) { self.onDone = onDone }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            onDone(scan.pageCount > 0 ? scan.imageOfPage(at: 0) : nil)
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { onDone(nil) }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: any Error) { onDone(nil) }
    }
}

/// Reads the text on this iPhone. The photo is never sent anywhere.
nonisolated enum ReceiptReader {
    @concurrent
    static func read(_ data: Data, currency: AsideCore.Currency) async -> Receipt {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try? VNImageRequestHandler(data: data).perform([request])
        let pieces = (request.results ?? []).compactMap { found -> Receipt.Piece? in
            guard let text = found.topCandidates(1).first?.string else { return nil }
            let box = found.boundingBox
            return Receipt.Piece(text: text, x: box.minX, y: 1 - box.midY, height: box.height)
        }
        return Receipt(pieces, currency: currency)
    }
}
