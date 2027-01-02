import Foundation
import SwiftData

/// What is needed to put something back after it was deleted.
///
/// It only exists in memory. Nothing that was deleted may stay in the database, because people are told that it is gone.
public struct DeletedCopy {
    private let record: any StoredModel
    private let photos: [TaskPhoto]

    fileprivate init(of record: some StoredModel, photos: [TaskPhoto]) {
        self.record = record.copyForMove()
        self.photos = photos.map { $0.copyForMove() }
    }

    /// Puts it back with the same id, so what refers to it finds it again. Call it once, and save right after.
    public func restore(in context: ModelContext) {
        context.insert(record)
        for photo in photos { context.insert(photo) }
    }
}

public extension ModelContext {
    /// Deletes something with its photos, and returns what can put it back.
    func deleteKeepingCopy(_ record: some StoredModel) -> DeletedCopy {
        let attached = photos(of: record.id)
        let copy = DeletedCopy(of: record, photos: attached)
        for photo in attached { delete(photo) }
        delete(record)
        return copy
    }
}
