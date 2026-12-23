<p align="center"><img src="docs/branding/executive-queer-icon.png" alt="Executive Queer" width="120"></p>

# Executive Queer
**Executive function. Queer edition.**

A native Apple idea inbox, project workspace and ChatGPT handoff companion for [It's a Plan](https://github.com/croffasia/itsaplan). Capture the thought, organize it, and work on it with your existing ChatGPT account. Keep Plan as the source of truth.

## Three native experiences

- **iPhone:** quick text/voice capture, inbox, tab navigation and task details.
- **iPadOS:** native split-view workspace, list/board, drag and drop, side-by-side task details in regular width, compact presentation in multitasking.
- **macOS:** native sidebar, resizable inspector, menu commands, dedicated Settings, quick capture window and menu bar capture.

Shared data and behavior; independent layouts. Dark plum, orange and pink are intentional.

## Functionality

- Offline capture inbox; drafts are persisted locally before submission.
- Discover projects and statuses from your Plan server. Create tasks, update status, edit descriptions/priority, add subtasks and checklists, post comments, attach text documents, read Plan activity.
- Sync cached Plan tasks on reconnect and active-app refresh. Check uncertain submissions against unique capture references instead of blindly retrying.
- On-device speech recognition where supported, text-file import, Quick Capture Shortcuts, iPhone/iPad widget and share extension.
- Organize, Collaborate, Execute: prepare an explicit ChatGPT task handoff with the Plan work item identifier. Copy or share the prompt, open ChatGPT and submit it yourself. ChatGPT can work via your existing Plan MCP integration; changes are read back from Plan.

**No OpenAI API key or paid AI worker required.** Executive Queer does not directly invoke your ChatGPT subscription, automatically submit prompts, view conversations, or run autonomous jobs. Any execution occurs inside ChatGPT with its available tools, permission controls and session capabilities.

## Install from source

1. Install full Xcode and open the checked-in `ExecutiveQueer.xcodeproj`.
2. Select the `ExecutiveQueer-macOS` or `ExecutiveQueer-iOS` scheme. The iOS scheme also builds the quick capture widget and sharing extension. iOS/iPadOS 17+ and macOS 14+ targets are configured.
3. In Signing & Capabilities, select your Apple development team for the app and extensions. If building under a different bundle ID, configure a matching App Group for the iOS app and share extension and update `CaptureStaging.group`.
4. Build and run on your Apple device. Native device installation requires appropriate Apple signing and provisioning. The optional GitHub build workflow compiles unsigned release-configuration archives on demand, not installable signed iOS packages.

For Mac from Xcode's command-line environment:

```bash
./script/build_and_run.sh
```

## Connect your Plan server

1. In your It's a Plan team settings, enable MCP access for the projects you want. Create an API key with only the necessary scopes.
2. Copy your HTTPS MCP endpoint, typically ending in `/api/mcp`.
3. Open Executive Queer Settings, paste the endpoint and API key, then **Connect to Plan**. Projects and work items are discovered rather than hardcoded.
4. For remote access, use your existing private VPN/tailnet and trusted HTTPS endpoint. No public exposure or additional Executive Queer server is required.

On your device, capture a thought before connecting if needed. Once projects load, open the inbox draft, choose its project and list, and send. Or copy an organization prompt and use ChatGPT with Plan connected. Do not submit the same capture both ways.

## Using the AI workflows

In AI Workspace, select Organize, Collaborate or Execute, choose an existing task if relevant, and describe your request. Review the generated prompt and copy it into ChatGPT. The app records the handoff locally; it does not claim the work is underway until ChatGPT actually performs it. Ask ChatGPT to save its results to your Plan issue, then refresh the app.

## Privacy and safety

- Your Plan API key lives in the device Keychain; no credential is included in source.
- Direct Plan MCP requests use HTTPS; redirects are disallowed to avoid forwarding authorization to another host.
- Captures and cached tasks are local to your device. Plan syncs submitted work across devices; unsent drafts remain on the original device.
- Share extension data stays in the configured App Group container until imported by the app.
- No telemetry, third-party tracking, or automatic LLM data forwarding.
- Local draft deletion does not delete remote tasks. Destructive operations are not exposed casually.
- Offline writes are restricted to capture drafts. Task edits require a live Plan connection. Uncertain deliveries must be reconciled before retry.
- Large projects currently load up to 500 work items per project per refresh. Use Plan/ChatGPT to access items outside that range.

See [Architecture](docs/architecture.md) and [Build and signing](docs/build.md).

## Status

Initial implementation source. Native platform build/signing and live installation depend on Xcode, Apple signing, and the configured Plan instance. The project does not ship a preconfigured credential or claim unverified integrations have been tested.

MIT © SweenLab
