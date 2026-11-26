import Foundation
import ImageIO
import UniformTypeIdentifiers

struct Multipart: Sendable {
    enum PhotoUse {
        case profile, inquiry, post, activity, space, report

        var countLimit: Int {
            switch self {
            case .profile: return 1
            case .inquiry: return 3
            case .post, .report: return 5
            case .activity, .space: return 10
            }
        }
    }

    let boundary = UUID().uuidString
    private(set) var data = Data()

    static func photos(_ images: [Data], for use: PhotoUse) throws -> Multipart {
        guard !images.isEmpty else { throw APIError(kind: .server, body: APIErrorBody(code: "INVALID_INPUT")) }
        var form = Multipart()
        try form.addPhotos(images, for: use)
        form.finish()
        return form
    }

    static func report(_ request: ReportRequest, photos: [Data]) throws -> Multipart {
        var form = Multipart()
        form.field("targetType", request.targetType)
        form.field("targetId", String(request.targetId))
        form.field("reason", request.reason)
        if let detail = request.detail, !detail.isEmpty { form.field("detail", detail) }
        try form.addPhotos(photos, for: .report)
        form.finish()
        return form
    }

    static func proof(_ bytes: Data) throws -> Multipart {
        guard bytes.count <= 20 * 1024 * 1024 else { throw APIError.fileTooLarge }
        let mime: String
        let ext: String
        if bytes.starts(with: "%PDF-".utf8) { (mime, ext) = ("application/pdf", "pdf") }
        else if bytes.starts(with: [0xff, 0xd8, 0xff]) { (mime, ext) = ("image/jpeg", "jpg") }
        else if bytes.starts(with: [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]) { (mime, ext) = ("image/png", "png") }
        else { throw APIError(kind: .server, body: APIErrorBody(code: "INVALID_FILE_TYPE")) }
        var form = Multipart()
        form.file("file", filename: "proof.\(ext)", mime: mime, bytes: bytes)
        form.finish()
        return form
    }

    private mutating func addPhotos(_ images: [Data], for use: PhotoUse) throws {
        guard images.count <= use.countLimit else { throw APIError(kind: .server, body: APIErrorBody(code: "INVALID_INPUT")) }
        let field = use == .profile ? "image" : (use == .report ? "photos" : "files")
        for (index, input) in images.enumerated() {
            let jpeg = try Self.jpeg(input, limit: (use == .profile ? 5 : 10) * 1024 * 1024)
            file(field, filename: use == .profile ? "profile" : "photo-\(index)", mime: "image/jpeg", bytes: jpeg)
        }
    }

    private static func jpeg(_ input: Data, limit: Int) throws -> Data {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: 2048]
        let invalid = APIError(kind: .server, body: APIErrorBody(code: "INVALID_FILE_TYPE"))
        guard let source = CGImageSourceCreateWithData(input as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw invalid }
        for quality in [0.88, 0.75] {
            let bytes = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(bytes, UTType.jpeg.identifier as CFString, 1, nil) else { throw invalid }
            CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            guard CGImageDestinationFinalize(destination) else { throw invalid }
            if bytes.length <= limit { return bytes as Data }
        }
        throw APIError.fileTooLarge
    }

    private mutating func field(_ name: String, _ value: String) {
        data.append(contentsOf: "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8)
    }

    private mutating func file(_ name: String, filename: String, mime: String, bytes: Data) {
        data.append(contentsOf: "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"; filename=\"\(filename)\"\r\nContent-Type: \(mime)\r\n\r\n".utf8)
        data.append(bytes)
        data.append(contentsOf: "\r\n".utf8)
    }

    private mutating func finish() { data.append(contentsOf: "--\(boundary)--\r\n".utf8) }
}
