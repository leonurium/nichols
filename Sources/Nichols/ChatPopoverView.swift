import SwiftUI
import NicholsKernel
import NicholsPet

struct ChatPopoverView: View {
    @ObservedObject var model: AppModel
    @State private var draft = ""
    @FocusState private var inputFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.3)
            statsGrid
            Divider().opacity(0.3)
            transcript
            Divider().opacity(0.3)
            composer
            footer
        }
        .frame(width: 320)
        .background(Color(red: 0.07, green: 0.07, blue: 0.08))
        .preferredColorScheme(.dark)
        .onReceive(NotificationCenter.default.publisher(for: .nicholsChatDidOpen)) { _ in
            inputFocused = true
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            PetCanvas(
                species: model.species,
                parameters: PoseResolver.parameters(for: model.pose, personality: model.personality)
            )
            .frame(width: 44, height: 28)
            .clipped()

            VStack(alignment: .leading, spacing: 1) {
                Text(model.petName)
                    .font(.system(size: 15, weight: .semibold))
                Text(L(LocKey.popoverDay, model.species.displayName, model.daysTogether))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            // Reachable here because an LSUIElement app's menu bar is invisible
            // unless it is frontmost, so the app-menu toggle was effectively
            // unreachable.
            // Plain text, not an SF Symbol: "touchbar" does not exist as a symbol,
            // so the button rendered as an invisible zero-width control.
            Button {
                model.setTouchBarPetEnabled(!model.touchBarPetEnabled)
            } label: {
                Text(model.touchBarPetEnabled ? "On bar" : "Off bar")
                    .font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(model.touchBarPetEnabled
                                  ? Color.accentColor.opacity(0.85)
                                  : Color.white.opacity(0.14))
                    )
                    .foregroundStyle(model.touchBarPetEnabled ? Color.black : Color.secondary)
            }
            .buttonStyle(.plain)
            .help(model.touchBarPetEnabled ? "Hide pet from Touch Bar" : "Show pet on Touch Bar")

            Button {
                NotificationCenter.default.post(name: .nicholsOpenSettings, object: nil)
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 13, weight: .semibold))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L(LocKey.popoverSettings))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private var statsGrid: some View {
        VStack(spacing: 5) {
            StatBar(label: L(LocKey.popoverSatiety), value: model.state.satiety, tint: .orange)
            StatBar(label: L(LocKey.popoverEnergy), value: model.state.energy, tint: .green)
            StatBar(label: L(LocKey.popoverHygiene), value: model.state.hygiene, tint: .teal)
            StatBar(label: L(LocKey.popoverHappiness), value: model.state.happiness, tint: .pink)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    let messages = model.messages().suffix(6)
                    if messages.isEmpty {
                        Text(L(LocKey.popoverSayHi, model.petName))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 4)
                    }
                    ForEach(Array(messages)) { message in
                        HStack {
                            if message.isUser { Spacer(minLength: 20) }
                            Text(message.text)
                                .font(.system(size: 12))
                                .foregroundStyle(message.isUser ? Color.white : Color(red: 0.95, green: 0.9, blue: 0.8))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(message.isUser
                                              ? Color(red: 0.20, green: 0.36, blue: 0.58)
                                              : Color.white.opacity(0.08))
                                )
                                .fixedSize(horizontal: false, vertical: true)
                            if !message.isUser { Spacer(minLength: 20) }
                        }
                        .id(message.id)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .frame(height: 150)
            .onChange(of: model.messages().count) { _ in
                if let last = model.messages().last {
                    withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
        }
    }

    private var composer: some View {
        HStack(spacing: 6) {
            TextField(L(LocKey.popoverPlaceholder), text: $draft)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                )
                .focused($inputFocused)
                .onSubmit(send)

            Button(action: send) {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 30, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color(red: 0.35, green: 0.78, blue: 0.98).opacity(draft.isEmpty ? 0.25 : 1))
                    )
            }
            .buttonStyle(.plain)
            .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityLabel(L(LocKey.popoverSend))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private var footer: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(model.brainKind == .scripted ? Color.orange : Color.green)
                .frame(width: 5, height: 5)
            Text(model.brainStatusText)
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer()
            if let error = model.lastError {
                Text(error)
                    .font(.system(size: 9))
                    .foregroundStyle(.orange)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 9)
    }

    private func send() {
        let text = draft
        draft = ""
        Task { await model.sendChat(text) }
    }
}

struct StatBar: View {
    let label: String
    let value: Double
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 58, alignment: .leading)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.09))
                    Capsule()
                        .fill(tint.opacity(value <= Balance.criticalThreshold ? 0.95 : 0.75))
                        .frame(width: max(2, geo.size.width * CGFloat(value / 100)))
                }
            }
            .frame(height: 5)

            Text("\(Int(value.rounded()))")
                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 24, alignment: .trailing)
        }
        .accessibilityElement()
        .accessibilityLabel("\(label), \(Int(value.rounded()))%")
    }
}
