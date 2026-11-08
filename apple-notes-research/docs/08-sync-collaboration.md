# Sync and collaboration

Status: BLOCKED
Scope: account/device/collaborator test prerequisites are not established.
Target: Notes 4.13 (3146.141.6), macOS 26.6.2 (25G83).
Owner: coordinator. Finalized 2026-10-24.

F-SS-04/05 documents copies versus iCloud collaboration, sharing of newly added notes in a shared folder, and same-account/per-device enablement requirements. F-SS-06 distinguishes On My Mac. F-D3-02 adds participant-specific tag adoption and shared editing effects.

F-D4-02 documents that a sent copy of a viewed locked note can be viewed without its note password. This does not imply unencrypted transport, removal of the source lock or lack of recipient-device encryption. No copy, invitation or public link was sent.

No device configuration, network state, synchronization traffic, conflict outcome or latency was observed. CloudKit linkage cannot establish the sync engine or CRDT/OT. Apple's private server implementation remains unknown.

Next probes: EXP-07/08 after establishing isolated test devices/accounts and an explicitly designated collaborator. Start with ordinary edit/reconnect and controlled concurrent operations; record observed outcomes without claiming an algorithm from UI results. Do not sign out accounts or change system networking.

