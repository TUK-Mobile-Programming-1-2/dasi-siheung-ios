import CoreLocation
import Foundation

@MainActor @Observable
final class ProviderRegistrationModel {
    let workspace: ProviderModel
    var draft = ProviderDraft()
    var space: ProviderSpaceResponse?
    var options: Options?
    var optionsError: String?
    var error: String?
    var geocodeError: String?
    var startupError: String?
    var confirmingReplacement = false
    var ready = false
    var progress: String?
    var manualCoordinates = false
    var locating = false
    private(set) var attachments: [UUID: Data] = [:]

    init(workspace: ProviderModel) { self.workspace = workspace }

    func open(replace: Bool = false) async {
        guard !ready else { return }
        do {
            let saved = try workspace.file.load()
            let selected = workspace.editingSpace
            if let saved, !replace {
                if let selected, saved.spaceID != selected.id {
                    if saved.outcomeUnknown {
                        startupError = "이전 제출 결과를 확인한 뒤 다른 공간을 수정해 주세요. 내 공간에서 공간 등록을 다시 열면 확인할 수 있어요."
                    } else { confirmingReplacement = true }
                    return
                }
                draft = saved
                if saved.outcomeUnknown { workspace.step = 4 }
                if let id = saved.spaceID {
                    space = try await workspace.api.send(Endpoints.providerSpace(spaceId: id))
                }
            } else {
                space = selected
                draft = selected.map(ProviderDraft.init) ?? ProviderDraft()
                if replace { try workspace.file.save(draft) }
            }
            try Task.checkCancellation()
            ready = true
            if ProviderRules.coordinate(draft.latitude, limit: 90) != nil { manualCoordinates = true }
        } catch {
            if !Task.isCancelled { startupError = ProviderRules.message(error) }
        }
    }

    func loadOptions() async {
        do {
            let result = try await workspace.api.send(Endpoints.options())
            try Task.checkCancellation()
            options = result
            optionsError = nil
        } catch {
            if !Task.isCancelled { optionsError = ProviderRules.message(error) }
        }
    }

    func saveAndExit() {
        do {
            try workspace.file.save(draft)
            if draft.outcomeUnknown {
                workspace.show("요청 결과를 확인하지 못했어요. 내 공간에서 등록·첨부 내역을 확인해 주세요")
            } else if draft.spaceID != nil {
                workspace.show("이미 저장된 내용은 그대로예요. 나머지는 공간 수정에서 이어서 할 수 있어요")
            } else {
                workspace.show("작성 내용을 이 기기에 저장했어요. 서버에는 아직 저장하지 않았어요")
            }
            workspace.stack.removeLast()
        } catch { self.error = "작성 내용을 저장하지 못했어요. 다시 시도해 주세요" }
    }

    func setProof(name: String, bytes: Data) throws {
        _ = try Multipart.proof(bytes)
        removeProof()
        let file = ProviderDraft.Attachment(name: name)
        draft.proof = file
        attachments[file.id] = bytes
    }

    func removeProof() {
        if let old = draft.proof { attachments.removeValue(forKey: old.id) }
        draft.proof = nil
    }

    func addPhotos(_ data: [Data]) throws {
        let attachedCount = draft.photos.filter { attachments[$0.id] != nil }.count
        if draft.existingPhotoIDs.count + attachedCount + data.count > 10 {
            throw ExploreFailure("현장 사진은 10장까지 올릴 수 있어요")
        }
        for file in data {
            guard file.count <= 10 * 1024 * 1024 else { throw APIError.fileTooLarge }
            _ = try Multipart.photos([file], for: .space)
        }
        for (index, bytes) in data.enumerated() {
            let old = draft.photos.firstIndex { attachments[$0.id] == nil }
            let file = ProviderDraft.Attachment(name: "현장 사진 \(draft.photos.count + index + 1)")
            if let old { draft.photos[old] = file } else { draft.photos.append(file) }
            attachments[file.id] = bytes
        }
    }

    func removePhoto(_ id: UUID) {
        draft.photos.removeAll { $0.id == id }
        attachments.removeValue(forKey: id)
    }

    func deleteSavedProof(proofID: Int64) async {
        guard !workspace.submitting, let id = draft.spaceID else { return }
        workspace.submitting = true
        error = nil
        defer { workspace.submitting = false }
        do {
            _ = try await workspace.api.send(Endpoints.deleteProof(spaceId: id, proofId: proofID))
            space?.proofs.removeAll { $0.id == proofID }
            workspace.show("저장된 증빙을 삭제했어요")
            await workspace.load()
        } catch {
            if !Task.isCancelled {
                self.error = ProviderRules.message(error, mutation: true)
            }
        }
    }

    func geocode(advance: Bool) async {
        guard !locating else { return }
        let address = draft.address.trimmed
        guard !address.isEmpty else {
            geocodeError = "도로명 주소를 입력해 주세요"
            return
        }
        guard address.utf16.count <= 200 else {
            geocodeError = "도로명 주소는 200자까지 쓸 수 있어요"
            return
        }
        geocodeError = nil
        locating = true
        defer { locating = false }
        let geocoder = CLGeocoder()
        let timeout = Task { @MainActor in
            try await Task.sleep(for: .seconds(10))
            geocoder.cancelGeocode()
        }
        defer { timeout.cancel() }
        do {
            let places = try await withTaskCancellationHandler {
                try await geocoder.geocodeAddressString(address, in: nil, preferredLocale: Locale(identifier: "ko_KR"))
            } onCancel: {
                Task { @MainActor in geocoder.cancelGeocode() }
            }
            try Task.checkCancellation()
            guard address == draft.address.trimmed else { return }
            guard let coordinate = places.first?.location?.coordinate,
                CLLocationCoordinate2DIsValid(coordinate) else {
                throw CLError(.geocodeFoundNoResult)
            }
            draft.latitude = ProviderDraft.coordinateText(coordinate.latitude)
            draft.longitude = ProviderDraft.coordinateText(coordinate.longitude)
            manualCoordinates = true
            geocodeError = nil
            error = nil
            if advance { next() }
        } catch {
            guard !Task.isCancelled, address == draft.address.trimmed else { return }
            manualCoordinates = true
            switch (error as? CLError)?.code {
            case .geocodeFoundNoResult:
                self.geocodeError = "입력한 주소의 좌표를 찾지 못했어요. 주소를 확인하거나 아래에서 좌표를 직접 입력해 주세요."
            case .denied:
                self.geocodeError = "이 기기에서는 주소 자동 변환을 사용할 수 없어요. 아래에서 좌표를 직접 입력해 주세요."
            default:
                self.geocodeError = "주소를 좌표로 변환하지 못했어요. 잠시 후 다시 시도하거나 아래에서 좌표를 직접 입력해 주세요."
            }
        }
    }

    func next() {
        error = draft.stepError(workspace.step, attached: Set(attachments.keys))
        if error == nil { workspace.step += 1 }
    }

    func submit() async {
        guard !workspace.submitting, !draft.outcomeUnknown else { return }
        for step in 0..<4 {
            if let issue = draft.stepError(step, attached: Set(attachments.keys)) {
                workspace.step = step
                error = issue
                return
            }
        }
        workspace.submitting = true
        error = nil
        defer { workspace.submitting = false; progress = nil }
        do {
            try await sendFields()
            guard let id = draft.spaceID else { throw ExploreFailure("공간을 확인할 수 없어요") }
            try await editPhotos(id)
            let uploadCount = draft.photos.count + (draft.proof != nil ? 1 : 0)
            var sent = 0
            if let proof = draft.proof, let data = attachments[proof.id] {
                progress = "\(sent + 1)/\(uploadCount)"
                let endpoint = try Endpoints.addProof(spaceId: id, proofType: draft.proofType, file: data)
                try await write(.proof, endpoint) { next, response in
                    guard response.id > 0 else { throw APIError(kind: .invalidResponse) }
                    next.proof = nil
                }
                attachments.removeValue(forKey: proof.id)
                sent += 1
            }
            for file in draft.photos {
                guard let data = attachments[file.id] else { throw ExploreFailure("현장 사진을 다시 선택해 주세요") }
                progress = "\(sent + 1)/\(uploadCount)"
                let endpoint = try Endpoints.addSpacePhotos(spaceId: id, photos: [data])
                try await write(.photo(file.id), endpoint) { next, photos in
                    let ids = photos.sorted { $0.sortOrder < $1.sortOrder }.map(\.id)
                    guard ids.allSatisfy({ $0 > 0 }), Set(ids).count == ids.count,
                          Set(next.baselinePhotoIDs).isSubset(of: Set(ids)), ids.count > next.baselinePhotoIDs.count else {
                        throw APIError(kind: .invalidResponse)
                    }
                    next.photos.removeAll { $0.id == file.id }
                    next.baselinePhotoIDs = ids
                    next.existingPhotoIDs = ids
                }
                attachments.removeValue(forKey: file.id)
                sent += 1
            }
            try workspace.file.remove()
            workspace.show("공간 정보를 저장했어요. 검수 상태는 내 공간에서 확인해 주세요")
            workspace.stack.removeAll()
            await workspace.load()
        } catch {
            self.error = draft.outcomeUnknown
                ? "이전 요청 결과를 확인하지 못했어요. 내 공간에서 등록·첨부 내역을 먼저 확인해 주세요"
                : ProviderRules.message(error)
            if draft.outcomeUnknown { await workspace.load() }
        }
    }

    private func sendFields() async throws {
        guard let request = draft.request(includeDates: true) else { throw ExploreFailure("공간 정보를 확인해 주세요") }
        guard let id = draft.spaceID else {
            try await write(.create, Endpoints.registerSpace(body: request)) { next, response in
                guard response.id > 0 else { throw APIError(kind: .invalidResponse) }
                next.spaceID = response.id
                next.baseline = request
            }
            return
        }
        guard draft.baseline != request else { return }
        let datesChanged = draft.baseline?.availableDates != request.availableDates
        var baselineWithoutDates = draft.baseline
        baselineWithoutDates?.availableDates = nil
        if let fields = draft.request(includeDates: false), baselineWithoutDates != fields {
            var body = request
            if !datesChanged { body.availableDates = nil }
            try await write(.fields, Endpoints.updateSpace(spaceId: id, body: body)) { next, response in
                guard response.id == id else { throw APIError(kind: .invalidResponse) }
                next.baseline = request
            }
        } else if datesChanged {
            try await write(.dates, Endpoints.changeAvailableDates(spaceId: id, body: AvailableDatesRequest(dates: request.availableDates ?? []))) { next, response in
                guard response.id == id else { throw APIError(kind: .invalidResponse) }
                next.baseline = request
            }
        }
    }

    private func editPhotos(_ id: Int64) async throws {
        for photoID in draft.baselinePhotoIDs where !draft.existingPhotoIDs.contains(photoID) {
            try await write(.removePhoto(photoID), Endpoints.deleteSpacePhoto(spaceId: id, photoId: photoID)) { next, _ in
                next.baselinePhotoIDs.removeAll { $0 == photoID }
            }
        }
        if draft.baselinePhotoIDs != draft.existingPhotoIDs {
            try await write(.order, Endpoints.reorderPhotos(spaceId: id, body: PhotoOrderRequest(photoIds: draft.existingPhotoIDs))) { next, response in
                guard response.sorted(by: { $0.sortOrder < $1.sortOrder }).map(\.id) == next.existingPhotoIDs else {
                    throw APIError(kind: .invalidResponse)
                }
                next.baselinePhotoIDs = next.existingPhotoIDs
            }
        }
    }

    private func write<T>(_ kind: ProviderDraft.Write, _ request: Endpoint<T>, apply: (inout ProviderDraft, T) throws -> Void) async throws {
        var pending = draft
        pending.pendingWrite = kind
        try workspace.file.save(pending)
        draft = pending
        let response: T
        do {
            try Task.checkCancellation()
            response = try await workspace.api.send(request)
            try Task.checkCancellation()
        } catch {
            if ProviderRules.refused(error), await workspace.api.client.snapshot == workspace.api.owner {
                pending.pendingWrite = nil
                try workspace.file.save(pending)
                draft = pending
            }
            throw error
        }
        try apply(&pending, response)
        pending.pendingWrite = nil
        try workspace.file.save(pending)
        draft = pending
    }

    func resolve(applied: Bool, createdID: Int64? = nil) async {
        guard !workspace.submitting, let pending = draft.pendingWrite else { return }
        workspace.submitting = true
        defer { workspace.submitting = false }
        var next = draft
        do {
            if applied {
                let id = pending == .create ? createdID : next.spaceID
                guard let id else { throw ExploreFailure("등록된 공간을 먼저 선택해 주세요") }
                let fresh = try await workspace.api.send(Endpoints.providerSpace(spaceId: id))
                try Task.checkCancellation()
                let server = ProviderDraft(fresh)
                if pending == .create, server.name.trimmed != next.name.trimmed || server.address.trimmed != next.address.trimmed {
                    throw ExploreFailure("등록하려던 공간과 이름 또는 주소가 달라요. 공간을 다시 선택해 주세요")
                }
                next.spaceID = id
                switch pending {
                case .create, .fields, .dates: next.baseline = server.baseline
                case .proof: next.proof = nil
                case .photo(let id): next.photos.removeAll { $0.id == id }
                case .removePhoto, .order: break
                }
                switch pending {
                case .create, .photo, .order:
                    next.existingPhotoIDs = server.existingPhotoIDs
                    next.baselinePhotoIDs = server.baselinePhotoIDs
                case .removePhoto:
                    next.baselinePhotoIDs = server.baselinePhotoIDs
                default: break
                }
                space = fresh
            }
            next.pendingWrite = nil
            try workspace.file.save(next)
            draft = next
            error = nil
            workspace.show("제출 상태를 확인했어요")
        } catch { self.error = ProviderRules.message(error) }
    }
}
