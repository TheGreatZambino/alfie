import SwiftUI
import MessageUI

/// Where friends download Alfie Track, and the text sent with the link.
enum AppShare {
    /// Numeric App Store ID (the digits after "id" in the app's App Store URL).
    /// Set this once the app is live so shared links open the product page directly.
    static let appStoreID = "6802048569"

    static var downloadURL: URL {
        if !appStoreID.isEmpty, let url = URL(string: "https://apps.apple.com/app/id\(appStoreID)") { return url }
        return URL(string: "https://apps.apple.com/search?term=Alfie%20Track")!
    }

    static let message = "I've been tracking my workouts, food and reading with Alfie Track. Get it here:"
}

/// The system Messages composer prefilled with the download link.
struct MessageComposer: UIViewControllerRepresentable {
    var body: String
    var onFinish: () -> Void

    static var canSendText: Bool { MFMessageComposeViewController.canSendText() }

    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let controller = MFMessageComposeViewController()
        controller.body = body
        controller.messageComposeDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: MFMessageComposeViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        let onFinish: () -> Void
        init(onFinish: @escaping () -> Void) { self.onFinish = onFinish }
        func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
            onFinish()
        }
    }
}

/// "Text Alfie Track to a friend": opens Messages with the link, or the share sheet where texting isn't available.
struct InviteFriendButton<Label: View>: View {
    @State private var showComposer = false
    @ViewBuilder var label: () -> Label

    var body: some View {
        if MessageComposer.canSendText {
            Button(action: { showComposer = true }, label: label)
                .sheet(isPresented: $showComposer) {
                    MessageComposer(body: "\(AppShare.message) \(AppShare.downloadURL.absoluteString)") { showComposer = false }
                        .ignoresSafeArea()
                }
        } else {
            ShareLink(item: AppShare.downloadURL, message: Text(AppShare.message), label: label)
        }
    }
}
