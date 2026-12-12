# ADR-005: Isolate context with a fail-closed workspace registry

## Context

CARINA context, sources, skills, and sessions are growing across
engineering, Apple-platform, and personal use. Without an isolation
layer, a request can combine a skill and a source that were never meant
to meet, and injected or mistaken input has no structural check before
it reaches the capability and approval boundary. Issue #16 (WS-001)
asks for workspaces as that isolation layer, without weakening the
existing boundary. No approved architecture document defining the
workspace catalogs exists in the repository yet.

## Decision

Add an immutable `WorkspaceRegistrySnapshot` and a fail-closed
`WorkspaceRouter` to `CARINAApprovalBoundary`, mirroring the existing
`CapabilityRegistrySnapshot` and `SofaCapabilityCatalog` patterns.
Definitions for Engineering, Apple, and Personal ship under snapshot
ID `carina-workspaces-v1` as PROPOSED catalogs pending owner approval.
The router accepts only a skill and source registered in the named
workspace, rejects unknown and empty identifiers, and rejects
cross-workspace attempts with distinct errors instead of rerouting.
Workspace and route types carry identifiers only: no execution
permission, approval, risk, or policy-override field exists to misuse.
The full contract is specified in `docs/WORKSPACE_ROUTING_SPEC.md`.

## Consequences

Routing becomes a structural isolation check that runs before, and
independently of, authorization. A successful route grants nothing;
the capability registry, ActionPlan locking, approval, replay
protection, idempotency, and verification remain authoritative, and
`ActionControlPlane` behavior is unchanged. Cross-workspace work is
impossible in v1, including legitimate cases, until a later
integration routes it through the existing policy engine under a new
ADR. Catalog changes require reviewed code and a new snapshot ID.
Acceptance criterion 3 of issue #16 stays open until the owner
approves the proposed catalogs, and `swift test --parallel` must pass
in `CARINAApprovalBoundary` before merge. This decision does not grant
action execution or waive owner security signoff.
