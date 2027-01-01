import DispliniKit
import Foundation
import FoundationModels
import Vision

// Measures how well this Mac recognizes food in photos without sending them anywhere. Run it with a folder:
//
//     swift run FoodCheck ~/food-photos
//
// A photo's name says what is on it, with a + between things: "rice+salmon+broccoli-2.jpg".

@Generable
struct Plate {
    @Guide(description: "Every food and drink that is clearly visible, the largest first. Empty when there is none.", .maximumCount(6))
    var items: [Item]

    @Generable
    struct Item {
        @Guide(description: "A plain English name of one or two words, such as 'banana' or 'white rice'")
        var name: String
        @Guide(description: "Estimated weight of what is visible, in grams")
        var grams: Int
    }
}

/// The names that the search of the food diary finds for a word, best first.
func found(_ name: String) -> [String] {
    FoodSearch.matches(name, in: FoodLibrary.foods + FoodLibrary.drinks) { "\($0.name) \($0.otherNames)" }.map(\.name)
}

/// What Apple's older image classifier sees.
func labels(of photo: URL) async -> [String] {
    let results = (try? await ClassifyImageRequest().perform(on: photo)) ?? []
    return results.sorted { $0.confidence > $1.confidence }.prefix(6).map {
        "\($0.identifier) \(Int($0.confidence * 100))%"
    }
}

guard CommandLine.arguments.count > 1 else { fatalError("Give a folder with photos") }
let model = SystemLanguageModel.default
guard model.isAvailable else { fatalError("The model is not available: \(model.availability)") }
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let photos = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
    .filter { ["jpg", "jpeg", "png", "heic"].contains($0.pathExtension.lowercased()) }
    .sorted { $0.lastPathComponent < $1.lastPathComponent }

var wanted = 0, seen = 0, extra = 0, listed = 0, named = 0
for photo in photos {
    let name = photo.deletingPathExtension().lastPathComponent.replacing(#/-\d+$/#, with: "")
    let expected = name == "nothing" ? [] : name.split(separator: "+").map { $0.replacing("_", with: " ") }
    let clock = ContinuousClock(), start = clock.now
    var items: [Plate.Item] = []
    do {
        let session = LanguageModelSession(instructions: "You name the food and drinks in a photo. Never guess at what isn't visible.")
        items = try await session.respond(generating: Plate.self, options: GenerationOptions(temperature: 0)) {
            "What food and drinks are in this photo?"
            Attachment(imageURL: photo)
        }.content.items
    } catch {
        print("ERROR \(photo.lastPathComponent): \(error)")
    }
    let time = (clock.now - start) / .seconds(1)
    let names = items.map { $0.name.lowercased() }
    // One shared word is enough, such as "rice" and "white rice". Read the list as well: this is a rough count.
    func matches(_ one: String, _ other: String) -> Bool {
        !Set(one.split(separator: " ").map { $0.prefix(5) }).isDisjoint(with: other.split(separator: " ").map { $0.prefix(5) })
    }
    wanted += expected.count
    seen += expected.filter { thing in names.contains { matches($0, thing) } }.count
    extra += names.filter { name in !expected.contains { matches(name, $0) } }.count
    named += names.count
    listed += names.filter { !found($0).isEmpty }.count
    print("\n\(photo.lastPathComponent) (\(time.formatted(.number.precision(.fractionLength(1)))) s)")
    for item in items { print("  model: \(item.name), \(item.grams) g -> \(found(item.name).prefix(3).joined(separator: " / "))") }
    print("  classifier: \(await labels(of: photo).joined(separator: ", "))")
}
print("\nSeen \(seen) of \(wanted), \(extra) that weren't there, \(listed) of \(named) names are in the food list")
