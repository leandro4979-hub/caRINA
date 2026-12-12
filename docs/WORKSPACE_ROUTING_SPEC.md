# Workspace Routing Specification

## Status

Draft for WS-001 (issue #16). The workspace catalogs in this document
are PROPOSED first-cut values pending owner approval. No approved
architecture document defining these catalogs exists in the repository
yet, so acceptance criterion 3 of issue #16 remains open until the
owner approves or replaces them.

## Purpose

CARINA Workspaces are an isolation layer for context, sources, skills,
and sessions. A workspace groups the skills and sources that may be
routed together so that, for example, a personal source cannot be
combined with an engineering skill by accident or by injected input.

## Model

- `WorkspaceID` is a stable string identifier for one workspace.
- `WorkspaceDefinition` contains an ID, a display name, the registered
  skill IDs, and the registered source IDs. Identifiers only.
- `WorkspaceRegistrySnapshot` is an immutable, workspace-ID-specific
  lookup compiled from reviewed definitions, mirroring
  `CapabilityRegistrySnapshot`. Unknown IDs resolve to `nil`.
- `WorkspaceCatalog` holds the v1 definitions under snapshot ID
  `carina-workspaces-v1`, mirroring `SofaCapabilityCatalog`.
- `WorkspaceRouter` validates one workspace, skill, and source triple
  against a snapshot and returns a `WorkspaceRoute` carrying
  identifiers only, or throws a `WorkspaceRoutingError`.

## Routing rules

1. Empty or whitespace-only identifiers are rejected.
2. An unknown workspace is rejected. There is no default workspace and
   no fallback to another workspace.
3. A skill that is not registered in the named workspace is rejected.
4. A source that is not registered in the named workspace is rejected.
5. A skill or source registered in a different workspace is a
   cross-workspace attempt and is rejected with a distinct error. The
   router never reroutes the request into the owning workspace.
6. A successful route proves only that the identifiers belong together
   in the snapshot. It authorizes nothing.

## Proposed catalogs

These catalogs are PROPOSED pending owner approval.

### Engineering

- Skills: `engineering.code-review`, `engineering.repo-search`,
  `engineering.build-test-report`.
- Sources: `source.github`, `source.local-repos`.

### Apple

- Skills: `apple.xcode-build`, `apple.simulator`,
  `apple.device-validation`.
- Sources: `source.apple-docs`, `source.xcode-projects`.

### Personal

- Skills: `personal.email-triage`, `personal.calendar`,
  `personal.job-search`.
- Sources: `source.gmail`, `source.calendar`.

## Security requirements

- A workspace is an organizational and context-isolation construct,
  not an authority source.
- No workspace, skill, source, session, or external input may convert
  `DENY` or `APPROVAL_REQUIRED` into `ALLOW`.
- Workspace types must contain no execution permission, approval,
  risk, or policy-override field. This is enforced by construction and
  covered by a reflection test over the stored properties.
- Workspace routing must remain incapable of granting execution
  permission. The existing capability registry, ActionPlan locking,
  approval, replay protection, idempotency, and verification remain
  authoritative and unchanged.
- Cross-workspace routing is rejected in v1 so it cannot bypass CARINA
  policy. A later integration may allow it only through the existing
  policy engine, under a new ADR.
- Registry snapshots are immutable after construction. Changing a
  catalog means publishing a new snapshot ID through reviewed code,
  never mutating a live snapshot from runtime or model output.
- Routing errors must not leak contents of other workspaces beyond the
  registered identifier the caller already supplied.

## Verification

Automated tests live in
`CARINAApprovalBoundary/Tests/CarinaTests/WorkspaceRegistryTests.swift`
and cover registry lookup, positive routing for each workspace,
unknown workspace, skill, and source rejection, cross-workspace skill
and source rejection, empty identifiers, and the identifiers-only
shape of the workspace types.

Run before merge, from the package directory:

```sh
cd CARINAApprovalBoundary && swift test --parallel
```

## Out of scope for v1

- Session persistence or session-to-workspace binding.
- Cross-workspace routing of any kind.
- Runtime registration of workspaces, skills, or sources.
- Any change to `ActionControlPlane` behavior.
