import CoreGraphics
import Foundation
import ImageIO
import SwiftData
import Testing
@testable import DispliniKit

struct TaskPlaceTests {
    @Test func needsANameAndAWholePosition() throws {
        #expect(TaskPlace(name: "  ") == nil)
        let half = try #require(TaskPlace(name: " Gym ", latitude: 52))
        #expect(half.name == "Gym" && half.latitude == nil && half.longitude == nil)
        #expect(TaskPlace(name: "Gym", latitude: 91, longitude: 4)?.latitude == nil)
    }

    @Test func opensMapsAtThePointOrAsASearch() throws {
        let exact = try #require(TaskPlace(name: "Café A+B & co", address: "Main St 1", latitude: 52.5, longitude: 4.25))
        let items = URLComponents(url: exact.mapsURL, resolvingAgainstBaseURL: false)?.queryItems
        #expect(items?.first { $0.name == "ll" }?.value == "52.5,4.25")
        #expect(items?.first { $0.name == "q" }?.value == "Café A+B & co")
        #expect(!exact.mapsURL.absoluteString.contains("+"))
        let typed = try #require(TaskPlace(name: "Gym", address: "Main St 1"))
        #expect(URLComponents(url: typed.mapsURL, resolvingAgainstBaseURL: false)?.queryItems?.map(\.value) == ["Gym, Main St 1"])
    }

    @Test func tasksAndSavedTasksKeepIt() {
        let place = TaskPlace(name: "Gym", address: "Main St 1", latitude: 52.5, longitude: 4.25)
        let task = PlannerTask(title: "Train", day: DayKey("2026-12-27"))
        #expect(task.place == nil)
        task.place = place
        #expect(task.place == place)
        #expect(task.detachedCopy(on: DayKey("2026-12-27")!, start: 600).place == place)
        let saved = SavedTask(title: "Train")
        saved.place = place
        #expect(saved.place == place)
        task.place = nil
        #expect(task.placeName.isEmpty && task.placeLatitude == nil)
    }
}

struct TaskPhotoTests {
    /// A wide image, with a position in it like a phone's camera adds.
    private func photo(width: Int, height: Int, orientation: Int = 1) throws -> Data {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.setFillColor(red: 0.2, green: 0.6, blue: 0.9, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let file = try #require(CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil))
        let details: [CFString: Any] = [
            kCGImagePropertyOrientation: orientation,
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 52.5, kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 4.25, kCGImagePropertyGPSLongitudeRef: "E",
            ] as [CFString: Any],
        ]
        CGImageDestinationAddImage(file, image, details as CFDictionary)
        #expect(CGImageDestinationFinalize(file))
        return data as Data
    }

    private func details(_ data: Data) throws -> [CFString: Any] {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    @Test func shrinksTurnsAndForgetsThePosition() throws {
        let original = try photo(width: 3000, height: 1500, orientation: 6)
        #expect(try details(original)[kCGImagePropertyGPSDictionary] != nil)
        let small = try details(try #require(PhotoFile.shrunk(original)))
        // Turned a quarter, so it is now upright.
        #expect(small[kCGImagePropertyPixelWidth] as? Int == 1024)
        #expect(small[kCGImagePropertyPixelHeight] as? Int == 2048)
        #expect(small[kCGImagePropertyGPSDictionary] == nil)
        #expect((small[kCGImagePropertyOrientation] as? Int ?? 1) == 1)
    }

    @Test func keepsTheSizeOfASmallPhotoAndRefusesOtherFiles() throws {
        let small = try details(try #require(PhotoFile.shrunk(try photo(width: 300, height: 200))))
        #expect(small[kCGImagePropertyPixelWidth] as? Int == 300)
        #expect(PhotoFile.shrunk(Data("not a photo".utf8)) == nil)
    }

    @MainActor
    @Test func photosFollowTheirTask() throws {
        let container = try ModelContainer(
            for: Schema(DispliniSchema.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        let day = DayKey("2026-12-27")!
        let task = PlannerTask(title: "Stretch", day: day), other = PlannerTask(title: "Read", day: day)
        task.repeatRule = .daily
        context.insert(task)
        context.insert(other)
        for position in [1, 0] {
            context.insert(TaskPhoto(taskID: task.id, position: position, data: Data([UInt8(position)])))
        }
        context.insert(TaskPhoto(taskID: other.id, position: 0, data: Data([9])))
        try context.save()
        #expect(context.photos(of: task.id).map(\.data) == [Data([0]), Data([1])])

        let copy = task.detachedCopy(on: day, start: 600)
        context.insert(copy, withPhotosOf: task)
        _ = context.deleteKeepingCopy(task)
        try context.save()
        #expect(context.photos(of: task.id).isEmpty)
        #expect(context.photos(of: copy.id).map(\.data) == [Data([0]), Data([1])])
        #expect(context.photos(of: other.id).count == 1)
    }

    @MainActor
    @Test func aDeletedTaskComesBackWithItsPhotos() throws {
        let container = try ModelContainer(
            for: Schema(DispliniSchema.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        let day = DayKey("2026-12-27")!
        let task = PlannerTask(title: "Stretch", day: day)
        let id = task.id
        task.checklist = [ChecklistItem(text: "Neck")]
        task.repeatRule = .daily
        task.setCompleted(true, on: day)
        context.insert(task)
        context.insert(TaskPhoto(taskID: id, position: 0, data: Data([7])))
        try context.save()

        let deleted = context.deleteKeepingCopy(task)
        try context.save()
        // Until Undo, nothing of it may be left in the database.
        #expect(try context.fetchCount(FetchDescriptor<PlannerTask>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<TaskPhoto>()) == 0)

        deleted.restore(in: context)
        try context.save()
        let back = try #require(try context.fetch(FetchDescriptor<PlannerTask>()).first)
        #expect(back.id == id && back.title == "Stretch" && back.checklist.map(\.text) == ["Neck"])
        #expect(back.isCompleted(on: day) && back.repeatRule == .daily)
        #expect(context.photos(of: id).map(\.data) == [Data([7])])
    }
}
