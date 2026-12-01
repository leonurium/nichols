import AppKit
import SwiftUI
import NicholsKernel
import NicholsPet

@MainActor
final class OnboardingController {
    static let shared = OnboardingController()

    private var window: NSWindow?
    private var onComplete: (() -> Void)?

    func present(model: AppModel, onComplete: @escaping () -> Void) {
        self.onComplete = onComplete
        let view = OnboardingView(model: model) { [weak self] in
            self?.finish()
        }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 420),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = L(LocKey.onboardingWelcome, Brand.displayName)
        window.center()
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: view)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = window
    }

    private func finish() {
        window?.close()
        window = nil
        onComplete?()
        onComplete = nil
    }
}

struct OnboardingView: View {
    @ObservedObject var model: AppModel
    let onDone: () -> Void
    @State private var step = 0

    var body: some View {
        VStack(spacing: 0) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(24)
            Divider()
            controls
                .padding(16)
        }
        .frame(width: 460, height: 420)
        .background(Color(red: 0.07, green: 0.07, blue: 0.08))
        .preferredColorScheme(.dark)
        .onAppear { model.petName = model.species.suggestedName }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case 0: speciesStep
        case 1: nameStep
        default: brainStep
        }
    }

    private var speciesStep: some View {
        VStack(spacing: 18) {
            Text(L(LocKey.onboardingMeetCompanion))
                .font(.system(size: 20, weight: .semibold))
            Text(L(LocKey.onboardingChooseSpecies))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            HStack(spacing: 14) {
                ForEach(Species.allCases) { species in
                    Button {
                        model.species = species
                    } label: {
                        VStack(spacing: 8) {
                            AnimatedPet(
                                species: species,
                                pose: .rest,
                                personality: model.personality
                            )
                            .frame(width: 120, height: 34)
                            Text(species.displayName)
                                .font(.system(size: 12, weight: .medium))
                        }
                        .padding(10)
                        .frame(width: 132)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(model.species == species
                                      ? Color.orange.opacity(0.18)
                                      : Color.white.opacity(0.05))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(model.species == species ? Color.orange : Color.clear, lineWidth: 1.5)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var nameStep: some View {
        VStack(spacing: 16) {
            Text(L(LocKey.onboardingWhatName))
                .font(.system(size: 20, weight: .semibold))

            TextField(L(LocKey.settingsName), text: $model.petName)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 14))
                .frame(width: 220)
                .multilineTextAlignment(.center)

            Text(L(LocKey.settingsPersonality))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.top, 4)

            Picker("Personality", selection: Binding(
                get: { preset },
                set: { setPreset($0) }
            )) {
                Text(L(LocKey.personalityLazy)).tag(0)
                Text(L(LocKey.personalityHyper)).tag(1)
                Text(L(LocKey.personalityGrumpy)).tag(2)
            }
            .pickerStyle(.segmented)
            .frame(width: 300)

            AnimatedPet(species: model.species, pose: .happy, personality: model.personality)
                .frame(width: 140, height: 34)
                .padding(.top, 6)
        }
    }

    private var brainStep: some View {
        VStack(spacing: 12) {
            Text(L(LocKey.onboardingWhereItLives))
                .font(.system(size: 20, weight: .semibold))

            Text(L(LocKey.onboardingLivesHelp, model.petName, Brand.displayName))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(width: 340)

            HStack(spacing: 6) {
                Circle()
                    .fill(model.brainKind == .scripted ? Color.orange : Color.green)
                    .frame(width: 7, height: 7)
                Text(model.brainStatusText)
                    .font(.system(size: 11))
            }
            .padding(.vertical, 6)

            Text(L(LocKey.onboardingChangeLater, "⌘,"))
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(width: 340)
        }
        .task { await model.refreshBrainStatus() }
    }

    private var preset: Int {
        switch model.personality {
        case .lazy: return 0
        case .hyper: return 1
        case .grumpy: return 2
        case .custom: return 0
        }
    }

    private func setPreset(_ index: Int) {
        switch index {
        case 0: model.personality = .lazy
        case 1: model.personality = .hyper
        default: model.personality = .grumpy
        }
    }

    private var controls: some View {
        HStack {
            if step > 0 {
                Button(L(LocKey.onboardingBack)) { step -= 1 }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if step < 2 {
                Button(L(LocKey.onboardingContinue)) { step += 1 }
                    .keyboardShortcut(.defaultAction)
            } else {
                Button(L(LocKey.onboardingLetItLoose)) { onDone() }
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}

struct NoTouchBarView: View {
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "rectangle.slash")
                .font(.system(size: 34))
                .foregroundStyle(.secondary)
            Text(L(LocKey.noTouchBarTitle, Brand.displayName))
                .font(.system(size: 16, weight: .semibold))
            Text(L(LocKey.noTouchBarBody, Brand.displayName))
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(width: 340)
            Button(L(LocKey.commonQuit)) { NSApp.terminate(nil) }
                .keyboardShortcut(.defaultAction)
                .padding(.top, 4)
        }
        .padding(24)
        .frame(width: 420, height: 220)
        .preferredColorScheme(.dark)
    }
}
