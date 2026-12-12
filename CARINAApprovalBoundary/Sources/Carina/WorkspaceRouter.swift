import Foundation

/// A request to route one skill and one source inside one workspace.
///
/// All three identifiers are untrusted input until the router validates
/// them against an immutable registry snapshot.
public struct WorkspaceRouteRequest: Codable, Sendable, Equatable {
    public let workspaceID: String
    public let skillID: String
    public let sourceID: String

    public init(workspaceID: String, skillID: String, sourceID: String) {
        self.workspaceID = workspaceID
        self.skillID = skillID
        self.sourceID = sourceID
    }
}

/// A successfully routed workspace request.
///
/// The result carries identifiers only. It grants no execution
/// permission, contains no approval, and cannot convert a `DENY` or
/// `APPROVAL_REQUIRED` outcome into `ALLOW`. Any subsequent action must
/// still pass the existing capability and approval boundary.
public struct WorkspaceRoute: Codable, Sendable, Equatable {
    public let registrySnapshotID: String
    public let workspaceID: WorkspaceID
    public let skillID: String
    public let sourceID: String

    public init(
        registrySnapshotID: String,
        workspaceID: WorkspaceID,
        skillID: String,
        sourceID: String
    ) {
        self.registrySnapshotID = registrySnapshotID
        self.workspaceID = workspaceID
        self.skillID = skillID
        self.sourceID = sourceID
    }
}

/// Fail-closed workspace routing errors.
///
/// Cross-workspace attempts are reported distinctly from unknown
/// identifiers, but both are rejected. The router never reroutes a
/// request into the workspace that registered the skill or source.
public enum WorkspaceRoutingError: Error, Sendable, Equatable {
    case emptyIdentifier(field: String)
    case unknownWorkspace(String)
    case unregisteredSkill(workspaceID: String, skillID: String)
    case unregisteredSource(workspaceID: String, sourceID: String)
    case crossWorkspaceSkill(
        skillID: String,
        registeredWorkspaceID: String,
        requestedWorkspaceID: String
    )
    case crossWorkspaceSource(
        sourceID: String,
        registeredWorkspaceID: String,
        requestedWorkspaceID: String
    )
}

/// Routes requests only to skills and sources registered in the named
/// workspace.
///
/// Routing is an isolation check, not an authorization decision. A
/// successful route means only that the identifiers belong together in
/// the snapshot; it does not authorize execution.
public struct WorkspaceRouter: Sendable {
    private let snapshot: WorkspaceRegistrySnapshot

    public init(snapshot: WorkspaceRegistrySnapshot = WorkspaceCatalog.snapshot) {
        self.snapshot = snapshot
    }

    public func route(_ request: WorkspaceRouteRequest) throws -> WorkspaceRoute {
        let workspaceID = request.workspaceID
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let skillID = request.skillID
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let sourceID = request.sourceID
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !workspaceID.isEmpty else {
            throw WorkspaceRoutingError.emptyIdentifier(field: "workspaceID")
        }
        guard !skillID.isEmpty else {
            throw WorkspaceRoutingError.emptyIdentifier(field: "skillID")
        }
        guard !sourceID.isEmpty else {
            throw WorkspaceRoutingError.emptyIdentifier(field: "sourceID")
        }

        guard let workspace = snapshot.workspace(id: workspaceID) else {
            throw WorkspaceRoutingError.unknownWorkspace(workspaceID)
        }

        guard workspace.skillIDs.contains(skillID) else {
            if let owner = snapshot.workspace(containingSkill: skillID) {
                throw WorkspaceRoutingError.crossWorkspaceSkill(
                    skillID: skillID,
                    registeredWorkspaceID: owner.id.rawValue,
                    requestedWorkspaceID: workspaceID
                )
            }
            throw WorkspaceRoutingError.unregisteredSkill(
                workspaceID: workspaceID,
                skillID: skillID
            )
        }

        guard workspace.sourceIDs.contains(sourceID) else {
            if let owner = snapshot.workspace(containingSource: sourceID) {
                throw WorkspaceRoutingError.crossWorkspaceSource(
                    sourceID: sourceID,
                    registeredWorkspaceID: owner.id.rawValue,
                    requestedWorkspaceID: workspaceID
                )
            }
            throw WorkspaceRoutingError.unregisteredSource(
                workspaceID: workspaceID,
                sourceID: sourceID
            )
        }

        return WorkspaceRoute(
            registrySnapshotID: snapshot.id,
            workspaceID: workspace.id,
            skillID: skillID,
            sourceID: sourceID
        )
    }
}
