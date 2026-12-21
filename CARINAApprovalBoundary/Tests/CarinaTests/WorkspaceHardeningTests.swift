import Foundation
import XCTest
@testable import Carina

final class WorkspaceHardeningTests: XCTestCase {
    func testAmbiguousSkillOwnershipIsRejected() {
        let a = WorkspaceDefinition(id: WorkspaceID("a"), displayName: "A",
                                    skillIDs: ["shared"], sourceIDs: ["one"])
        let b = WorkspaceDefinition(id: WorkspaceID("b"), displayName: "B",
                                    skillIDs: ["shared"], sourceIDs: ["two"])
        XCTAssertThrowsError(try WorkspaceRegistrySnapshot(id: "custom", definitions: [a, b])) {
            XCTAssertEqual($0 as? WorkspaceRegistryError, .duplicateSkillID)
        }
    }

    func testCrossWorkspaceErrorDoesNotRevealOwner() throws {
        XCTAssertThrowsError(try WorkspaceRouter().route(
            WorkspaceRouteRequest(workspaceID: "personal",
                                  skillID: "engineering.code-review",
                                  sourceID: "source.gmail")
        )) { error in
            // The supplied skill includes "engineering"; the owning workspace
            // must not be separately disclosed in the error payload.
            XCTAssertFalse(Mirror(reflecting: error).children.contains {
                Mirror(reflecting: $0.value).children.contains {
                    $0.label == "registeredWorkspaceID"
                }
            })
        }
    }

    func testRouteIsNotDecodable() {
        let type: Any.Type = WorkspaceRoute.self
        XCTAssertFalse(type is any Decodable.Type)
    }

    func testDuplicateWorkspaceIDIsRejectedWithoutTrap() {
        let a = WorkspaceCatalog.engineering
        let b = WorkspaceDefinition(id: a.id, displayName: "Other",
                                    skillIDs: ["other.skill"], sourceIDs: ["other.source"])
        XCTAssertThrowsError(try WorkspaceRegistrySnapshot(id: "custom", definitions: [a, b])) {
            XCTAssertEqual($0 as? WorkspaceRegistryError, .duplicateWorkspaceID)
        }
    }

    func testAmbiguousSourceOwnershipIsRejected() {
        let a = WorkspaceDefinition(id: WorkspaceID("a"), displayName: "A",
                                    skillIDs: ["one"], sourceIDs: ["shared"])
        let b = WorkspaceDefinition(id: WorkspaceID("b"), displayName: "B",
                                    skillIDs: ["two"], sourceIDs: ["shared"])
        XCTAssertThrowsError(try WorkspaceRegistrySnapshot(id: "custom", definitions: [a, b])) {
            XCTAssertEqual($0 as? WorkspaceRegistryError, .duplicateSourceID)
        }
    }

    func testNoncanonicalRegistryIdentifiersAreRejected() {
        for definition in [
            WorkspaceDefinition(id: WorkspaceID(" "), displayName: "A",
                                skillIDs: ["one"], sourceIDs: ["two"]),
            WorkspaceDefinition(id: WorkspaceID("a"), displayName: "A",
                                skillIDs: [" one"], sourceIDs: ["two"]),
            WorkspaceDefinition(id: WorkspaceID("a"), displayName: "A",
                                skillIDs: ["one"], sourceIDs: [""])
        ] {
            XCTAssertThrowsError(try WorkspaceRegistrySnapshot(id: "custom", definitions: [definition])) {
                XCTAssertEqual($0 as? WorkspaceRegistryError, .invalidIdentifier)
            }
        }
        XCTAssertThrowsError(try WorkspaceRegistrySnapshot(id: " custom", definitions: [])) {
            XCTAssertEqual($0 as? WorkspaceRegistryError, .invalidIdentifier)
        }
    }

    func testDistinctDefinitionsCanBeRouted() throws {
        let snapshot = try WorkspaceRegistrySnapshot(id: "custom", definitions: [
            WorkspaceCatalog.engineering, WorkspaceCatalog.apple
        ])
        let route = try WorkspaceRouter(snapshot: snapshot).route(
            WorkspaceRouteRequest(workspaceID: "apple", skillID: "apple.xcode-build",
                                  sourceID: "source.apple-docs")
        )
        XCTAssertEqual(route.workspaceID, WorkspaceID("apple"))
        XCTAssertEqual(route.registrySnapshotID, "custom")
    }

    func testCrossWorkspaceSourceErrorOmitsOwner() {
        XCTAssertThrowsError(try WorkspaceRouter().route(
            WorkspaceRouteRequest(workspaceID: "engineering", skillID: "engineering.code-review",
                                  sourceID: "source.gmail")
        )) {
            XCTAssertEqual($0 as? WorkspaceRoutingError,
                           .crossWorkspaceSource(sourceID: "source.gmail",
                                                 requestedWorkspaceID: "engineering"))
        }
    }

    func testEmptySnapshotNeverRoutes() throws {
        let snapshot = try WorkspaceRegistrySnapshot(id: "empty", definitions: [])
        XCTAssertThrowsError(try WorkspaceRouter(snapshot: snapshot).route(
            WorkspaceRouteRequest(workspaceID: "engineering", skillID: "engineering.code-review",
                                  sourceID: "source.github")
        )) {
            XCTAssertEqual($0 as? WorkspaceRoutingError, .unknownWorkspace("engineering"))
        }
    }

    func testConcurrentRoutingDoesNotAdmitRejectedRequests() async {
        let router = WorkspaceRouter()
        let valid = WorkspaceRouteRequest(workspaceID: "engineering", skillID: "engineering.code-review",
                                          sourceID: "source.github")
        let invalid = WorkspaceRouteRequest(workspaceID: "engineering", skillID: "engineering.code-review",
                                            sourceID: "source.gmail")
        let counts = await withTaskGroup(of: Int.self, returning: [Int].self) { group in
            for i in 0..<200 {
                group.addTask {
                    do {
                        let route = try router.route(i.isMultiple(of: 2) ? valid : invalid)
                        return i.isMultiple(of: 2) && route.workspaceID == WorkspaceID("engineering") ? 0 : 2
                    } catch {
                        return !i.isMultiple(of: 2) && (error as? WorkspaceRoutingError) ==
                            .crossWorkspaceSource(sourceID: "source.gmail", requestedWorkspaceID: "engineering") ? 1 : 2
                    }
                }
            }
            var counts = [0, 0, 0]
            for await result in group { counts[result] += 1 }
            return counts
        }
        XCTAssertEqual(counts, [100, 100, 0])
    }

}
