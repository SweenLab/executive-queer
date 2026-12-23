import Foundation
import Speech
import AVFoundation
import Observation

@MainActor @Observable
final class VoiceCapture {
    private let recognizer = SFSpeechRecognizer()
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var installedTap = false
    var recording = false
    var transcript = ""
    var error: String?

    func start() async {
        error = nil
        let authorization = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard authorization == .authorized else { error = "Speech recognition access is disabled."; return }
        guard let recognizer, recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
            error = "On-device recognition is unavailable. You can still use the keyboard's dictation feature."
            return
        }
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        let allowed = await AVAudioApplication.requestRecordPermission()
        guard allowed else { error = "Microphone access is disabled."; return }
        do { try session.setCategory(.record, mode: .measurement); try session.setActive(true) }
        catch { self.error = error.localizedDescription; return }
        #else
        guard await AVCaptureDevice.requestAccess(for: .audio) else { error = "Microphone access is disabled."; return }
        #endif
        transcript = ""
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.requiresOnDeviceRecognition = true
        req.shouldReportPartialResults = true
        request = req
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { error = "No microphone input is available."; return }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in req.append(buffer) }
        installedTap = true
        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            let words = result?.bestTranscription.formattedString
            let final = result?.isFinal == true
            let failure = error?.localizedDescription
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let words { self.transcript = words }
                if final { self.stop() }
                if let failure, self.recording { self.error = failure; self.stop() }
            }
        }
        do { engine.prepare(); try engine.start(); recording = true }
        catch { self.error = error.localizedDescription; stop() }
    }
    func stop() {
        engine.stop()
        if installedTap { engine.inputNode.removeTap(onBus: 0); installedTap = false }
        request?.endAudio()
        request = nil
        task?.cancel(); task = nil
        recording = false
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false)
        #endif
    }
}
