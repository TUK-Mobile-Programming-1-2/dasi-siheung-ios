import SwiftUI

struct AuthFlowView: View {
    private enum Route: Hashable {
        case role
        case changeRole
        case signup
        case document(LegalDocument)
    }

    private let roleStore: any RoleStoring
    private let savedRole: AccountRole?
    private let sessionExpired: Bool
    private let accountWithdrawn: Bool

    @State private var path: [Route] = []
    @State private var confirmedRole: AccountRole?
    @State private var emailLoginModel: EmailLoginModel
    @State private var roleSelectionModel: RoleSelectionModel
    @State private var changeRoleModel: RoleSelectionModel
    @State private var signupModel: SignupModel

    init(
        authService: (any AuthServicing)? = nil,
        roleStore: any RoleStoring = InMemoryRoleStore(),
        savedRole: AccountRole? = nil,
        sessionExpired: Bool = false,
        accountWithdrawn: Bool = false,
        onAuthenticated: ((AccountRole) -> Void)? = nil
    ) {
        let resolvedAuthService: any AuthServicing = authService ?? {
            #if DEBUG
            return MockAuthService()
            #else
            return LiveAuthService()
            #endif
        }()
        self.roleStore = roleStore
        self.savedRole = savedRole
        self.sessionExpired = sessionExpired
        self.accountWithdrawn = accountWithdrawn
        _emailLoginModel = State(
            initialValue: EmailLoginModel(
                authService: resolvedAuthService,
                onAuthenticated: onAuthenticated
            )
        )
        _roleSelectionModel = State(
            initialValue: RoleSelectionModel(roleStore: roleStore)
        )
        _changeRoleModel = State(
            initialValue: RoleSelectionModel(roleStore: roleStore, initialRole: savedRole)
        )
        _signupModel = State(
            initialValue: SignupModel(authService: resolvedAuthService)
        )
    }

    var body: some View {
        NavigationStack(path: $path) {
            EmailLoginView(
                model: emailLoginModel,
                sessionExpired: sessionExpired,
                accountWithdrawn: accountWithdrawn,
                onSignup: openRoleSelection,
                onOpenPrivacy: { pushDocument(.privacy) },
                onOpenTerms: { pushDocument(.terms) }
            )
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                destinationView(for: route)
            }
        }
    }

    @ViewBuilder
    private func destinationView(for route: Route) -> some View {
        switch route {
        case .role:
            RoleSelectionView(
                model: roleSelectionModel,
                onBack: {
                    if path.last == .role {
                        path.removeLast()
                    }
                },
                onConfirmed: { role in
                    confirmedRole = role
                    signupModel.reset()
                    var nextPath = path
                    if nextPath.last == .role {
                        nextPath[nextPath.count - 1] = .signup
                    } else if !nextPath.contains(.signup) {
                        nextPath.append(.signup)
                    }
                    path = nextPath
                }
            )

        case .changeRole:
            RoleSelectionView(
                model: changeRoleModel,
                onBack: {
                    if path.last == .changeRole {
                        path.removeLast()
                    }
                },
                onConfirmed: { role in
                    confirmedRole = role
                    if path.last == .changeRole {
                        path.removeLast()
                    }
                }
            )

        case .signup:
            if let role = resolvedSignupRole(confirmed: confirmedRole, saved: savedRole) {
                SignupContainerView(
                    model: signupModel,
                    role: role,
                    onChangeRole: openChangeRole,
                    onExit: returnToEmailLoginRoot,
                    onFinished: returnToEmailLoginRoot,
                    onViewTerm: { term in
                        if let doc = term.legalDocument {
                            pushDocument(doc)
                        }
                    },
                    onOpenPrivacy: { pushDocument(.privacy) },
                    onOpenTerms: { pushDocument(.terms) }
                )
            } else {
                Color.clear
                    .background(DsColor.bg.ignoresSafeArea())
                    .task {
                        roleSelectionModel = RoleSelectionModel(roleStore: roleStore)
                        var nextPath = path
                        if nextPath.last == .signup {
                            nextPath[nextPath.count - 1] = .role
                        } else if !nextPath.contains(.role) {
                            nextPath.append(.role)
                        }
                        path = nextPath
                    }
            }

        case .document(let document):
            LegalDocumentView(
                document: document,
                externalURL: LegalConfig.url(for: document.authRouteKey),
                onBack: {
                    if case .document = path.last {
                        path.removeLast()
                    }
                }
            )
        }
    }

    private func openRoleSelection() {
        guard path.last != .role else { return }
        roleSelectionModel = RoleSelectionModel(roleStore: roleStore)
        path.append(.role)
    }

    private func openChangeRole() {
        guard path.last != .changeRole else { return }
        let currentRole = resolvedSignupRole(confirmed: confirmedRole, saved: savedRole)
        changeRoleModel = RoleSelectionModel(roleStore: roleStore, initialRole: currentRole)
        path.append(.changeRole)
    }

    private func returnToEmailLoginRoot() {
        path.removeAll()
        signupModel.reset()
    }

    private func pushDocument(_ document: LegalDocument) {
        let route = Route.document(document)
        guard path.last != route else { return }
        path.append(route)
    }
}

private extension LegalDocument {
    var authRouteKey: String {
        switch self {
        case .terms: return "terms"
        case .privacy: return "privacy"
        case .location: return "location"
        }
    }
}
