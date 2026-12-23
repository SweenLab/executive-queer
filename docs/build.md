# Build and signing

The checked-in Xcode project contains four targets:

| Scheme/target | Purpose |
|---|---|
| ExecutiveQueer-macOS | Native desktop application |
| ExecutiveQueer-iOS | Native iPhone/iPad application |
| CaptureWidget | Quick capture Home Screen widget |
| ShareCapture | Capture shared links and text |

Open ExecutiveQueer.xcodeproj using full Xcode. Select the app scheme, sign each associated target using your own Apple development team, then choose a device. The default identifiers are under org.sweenlab.executive-queer. App group group.org.sweenlab.executive-queer must match the iOS app, share extension and capture staging constant.

If changing the project structure, regenerate the Xcode project with:
```bash
python3 script/generate_project.py
```
The icon catalog and branded PNGs can be regenerated with:
```bash
python3 script/generate_assets.py
```
Both generators use only Python's standard library. The project's optional manually triggered GitHub Actions build produces unsigned archives for inspection or subsequent packaging, not App Store-ready signed distributions. For App Store or notarized external distribution, use Xcode's Archive workflow with your signing credentials.

## Requirements and limitations

- Full Xcode for Apple device SDKs, build and provisioning.
- A Plan endpoint reachable over trusted HTTPS and an authorized key.
- An existing ChatGPT conversation with the Plan MCP integration for AI handoff.
- Share extension App Group entitlement and matching signing team.
- Microphone and speech recognition permissions for voice capture; the app requires on-device recognition and falls back to normal keyboard dictation if unavailable.

The app works without a separate Executive Queer Docker service; the existing self-hosted Plan instance remains its backend.
