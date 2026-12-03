import Foundation
import Observation

@MainActor @Observable
final class ProviderRequestReviewModel {
    let workspace: ProviderModel
    let id: Int64
    var request: ApplicationDTO?
    var related: [ApplicationSummaryDTO] = []
    var blocked = false
    var checksReady = false
    var requestIsCurrent = false
    var error: String?
    var actionError: String?
    private var generation = 0

    init(workspace: ProviderModel, id: Int64) {
        self.workspace = workspace
        self.id = id
    }

    func load() async {
        generation += 1
        let ticket = generation
        checksReady = false
        requestIsCurrent = false
        error = nil
        do {
            let target = try await workspace.api.send(Endpoints.application(id: id))
            try Task.checkCancellation()
            guard ticket == generation else { return }
            request = target
            requestIsCurrent = true
            guard target.providerStatus(today: workspace.today()) == .pending else { return }
            guard let spaceID = target.space?.id, let applicant = target.applicant?.id else {
                error = "공간 또는 신청자 정보를 확인할 수 없어요"
                return
            }
            let api = workspace.api
            async let others = api.all(id: \ApplicationSummaryDTO.id) {
                Endpoints.providerApplications(spaceId: spaceID, page: $0, size: $1)
            }
            async let blocks = api.all(id: \BlockedMemberDTO.id) { Endpoints.blocks(page: $0, size: $1) }
            let (fresh, blockedList) = try await (others, blocks)
            try Task.checkCancellation()
            guard ticket == generation else { return }
            related = fresh
            blocked = blockedList.contains { $0.id == applicant }
            checksReady = true
        } catch {
            if !Task.isCancelled, ticket == generation { self.error = ProviderRules.message(error) }
        }
    }

    func decide(_ endpoint: Endpoint<ApplicationDTO>, message: String) async {
        guard !workspace.submitting, requestIsCurrent, request?.providerStatus(today: workspace.today()) == .pending else { return }
        requestIsCurrent = false
        generation += 1
        workspace.invalidate()
        workspace.submitting = true
        actionError = nil
        defer { workspace.submitting = false }
        do {
            request = try await workspace.api.send(endpoint)
            workspace.show(message)
        } catch {
            actionError = ProviderRules.message(error, mutation: true)
        }
        await load()
        await workspace.load()
    }

    func openChat() async {
        guard !workspace.submitting, let request else { return }
        if let id = request.conversationId, id > 0 {
            workspace.push(.chat(id))
            return
        }
        workspace.submitting = true
        do {
            let room = try await workspace.api.send(Endpoints.openApplicationConversation(id: id))
            self.request?.conversationId = room.id
            workspace.submitting = false
            workspace.push(.chat(room.id))
        } catch {
            actionError = ProviderRules.message(error, mutation: true)
            workspace.submitting = false
            await load()
        }
    }
}
