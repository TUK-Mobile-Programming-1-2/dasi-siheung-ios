import Foundation

struct MapMarker: Codable, Sendable {
    var id: Int64
    var title: String?
    var region: String?
    var dailyPrice: Int?
    var latitude: Double?
    var longitude: Double?
}

struct RecommendationResponse: Codable, Sendable {
    var space: SpaceSummaryDTO?
    var score: Decimal?
    var reasons: [String] = []
}

extension RecommendationResponse {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        space = try values.decodeIfPresent(SpaceSummaryDTO.self, forKey: .space)
        score = try values.decodeIfPresent(Decimal.self, forKey: .score)
        reasons = try values.decodeIfPresent([String].self, forKey: .reasons) ?? []
    }
}

struct SpaceMapResponse: Codable, Sendable {
    var markers: [MapMarker] = []
    var truncated: Bool?
}

extension SpaceMapResponse {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        markers = try values.decodeIfPresent([MapMarker].self, forKey: .markers) ?? []
        truncated = try values.decodeIfPresent(Bool.self, forKey: .truncated)
    }
}

struct EquipmentDTO: Codable, Equatable, Sendable {
    var name: String = ""
    var quantity: Int = 1
}

extension EquipmentDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        name = try values.decodeIfPresent(String.self, forKey: .name) ?? ""
        quantity = try values.decodeIfPresent(Int.self, forKey: .quantity) ?? 1
    }
}

struct FavoriteDTO: Codable, Sendable {
    var spaceId: Int64
    var favorited: Bool
    var favoriteCount: Int = 0
}

extension FavoriteDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        spaceId = try values.decode(Int64.self, forKey: .spaceId)
        favorited = try values.decode(Bool.self, forKey: .favorited)
        favoriteCount = try values.decodeIfPresent(Int.self, forKey: .favoriteCount) ?? 0
    }
}

struct ProviderProfileDTO: Codable, Sendable {
    var id: Int64
    var name: String = ""
}

extension ProviderProfileDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int64.self, forKey: .id)
        name = try values.decodeIfPresent(String.self, forKey: .name) ?? ""
    }
}

struct SpaceDetailDTO: Codable, Sendable {
    var status: String?
    var id: Int64
    var region: String?
    var title: String = ""
    var description: String = ""
    var rules: String?
    var address: String = ""
    var buildingName: String?
    var unitNumber: String?
    var latitude: Double = 0.0
    var longitude: Double = 0.0
    var areaSqm: Decimal = 0.0
    var buildingUse: String?
    var buildingUseEtc: String?
    var commercialTheme: String?
    var dailyPrice: Int = 0
    var facilities: [String] = []
    var activityTypes: [String] = []
    var availableDates: [String] = []
    var photos: [SpacePhotoDTO] = []
    var equipment: [EquipmentDTO] = []
    var maxCapacity: Int?
    var priceNegotiable: Bool = true
    var provider: ProviderProfileDTO?
    var favoriteCount: Int = 0
    var reviewCount: Int = 0
    var ratingAverage: Double = 0.0
    var favorited: Bool = false
}

extension SpaceDetailDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        status = try values.decodeIfPresent(String.self, forKey: .status)
        id = try values.decode(Int64.self, forKey: .id)
        region = try values.decodeIfPresent(String.self, forKey: .region)
        title = try values.decodeIfPresent(String.self, forKey: .title) ?? ""
        description = try values.decodeIfPresent(String.self, forKey: .description) ?? ""
        rules = try values.decodeIfPresent(String.self, forKey: .rules)
        address = try values.decodeIfPresent(String.self, forKey: .address) ?? ""
        buildingName = try values.decodeIfPresent(String.self, forKey: .buildingName)
        unitNumber = try values.decodeIfPresent(String.self, forKey: .unitNumber)
        latitude = try values.decodeIfPresent(Double.self, forKey: .latitude) ?? 0.0
        longitude = try values.decodeIfPresent(Double.self, forKey: .longitude) ?? 0.0
        areaSqm = try values.decodeIfPresent(Decimal.self, forKey: .areaSqm) ?? 0.0
        buildingUse = try values.decodeIfPresent(String.self, forKey: .buildingUse)
        buildingUseEtc = try values.decodeIfPresent(String.self, forKey: .buildingUseEtc)
        commercialTheme = try values.decodeIfPresent(String.self, forKey: .commercialTheme)
        dailyPrice = try values.decodeIfPresent(Int.self, forKey: .dailyPrice) ?? 0
        facilities = try values.decodeIfPresent([String].self, forKey: .facilities) ?? []
        activityTypes = try values.decodeIfPresent([String].self, forKey: .activityTypes) ?? []
        availableDates = try values.decodeIfPresent([String].self, forKey: .availableDates) ?? []
        photos = try values.decodeIfPresent([SpacePhotoDTO].self, forKey: .photos) ?? []
        equipment = try values.decodeIfPresent([EquipmentDTO].self, forKey: .equipment) ?? []
        maxCapacity = try values.decodeIfPresent(Int.self, forKey: .maxCapacity)
        priceNegotiable = try values.decodeIfPresent(Bool.self, forKey: .priceNegotiable) ?? true
        provider = try values.decodeIfPresent(ProviderProfileDTO.self, forKey: .provider)
        favoriteCount = try values.decodeIfPresent(Int.self, forKey: .favoriteCount) ?? 0
        reviewCount = try values.decodeIfPresent(Int.self, forKey: .reviewCount) ?? 0
        ratingAverage = try values.decodeIfPresent(Double.self, forKey: .ratingAverage) ?? 0.0
        favorited = try values.decodeIfPresent(Bool.self, forKey: .favorited) ?? false
    }
}

struct SpacePhotoDTO: Codable, Sendable {
    var id: Int64 = 0
    var url: String = ""
    var sortOrder: Int = 0
}

extension SpacePhotoDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(Int64.self, forKey: .id) ?? 0
        url = try values.decodeIfPresent(String.self, forKey: .url) ?? ""
        sortOrder = try values.decodeIfPresent(Int.self, forKey: .sortOrder) ?? 0
    }
}

struct SpaceSummaryDTO: Codable, Sendable {
    var id: Int64
    var title: String = ""
    var region: String?
    var address: String = ""
    var thumbnailUrl: String?
    var dailyPrice: Int = 0
    var areaSqm: Decimal = 0.0
    var commercialTheme: String?
    var activityTypes: [String] = []
    var latitude: Double = 0.0
    var longitude: Double = 0.0
    var maxCapacity: Int?
    var priceNegotiable: Bool = true
    var favoriteCount: Int = 0
    var reviewCount: Int = 0
    var ratingAverage: Double = 0.0
    var availableToday: Bool = true
}

extension SpaceSummaryDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int64.self, forKey: .id)
        title = try values.decodeIfPresent(String.self, forKey: .title) ?? ""
        region = try values.decodeIfPresent(String.self, forKey: .region)
        address = try values.decodeIfPresent(String.self, forKey: .address) ?? ""
        thumbnailUrl = try values.decodeIfPresent(String.self, forKey: .thumbnailUrl)
        dailyPrice = try values.decodeIfPresent(Int.self, forKey: .dailyPrice) ?? 0
        areaSqm = try values.decodeIfPresent(Decimal.self, forKey: .areaSqm) ?? 0.0
        commercialTheme = try values.decodeIfPresent(String.self, forKey: .commercialTheme)
        activityTypes = try values.decodeIfPresent([String].self, forKey: .activityTypes) ?? []
        latitude = try values.decodeIfPresent(Double.self, forKey: .latitude) ?? 0.0
        longitude = try values.decodeIfPresent(Double.self, forKey: .longitude) ?? 0.0
        maxCapacity = try values.decodeIfPresent(Int.self, forKey: .maxCapacity)
        priceNegotiable = try values.decodeIfPresent(Bool.self, forKey: .priceNegotiable) ?? true
        favoriteCount = try values.decodeIfPresent(Int.self, forKey: .favoriteCount) ?? 0
        reviewCount = try values.decodeIfPresent(Int.self, forKey: .reviewCount) ?? 0
        ratingAverage = try values.decodeIfPresent(Double.self, forKey: .ratingAverage) ?? 0.0
        availableToday = try values.decodeIfPresent(Bool.self, forKey: .availableToday) ?? true
    }
}
