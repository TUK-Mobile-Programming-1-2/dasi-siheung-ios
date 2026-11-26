import Foundation

extension Endpoints {
    static func report(request: ReportRequest, photos: [Data] = []) throws -> Endpoint<ReportDTO> {
        let upload = try Multipart.report(request, photos: photos)
        return Endpoint(.post, "reports", body: .multipart(upload))
    }
}
