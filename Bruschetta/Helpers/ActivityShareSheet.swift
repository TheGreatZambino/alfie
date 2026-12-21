import UIKit

/// Presents the system share sheet for a set of already-written files (e.g. a multi-file data
/// export). `ShareLink` can't defer building its items until the user taps, and wrapping
/// `UIActivityViewController` in a SwiftUI `.sheet` shows an empty full-height sheet while it
/// loads, so it is presented directly from UIKit.
enum ActivityShareSheet {
    @MainActor
    static func present(items: [Any]) {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        guard var presenter = scene?.keyWindow?.rootViewController else { return }
        // Settings and Bills are themselves inside a sheet, so present from the topmost controller.
        while let presented = presenter.presentedViewController, !presented.isBeingDismissed {
            presenter = presented
        }

        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        // iPad shows the share sheet as a popover and crashes without an anchor.
        if let popover = controller.popoverPresentationController {
            popover.sourceView = presenter.view
            popover.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        presenter.present(controller, animated: true)
    }
}
