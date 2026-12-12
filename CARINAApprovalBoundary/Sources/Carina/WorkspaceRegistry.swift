import Foundation

/// A stable identifier for a CARINA workspace.
///
/// A workspace is an organizational and context-isolation construct only.
/// It is not an authority source and carries no execution permission.
public struct WorkspaceID: Codable, Sendable, Equatable, Hashable {
    public let rawValue: String

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }
}

/// A reviewed workspace definition compiled into a registry snapshot.
///
/// The definition contains identifiers only: the skills and sources that
/// may be routed inside this workspace. It intentionally has no execution
/// permission, approval, risk, or policy-override field. The existing
/// capability registry, ActionPlan locking, approval, replay protection,
/// idempotency, and verification remain authoritative.
public struct WorkspaceDefinition: Codable, Sendable, Equatable {
    public let id: WorkspaceID
    public let displayName: String
    public let skillIDs: Set<String>
    public let sourceIDs: Set<String>

    public init(
        id: WorkspaceID,
        displayName: String,
        skillIDs: Set<String>,
        sourceIDs: Set<String>
    ) {
        self.id = id
        self.displayName = displayName
        self.skillIDs = skillIDs
        self.sourceIDs = sourceIDs
    }
}

/// An immutable workspace registry snapshot.
///
/// Lookup is workspace-ID specific. Unknown identifiers resolve to `nil`
/// so callers fail closed instead of falling back to another workspace.
public struct WorkspaceRegistrySnapshot: Sendable {
    public let id: String
    private let definitions: [WorkspaceID: WorkspaceDefinition]

    public init(id: String, definitions: [WorkspaceDefinition]) {
        self.id = id
        self.definitions = Dictionary(
            uniqueKeysWithValues: definitions.map { ($0.id, $0) }
        )
    }

    public var allWorkspaces: [WorkspaceDefinition] {
        definitions.values.sorted { $0.id.rawValue < $1.id.rawValue }
    }

    public func workspace(id: WorkspaceID) -> WorkspaceDefinition? {
        definitions[id]
    }

    public func workspace(id rawValue: String) -> WorkspaceDefinition? {
        definitions[WorkspaceID(rawValue)]
    }

    /// Returns the workspace that registered `skillID`, if any.
    ///
    /// The router uses this only to distinguish a cross-workspace attempt
    /// from a wholly unknown skill. It never reroutes to that workspace.
    func workspace(containingSkill skillID: String) -> WorkspaceDefinition? {
        allWorkspaces.first { $0.skillIDs.contains(skillID) }
    }

    /// Returns the workspace that registered `sourceID`, if any.
    ///
    /// The router uses this only to distinguish a cross-workspace attempt
    /// from a wholly unknown source. It never reroutes to that workspace.
    func workspace(containingSource sourceID: String) -> WorkspaceDefinition? {
        allWorkspaces.first { $0.sourceIDs.contains(sourceID) }
    }
}

/// The v1 workspace catalog.
///
/// The skill and source catalogs below are PROPOSED first-cut values
/// pending owner approval. No approved architecture document defining
/// these catalogs exists in the repository yet. See
/// `docs/WORKSPACE_ROUTING_SPEC.md`.
public enum WorkspaceCatalog {
    public static let snapshotID = "carina-workspaces-v1"

    public static let engineering = WorkspaceDefinition(
        id: WorkspaceID("engineering"),
        displayName: "Engineering",
        skillIDs: [
            "engineering.code-review",
            "engineering.repo-search",
            "engineering.build-test-report",
        ],
        sourceIDs: [
            "source.github",
            "source.local-repos",
        ]
    )

    public static let apple = WorkspaceDefinition(
        id: WorkspaceID("apple"),
        displayName: "Apple",
        skillIDs: [
            "apple.xcode-build",
            "apple.simulator",
            "apple.device-validation",
        ],
        sourceIDs: [
            "source.apple-docs",
            "source.xcode-projects",
        ]
    )

    public static let personal = WorkspaceDefinition(
        id: WorkspaceID("personal"),
        displayName: "Personal",
        skillIDs: [
            "personal.email-triage",
            "personal.calendar",
            "personal.job-search",
        ],
        sourceIDs: [
            "source.gmail",
            "source.calendar",
        ]
    )

    public static let all: [WorkspaceDefinition] = [engineering, apple, personal]

    public static var snapshot: WorkspaceRegistrySnapshot {
        WorkspaceRegistrySnapshot(id: snapshotID, definitions: all)
    }
}
