import SwiftUI
import NicholsKernel
import NicholsAI
import NicholsPet

struct SettingsScene: View {
    @ObservedObject var model: AppModel

    var body: some View {
        TabView {
            PetSettingsPane(model: model)
                .tabItem { Label(L(LocKey.tabPet), systemImage: "pawprint.fill") }
            AISettingsPane(model: model)
                .tabItem { Label(L(LocKey.tabAI), systemImage: "brain") }
            GeneralSettingsPane(model: model)
                .tabItem { Label(L(LocKey.tabGeneral), systemImage: "gearshape.fill") }
            AboutSettingsPane()
                .tabItem { Label(L(LocKey.tabAbout), systemImage: "info.circle") }
        }
        .navigationTitle(L(LocKey.settingsTitle, Brand.displayName))
        .frame(width: 480, height: 380)
        .preferredColorScheme(.dark)
    }
}

struct PetSettingsPane: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Section(L(LocKey.settingsSpecies)) {
                Picker(L(LocKey.settingsSpecies), selection: $model.species) {
                    ForEach(Species.allCases) { species in
                        Text(species.displayName).tag(species)
                    }
                }
                .pickerStyle(.segmented)

                HStack {
                    Spacer()
                    PetCanvas(
                        species: model.species,
                        parameters: PoseResolver.parameters(for: model.pose, personality: model.personality)
                    )
                    .frame(width: 120, height: 24)
                    Spacer()
                }
                .padding(.vertical, 2)
            }

            Section(L(LocKey.settingsIdentity)) {
                TextField(L(LocKey.settingsName), text: $model.petName)
                    .onChange(of: model.petName) { newValue in
                        if newValue.count > 20 {
                            model.petName = String(newValue.prefix(20))
                        }
                    }

                Picker(L(LocKey.settingsPersonality), selection: Binding(
                    get: { presetSelection },
                    set: { setPreset($0) }
                )) {
                    Text(L(LocKey.personalityLazy)).tag(0)
                    Text(L(LocKey.personalityHyper)).tag(1)
                    Text(L(LocKey.personalityGrumpy)).tag(2)
                    Text(L(LocKey.personalityCustom)).tag(3)
                }
                .pickerStyle(.segmented)

                if case .custom(let text) = model.personality {
                    TextField(L(LocKey.personalityCustomPrompt), text: Binding(
                        get: { text },
                        set: { model.personality = .custom(String($0.prefix(200))) }
                    ))
                }
            }

            Section(L(LocKey.settingsThisPet)) {
                LabeledContent(L(LocKey.settingsDaysTogether), value: "\(model.daysTogether)")
                LabeledContent(L(LocKey.settingsPoopOnBar), value: "\(model.poopCount)")
                Button(L(LocKey.settingsResetPet), role: .destructive) { model.resetPet() }
            }
        }
        .formStyle(.grouped)
        .padding(6)
    }

    private var presetSelection: Int {
        switch model.personality {
        case .lazy: return 0
        case .hyper: return 1
        case .grumpy: return 2
        case .custom: return 3
        }
    }

    private func setPreset(_ index: Int) {
        switch index {
        case 0: model.personality = .lazy
        case 1: model.personality = .hyper
        case 2: model.personality = .grumpy
        default:
            if !model.personality.isCustom { model.personality = .custom("friendly and curious") }
        }
    }
}

struct AISettingsPane: View {
    @ObservedObject var model: AppModel
    @State private var keyDraft = ""
    @State private var showingKeyField = false

    var body: some View {
        Form {
            Section(L(LocKey.settingsAIMode)) {
                ForEach(AIMode.allCases) { mode in
                    ModeRow(
                        mode: mode,
                        selected: model.aiMode == mode,
                        enabled: isEnabled(mode),
                        detail: detail(for: mode)
                    ) {
                        model.aiMode = mode
                    }
                }
            }

            if model.aiMode == .cloud {
                Section {
                    HStack(spacing: 6) {
                        Image(systemName: "gift.fill").foregroundStyle(.orange)
                        Text(L(LocKey.settingsCloudFree))
                            .font(.system(size: 11))
                        Spacer()
                        Button(L(LocKey.settingsCloudDeviceReset)) {
                            model.resetCloudDevice()
                        }
                        .font(.system(size: 10))
                    }
                }
            }

            if model.aiMode == .ownKey {
                ownKeySection
            }

            Section(L(LocKey.settingsLanguage)) {
                Picker(L(LocKey.settingsConversation), selection: Binding(
                    get: { model.aiPreferences.language },
                    set: { model.aiPreferences.language = $0 }
                )) {
                    Text(L(LocKey.settingsFollowSystem)).tag(AppLanguage.system)
                    Text("English").tag(AppLanguage.en)
                    Text("Bahasa Indonesia").tag(AppLanguage.id)
                }
            }

            Section {
                HStack {
                    Circle()
                        .fill(model.brainKind == .scripted ? Color.orange : Color.green)
                        .frame(width: 7, height: 7)
                    Text(model.brainStatusText)
                        .font(.system(size: 11))
                    Spacer()
                    Button(L(LocKey.settingsRefresh)) {
                        Task { await model.refreshBrainStatus() }
                    }
                    .font(.system(size: 10))
                }
                Text(L(LocKey.settingsPrivacyNote))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding(6)
    }

    // Advanced provider fields appear only for "your own key", so the default
    // experience is three choices and nothing technical.
    @ViewBuilder
    private var ownKeySection: some View {
        Section(L(LocKey.settingsAdvanced)) {
            Picker(L(LocKey.settingsProvider), selection: Binding(
                get: { model.aiPreferences.providerID },
                set: { apply($0) }
            )) {
                ForEach(AIProviderConfig.presets) { preset in
                    Text(preset.displayName).tag(preset.providerID)
                }
                Text(L(LocKey.brainAnthropic)).tag("anthropic")
            }

            if model.aiPreferences.providerID == "anthropic" {
                TextField(L(LocKey.settingsModel), text: Binding(
                    get: { model.aiPreferences.anthropicModel },
                    set: { model.aiPreferences.anthropicModel = $0 }
                ))
            } else {
                TextField(L(LocKey.settingsBaseURL), text: Binding(
                    get: { model.aiPreferences.baseURL },
                    set: { model.aiPreferences.baseURL = $0 }
                ))
                TextField(L(LocKey.settingsModel), text: Binding(
                    get: { model.aiPreferences.model },
                    set: { model.aiPreferences.model = $0 }
                ))
            }

            HStack {
                if showingKeyField {
                    SecureField(L(LocKey.settingsAPIKey), text: $keyDraft)
                    Button(L(LocKey.settingsSave)) {
                        model.setAPIKey(keyDraft, provider: model.aiPreferences.providerID)
                        keyDraft = ""
                        showingKeyField = false
                    }
                } else {
                    Text(hasKey ? L(LocKey.settingsKeyStored) : L(LocKey.settingsNoKey))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(hasKey ? L(LocKey.settingsReplaceKey) : L(LocKey.settingsAddKey)) {
                        showingKeyField = true
                    }
                    if hasKey {
                        Button(L(LocKey.settingsRemoveKey), role: .destructive) {
                            model.setAPIKey("", provider: model.aiPreferences.providerID)
                        }
                    }
                }
            }
        }
    }

    private func isEnabled(_ mode: AIMode) -> Bool {
        switch mode {
        case .onDevice: return model.isOnDeviceAvailable
        case .cloud: return model.isCloudAvailable
        case .ownKey: return true
        }
    }

    private func detail(for mode: AIMode) -> String? {
        if !isEnabled(mode) {
            return mode == .cloud ? L(LocKey.settingsCloudUnavailable) : L(LocKey.settingsModeUnavailable)
        }
        return L(mode.subtitleKey)
    }

    private var hasKey: Bool {
        !model.apiKey(provider: model.aiPreferences.providerID).isEmpty
    }

    private func apply(_ providerID: String) {
        var prefs = model.aiPreferences
        prefs.providerID = providerID
        if providerID == "anthropic" {
            prefs.baseURL = ""
            prefs.model = ""
        } else if let preset = AIProviderConfig.presets.first(where: { $0.providerID == providerID }) {
            prefs.baseURL = preset.baseURL
            prefs.model = preset.model
        }
        model.aiPreferences = prefs
    }
}

/// One selectable AI mode. Large target, plain-language subtitle, no jargon.
struct ModeRow: View {
    let mode: AIMode
    let selected: Bool
    let enabled: Bool
    let detail: String?
    let action: () -> Void

    private var iconStyle: AnyShapeStyle {
        if !enabled { return AnyShapeStyle(.tertiary) }
        return AnyShapeStyle(selected ? Color.accentColor : Color.secondary)
    }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: mode.systemImage)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(iconStyle)
                    .frame(width: 22)

                VStack(alignment: .leading, spacing: 2) {
                    Text(L(mode.titleKey))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(enabled ? .primary : .secondary)
                    if let detail {
                        Text(detail)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .multilineTextAlignment(.leading)
                    }
                }

                Spacer()

                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.accentColor)
                        .font(.system(size: 13))
                }
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

struct GeneralSettingsPane: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Section(L(LocKey.settingsStartup)) {
                Toggle(L(LocKey.settingsLaunchAtLogin), isOn: $model.launchAtLogin)
                Text(L(LocKey.settingsLaunchAtLoginHelp))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }

            Section(L(LocKey.settingsAppearance)) {
                Toggle(L(LocKey.settingsReduceMotion), isOn: $model.reduceMotion)
                Text(L(LocKey.settingsReduceMotionHelp))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }

            Section(L(LocKey.settingsBehaviour)) {
                Toggle(L(LocKey.settingsScriptedLines), isOn: $model.showScriptedLines)
                Text(L(LocKey.settingsScriptedLinesHelp))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }

            Section(L(LocKey.settingsLanguage)) {
                Picker(L(LocKey.settingsLanguage), selection: Binding(
                    get: { model.uiLanguage },
                    set: { model.uiLanguage = $0 }
                )) {
                    Text(L(LocKey.settingsFollowSystem)).tag(AppLanguage.system)
                    Text("English").tag(AppLanguage.en)
                    Text("Bahasa Indonesia").tag(AppLanguage.id)
                }
                Text(L(LocKey.settingsLanguageHelp))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }

            Section(L(LocKey.settingsTouchBar)) {
                LabeledContent(L(LocKey.settingsPresence), value: presenceLabel)
                Text(L(LocKey.settingsPresenceHelp))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding(6)
    }

    private var presenceLabel: String {
        #if NICHOLS_PRIVATE_TOUCHBAR
        return L(LocKey.settingsPresenceAlways)
        #else
        return L(LocKey.settingsPresenceActive)
        #endif
    }
}

struct AboutSettingsPane: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "pawprint.circle.fill")
                .font(.system(size: 44))
                .foregroundStyle(.orange)
            Text(Brand.displayName)
                .font(.system(size: 17, weight: .semibold))
            Text(L(LocKey.settingsVersion, Brand.version))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Text(L(LocKey.settingsCodename, Brand.codename))
                .font(.system(size: 9).monospaced())
                .foregroundStyle(.tertiary)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(20)
    }
}

extension AIProviderConfig: Identifiable {
    public var id: String { providerID }
}
