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
public enum WorkspaceRegistryError: Error, Sendable, Equatable {
    case invalidIdentifier
    case duplicateWorkspaceID
    case duplicateSkillID
    case duplicateSourceID
}

public struct WorkspaceRegistrySnapshot: Sendable {
    public let id: String
    private let definitions: [WorkspaceID: WorkspaceDefinition]

    /// Only trusted, reviewed definitions may be supplied by a deployment.
    /// Invalid or ambiguous catalogs never produce a usable snapshot.
    public init(id: String, definitions: [WorkspaceDefinition]) throws {
        guard Self.isCanonical(id) else {
            throw WorkspaceRegistryError.invalidIdentifier
        }
        var indexed: [WorkspaceID: WorkspaceDefinition] = [:]
        var skills = Set<String>()
        var sources = Set<String>()
        for definition in definitions {
            guard Self.isCanonical(definition.id.rawValue),
                  definition.skillIDs.allSatisfy(Self.isCanonical),
                  definition.sourceIDs.allSatisfy(Self.isCanonical) else {
                throw WorkspaceRegistryError.invalidIdentifier
            }
            guard indexed[definition.id] == nil else {
                throw WorkspaceRegistryError.duplicateWorkspaceID
            }
            guard skills.isDisjoint(with: definition.skillIDs) else {
                throw WorkspaceRegistryError.duplicateSkillID
            }
            guard sources.isDisjoint(with: definition.sourceIDs) else {
                throw WorkspaceRegistryError.duplicateSourceID
            }
            indexed[definition.id] = definition
            skills.formUnion(definition.skillIDs)
            sources.formUnion(definition.sourceIDs)
        }
        self.id = id
        self.definitions = indexed
    }

    private static func isCanonical(_ value: String) -> Bool {
        !value.isEmpty && value == value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The built-in catalog must not trap or silently select another workspace
    /// if a future source change introduces invalid definitions.
    fileprivate static var denyAll: Self {
        Self(id: "", indexed: [:])
    }

    private init(id: String, indexed: [WorkspaceID: WorkspaceDefinition]) {
        self.id = id
        self.definitions = indexed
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
/// The skill and source catalogs below are owner-approved organizational
/// definitions only. They grant no source access or execution authority. See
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

    public static let snapshot: WorkspaceRegistrySnapshot =
        (try? WorkspaceRegistrySnapshot(id: snapshotID, definitions: all))
        ?? .denyAll
}
