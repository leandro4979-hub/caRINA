# Workspace Routing Specification

## Status

WS-001 (issue #16). The owner approved the Engineering, Apple, and
Personal organizational catalogs on 2026-12-14. This approval grants
no source access, execution permission, or policy override.
The hardened implementation remains staged pending review and merge authorization.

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

## Registry validation

Construction throws on duplicate workspace IDs, skills or sources owned
by multiple workspaces, and empty or whitespace-padded registry identifiers.
Workspace IDs remain stable strings, not UUIDs. Skill and source identifiers
are separate namespaces. An invalid built-in catalog fails closed to an
empty snapshot; it cannot route any request. Custom snapshots are trusted
deployment inputs, not runtime or model-controlled registration.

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
   in the snapshot. It authorizes nothing. Only the router constructs route
   values; they are encodable for evidence but cannot be decoded. External
   requests must be routed again against the trusted snapshot.
7. Cross-workspace errors report the requested workspace and supplied
   identifier, not the owning workspace. They still distinguish cross-workspace
   from unknown identifiers; that limited membership signal is intentional.
8. Request identifiers are trimmed at the edges before lookup; registry
   identifiers must already be canonical with no edge whitespace.

## Approved organizational catalogs

These definitions establish membership only; they confer no authority.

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
shape of the workspace types. `WorkspaceHardeningTests.swift` additionally
covers duplicate definitions, ambiguous ownership, malformed registry
identifiers, empty snapshots, route decoding restrictions, reduced error
metadata, and 200 concurrent valid/invalid routing requests. This verifies
router behavior only, not production execution or side effects.

Run before merge, from the package directory:

```sh
cd CARINAApprovalBoundary && swift test --parallel
```

## Out of scope for v1

- Session persistence or session-to-workspace binding.
- Cross-workspace routing of any kind.
- Runtime registration of workspaces, skills, or sources.
- Any change to `ActionControlPlane` behavior.
- Mandatory production router invocation, trusted session binding, and
  workspace-scoped durable replay/recovery; these require a separately
  approved WS-002 design.
