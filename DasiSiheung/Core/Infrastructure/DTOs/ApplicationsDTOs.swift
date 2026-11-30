import Foundation

struct ApplicationRequest: Codable, Sendable {
    var spaceId: Int64
    var activityType: String
    var activityTitle: String
    var plan: String
    var headcount: Int
    var startDate: String
    var endDate: String
    var offerAmount: Int?
    var offerMessage: String?
}

struct CancelApplicationRequest: Codable, Sendable {
    var reason: String?
}

struct PriceOfferRequest: Codable, Sendable {
    var amount: Int
    var message: String?
}

struct RejectOfferRequest: Codable, Sendable {
    var message: String?
}

struct ActivityPhotoDTO: Codable, Sendable {
    var id: Int64
    var phase: String = "BEFORE"
    var uploaderSide: String = "APPLICANT"
    var uploaderName: String = ""
    var url: String = ""
    var createdAt: String?
}

extension ActivityPhotoDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int64.self, forKey: .id)
        phase = try values.decodeIfPresent(String.self, forKey: .phase) ?? "BEFORE"
        uploaderSide = try values.decodeIfPresent(String.self, forKey: .uploaderSide) ?? "APPLICANT"
        uploaderName = try values.decodeIfPresent(String.self, forKey: .uploaderName) ?? ""
        url = try values.decodeIfPresent(String.self, forKey: .url) ?? ""
        createdAt = try values.decodeIfPresent(String.self, forKey: .createdAt)
    }
}

struct ApplicantDTO: Codable, Sendable {
    var id: Int64
    var name: String = ""
}

extension ApplicantDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int64.self, forKey: .id)
        name = try values.decodeIfPresent(String.self, forKey: .name) ?? ""
    }
}

struct ApplicationDTO: Codable, Sendable {
    var id: Int64
    var status: String = "PENDING"
    var statusReason: String?
    var space: ApplicationSpaceDTO?
    var applicant: ApplicantDTO?
    var activityType: String?
    var activityTitle: String = ""
    var plan: String = ""
    var headcount: Int = 1
    var startDate: String
    var endDate: String
    var days: Int = 1
    var listDailyPrice: Int = 0
    var listTotalPrice: Int = 0
    var totalPrice: Int = 0
    var negotiationStatus: String = "NONE"
    var conversationId: Int64?
    var pendingOfferAmount: Int?
    var respondingSide: String?
    var offerableSides: [String] = []
    var offers: [PriceOfferDTO] = []
    var createdAt: String?
    var decidedAt: String?
}

extension ApplicationDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int64.self, forKey: .id)
        status = try values.decodeIfPresent(String.self, forKey: .status) ?? "PENDING"
        statusReason = try values.decodeIfPresent(String.self, forKey: .statusReason)
        space = try values.decodeIfPresent(ApplicationSpaceDTO.self, forKey: .space)
        applicant = try values.decodeIfPresent(ApplicantDTO.self, forKey: .applicant)
        activityType = try values.decodeIfPresent(String.self, forKey: .activityType)
        activityTitle = try values.decodeIfPresent(String.self, forKey: .activityTitle) ?? ""
        plan = try values.decodeIfPresent(String.self, forKey: .plan) ?? ""
        headcount = try values.decodeIfPresent(Int.self, forKey: .headcount) ?? 1
        startDate = try values.decode(String.self, forKey: .startDate)
        endDate = try values.decode(String.self, forKey: .endDate)
        days = try values.decodeIfPresent(Int.self, forKey: .days) ?? 1
        listDailyPrice = try values.decodeIfPresent(Int.self, forKey: .listDailyPrice) ?? 0
        listTotalPrice = try values.decodeIfPresent(Int.self, forKey: .listTotalPrice) ?? 0
        totalPrice = try values.decodeIfPresent(Int.self, forKey: .totalPrice) ?? 0
        negotiationStatus = try values.decodeIfPresent(String.self, forKey: .negotiationStatus) ?? "NONE"
        conversationId = try values.decodeIfPresent(Int64.self, forKey: .conversationId)
        pendingOfferAmount = try values.decodeIfPresent(Int.self, forKey: .pendingOfferAmount)
        respondingSide = try values.decodeIfPresent(String.self, forKey: .respondingSide)
        offerableSides = try values.decodeIfPresent([String].self, forKey: .offerableSides) ?? []
        offers = try values.decodeIfPresent([PriceOfferDTO].self, forKey: .offers) ?? []
        createdAt = try values.decodeIfPresent(String.self, forKey: .createdAt)
        decidedAt = try values.decodeIfPresent(String.self, forKey: .decidedAt)
    }
}

struct ApplicationSpaceDTO: Codable, Sendable {
    var id: Int64
    var title: String = ""
    var region: String?
    var address: String = ""
    var thumbnailUrl: String?
}

extension ApplicationSpaceDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int64.self, forKey: .id)
        title = try values.decodeIfPresent(String.self, forKey: .title) ?? ""
        region = try values.decodeIfPresent(String.self, forKey: .region)
        address = try values.decodeIfPresent(String.self, forKey: .address) ?? ""
        thumbnailUrl = try values.decodeIfPresent(String.self, forKey: .thumbnailUrl)
    }
}

struct ApplicationSummaryDTO: Codable, Sendable {
    var id: Int64
    var status: String = "PENDING"
    var spaceId: Int64 = 0
    var spaceTitle: String = ""
    var thumbnailUrl: String?
    var applicantName: String = ""
    var activityType: String?
    var activityTitle: String = ""
    var startDate: String
    var endDate: String
    var totalPrice: Int = 0
    var negotiationStatus: String = "NONE"
    var conversationId: Int64?
    var createdAt: String?
}

extension ApplicationSummaryDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int64.self, forKey: .id)
        status = try values.decodeIfPresent(String.self, forKey: .status) ?? "PENDING"
        spaceId = try values.decodeIfPresent(Int64.self, forKey: .spaceId) ?? 0
        spaceTitle = try values.decodeIfPresent(String.self, forKey: .spaceTitle) ?? ""
        thumbnailUrl = try values.decodeIfPresent(String.self, forKey: .thumbnailUrl)
        applicantName = try values.decodeIfPresent(String.self, forKey: .applicantName) ?? ""
        activityType = try values.decodeIfPresent(String.self, forKey: .activityType)
        activityTitle = try values.decodeIfPresent(String.self, forKey: .activityTitle) ?? ""
        startDate = try values.decode(String.self, forKey: .startDate)
        endDate = try values.decode(String.self, forKey: .endDate)
        totalPrice = try values.decodeIfPresent(Int.self, forKey: .totalPrice) ?? 0
        negotiationStatus = try values.decodeIfPresent(String.self, forKey: .negotiationStatus) ?? "NONE"
        conversationId = try values.decodeIfPresent(Int64.self, forKey: .conversationId)
        createdAt = try values.decodeIfPresent(String.self, forKey: .createdAt)
    }
}

struct PriceOfferDTO: Codable, Sendable {
    var id: Int64 = 0
    var proposerSide: String = "APPLICANT"
    var proposerName: String = ""
    var amount: Int = 0
    var message: String?
    var acceptedAt: String?
    var rejectedAt: String?
    var rejectionMessage: String?
    var createdAt: String?
}

extension PriceOfferDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(Int64.self, forKey: .id) ?? 0
        proposerSide = try values.decodeIfPresent(String.self, forKey: .proposerSide) ?? "APPLICANT"
        proposerName = try values.decodeIfPresent(String.self, forKey: .proposerName) ?? ""
        amount = try values.decodeIfPresent(Int.self, forKey: .amount) ?? 0
        message = try values.decodeIfPresent(String.self, forKey: .message)
        acceptedAt = try values.decodeIfPresent(String.self, forKey: .acceptedAt)
        rejectedAt = try values.decodeIfPresent(String.self, forKey: .rejectedAt)
        rejectionMessage = try values.decodeIfPresent(String.self, forKey: .rejectionMessage)
        createdAt = try values.decodeIfPresent(String.self, forKey: .createdAt)
    }
}

struct RejectApplicationRequest: Codable, Sendable {
    var reason: String
}
