import Foundation

protocol PhotoRecordServiceProtocol: Sendable {
    func list(applicationId: String) async throws -> [RecordedPhoto]
    func upload(applicationId: String, phase: ActivityPhotoPhase, photos: [Data]) async throws
    func delete(applicationId: String, photoId: Int64) async throws
}
