import Combine
import Foundation

/// Bridges an `AppModelProtocol` existential into something `@ObservedObject`
/// can hold on macOS 13. Forwards the model's `objectWillChange` as its own.
@MainActor
public final class ModelObserver: ObservableObject {
    public let model: AppModelProtocol
    private var cancellable: AnyCancellable?

    public init(model: AppModelProtocol) {
        self.model = model
        cancellable = model.objectWillChange.sink { [weak self] (_: Void) in
            self?.objectWillChange.send()
        }
    }
}
