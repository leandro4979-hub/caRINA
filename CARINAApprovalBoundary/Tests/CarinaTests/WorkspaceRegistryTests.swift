import Foundation
import XCTest
@testable import Carina

final class WorkspaceRegistryTests: XCTestCase {
    private let snapshot = WorkspaceCatalog.snapshot
    private let router = WorkspaceRouter()

    // MARK: - Registry lookup (acceptance criterion 1)

    func testCatalogContainsEngineeringAppleAndPersonal() {
        XCTAssertEqual(WorkspaceCatalog.snapshotID, "carina-workspaces-v1")
        XCTAssertEqual(snapshot.id, WorkspaceCatalog.snapshotID)
        XCTAssertEqual(
            snapshot.allWorkspaces.map(\.id.rawValue),
            ["apple", "engineering", "personal"]
        )
    }

    func testEachWorkspaceResolvesByID() {
        XCTAssertEqual(
            snapshot.workspace(id: "engineering")?.displayName,
            "Engineering"
        )
        XCTAssertEqual(snapshot.workspace(id: "apple")?.displayName, "Apple")
        XCTAssertEqual(
            snapshot.workspace(id: "personal")?.displayName,
            "Personal"
        )
        XCTAssertEqual(
            snapshot.workspace(id: WorkspaceID("engineering")),
            WorkspaceCatalog.engineering
        )
    }

    func testUnknownWorkspaceLookupFailsClosed() {
        XCTAssertNil(snapshot.workspace(id: "unknown"))
        XCTAssertNil(snapshot.workspace(id: ""))
        XCTAssertNil(snapshot.workspace(id: "Engineering"))
    }

    // MARK: - Positive routing

    func testRegisteredSkillAndSourceRouteInEachWorkspace() throws {
        let engineering = try router.route(
            WorkspaceRouteRequest(
                workspaceID: "engineering",
                skillID: "engineering.code-review",
                sourceID: "source.github"
            )
        )
        XCTAssertEqual(engineering.registrySnapshotID, "carina-workspaces-v1")
        XCTAssertEqual(engineering.workspaceID, WorkspaceID("engineering"))
        XCTAssertEqual(engineering.skillID, "engineering.code-review")
        XCTAssertEqual(engineering.sourceID, "source.github")

        let apple = try router.route(
            WorkspaceRouteRequest(
                workspaceID: "apple",
                skillID: "apple.device-validation",
                sourceID: "source.xcode-projects"
            )
        )
        XCTAssertEqual(apple.workspaceID, WorkspaceID("apple"))

        let personal = try router.route(
            WorkspaceRouteRequest(
                workspaceID: "personal",
                skillID: "personal.email-triage",
                sourceID: "source.gmail"
            )
        )
        XCTAssertEqual(personal.workspaceID, WorkspaceID("personal"))
    }

    // MARK: - Fail-closed routing (acceptance criteria 2 and 4)

    func testUnknownWorkspaceIsRejected() {
        XCTAssertThrowsError(
            try router.route(
                WorkspaceRouteRequest(
                    workspaceID: "unknown",
                    skillID: "engineering.code-review",
                    sourceID: "source.github"
                )
            )
        ) { error in
            XCTAssertEqual(
                error as? WorkspaceRoutingError,
                .unknownWorkspace("unknown")
            )
        }
    }

    func testUnknownSkillIsRejected() {
        XCTAssertThrowsError(
            try router.route(
                WorkspaceRouteRequest(
                    workspaceID: "engineering",
                    skillID: "engineering.unknown",
                    sourceID: "source.github"
                )
            )
        ) { error in
            XCTAssertEqual(
                error as? WorkspaceRoutingError,
                .unregisteredSkill(
                    workspaceID: "engineering",
                    skillID: "engineering.unknown"
                )
            )
        }
    }

    func testUnknownSourceIsRejected() {
        XCTAssertThrowsError(
            try router.route(
                WorkspaceRouteRequest(
                    workspaceID: "engineering",
                    skillID: "engineering.code-review",
                    sourceID: "source.unknown"
                )
            )
        ) { error in
            XCTAssertEqual(
                error as? WorkspaceRoutingError,
                .unregisteredSource(
                    workspaceID: "engineering",
                    sourceID: "source.unknown"
                )
            )
        }
    }

    func testCrossWorkspaceSkillIsRejected() {
        XCTAssertThrowsError(
            try router.route(
                WorkspaceRouteRequest(
                    workspaceID: "personal",
                    skillID: "engineering.code-review",
                    sourceID: "source.gmail"
                )
            )
        ) { error in
            XCTAssertEqual(
                error as? WorkspaceRoutingError,
                .crossWorkspaceSkill(
                    skillID: "engineering.code-review",
                    registeredWorkspaceID: "engineering",
                    requestedWorkspaceID: "personal"
                )
            )
        }
    }

    func testCrossWorkspaceSourceIsRejected() {
        XCTAssertThrowsError(
            try router.route(
                WorkspaceRouteRequest(
                    workspaceID: "engineering",
                    skillID: "engineering.code-review",
                    sourceID: "source.gmail"
                )
            )
        ) { error in
            XCTAssertEqual(
                error as? WorkspaceRoutingError,
                .crossWorkspaceSource(
                    sourceID: "source.gmail",
                    registeredWorkspaceID: "personal",
                    requestedWorkspaceID: "engineering"
                )
            )
        }
    }

    func testEmptyIdentifiersAreRejected() {
        XCTAssertThrowsError(
            try router.route(
                WorkspaceRouteRequest(
                    workspaceID: " ",
                    skillID: "engineering.code-review",
                    sourceID: "source.github"
                )
            )
        ) { error in
            XCTAssertEqual(
                error as? WorkspaceRoutingError,
                .emptyIdentifier(field: "workspaceID")
            )
        }

        XCTAssertThrowsError(
            try router.route(
                WorkspaceRouteRequest(
                    workspaceID: "engineering",
                    skillID: "",
                    sourceID: "source.github"
                )
            )
        ) { error in
            XCTAssertEqual(
                error as? WorkspaceRoutingError,
                .emptyIdentifier(field: "skillID")
            )
        }

        XCTAssertThrowsError(
            try router.route(
                WorkspaceRouteRequest(
                    workspaceID: "engineering",
                    skillID: "engineering.code-review",
                    sourceID: "\n"
                )
            )
        ) { error in
            XCTAssertEqual(
                error as? WorkspaceRoutingError,
                .emptyIdentifier(field: "sourceID")
            )
        }
    }

    // MARK: - No permission surface (acceptance criterion 5)

    func testWorkspaceTypesExposeIdentifiersOnly() throws {
        let definitionLabels = Set(
            Mirror(reflecting: WorkspaceCatalog.engineering)
                .children.compactMap(\.label)
        )
        XCTAssertEqual(
            definitionLabels,
            ["id", "displayName", "skillIDs", "sourceIDs"]
        )

        let route = try router.route(
            WorkspaceRouteRequest(
                workspaceID: "engineering",
                skillID: "engineering.repo-search",
                sourceID: "source.local-repos"
            )
        )
        let routeLabels = Set(
            Mirror(reflecting: route).children.compactMap(\.label)
        )
        XCTAssertEqual(
            routeLabels,
            ["registrySnapshotID", "workspaceID", "skillID", "sourceID"]
        )
    }
}
