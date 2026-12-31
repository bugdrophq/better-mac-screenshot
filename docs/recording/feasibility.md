# Screen recording · Feasibility evidence

31 December 2026 · [Proposed plan](README.md) · [Workflow decisions](workflows.md)

## What was checked

- Inspected [d0b6352](https://github.com/bugdrophq/better-mac-screenshot/commit/d0b63523e0c04f27f869beb65fb87f11bbe4cb20) on main using a clean checkout.
- Xcode 27.3 (27C47), Swift 6.4.4, macOS SDK 27.3. Type checking targeted macOS 15.0, matching the [declared minimum](https://github.com/bugdrophq/better-mac-screenshot/blob/d0b63523e0c04f27f869beb65fb87f11bbe4cb20/project.yml#L1-L45). No application launched, microphone opened, screen recorded, permission changed or distribution job started.
- Check [Quality](../../.github/workflows/quality.yml) and CodeQL at each stage. The [direct workflow](../../.github/workflows/distribution.yml) responds to version tags and dispatch. The [Store workflow](../../.github/workflows/mac-app-store.yml) requires dispatch. No distribution triggers belong in the prototype.
- Before implementation, use a fresh isolated checkout and run `make setup`. Recheck branch rules, current SDK, available hardware and app identities.

## Platform findings

| Evidence | Design implication |
|---|---|
| Apple demonstrates [three separate stream outputs](https://developer.apple.com/videos/play/wwdc2024/10088/) and [window and screen filters](https://developer.apple.com/videos/play/wwdc2022/10156/). The installed SDK declares the microphone output and native click highlighting from macOS 15. | Try one SCStream with separate queues for screen, system sound and microphone. Start with SDR and BGRA for Apple's click indicator. Test the cursor and click indicator independently. The SDK notes that the indicator currently applies to BGRA. |
| The [file recorder’s separate-track option](https://developer.apple.com/documentation/screencapturekit/screcordingoutputconfiguration/mixesaudiowithmicrophone) defaults to mixing. The installed SCRecordingOutput.h marks it macOS 27+. SCStream.h warns that a configuration update stops an attached file recording. | For 15+, prototype timestamped samples with [AVAssetWriter](https://developer.apple.com/documentation/AVFoundation/AVAssetWriter). Test writer segments across pauses, toggles and device changes. Separate output callbacks alone do not prove sync or reliable runtime switching. |
| Apple explains [app-level audio filtering](https://developer.apple.com/videos/play/wwdc2022/10155/) for a single window. | System Audio can include sound from other windows belonging to the same application. A region is a visual crop. Show effective scope before recording and again when enabling audio. Test multi-process browsers, two apps and overlapping windows. Exclude the recorder’s own sounds. |
| [Media authorization](https://developer.apple.com/documentation/avfoundation/requesting-authorization-to-capture-and-save-media), [sandbox microphone capability](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.device.microphone), [hardened runtime audio input](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.device.audio-input) and [system audio purpose string](https://developer.apple.com/documentation/bundleresources/information-property-list/nsaudiocaptureusagedescription). | Enable the narrow applicable capabilities on a dedicated signed test target first. Inspect the effective entitlements Xcode generates for both signing paths. Verify NSMicrophoneUsageDescription and screen wording in the packaged app. Check NSAudioCaptureUsageDescription against the selected capture path and real prompts. The key's documentation references Core Audio taps. Do not assume taps are necessary for ScreenCaptureKit. |
| Apple documents [composition time ranges](https://developer.apple.com/documentation/AVFoundation/AVMutableComposition), [custom video compositing](https://developer.apple.com/documentation/AVFoundation/AVVideoCompositing) and [image generation](https://developer.apple.com/documentation/avfoundation/avassetimagegenerator). | Use one mapping of source time to edited time for preview, stills and final video. A compositor can serve all three paths. Verify that the actual selected frame, mask coverage, mixed audio and export match. |
| [Review guideline 2.5.14](https://developer.apple.com/app-store/review/guidelines/#software-requirements), [Apple’s privacy definitions](https://developer.apple.com/app-store/app-privacy-details/) and [required-reason API categories](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype). | Require intentional start and a clear recording indicator. On-device processing alone does not trigger collection disclosure. Re-audit the final build, exports, diagnostics and support before affirming the label. If checking available disk space, evaluate the specific APIs and document the applicable manifest reason. |

## Source findings

All links point to the inspected revision. Paths below are relative to the repository.

- [LiveCapture](https://github.com/bugdrophq/better-mac-screenshot/blob/d0b63523e0c04f27f869beb65fb87f11bbe4cb20/App/Shared/Capture/LiveCapture.swift#L29-L61) uses a single image, hidden cursor and no audio. [LiveSession](https://github.com/bugdrophq/better-mac-screenshot/blob/d0b63523e0c04f27f869beb65fb87f11bbe4cb20/App/Shared/Capture/LiveSession.swift) observes focus loss and commits on mouse-up. Reuse target geometry. Give recording its own start, pause, interruption and recovery states. Window positions are global Quartz points and regions are display-local. Verify conversions to source pixels.
- [GlobalShortcut](https://github.com/bugdrophq/better-mac-screenshot/blob/d0b63523e0c04f27f869beb65fb87f11bbe4cb20/App/Shared/Shortcuts/GlobalShortcut.swift#L1-L42) assumes one other shortcut. Preserve custom and disabled chords when adding a third action. Its existing recording flag describes learning a chord.
- [InboxStore](https://github.com/bugdrophq/better-mac-screenshot/blob/d0b63523e0c04f27f869beb65fb87f11bbe4cb20/App/Storage/InboxStore.swift) and StoredCapture are screenshot-oriented. Keep project media outside the screenshot database. [Replacement](https://github.com/bugdrophq/better-mac-screenshot/blob/d0b63523e0c04f27f869beb65fb87f11bbe4cb20/App/Storage/RedactionConsent.swift#L43-L57) and [report review](https://github.com/bugdrophq/better-mac-screenshot/blob/d0b63523e0c04f27f869beb65fb87f11bbe4cb20/App/Reports/ReportReview.swift#L63-L85) keep only pins with text. A visible video pin would disappear if passed through that route as an empty note.
- [TransferFiles](https://github.com/bugdrophq/better-mac-screenshot/blob/d0b63523e0c04f27f869beb65fb87f11bbe4cb20/App/Sharing/TransferFiles.swift) already checks revisions and revokes staged transfers. Extend the pattern to bounded file-based delivery. Keep the report membership filter independent of the media type filter.
- [Store purpose string](https://github.com/bugdrophq/better-mac-screenshot/blob/d0b63523e0c04f27f869beb65fb87f11bbe4cb20/Config/Store-Info.plist) expressly rules out video and audio. [Signing checks](https://github.com/bugdrophq/better-mac-screenshot/blob/d0b63523e0c04f27f869beb65fb87f11bbe4cb20/scripts/distribution/signing.py) expect exactly two entitlements on each architecture. The [Store verifier](https://github.com/bugdrophq/better-mac-screenshot/blob/d0b63523e0c04f27f869beb65fb87f11bbe4cb20/scripts/distribution/store.py) reuses them for signed archives. An unsigned rehearsal skips those checks. Update both channels deliberately. Never relax the check to allow arbitrary keys.

## Reproducible compiler checks

Both targets accepted this declaration-only probe using Swift 6 and warnings as errors. These checks cover type and OS availability. No media handling, permission flow, performance, Intel runtime or macOS 15 execution was tested.

```sh
for arch in arm64 x86_64; do
  xcrun swiftc -typecheck -target "$arch-apple-macosx15.0" -swift-version 6 -warnings-as-errors - <<'SWIFT'
import AppKit
import AVFoundation
import ScreenCaptureKit
func verify(_ output: any SCStreamOutput, _ stream: SCStream, _ writer: AVAssetWriter, _ config: SCStreamConfiguration, _ source: SCDisplay, _ window: SCWindow, _ app: SCRunningApplication) throws {
    _ = SCContentFilter(desktopIndependentWindow: window)
    _ = SCContentFilter(display: source, excludingApplications: [app], exceptingWindows: [])
    config.showsCursor = true
    config.showMouseClicks = false
    config.capturesAudio = true
    config.captureMicrophone = true
    config.excludesCurrentProcessAudio = true
    config.pixelFormat = kCVPixelFormatType_32BGRA
    for kind: SCStreamOutputType in [.screen, .audio, .microphone] {
        try stream.addStreamOutput(output, type: kind, sampleHandlerQueue: nil)
    }
    _ = writer.canAdd(AVAssetWriterInput(mediaType: .audio, outputSettings: nil))
    _ = AVAssetImageGenerator.self
    _ = AVMutableComposition.self
    _ = AVVideoCompositing.self
}
SWIFT
done
```

This control intentionally failed for macOS 15. The compiler reported that the property needs macOS 27.0 or newer.

```sh
xcrun swiftc -typecheck -target arm64-apple-macosx15.0 - <<'SWIFT'
import ScreenCaptureKit
func check(_ c: SCRecordingOutputConfiguration) { c.mixesAudioWithMicrophone = false }
SWIFT
```

SDK references for reproduction are `SCStream.h` lines 34–37, 274–289, 315–330, 378–385 and 563 and `SCRecordingOutput.h` lines 54–56 under the selected macOS SDK’s ScreenCaptureKit framework.
