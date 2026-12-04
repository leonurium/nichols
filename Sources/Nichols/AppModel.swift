import AppKit
import Combine
import SwiftUI
import NicholsKernel
import NicholsAI
import ComposableArchitecture
import NicholsAppFeature
import NicholsScene
import NicholsPet
import NicholsTouchBar

/// Composition root and single source of truth for the UI.
@MainActor
final class AppModel: ObservableObject, AppModelProtocol {
    // MARK: - Published bar state

    /// The single owner of pet state. A real TCA store rather than a bare value,
    /// because invoking a reducer directly is deprecated (TCA requires `send`).
    private var petStore: StoreOf<AppReducer>

    /// Forwarding accessor so view code reads pet state without knowing about
    /// the store. Mutations must go through `send`.
    var state: PetState { petStore.state.pet }
    @Published private(set) var pose: Pose = .rest
    @Published private(set) var mouthCurve: Double = 0
    @Published private(set) var bubbleText: String?
    @Published private(set) var brainKind: BrainKind = .scripted
    @Published private(set) var brainStatusText: String = ""
    @Published private(set) var lastError: String?

    // MARK: - Settings (persisted in UserDefaults)

    @Published var species: Species {
        didSet { petStore.send(.setSpecies(species)); persistPreferences(); refreshPose(); save() }
    }
    @Published var personality: Personality {
        didSet { petStore.send(.setPersonality(personality)); persistPreferences(); refreshPose(); save() }
    }
    @Published var petName: String {
        didSet { petStore.send(.setName(petName)); persistPreferences(); save() }
    }
    @Published var reduceMotion: Bool {
        didSet { UserDefaults.standard.set(reduceMotion, forKey: Keys.reduceMotion) }
    }

    /// Show the bundled scripted lines. Off means the pet only speaks when the AI
    /// replies, and stays quiet otherwise (design §7). No network cost either way.
    @Published var showScriptedLines: Bool {
        didSet { UserDefaults.standard.set(showScriptedLines, forKey: Keys.showScriptedLines) }
    }
    /// Interface language override. Applied by writing `AppleLanguages`, which
    /// takes effect on next launch — macOS reads it at process start.
    @Published var uiLanguage: AppLanguage {
        didSet { applyUILanguage() }
    }
    @Published var aiPreferences: AIPreferences {
        didSet { persistAIPreferences(); Task { await refreshBrainStatus() } }
    }

    /// The three-way choice shown in Settings. Stored via `aiPreferences` so there
    /// is one source of truth, not a second flag that can disagree.
    var aiMode: AIMode {
        get { aiPreferences.mode }
        set {
            var prefs = aiPreferences
            prefs.setMode(newValue)
            aiPreferences = prefs
        }
    }

    /// Whether Apple Intelligence can actually run here. Cached after a probe so
    /// the settings UI does not flicker or re-probe on every redraw.
    @Published private(set) var isOnDeviceAvailable = false
    /// Whether this build has a cloud proxy configured at all.
    var isCloudAvailable: Bool { Brand.cloudProxyURL != nil }

    /// Launch at login (PRD F6.2). Backed by SMAppService, so the value reflects
    /// the real login-item state rather than a stored preference.
    @Published var launchAtLogin: Bool {
        didSet {
            guard launchAtLogin != oldValue else { return }
            if let failure = loginItem.setEnabled(launchAtLogin) {
                lastError = failure
                // Reflect reality rather than leaving the switch lying.
                launchAtLogin = loginItem.isEnabled()
            }
        }
    }

    /// True when macOS requires the user to approve the login item in System
    /// Settings before it takes effect.
    @Published private(set) var loginItemNeedsApproval = false

    // MARK: - Protocol surface

    var canPlay: Bool { !state.isSleeping && state.energy > Balance.playEnergyFloor }
    var isSleeping: Bool { state.isSleeping }
    var poopCount: Int { state.poop.count }
    var mood: Mood { Mood.derive(state) }
    var daysTogether: Int { state.daysTogether }

    // MARK: - Collaborators

    let store: StateStore
    private let timeSource: TimeSource
    /// Injected AI brain, so the model never reaches for the network directly.
    private let brainClient: BrainClient
    /// Injected login-item control, so launch-at-login is testable.
    private let loginItem: LoginItemClient
    private var presence: TouchBarPresenceStrategy?
    private var heartbeat: Timer?
    private var bubbleTimer: Timer?
    private var transientTimer: Timer?
    private var chatMessages: [ChatMessage] = []
    private var lineSeed = 0
    private var isStarted = false

    struct ChatMessage: Identifiable, Equatable {
        let id = UUID()
        let isUser: Bool
        let text: String
    }

    // MARK: - Init

    init(
        store: StateStore = StateStore(),
        timeSource: TimeSource = SystemTimeSource(),
        brainClient: BrainClient = BrainClient.liveValue,
        loginItem: LoginItemClient = LoginItemClient.liveValue
    ) {
        self.store = store
        self.timeSource = timeSource
        self.brainClient = brainClient
        self.loginItem = loginItem

        let defaults = UserDefaults.standard
        let loaded = store.load(now: timeSource.now())
        let initial: PetState
        if let loadedState = loaded.state {
            initial = loadedState
        } else {
            initial = PetState.newborn(
                name: Species.cat.suggestedName,
                species: .cat,
                personality: .lazy,
                now: timeSource.now()
            )
        }
        self.petStore = Store(initialState: AppReducer.State(pet: initial)) { AppReducer() }

        self.petName = initial.name
        self.species = initial.species
        self.personality = initial.personality
        self.reduceMotion = defaults.object(forKey: Keys.reduceMotion) as? Bool
            ?? NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        self.showScriptedLines = defaults.object(forKey: Keys.showScriptedLines) as? Bool ?? true
        self.uiLanguage = AppLanguage(rawValue: defaults.string(forKey: Keys.uiLanguage) ?? "") ?? .system
        self.launchAtLogin = loginItem.isEnabled()
        self.aiPreferences = Self.loadAIPreferences()

        if loaded.recoveredFromCorruption {
            self.lastError = "Your pet's save file was unreadable. A backup was kept and a new pet was started."
        }

        refreshPose()
    }

    // MARK: - Lifecycle

    /// Mirrors the persisted preference so views can bind to it.
    @Published private(set) var touchBarPetEnabled = TouchBarPetPreference.enabled

    /// Enables or disables the pet's takeover of the physical Touch Bar.
    func setTouchBarPetEnabled(_ enabled: Bool) {
        TouchBarPetPreference.enabled = enabled
        touchBarPetEnabled = enabled
        objectWillChange.send()
        if enabled {
            presence?.activate(model: self)
        } else {
            presence?.deactivate()
        }
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true

        // Build the presence object unconditionally: it is created here and used
        // later by the toggle. Activating it is what claims the bar, so an early
        // return left `presence` nil and the toggle silently did nothing.
        presence = PresenceSelector.make()

        guard TouchBarPetPreference.enabled else {
            Log.touchbar.notice("Pet bar disabled by preference; system bar left alone")
            return
        }

        updateAnimationGate()

        presence?.activate(model: self)

        scheduleHeartbeat()

        Task { await refreshBrainStatus() }

        if showScriptedLines, let greeting = optionalLine(.greeting) {
            showBubble(greeting, duration: 4)
        }
    }

    func stop() {
        heartbeat?.invalidate()
        bubbleTimer?.invalidate()
        transientTimer?.invalidate()
        save()
        presence?.deactivate()
    }

    func save() {
        var snapshot = state
        snapshot.name = petName
        snapshot.species = species
        snapshot.personality = personality
        store.save(snapshot)
    }

    // MARK: - Simulation

    /// Ticks every minute normally, and every 10 s while the pet is asleep so the
    /// energy gain is actually visible. A 60 s beat at 60/h shows one point a
    /// minute, which still looks static; 10 s makes it move.
    private func scheduleHeartbeat() {
        heartbeat?.invalidate()
        let interval = state.isSleeping ? 10.0 : Balance.heartbeatInterval
        heartbeat = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        heartbeat.map { RunLoop.main.add($0, forMode: .common) }
    }

    private func tick() {
        let wasSleeping = state.isSleeping
        _ = dispatch(.advance(to: timeSource.now()))
        refreshPose()
        save()
        // Switching in or out of sleep changes the beat rate.
        if wasSleeping != state.isSleeping { scheduleHeartbeat() }
    }

    private func refreshPose() {
        if state.isSleeping {
            pose = .sleeping
            return
        }
        let derived = Mood.derive(state)
        if transientTimer == nil {
            pose = derived.pose
            mouthCurve = PoseResolver.parameters(for: derived.pose, personality: personality).mouthCurve
        }
    }

    private func apply(_ action: AppAction) {
        let reaction = dispatch(action)
        pose = reaction.pose
        mouthCurve = reaction.mouthCurve
        objectWillChange.send()
        save()

        if let transient = reaction.transientDuration {
            transientTimer?.invalidate()
            transientTimer = Timer.scheduledTimer(withTimeInterval: transient, repeats: false) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.transientTimer = nil
                    self.pose = reaction.settlePose
                    self.mouthCurve = PoseResolver.parameters(for: reaction.settlePose, personality: self.personality).mouthCurve
                }
            }
            RunLoop.main.add(transientTimer!, forMode: .common)
        }

        if showScriptedLines, let key = reaction.lineKey {
            showBubble(line(for: key), duration: 3.5)
        }
    }

    /// Threads one action through the composed capability reducers, then maps the
    /// resulting state to what the UI should show.
    ///
    /// Mutation lives in the capability reducers (`NicholsAppFeature`); display
    /// lives in `Presenter`. This function is the seam between them.
    private func dispatch(_ action: AppAction) -> Reaction {
        let before = petStore.state.pet
        petStore.send(action)
        let after = petStore.state.pet
        objectWillChange.send()
        return Presenter.reaction(for: action, from: before, to: after)
    }

    // MARK: - Intents (protocol)

    /// The on-bar scene: dropped food, pet position, and what it is doing.
    @Published private(set) var scene: PlaySession = .resting
    /// True while a finger is down, so drags can move the pet rather than drop food.
    private var draggingPet = false

    // MARK: - Canvas interaction (real Touch Bar touches)

    /// A tap on the canvas. What it does depends on what is under the finger:
    /// the poop, the pet, or empty space.
    func canvasTapped(atFraction x: Double) {
        let intent = SceneLogic.resolveTap(
            at: x,
            scene: scene,
            poopCount: poopCount,
            isSleeping: state.isSleeping
        )
        switch intent {
        case .cleanPoop:
            clean()
            objectWillChange.send()
        case .pet:
            draggingPet = true
            tapPet()
            scene.startReaction()
            decayReaction()
        case .wake:
            toggleSleep()
            scene.startReaction()
            decayReaction()
        case .dropFood(let spot):
            guard !state.isSleeping else { break }
            draggingPet = false
            scene.dropFood(at: spot)
            objectWillChange.send()
            advanceScene()
        case .ignore:
            break
        }
    }

    /// Dragging moves the pet directly, which is how you play with it.
    func canvasDragged(toFraction x: Double, velocity: Double) {
        guard draggingPet else { return }
        scene.petX = min(max(x, 0.05), 0.95)
        scene.targetX = nil
        scene.activity = .happy
        objectWillChange.send()
    }

    /// A press held on the pet toggles sleep, so energy can actually recover.
    /// Tapping wakes it; holding puts it to bed. There was previously no way to
    /// make it sleep, which left energy stuck at 0.
    func canvasLongPressed(atFraction x: Double) {
        guard abs(x - scene.petX) < 0.15 else { return }
        toggleSleep()
        scene.startReaction()
        decayReaction()
    }

    /// Releasing a dragged pet counts as play: it gets a real hop and a burst of
    /// happiness, rather than dropping back to idle.
    func canvasTouchEnded(atFraction x: Double) {
        guard draggingPet else { return }
        draggingPet = false
        play()
        scene.startReaction()
        decayReaction()
        objectWillChange.send()
    }

    /// Steps the reaction hop down to zero so the pet lands.
    private func decayReaction() {
        Task { @MainActor in
            for _ in 0..<8 {
                try? await Task.sleep(nanoseconds: 70_000_000)
                scene.decayReaction()
                objectWillChange.send()
            }
            scene.reactionHop = 0
            scene.settle()
            objectWillChange.send()
        }
    }

    func canvasTouchCancelled() {
        draggingPet = false
    }

    /// Called when the tray paw toggles the bar, so the popover switch stays in
    /// sync with the Control Strip button.
    func touchBarPetToggledFromTray(enabled: Bool) {
        touchBarPetEnabled = enabled
        objectWillChange.send()
    }

    /// Named actions, kept for the app-owned bar and the popover.
    func barActionTapped(_ action: String) {
        switch action {
        case "pet": tapPet()
        case "feed": feed()
        case "play": play()
        case "clean": clean()
        case "sleep": toggleSleep()
        case "talk": talk()
        default: break
        }
    }

    private var wanderTimer: Timer?

    /// Idle wandering: with no food and nothing else to do, the pet picks a random
    /// spot and walks there slowly. Pace and frequency follow personality, so a
    /// Hyper pet roams more than a Lazy one.
    func startWandering() {
        wanderTimer?.invalidate()
        let period = Balance.wanderInterval(personality: state.personality)
        let timer = Timer.scheduledTimer(withTimeInterval: period, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.wanderOnce() }
        }
        RunLoop.main.add(timer, forMode: .common)
        wanderTimer = timer
    }

    private func wanderOnce() {
        guard !state.isSleeping, scene.food.isEmpty, scene.targetX == nil else { return }
        let target = Double.random(in: 0.12...0.88)
        // Ignore targets that are essentially where the pet already stands.
        guard abs(target - scene.petX) > 0.06 else { return }
        scene.targetX = target
        scene.activity = .walkingToFood
        advanceScene()
    }

    /// Steps the scene so the pet visibly walks to food instead of teleporting.
    private func advanceScene() {
        Task { @MainActor in
            var guardCount = 0
            while guardCount < 60 {
                guardCount += 1
                try? await Task.sleep(nanoseconds: 100_000_000)
                // Stop walking if the pet falls asleep mid-walk.
                guard !state.isSleeping else { break }
                let arrived = scene.step(delta: 0.05)
                if arrived, let item = scene.reachableFood {
                    scene.eat(item)
                    scene.settle()
                    petStore.send(.feed(at: timeSource.now()))
                    save()
                }
                objectWillChange.send()
                if scene.targetX == nil && scene.food.isEmpty { break }
            }
            scene.settle()
            objectWillChange.send()
        }
    }

    /// Routes a tap on the bar to the pet or one of the action buttons.
    ///
    /// Mirrors `PetBarView`: pet on the left, five 52 pt action buttons at the
    /// right with 4 pt gaps and a 6 pt trailing inset. Compact bars have a single
    /// action instead.
    func barTapped(atX x: CGFloat, width: CGFloat) {
        guard width > 0 else { return }

        // Compact bar: pet zone then one action.
        if width < 400 {
            if x <= 120 { tapPet() } else { performCompactAction() }
            return
        }

        let petZone: CGFloat = 200
        let actionsWidth: CGFloat = 52 * 5 + 4 * 4 + 6
        let actionsStart = width - actionsWidth

        if x <= petZone {
            tapPet()
            return
        }
        guard x >= actionsStart else { return }   // bubble area: no action

        let slot = Int((x - actionsStart) / 56)
        switch slot {
        case 0: feed()
        case 1: play()
        case 2: clean()
        case 3: toggleSleep()
        case 4: talk()
        default: break
        }
    }

    /// The single action shown in compact mode: clean if dirty, feed if hungry,
    /// wake if asleep, otherwise a pat.
    private func performCompactAction() {
        if state.isSleeping { toggleSleep(); return }
        if poopCount > 0 { clean(); return }
        if mood == .hungry { feed(); return }
        if mood == .sleepy { toggleSleep(); return }
        tapPet()
    }

    func tapPet() {
        if state.isSleeping {
            apply(.wake)
            return
        }
        let reaction = dispatch(.poke)
        pose = .happy
        mouthCurve = reaction.mouthCurve
        objectWillChange.send()
        save()

        Task {
            if let reply = await currentBrainReply(for: "pokes you") {
                showBubble(reply, duration: 3.5)
            } else if let line = optionalLine(Mood.derive(state).lineKey) {
                showBubble(line, duration: 3.5)
            }
            await settleAfterReaction()
        }
    }

    func feed() { apply(.feed(at: timeSource.now())) }
    func play() { apply(.play) }
    func clean() { apply(.clean) }
    func toggleSleep() { apply(state.isSleeping ? .wake : .sleep) }
    func talk() { NotificationCenter.default.post(name: .nicholsFocusChat, object: nil) }

    // MARK: - Chat

    func sendChat(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        chatMessages.append(ChatMessage(isUser: true, text: trimmed))
        _ = dispatch(.talk)
        save()

        let status = await brainClient.status()
        brainKind = status.kind

        do {
            let bubbles = try await brainClient.reply(trimmed, context())
            let reply = bubbles.joined(separator: " ")
            chatMessages.append(ChatMessage(isUser: false, text: reply))
            showBubble(bubbles.first ?? reply, duration: 4.5)
        } catch {
            lastError = error.localizedDescription
            let fallback = line(for: .noBrain)
            chatMessages.append(ChatMessage(isUser: false, text: fallback))
            showBubble(fallback, duration: 4)
        }
        objectWillChange.send()
    }

    func messages() -> [ChatMessage] { chatMessages }

    private func currentBrainReply(for input: String) async -> String? {
        let status = await brainClient.status()
        brainKind = status.kind
        guard status.kind != .scripted else { return nil }
        return try? await brainClient.reply(input, context()).first
    }

    private func settleAfterReaction() async {
        try? await Task.sleep(nanoseconds: 600_000_000)
        refreshPose()
    }

    private func context() -> PetContext {
        PetContext(
            name: petName,
            species: species,
            personality: personality,
            satiety: state.satiety,
            energy: state.energy,
            hygiene: state.hygiene,
            happiness: state.happiness,
            mood: Mood.derive(state),
            isSleeping: state.isSleeping,
            language: resolvedLanguage,
            daysTogether: state.daysTogether
        )
    }

    // MARK: - Brain status

    var resolvedLanguage: AppLanguage {
        aiPreferences.language.resolved()
    }

    func refreshBrainStatus() async {
        let status = await brainClient.status()
        brainKind = status.kind
        brainStatusText = status.display
        isOnDeviceAvailable = await AppleOnDeviceBrain().availability().isAvailable
    }

    static func displayName(for kind: BrainKind) -> String {
        switch kind {
        case .appleOnDevice: return "On-device"
        case .cloud: return "Ultimate Bar Cloud"
        case .openAICompatible: return "OpenAI-compatible"
        case .anthropic: return "Anthropic"
        case .scripted: return "Scripted mode"
        }
    }

    // MARK: - Lines & bubbles

    private func line(for key: LineKey) -> String {
        lineSeed += 1
        return LinePool.line(for: key, language: resolvedLanguage, seed: lineSeed)
    }

    private func optionalLine(_ key: LineKey) -> String? {
        line(for: key)
    }

    func showBubble(_ text: String, duration: TimeInterval) {
        objectWillChange.send()
        bubbleText = text
        bubbleTimer?.invalidate()
        bubbleTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.bubbleText = nil
                self?.objectWillChange.send()
            }
        }
        RunLoop.main.add(bubbleTimer!, forMode: .common)
    }

    // MARK: - Preferences

    func persistPreferences() {
        let defaults = UserDefaults.standard
        defaults.set(species.rawValue, forKey: Keys.species)
        defaults.set(reduceMotion, forKey: Keys.reduceMotion)
        let personalityData = try? JSONEncoder().encode(personality)
        defaults.set(personalityData, forKey: Keys.personality)
        defaults.set(petName, forKey: Keys.name)
    }

    private func persistAIPreferences() {
        let defaults = UserDefaults.standard
        defaults.set(aiPreferences.preferOnDevice, forKey: Keys.preferOnDevice)
        defaults.set(aiPreferences.useCloud, forKey: Keys.useCloud)
        defaults.set(aiPreferences.providerID, forKey: Keys.providerID)
        defaults.set(aiPreferences.baseURL, forKey: Keys.baseURL)
        defaults.set(aiPreferences.model, forKey: Keys.model)
        defaults.set(aiPreferences.anthropicModel, forKey: Keys.anthropicModel)
        defaults.set(aiPreferences.language.rawValue, forKey: Keys.language)
    }

    private static func loadAIPreferences() -> AIPreferences {
        let defaults = UserDefaults.standard
        var prefs = AIPreferences()
        prefs.preferOnDevice = defaults.object(forKey: Keys.preferOnDevice) as? Bool ?? true
        prefs.useCloud = defaults.object(forKey: Keys.useCloud) as? Bool ?? false
        prefs.providerID = defaults.string(forKey: Keys.providerID) ?? prefs.providerID
        prefs.baseURL = defaults.string(forKey: Keys.baseURL) ?? prefs.baseURL
        prefs.model = defaults.string(forKey: Keys.model) ?? prefs.model
        prefs.anthropicModel = defaults.string(forKey: Keys.anthropicModel) ?? prefs.anthropicModel
        prefs.language = AppLanguage(rawValue: defaults.string(forKey: Keys.language) ?? "") ?? .system
        return prefs
    }

    func setAPIKey(_ key: String, provider: String) {
        Keychain.setKey(key, for: provider)
        Task { await refreshBrainStatus() }
    }

    func apiKey(provider: String) -> String {
        Keychain.key(for: provider) ?? ""
    }

    /// Stops the idle animation when it cannot be seen. A running SwiftUI timeline
    /// costs ~7% CPU regardless of frame rate (PRD §13 budget is 3%), so this is
    /// the difference between the app being a background drain and being idle.
    func updateAnimationGate() {
        AnimatedPet.shouldAnimate =
            !reduceMotion && NSApp.isActive && CGDisplayIsAsleep(CGMainDisplayID()) == 0
    }

    /// Rotates the anonymous device id, giving a fresh free-tier allowance. Used
    /// by the "Reset free tier" button; deliberately a user action, not automatic.
    func resetCloudDevice() {
        _ = DeviceIdentity.rotate()
        objectWillChange.send()
    }

    func resetPet() {
        let fresh = PetState.newborn(
            name: petName,
            species: species,
            personality: personality,
            now: timeSource.now()
        )
        // Replacing wholesale is not an action any capability handles, so the
        // store is rebuilt rather than mutated behind its back.
        petStore = Store(initialState: AppReducer.State(pet: fresh)) { AppReducer() }
        refreshPose()
        objectWillChange.send()
        save()
    }

    /// Writes the override for the next launch. Changing the language of a running
    /// process is not supported by AppKit, so the settings pane says a restart is
    /// needed rather than pretending otherwise.
    private func applyUILanguage() {
        let defaults = UserDefaults.standard
        defaults.set(uiLanguage.rawValue, forKey: Keys.uiLanguage)
        switch uiLanguage {
        case .system:
            defaults.removeObject(forKey: "AppleLanguages")
        case .en:
            defaults.set(["en"], forKey: "AppleLanguages")
        case .id:
            defaults.set(["id"], forKey: "AppleLanguages")
        }
    }

    enum Keys {
        static let species = "pet.species"
        static let personality = "pet.personality"
        static let name = "pet.name"
        static let reduceMotion = "ui.reduceMotion"
        static let showScriptedLines = "ui.showScriptedLines"
        static let uiLanguage = "ui.language"
        static let preferOnDevice = "ai.preferOnDevice"
        static let useCloud = "ai.useCloud"
        static let providerID = "ai.providerID"
        static let baseURL = "ai.baseURL"
        static let model = "ai.model"
        static let anthropicModel = "ai.anthropicModel"
        static let language = "ai.language"
        static let onboardingDone = "app.onboardingDone"
    }
}

extension Notification.Name {
    static let nicholsFocusChat = Notification.Name("nichols.focusChat")
    static let nicholsOpenSettings = Notification.Name("nichols.openSettings")
}
