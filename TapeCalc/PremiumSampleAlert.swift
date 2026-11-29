import SwiftUI
import UIKit

@MainActor
struct PremiumSampleAlert: UIViewRepresentable {
    @ObservedObject var model: TapeModel

    func makeUIView(context: Context) -> Anchor {
        let view = Anchor()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: Anchor, context: Context) {
        view.update(model: model)
    }

    final class Anchor: UIView {
        private struct Presentation {
            let id: UUID
            let alert: UIAlertController
            var confirmed: Bool? = nil
        }

        private weak var model: TapeModel?
        private var presentation: Presentation?
        private var updateTask: Task<Void, Never>?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            scheduleUpdate()
        }

        func update(model: TapeModel) {
            self.model = model
            scheduleUpdate()
        }

        private func scheduleUpdate() {
            guard updateTask == nil,
                  presentation?.id != model?.premiumSampleID || presentation?.confirmed != nil else { return }
            updateTask = Task { [weak self] in
                while self?.updatePresentation() == true {
                    try? await Task.sleep(for: .milliseconds(25))
                }
                self?.updateTask = nil
            }
        }

        private func updatePresentation() -> Bool {
            let requestID = model?.premiumSampleID
            if let current = presentation {
                let alert = current.alert
                if current.id == requestID {
                    guard let confirmed = current.confirmed else { return false }
                    if alert.isBeingDismissed || alert.presentingViewController != nil || alert.viewIfLoaded?.window != nil {
                        return true
                    }
                    presentation = nil
                    model?.resolvePremiumSample(id: current.id, confirmed: confirmed)
                    return false
                }
                if alert.isBeingPresented || alert.isBeingDismissed { return true }
                if alert.presentingViewController != nil {
                    alert.dismiss(animated: true)
                    return true
                }
                if alert.viewIfLoaded?.window != nil { return true }
                presentation = nil
            }

            guard let requestID, var presenter = window?.rootViewController else { return false }
            while let presented = presenter.presentedViewController { presenter = presented }
            guard presenter.viewIfLoaded?.window != nil, presenter.transitionCoordinator == nil,
                  !presenter.isBeingPresented, !presenter.isBeingDismissed,
                  !(presenter is UIAlertController) else { return true }

            let alert = UIAlertController(title: L.t("premiumSamplePrompt"), message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: L.t("sampleAction"), style: .default) { [weak self] _ in
                self?.answer(true, for: requestID)
            })
            alert.addAction(UIAlertAction(title: L.t("cancel"), style: .cancel) { [weak self] _ in
                self?.answer(false, for: requestID)
            })
            presentation = Presentation(id: requestID, alert: alert)
            presenter.present(alert, animated: true)
            return false
        }

        private func answer(_ confirmed: Bool, for id: UUID) {
            guard presentation?.id == id, presentation?.confirmed == nil else { return }
            presentation?.confirmed = confirmed
            scheduleUpdate()
        }
    }
}
