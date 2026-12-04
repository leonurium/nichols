import SwiftUI
import AppKit
import Combine
import NicholsKernel
import NicholsPet
import NicholsTouchBar

/// Renders the Touch Bar composition offscreen to PNG so the pet art and layout
/// can be reviewed without hardware. Run: swift run --target ... (or via test).
@MainActor
final class PreviewModel: AppModelProtocol {
    let objectWillChange = ObservableObjectPublisher()
    var petName = "Mochi"
    var species: Species = .cat
    var pose: Pose = .rest
    var personality: Personality = .lazy
    var mood: Mood = .happy
    var bubbleText: String? = "Best day ever."
    var mouthCurve: Double = 0.1
    var reduceMotion = true
    var canPlay = true
    var isSleeping = false
    var poopCount = 0
    var scene: PlaySession = .resting

    func barActionTapped(_ action: String) {}
    func canvasTapped(atFraction x: Double) {}
    func canvasDragged(toFraction x: Double, velocity: Double) {}
    func canvasLongPressed(atFraction x: Double) {}
    func canvasTouchEnded(atFraction x: Double) {}
    func canvasTouchCancelled() {}
    func touchBarPetToggledFromTray(enabled: Bool) {}
    func barTapped(atX x: CGFloat, width: CGFloat) {}
    func tapPet() {}
    func feed() {}
    func play() {}
    func clean() {}
    func toggleSleep() {}
    func talk() {}
}

enum SnapshotRenderer {
    static func render(_ view: some View, size: CGSize, scale: CGFloat = 2) -> Data? {
        MainActor.assumeIsolated {
            let wrapped = view
                .frame(width: size.width, height: size.height)
                .environment(\.colorScheme, .dark)
            let hosting = NSHostingView(rootView: wrapped)
            hosting.frame = NSRect(origin: .zero, size: size)

            let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds)
            guard let rep else { return nil }
            hosting.cacheDisplay(in: hosting.bounds, to: rep)
            return rep.representation(using: .png, properties: [:])
        }
    }

    /// Renders one species/pose into a single strip for review.
    @MainActor
    static func renderSpeciesStrip(species: Species, poses: [Pose], path: String) -> Bool {
        let cellW: CGFloat = 120
        let h: CGFloat = 40
        let width = cellW * CGFloat(poses.count)
        let view = HStack(spacing: 0) {
            ForEach(Array(poses.enumerated()), id: \.offset) { _, pose in
                AnimatedPet(species: species, pose: pose, personality: .lazy, reduceMotion: true)
                    .frame(width: cellW, height: h)
            }
        }
        .frame(width: width, height: h)
        .background(Color(red: 0.04, green: 0.04, blue: 0.05))

        guard let data = render(view, size: CGSize(width: width, height: h)) else { return false }
        return (try? data.write(to: URL(fileURLWithPath: path))) != nil
    }

    @MainActor
    static func renderBar(path: String) -> Bool {
        let model = PreviewModel()
        let view = PetBarView(model: model, width: 1085)
        guard let data = render(view, size: CGSize(width: 1085, height: 30), scale: 2) else { return false }
        return (try? data.write(to: URL(fileURLWithPath: path))) != nil
    }

    /// All three species side by side at true bar scale (30 pt tall), to check
    /// silhouette distinctness at the size users actually see.
    @MainActor
    static func renderSpeciesLegend(path: String) -> Bool {
        let width: CGFloat = 360
        let height: CGFloat = 30
        let view = HStack(spacing: 12) {
            ForEach(Species.allCases) { species in
                AnimatedPet(species: species, pose: .rest, personality: .lazy, reduceMotion: true)
                    .frame(width: 100, height: 28)
            }
        }
        .frame(width: width, height: height)
        .background(Color(red: 0.04, green: 0.04, blue: 0.05))
        guard let data = render(view, size: CGSize(width: width, height: height), scale: 4) else { return false }
        return (try? data.write(to: URL(fileURLWithPath: path))) != nil
    }
}

/// Dev-only preview renderer. Kept in its own directory and excluded from the
/// app bundle so release builds are unaffected.
enum SnapshotToolMain {
    @MainActor
    static func run() {
        let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "build/previews"
        try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

        let poses: [Pose] = [.rest, .happy, .hungry, .sleepy, .sleeping, .dirty, .sad, .eating, .playing]
        for species in Species.allCases {
            let path = "\(outDir)/\(species.rawValue)-poses.png"
            let ok = SnapshotRenderer.renderSpeciesStrip(species: species, poses: poses, path: path)
            print("\(species.rawValue): \(ok ? "ok" : "FAILED") -> \(path)")
        }

        let barPath = "\(outDir)/bar.png"
        print("bar: \(SnapshotRenderer.renderBar(path: barPath) ? "ok" : "FAILED") -> \(barPath)")

        let legendPath = "\(outDir)/species-legend.png"
        print("legend: \(SnapshotRenderer.renderSpeciesLegend(path: legendPath) ? "ok" : "FAILED") -> \(legendPath)")
    }
}

MainActor.assumeIsolated { SnapshotToolMain.run() }
