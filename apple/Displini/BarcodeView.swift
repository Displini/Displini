import DispliniKit
import SwiftData
import SwiftUI
#if os(iOS)
import AVFoundation
import VisionKit
#endif

/// Finds a product by its barcode, first among the person's own foods and then in Open Food Facts.
///
/// Only the number of the barcode is sent, and only when the person scans it or taps Search.
struct BarcodeView: View {
    private enum Result {
        case searching, unknown, offline, wrongNumber
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var saved: [SavedFood]
    @State private var number = ""
    @State private var result: Result?
    @State private var canScan = false
    let onFound: (FoodItem) -> Void

    /// Keeps no cookies and no history of what was looked up.
    private static let web = URLSession(configuration: .ephemeral)

    var body: some View {
        NavigationStack {
            CardForm {
                #if os(iOS)
                if canScan {
                    Section {
                        BarcodeScanner { code in
                            guard result != .searching, code != number else { return }
                            number = code
                            search()
                        }
                        .frame(height: 220)
                        .listRowInsets(EdgeInsets())
                        .accessibilityLabel("Camera")
                    }
                }
                #endif
                Section {
                    PromptField("Number under the barcode", text: $number)
                        #if os(iOS)
                        .keyboardType(UIDevice.current.userInterfaceIdiom == .pad ? .numbersAndPunctuation : .numberPad)
                        #endif
                        .accessibilityIdentifier("barcode")
                    Button("Search", action: search)
                        .tint(.primary)
                        .disabled(number.isBlank || result == .searching)
                } footer: {
                    message
                }
            }
            .formStyle(.grouped)
            .pageLook()
            .navigationTitle("Barcode")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        #if os(iOS)
        .task {
            // Asks for the camera the first time. Without it, the number can still be typed.
            guard DataScannerViewController.isSupported else { return }
            canScan = await AVCaptureDevice.requestAccess(for: .video) && DataScannerViewController.isAvailable
        }
        #else
        .frame(width: 420, height: 300)
        #endif
    }

    private var message: Text {
        switch result {
        case .searching: Text("Searching…")
        case .unknown: Text("This product isn't known yet. Close this and tap New Food or New Drink to add it yourself.")
        case .offline: Text("Open Food Facts can't be reached. Check your connection and try again.")
        case .wrongNumber: Text("This isn't a complete barcode. Check the number.")
        case nil: Text("Displini sends the number of the barcode, and nothing else you entered, to Open Food Facts (openfoodfacts.org). The product information comes from there, under the Open Database License. Check it against the package.")
        }
    }

    private func search() {
        guard let code = Barcode.digits(in: number) else {
            result = .wrongNumber
            return
        }
        if let known = saved.first(where: { $0.barcode == code }) {
            finish(known.item)
            return
        }
        guard let url = OpenFoodFacts.url(barcode: code) else { return }
        result = .searching
        Task {
            do {
                var request = URLRequest(url: url, timeoutInterval: 15)
                // They ask every app to say which one it is.
                request.setValue("Displini/1.0 (https://displini.com)", forHTTPHeaderField: "User-Agent")
                let (data, response) = try await Self.web.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard status == 200 || status == 404 else {
                    result = .offline
                    return
                }
                guard let food = OpenFoodFacts.food(from: data) else {
                    result = .unknown
                    return
                }
                context.insert(SavedFood(food, barcode: code))
                context.saveNow()
                finish(food)
            } catch {
                result = .offline
            }
        }
    }

    private func finish(_ food: FoodItem) {
        Haptics.play(.success)
        onFound(food)
        dismiss()
    }
}

#if os(iOS)
/// The camera, looking for the barcodes that are on food.
private struct BarcodeScanner: UIViewControllerRepresentable {
    let onScan: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onScan: onScan) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce])], isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.onScan = onScan
        if !scanner.isScanning { try? scanner.startScanning() }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onScan: (String) -> Void

        init(onScan: @escaping (String) -> Void) { self.onScan = onScan }

        func dataScanner(
            _ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]
        ) {
            for case .barcode(let barcode) in addedItems {
                if let code = barcode.payloadStringValue {
                    onScan(code)
                    return
                }
            }
        }
    }
}
#endif
