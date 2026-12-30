import AVFoundation
import DispliniKit
import Speech
import SwiftUI

/// Writes down what someone says. The sound is never kept.
///
/// It only works on the device. What someone says for their journal never goes to Apple's servers, so a language that the
/// device can't do itself doesn't work here.
@MainActor
@Observable
final class VoiceWriter {
    enum Problem: Equatable {
        case noAccess, notAvailable, notOnDevice

        var text: LocalizedStringKey {
            switch self {
            case .noAccess: "Displini can't use the microphone or speech recognition. You can allow both in the Settings app."
            case .notAvailable: "Speech recognition doesn't work right now. Try again later, or pick another language."
            case .notOnDevice: "This device can't write down this language by itself. Pick another language, or use the microphone on your keyboard."
            }
        }
    }

    private(set) var isListening = false
    var problem: Problem?
    /// Everything that was said since it started.
    private(set) var spoken = SpokenText()

    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    /// Someone can stop while the system still asks for access.
    @ObservationIgnored private var attempt = 0

    /// The languages that can be picked, with the ones of this device first.
    static let languages: [Locale] = {
        let all = SFSpeechRecognizer.supportedLocales().sorted { $0.identifier < $1.identifier }
        let own = Locale.preferredLanguages.compactMap { match($0, in: all) }
        var seen = Set<String>()
        return (own + all).filter { seen.insert($0.identifier).inserted }
    }()

    /// `language` is empty for the language of the device.
    static func locale(for language: String) -> Locale? {
        language.isEmpty ? languages.first : languages.first { $0.identifier == language }
    }

    private static func match(_ language: String, in locales: [Locale]) -> Locale? {
        let wanted = Locale(identifier: language)
        return locales.first { $0.identifier(.bcp47) == wanted.identifier(.bcp47) }
            ?? locales.first { $0.language.languageCode == wanted.language.languageCode && $0.region == wanted.region }
            ?? locales.first { $0.language.languageCode == wanted.language.languageCode }
    }

    func start(language: String) async {
        guard !isListening else { return }
        problem = nil
        attempt += 1
        let own = attempt
        guard await Self.hasAccess() else {
            problem = .noAccess
            return
        }
        guard own == attempt else { return }
        guard let locale = Self.locale(for: language), let recognizer = SFSpeechRecognizer(locale: locale) else {
            problem = .notAvailable
            return
        }
        guard recognizer.supportsOnDeviceRecognition else {
            problem = .notOnDevice
            return
        }
        guard recognizer.isAvailable else {
            problem = .notAvailable
            return
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = true
        request.addsPunctuation = true
        request.taskHint = .dictation
        do {
            engine = try Self.startEngine(for: request)
        } catch {
            problem = .notAvailable
            Self.closeSession()
            return
        }
        self.request = request
        spoken = SpokenText()
        isListening = true
        Haptics.play(.tap)
        task = Self.recognize(request, with: recognizer) { [weak self] text, isEnd, isOver in
            guard let self, own == self.attempt else { return }
            if let text { self.spoken.hear(text, isEnd: isEnd) }
            if isOver { self.stop() }
        }
    }

    func stop() {
        attempt += 1
        guard isListening else { return }
        isListening = false
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        request?.endAudio()
        request = nil
        task?.cancel()
        task = nil
        Self.closeSession()
        Haptics.play(.selection)
    }

    // The system calls back on threads of its own, so nothing below may belong to the main actor.

    private nonisolated static func hasAccess() async -> Bool {
        let mayListen = await AVAudioApplication.requestRecordPermission()
        guard mayListen else { return false }
        return await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
        }
    }

    private nonisolated static func startEngine(for request: SFSpeechAudioBufferRecognitionRequest) throws -> AVAudioEngine {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: .duckOthers)
        try session.setActive(true, options: .notifyOthersOnDeactivation)
        #endif
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        // Without a microphone, listening would crash.
        guard format.sampleRate > 0, format.channelCount > 0 else { throw CocoaError(.featureUnsupported) }
        // Adding sound is allowed from any thread.
        nonisolated(unsafe) let request = request
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in request.append(buffer) }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw error
        }
        return engine
    }

    private nonisolated static func closeSession() {
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }

    /// `onText` gets the words so far, whether a sentence ended, and whether listening is over.
    private nonisolated static func recognize(
        _ request: SFSpeechAudioBufferRecognitionRequest, with recognizer: SFSpeechRecognizer,
        onText: @escaping @MainActor (String?, Bool, Bool) -> Void
    ) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            let text = result?.bestTranscription.formattedString
            let isEnd = result?.speechRecognitionMetadata != nil
            let isOver = error != nil || result?.isFinal == true
            Task { @MainActor in onText(text, isEnd, isOver) }
        }
    }
}

/// The button to talk, and what goes with it, below the text it writes in.
struct VoiceButton: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Setting.speechLanguage) private var language = ""
    @Binding var text: String
    let voice: VoiceWriter
    /// Starts listening right away.
    var startsNow = false
    /// What was there before someone started to talk.
    @State private var before = ""
    @State private var hasStarted = false

    var body: some View {
        Button { voice.isListening ? voice.stop() : listen() } label: {
            Label {
                Text(voice.isListening ? "Stop listening" : "Talk")
            } icon: {
                Image(systemName: voice.isListening ? "waveform" : "mic")
                    .symbolEffect(.variableColor.iterative, isActive: voice.isListening && !reduceMotion)
                    .contentTransition(.symbolEffect(.replace))
            }
        }
        .tint(voice.isListening ? .red : .primary)
        .accessibilityHint(voice.isListening ? "" : "Writes down what you say")
        .accessibilityIdentifier("talk")
        .onChange(of: voice.spoken) { text = voice.spoken.added(to: before) }
        .onChange(of: scenePhase) { if scenePhase != .active, voice.isListening { voice.stop() } }
        .onDisappear { voice.stop() }
        .onAppear {
            guard startsNow, !hasStarted else { return }
            hasStarted = true
            listen()
        }
        // The answers to the system's questions make the app inactive for a moment, and nothing listens yet then.
        if let problem = voice.problem {
            Text(problem.text).font(.footnote).foregroundStyle(Color.muted)
        }
        Picker("Spoken language", selection: $language) {
            Text("Same as device").tag("")
            ForEach(VoiceWriter.languages, id: \.identifier) { locale in
                Text(Locale.current.localizedString(forIdentifier: locale.identifier) ?? locale.identifier)
                    .tag(locale.identifier)
            }
        }
        .disabled(voice.isListening)
        .onChange(of: language) { voice.problem = nil }
    }

    private func listen() {
        before = text
        Task { await voice.start(language: language) }
    }
}
