import Foundation

struct ProviderSpaceResponse: Codable, Sendable {
    var id: Int64
    var status: String
    var reviewComment: String?
    var reviewedAt: String?
    var region: String?
    var title: String?
    var description: String?
    var rules: String?
    var address: String?
    var buildingName: String?
    var unitNumber: String?
    var latitude: Double
    var longitude: Double
    var areaSqm: Decimal?
    var buildingUse: String?
    var buildingUseEtc: String?
    var commercialTheme: String?
    var dailyPrice: Int
    var facilities: [String]
    var activityTypes: [String]
    var maxCapacity: Int?
    var equipment: [EquipmentDTO] = []
    var priceNegotiable: Bool = true
    var availableDates: [String]
    var photos: [SpacePhotoDTO]
    var proofs: [SpaceProofResponse]
    var createdAt: String?
    var updatedAt: String?
}

extension ProviderSpaceResponse {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int64.self, forKey: .id)
        status = try values.decode(String.self, forKey: .status)
        reviewComment = try values.decodeIfPresent(String.self, forKey: .reviewComment)
        reviewedAt = try values.decodeIfPresent(String.self, forKey: .reviewedAt)
        region = try values.decodeIfPresent(String.self, forKey: .region)
        title = try values.decodeIfPresent(String.self, forKey: .title)
        description = try values.decodeIfPresent(String.self, forKey: .description)
        rules = try values.decodeIfPresent(String.self, forKey: .rules)
        address = try values.decodeIfPresent(String.self, forKey: .address)
        buildingName = try values.decodeIfPresent(String.self, forKey: .buildingName)
        unitNumber = try values.decodeIfPresent(String.self, forKey: .unitNumber)
        latitude = try values.decode(Double.self, forKey: .latitude)
        longitude = try values.decode(Double.self, forKey: .longitude)
        areaSqm = try values.decodeIfPresent(Decimal.self, forKey: .areaSqm)
        buildingUse = try values.decodeIfPresent(String.self, forKey: .buildingUse)
        buildingUseEtc = try values.decodeIfPresent(String.self, forKey: .buildingUseEtc)
        commercialTheme = try values.decodeIfPresent(String.self, forKey: .commercialTheme)
        dailyPrice = try values.decode(Int.self, forKey: .dailyPrice)
        facilities = try values.decode([String].self, forKey: .facilities)
        activityTypes = try values.decode([String].self, forKey: .activityTypes)
        maxCapacity = try values.decodeIfPresent(Int.self, forKey: .maxCapacity)
        equipment = try values.decodeIfPresent([EquipmentDTO].self, forKey: .equipment) ?? []
        priceNegotiable = try values.decodeIfPresent(Bool.self, forKey: .priceNegotiable) ?? true
        availableDates = try values.decode([String].self, forKey: .availableDates)
        photos = try values.decode([SpacePhotoDTO].self, forKey: .photos)
        proofs = try values.decode([SpaceProofResponse].self, forKey: .proofs)
        createdAt = try values.decodeIfPresent(String.self, forKey: .createdAt)
        updatedAt = try values.decodeIfPresent(String.self, forKey: .updatedAt)
    }
}

struct ProviderSpaceSummaryResponse: Codable, Sendable {
    var id: Int64
    var title: String?
    var region: String?
    var status: String
    var reviewComment: String?
    var thumbnailUrl: String?
    var dailyPrice: Int
    var photoCount: Int
    var proofCount: Int
    var availableDateCount: Int
    var updatedAt: String?
}

struct SpaceProofResponse: Codable, Sendable {
    var id: Int64
    var proofType: String?
    var originalName: String?
    var contentType: String?
    var fileSize: Int64
    var url: String?
    var createdAt: String?
}

struct AvailableDatesRequest: Codable, Sendable {
    var dates: [String]
}

struct PhotoOrderRequest: Codable, Sendable {
    var photoIds: [Int64]
}

struct SpaceWriteRequest: Codable, Equatable, Sendable {
    var title: String
    var description: String
    var rules: String?
    var address: String
    var buildingName: String?
    var unitNumber: String?
    var latitude: Double
    var longitude: Double
    var areaSqm: Decimal
    var buildingUse: String
    var buildingUseEtc: String?
    var commercialTheme: String?
    var dailyPrice: Int
    var facilities: [String]
    var activityTypes: [String]
    var availableDates: [String]?
    var maxCapacity: Int?
    var equipment: [EquipmentDTO]
    var priceNegotiable: Bool
}
