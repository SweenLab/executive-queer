# Architecture

## Boundaries

- **App/ and Views/**: three native interaction shells, shared task editors, capture and presentation. Mac and iPad use different split navigation and phone uses a tabbed stack.
- **Models/**: typed Plan results and local queued capture models.
- **Services/**: direct Streamable HTTP MCP client, Keychain, on-device dictation and incoming capture staging.
- **Stores/**: main-actor observable workspace state, local atomic snapshots, explicit submission and reconciliation.
- **Extensions/**: iOS/iPadOS home widget and share extension. Shortcuts use AppIntents.
- **Resources/**: target-specific app metadata, entitlements and original icon set.

MCP lifecycle uses initialize, initialized notification, tools/list discovery and tools/call with negotiated protocol version and session headers. JSON and finite SSE results are supported. Server tools are resolved by exact name or an unambiguous namespaced suffix. Plan returns typed success/error envelopes. The code expects the Plan v2 tool contract used by the SweenLab integration.

References:
- https://modelcontextprotocol.io/specification/2025-11-25/basic/transports
- https://modelcontextprotocol.io/specification/2025-11-25/basic/lifecycle

## AI boundary

ChatGPT Plus is not an app API. No unofficial session scraping or login-token reuse. The app prepares a copyable prompt and opens ChatGPT. ChatGPT with an authorized Plan connector can apply changes and, in an appropriate conversation, execute work. Refresh reads actual Plan changes. No fabricated execution progress.

A future optional independent worker would require its own model/API connection, permission scopes, execution and budget controls. Not included in this no-paid-API version.

## Synchronization

Plan is authoritative for submitted work. A local queue holds raw captures until explicitly submitted. A capture ID is embedded in the issue description so a failed/ambiguous request can be located before retry. Credentials never travel with staged captures or caches. Changing endpoints resets server IDs and makes queued captures drafts to prevent cross-instance writes. Editing tasks checks the server update timestamp immediately before saving; this is best-effort conflict detection, not server-side transactional locking.

## Branding

Dark charcoal/plum foundation, thin text, warm orange and pink accents inspired by the lesbian pride palette. The app icon is locally generated original geometric artwork. The widget has an explicit capture destination; it does not expose task data on the Home Screen.

## Release gates

No app preview or simulated task testing is part of the initial source delivery. Device deployment requires an Apple development team, provisioning and appropriate entitlement configuration. Signing credentials, App Store distribution, and live Plan API credentials must be supplied by the operator. Never commit them.
