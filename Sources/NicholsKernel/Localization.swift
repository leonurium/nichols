import Foundation

/// Localized string lookup.
///
/// `NSLocalizedString` resolves against `Bundle.main`, which in this app is the
/// assembled `.app` — not an SPM resource bundle. The Makefile compiles
/// `Packaging/Localizable.xcstrings` with `xcstringstool` and copies the
/// resulting `en.lproj` / `id.lproj` into `Contents/Resources`, so `Bundle.main`
/// is correct here. See ADR-020.
///
/// A missing key falls back to the key itself in DEBUG, making omissions visible,
/// and to the source English value in RELEASE.
public func L(_ key: String, comment: String = "") -> String {
    let value = Bundle.main.localizedString(forKey: key, value: nil, table: nil)
    #if DEBUG
    if value == key {
        return key
    }
    #endif
    return value
}

/// Localized string with positional format arguments.
public func L(_ key: String, _ arguments: CVarArg...) -> String {
    String(format: L(key), arguments: arguments)
}

/// Keys for every user-facing string, so a typo is a compile error rather than a
/// silently missing translation.
public enum LocKey {
    // Touch Bar actions
    public static let actionFeed = "action.feed"
    public static let actionPlay = "action.play"
    public static let actionClean = "action.clean"
    public static let actionSleep = "action.sleep"
    public static let actionWake = "action.wake"
    public static let actionTalk = "action.talk"
    public static let actionPat = "action.pat"

    // Popover
    public static let popoverSatiety = "popover.satiety"
    public static let popoverEnergy = "popover.energy"
    public static let popoverHygiene = "popover.hygiene"
    public static let popoverHappiness = "popover.happiness"
    public static let popoverPlaceholder = "popover.placeholder"
    public static let popoverSayHi = "popover.sayHi"
    public static let popoverSend = "popover.send"
    public static let popoverSettings = "popover.settings"
    public static let popoverDay = "popover.day"
    public static let petAccessibilityLabel = "pet.accessibility.label"

    // Menus
    public static let menuSettings = "menu.settings"
    public static let menuAbout = "menu.about"
    public static let menuHide = "menu.hide"
    public static let menuQuit = "menu.quit"
    public static let settingsTitle = "settings.title"

    // Tabs
    public static let tabPet = "tab.pet"
    public static let tabAI = "tab.ai"
    public static let tabGeneral = "tab.general"
    public static let tabAbout = "tab.about"

    // Settings — pet
    public static let settingsSpecies = "settings.species"
    public static let settingsIdentity = "settings.identity"
    public static let settingsName = "settings.name"
    public static let settingsPersonality = "settings.personality"
    public static let personalityLazy = "settings.personality.lazy"
    public static let personalityHyper = "settings.personality.hyper"
    public static let personalityGrumpy = "settings.personality.grumpy"
    public static let personalityCustom = "settings.personality.custom"
    public static let personalityCustomPrompt = "settings.personality.customPrompt"
    public static let settingsThisPet = "settings.thisPet"
    public static let settingsDaysTogether = "settings.daysTogether"
    public static let settingsPoopOnBar = "settings.poopOnBar"
    public static let settingsResetPet = "settings.resetPet"

    // Settings — AI
    public static let settingsBrain = "settings.brain"
    public static let settingsRefresh = "settings.refresh"
    public static let settingsPreferOnDevice = "settings.preferOnDevice"
    public static let settingsOnDeviceHelp = "settings.onDeviceHelp"
    public static let settingsProvider = "settings.provider"
    public static let settingsModel = "settings.model"
    public static let settingsBaseURL = "settings.baseURL"
    public static let settingsAPIKey = "settings.apiKey"
    public static let settingsKeyStored = "settings.keyStored"
    public static let settingsNoKey = "settings.noKey"
    public static let settingsAddKey = "settings.addKey"
    public static let settingsReplaceKey = "settings.replaceKey"
    public static let settingsRemoveKey = "settings.removeKey"
    public static let settingsSave = "settings.save"
    public static let settingsLanguage = "settings.language"
    public static let settingsStartup = "settings.startup"
    public static let settingsLaunchAtLogin = "settings.launchAtLogin"
    public static let settingsLaunchAtLoginHelp = "settings.launchAtLoginHelp"
    public static let settingsBehaviour = "settings.behaviour"
    public static let settingsScriptedLines = "settings.scriptedLines"
    public static let settingsScriptedLinesHelp = "settings.scriptedLinesHelp"
    public static let settingsLanguageHelp = "settings.languageHelp"
    public static let settingsUILanguage = "settings.uiLanguage"
    public static let settingsConversation = "settings.conversation"
    public static let settingsFollowSystem = "settings.followSystem"
    public static let settingsPrivacyNote = "settings.privacyNote"

    // Settings — general
    public static let settingsAppearance = "settings.appearance"
    public static let settingsReduceMotion = "settings.reduceMotion"
    public static let settingsReduceMotionHelp = "settings.reduceMotionHelp"
    public static let settingsTouchBar = "settings.touchBar"
    public static let settingsPresence = "settings.presence"
    public static let settingsPresenceAlways = "settings.presenceAlways"
    public static let settingsPresenceActive = "settings.presenceActive"
    public static let settingsPresenceHelp = "settings.presenceHelp"

    // Settings — about
    public static let settingsVersion = "settings.version"
    public static let settingsCodename = "settings.codename"

    // Onboarding
    public static let onboardingWelcome = "onboarding.welcome"
    public static let onboardingMeetCompanion = "onboarding.meetCompanion"
    public static let onboardingChooseSpecies = "onboarding.chooseSpecies"
    public static let onboardingWhatName = "onboarding.whatName"
    public static let onboardingWhereItLives = "onboarding.whereItLives"
    public static let onboardingLivesHelp = "onboarding.livesHelp"
    public static let onboardingChangeLater = "onboarding.changeLater"
    public static let onboardingContinue = "onboarding.continue"
    public static let onboardingBack = "onboarding.back"
    public static let onboardingLetItLoose = "onboarding.letItLoose"

    // No Touch Bar
    public static let noTouchBarTitle = "noTouchBar.title"
    public static let noTouchBarBody = "noTouchBar.body"
    public static let commonQuit = "common.quit"

    // Species
    public static let speciesCat = "species.cat"
    public static let speciesDog = "species.dog"
    public static let speciesCapybara = "species.capybara"
    public static let speciesBear = "species.bear"
    public static let speciesMonkey = "species.monkey"
    public static let speciesRat = "species.rat"

    // AI mode selection
    public static let modeOnDevice = "mode.onDevice"
    public static let modeOnDeviceSubtitle = "mode.onDevice.subtitle"
    public static let modeCloud = "mode.cloud"
    public static let modeCloudSubtitle = "mode.cloud.subtitle"
    public static let modeOwnKey = "mode.ownKey"
    public static let modeOwnKeySubtitle = "mode.ownKey.subtitle"
    public static let settingsAIMode = "settings.aiMode"
    public static let settingsCloudFree = "settings.cloudFree"
    public static let settingsCloudLimitReached = "settings.cloudLimitReached"
    public static let settingsCloudUnavailable = "settings.cloudUnavailable"
    public static let settingsCloudDeviceReset = "settings.cloudDeviceReset"
    public static let settingsAdvanced = "settings.advanced"
    public static let settingsModeUnavailable = "settings.modeUnavailable"

    // Brain
    public static let brainOnDevice = "brain.onDevice"
    public static let brainOpenAICompatible = "brain.openAICompatible"
    public static let brainAnthropic = "brain.anthropic"
    public static let brainScripted = "brain.scripted"
}
