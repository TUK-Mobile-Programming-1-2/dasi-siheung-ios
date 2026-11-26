import Foundation

struct Options: Codable, Sendable {
    var signupRoles: [OptionItemDTO]
    var regions: [OptionItemDTO]
    var activityTypes: [OptionItemDTO]
    var facilities: [OptionItemDTO]
    var buildingUses: [OptionItemDTO]
    var commercialThemes: [OptionItemDTO]
    var usePurposes: [OptionItemDTO]
    var proofTypes: [OptionItemDTO] = []
    var spaceStatuses: [OptionItemDTO] = []
    var reviewDecisions: [OptionItemDTO] = []
    var spaceSorts: [OptionItemDTO] = []
    var applicationStatuses: [OptionItemDTO] = []
    var negotiationStatuses: [OptionItemDTO] = []
    var offerSides: [OptionItemDTO] = []
    var photoPhases: [OptionItemDTO] = []
    var postCategories: [OptionItemDTO] = []
    var reportTargetTypes: [OptionItemDTO] = []
    var reportReasons: [OptionItemDTO] = []
    var reportStatuses: [OptionItemDTO] = []
    var reportActions: [OptionItemDTO] = []
}

extension Options {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        signupRoles = try values.decode([OptionItemDTO].self, forKey: .signupRoles)
        regions = try values.decode([OptionItemDTO].self, forKey: .regions)
        activityTypes = try values.decode([OptionItemDTO].self, forKey: .activityTypes)
        facilities = try values.decode([OptionItemDTO].self, forKey: .facilities)
        buildingUses = try values.decode([OptionItemDTO].self, forKey: .buildingUses)
        commercialThemes = try values.decode([OptionItemDTO].self, forKey: .commercialThemes)
        usePurposes = try values.decode([OptionItemDTO].self, forKey: .usePurposes)
        proofTypes = try values.decodeIfPresent([OptionItemDTO].self, forKey: .proofTypes) ?? []
        spaceStatuses = try values.decodeIfPresent([OptionItemDTO].self, forKey: .spaceStatuses) ?? []
        reviewDecisions = try values.decodeIfPresent([OptionItemDTO].self, forKey: .reviewDecisions) ?? []
        spaceSorts = try values.decodeIfPresent([OptionItemDTO].self, forKey: .spaceSorts) ?? []
        applicationStatuses = try values.decodeIfPresent([OptionItemDTO].self, forKey: .applicationStatuses) ?? []
        negotiationStatuses = try values.decodeIfPresent([OptionItemDTO].self, forKey: .negotiationStatuses) ?? []
        offerSides = try values.decodeIfPresent([OptionItemDTO].self, forKey: .offerSides) ?? []
        photoPhases = try values.decodeIfPresent([OptionItemDTO].self, forKey: .photoPhases) ?? []
        postCategories = try values.decodeIfPresent([OptionItemDTO].self, forKey: .postCategories) ?? []
        reportTargetTypes = try values.decodeIfPresent([OptionItemDTO].self, forKey: .reportTargetTypes) ?? []
        reportReasons = try values.decodeIfPresent([OptionItemDTO].self, forKey: .reportReasons) ?? []
        reportStatuses = try values.decodeIfPresent([OptionItemDTO].self, forKey: .reportStatuses) ?? []
        reportActions = try values.decodeIfPresent([OptionItemDTO].self, forKey: .reportActions) ?? []
    }
}

struct OptionItemDTO: Codable, Sendable {
    var code: String = ""
    var label: String = ""
}

extension OptionItemDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        code = try values.decodeIfPresent(String.self, forKey: .code) ?? ""
        label = try values.decodeIfPresent(String.self, forKey: .label) ?? ""
    }
}
