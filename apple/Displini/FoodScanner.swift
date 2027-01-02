import DispliniKit
import Foundation
import FoundationModels

/// Names the food in a photo with Apple's model, on the device.
///
/// It sees most foods and can't weigh them, so its amounts aren't asked for. See `FoodCheck` for how good it is.
enum FoodScanner {
    /// False on a device that can never do it, so that nobody sees a button that doesn't work.
    @MainActor
    static var isOffered: Bool {
        if sample != nil { return true }
        #if compiler(>=6.4)
        if #available(iOS 27, macOS 27, *) { return OnDeviceModel().availability != .unsupported }
        #endif
        return false
    }

    /// What the UI tests see instead of a photo.
    static var sample: [String]? {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-sampleFoodScan") { return ["banana", "egg", "gravy", "water"] }
        #endif
        return nil
    }

    nonisolated static func names(in photo: Data) async throws -> [String] {
        #if compiler(>=6.4)
        if #available(iOS 27, macOS 27, *) {
            guard let image = PhotoFile.thumbnail(photo, longestSide: 1200) else { throw OnDeviceModel.Failure.other }
            let session = LanguageModelSession(
                instructions: "You name the food and drinks in a photo. Never guess at what isn't visible."
            )
            let plate = try await session.respond(generating: Plate.self, options: GenerationOptions(temperature: 0)) {
                "What food and drinks are in this photo?"
                Attachment(image)
            }.content
            return plate.names
        }
        #endif
        throw OnDeviceModel.Failure.other
    }
}

@available(iOS 26, macOS 26, *)
@Generable
private struct Plate {
    @Guide(
        description: "Every food and drink that is clearly visible, the largest first, each as a plain English name of one or two words, such as 'banana' or 'white rice'. Empty when there is none.",
        .maximumCount(6)
    )
    var names: [String]
}
