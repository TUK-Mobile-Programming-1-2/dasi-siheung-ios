import Foundation

struct ProviderDraft: Codable {
    struct Equipment: Codable, Identifiable {
        var id = UUID()
        var name = ""
        var quantity = ""
    }

    struct Attachment: Codable, Identifiable {
        var id = UUID()
        var name: String
    }

    enum Write: Codable, Equatable {
        case create, fields, dates, proof, photo(UUID), removePhoto(Int64), order
    }

    var name = ""
    var description = ""
    var rules = ""
    var address = ""
    var buildingName = ""
    var unitNumber = ""
    var latitude = ""
    var longitude = ""
    var area = ""
    var capacity = ""
    var buildingUse = ""
    var buildingUseEtc = ""
    var theme = ""
    var facilities: Set<String> = []
    var activities: Set<String> = []
    var equipment: [Equipment] = []
    var dailyPrice = ""
    var negotiable = true
    var dates: [String] = []
    var proofType = ""
    var proof: Attachment?
    var photos: [Attachment] = []
    var existingPhotoIDs: [Int64] = []
    var baselinePhotoIDs: [Int64] = []
    var spaceID: Int64?
    var baseline: SpaceWriteRequest?
    var pendingWrite: Write?
    var outcomeUnknown: Bool { pendingWrite != nil }

    static let proofChoices = [
        OptionItemDTO(code: "REGISTRY_CERTIFICATE", label: "등기사항증명서"),
        OptionItemDTO(code: "LEASE_CONTRACT", label: "임대차계약서"),
        OptionItemDTO(code: "SUBLEASE_CONSENT", label: "전대 동의서"),
        OptionItemDTO(code: "POWER_OF_ATTORNEY", label: "위임장"),
        OptionItemDTO(code: "BUSINESS_REGISTRATION", label: "사업자등록증"),
        OptionItemDTO(code: "OTHER", label: "기타")
    ]
    private static let usePrefix = "[건축물 용도(기타): "

    init() {}

    init(_ space: ProviderSpaceResponse) {
        spaceID = space.id
        name = space.title ?? ""
        description = space.description ?? ""
        rules = space.rules ?? ""
        address = space.address ?? ""
        buildingName = space.buildingName ?? ""
        unitNumber = space.unitNumber ?? ""
        latitude = Self.coordinateText(space.latitude)
        longitude = Self.coordinateText(space.longitude)
        area = space.areaSqm.map { NSDecimalNumber(decimal: $0).stringValue } ?? ""
        capacity = space.maxCapacity.map(String.init) ?? ""
        buildingUse = space.buildingUse ?? ""
        buildingUseEtc = space.buildingUseEtc ?? ""
        if buildingUse == "ETC", description.hasPrefix(Self.usePrefix) {
            let lines = description.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
            if let first = lines.first, first.last == "]" {
                let custom = String(first.dropFirst(Self.usePrefix.count).dropLast()).trimmed
                if !custom.isEmpty && custom.utf16.count <= 50 {
                    if buildingUseEtc.isEmpty { buildingUseEtc = custom }
                    description = lines.count == 2 ? String(lines[1]) : ""
                }
            }
        }
        theme = space.commercialTheme ?? ""
        facilities = Set(space.facilities)
        activities = Set(space.activityTypes)
        equipment = space.equipment.map { Equipment(name: $0.name, quantity: String($0.quantity)) }
        dailyPrice = String(space.dailyPrice)
        negotiable = space.priceNegotiable
        dates = Array(Set(space.availableDates)).sorted()
        existingPhotoIDs = space.photos.sorted { $0.sortOrder < $1.sortOrder }.map(\.id)
        baselinePhotoIDs = existingPhotoIDs
        baseline = request(includeDates: true)
    }

    static func coordinateText(_ value: Double) -> String {
        guard ProviderRules.coordinate(String(value), limit: 180) == nil else { return String(value) }
        return NSDecimalNumber(decimal: Decimal(value)).stringValue
    }

    var encodedDescription: String {
        let custom = buildingUseEtc.replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ").trimmed
        if buildingUse == "ETC", !custom.isEmpty { return "\(Self.usePrefix)\(custom)]\n\(description.trimmed)" }
        return description.trimmed
    }

    func basicError() -> String? {
        if name.trimmed.isEmpty { return "공간명을 입력해 주세요" }
        if name.utf16.count > 60 { return "공간명은 60자까지 쓸 수 있어요" }
        if description.trimmed.isEmpty { return "공간 소개를 입력해 주세요" }
        if description.utf16.count > 2000 { return "공간 소개는 2000자까지 쓸 수 있어요" }
        if address.trimmed.isEmpty { return "도로명 주소를 입력해 주세요" }
        if address.utf16.count > 200 { return "도로명 주소는 200자까지 쓸 수 있어요" }
        if buildingName.utf16.count > 60 { return "건물 이름은 60자까지 쓸 수 있어요" }
        if unitNumber.utf16.count > 30 { return "호실은 30자까지 쓸 수 있어요" }
        if area.isEmpty { return "전용 면적을 숫자로 입력해 주세요" }
        if ProviderRules.area(area) == nil { return "전용 면적은 1~999,999.99㎡, 소수 둘째 자리까지 입력할 수 있어요" }
        if !capacity.isEmpty && !(1...500).contains(ProviderRules.number(capacity) ?? 0) {
            return "최대 수용 인원은 1~500명으로 입력하거나 비워 두세요"
        }
        if buildingUse.isEmpty { return "건축물 용도를 선택해 주세요" }
        if buildingUse == "ETC" {
            if buildingUseEtc.trimmed.isEmpty { return "기타 건축물 용도를 직접 입력해 주세요" }
            if buildingUseEtc.trimmed.utf16.count > 50 { return "기타 건축물 용도는 50자까지 쓸 수 있어요" }
            if encodedDescription.utf16.count > 2000 { return "공간 소개와 기타 건축물 용도를 합쳐 2000자까지 쓸 수 있어요" }
        }
        return nil
    }

    func stepError(_ step: Int, attached: Set<UUID> = []) -> String? {
        switch step {
        case 0:
            if let error = basicError() { return error }
            if ProviderRules.coordinate(latitude, limit: 90) == nil { return "위도를 -90~90 사이의 숫자로 입력해 주세요" }
            if ProviderRules.coordinate(longitude, limit: 180) == nil { return "경도를 -180~180 사이의 숫자로 입력해 주세요" }
        case 1:
            if activities.isEmpty { return "허용 활동을 한 개 이상 선택해 주세요" }
            if equipment.count > 20 { return "비품은 20줄까지 적을 수 있어요" }
            var names: Set<String> = []
            for (index, row) in equipment.enumerated() {
                let name = row.name.trimmed
                if name.isEmpty { return "\(index + 1)번째 비품 이름을 입력하거나 그 줄을 지워 주세요" }
                if name.utf16.count > 40 { return "비품 이름은 40자까지 쓸 수 있어요" }
                if !(1...999).contains(ProviderRules.number(row.quantity) ?? 0) {
                    return "\(index + 1)번째 비품 수량을 1~999 사이 숫자로 입력해 주세요"
                }
                if !names.insert(name.lowercased()).inserted { return "같은 이름의 비품이 있어요. 수량으로 합쳐 주세요" }
            }
        case 2:
            if ProviderRules.matches(dailyPrice, "[0-9]+"), (Int(dailyPrice) ?? Int.max) > 10_000_000 {
                return "기본 요금은 1일 10,000,000원까지 입력할 수 있어요"
            }
            if ProviderRules.number(dailyPrice) == nil { return "기본 요금을 숫자로 입력해 주세요" }
            if dates.isEmpty && spaceID == nil { return "이용 가능 기간을 선택해 주세요" }
            if dates.count > 366 { return "이용 가능 날짜는 366일까지 고를 수 있어요" }
            if dates.contains(where: { ExploreDate.parse($0) == nil }) { return "이용 가능 날짜를 다시 선택해 주세요" }
            if rules.utf16.count > 2000 { return "이용 수칙은 2000자까지 쓸 수 있어요" }
        case 3:
            if proof == nil && spaceID == nil { return "제공 권한 증빙을 선택해 주세요" }
            if let proof {
                if !attached.contains(proof.id) { return "증빙 파일을 다시 확인하거나 선택해 주세요" }
                if !Self.proofChoices.contains(where: { $0.code == proofType }) { return "증빙 종류를 선택해 주세요" }
            }
            if photos.contains(where: { !attached.contains($0.id) }) { return "현장 사진을 다시 확인하거나 삭제해 주세요" }
            if photos.count + existingPhotoIDs.count > 10 { return "현장 사진은 10장까지 올릴 수 있어요" }
        default: break
        }
        return nil
    }

    func request(includeDates: Bool) -> SpaceWriteRequest? {
        guard let latitude = ProviderRules.coordinate(latitude, limit: 90),
              let longitude = ProviderRules.coordinate(longitude, limit: 180),
              let area = ProviderRules.area(area), let price = ProviderRules.number(dailyPrice) else { return nil }
        func optional(_ value: String) -> String? { value.trimmed.isEmpty ? nil : value.trimmed }
        let custom = buildingUseEtc.replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ")
        return SpaceWriteRequest(
            title: name.trimmed, description: encodedDescription, rules: optional(rules), address: address.trimmed,
            buildingName: optional(buildingName), unitNumber: optional(unitNumber), latitude: latitude, longitude: longitude,
            areaSqm: area, buildingUse: buildingUse, buildingUseEtc: buildingUse == "ETC" ? optional(custom) : nil,
            commercialTheme: optional(theme), dailyPrice: price, facilities: facilities.sorted(),
            activityTypes: activities.sorted(), availableDates: includeDates ? Array(Set(dates)).sorted() : nil,
            maxCapacity: ProviderRules.number(capacity),
            equipment: equipment.compactMap { row in ProviderRules.number(row.quantity).map { EquipmentDTO(name: row.name.trimmed, quantity: $0) } },
            priceNegotiable: negotiable
        )
    }
}

struct ProviderDraftFile {
    let url: URL

    init(memberID: Int64, baseDirectory: URL = .applicationSupportDirectory) {
        url = AccountStateCleaner.StorageScope
            .providerDirectory(for: memberID, in: baseDirectory)
            .appending(path: "space.json")
    }

    init(url: URL) { self.url = url }

    func load() throws -> ProviderDraft? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try JSONDecoder().decode(ProviderDraft.self, from: Data(contentsOf: url))
    }

    func save(_ draft: ProviderDraft) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(draft).write(to: url, options: [.atomic, .completeFileProtection])
    }

    func hasPendingReply(_ id: Int64) -> Bool {
        FileManager.default.fileExists(atPath: replyURL(id).path)
    }

    func setPendingReply(_ pending: Bool, id: Int64) throws {
        let marker = replyURL(id)
        if pending {
            try FileManager.default.createDirectory(at: marker.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data().write(to: marker, options: [.atomic, .completeFileProtection])
        } else if hasPendingReply(id) { try FileManager.default.removeItem(at: marker) }
    }

    private func replyURL(_ id: Int64) -> URL { url.deletingLastPathComponent().appending(path: "reply-\(id)") }

    func remove() throws {
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }
}
