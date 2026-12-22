import SwiftUI
import SwiftData

/// Size every share card is drawn at (9:16, like a story); rendered at 3x for a crisp picture.
enum ShareCardMetrics {
    static let size = CGSize(width: 360, height: 640)
}

/// The shared "Wrapped" look: a bold gradient, soft glow shapes, a big headline, and the Alfie Track footer.
struct ShareCardFrame<Content: View>: View {
    let eyebrow: String
    let title: String
    let symbol: String
    let colors: [Color]
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(.white.opacity(0.10)).frame(width: 320).offset(x: 150, y: -240)
            Circle().fill(.black.opacity(0.10)).frame(width: 280).offset(x: -170, y: 280)
            Image(systemName: symbol)
                .font(.system(size: 200, weight: .black))
                .foregroundStyle(.white.opacity(0.07))
                .rotationEffect(.degrees(-14))
                .offset(x: 90, y: 150)

            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(eyebrow.uppercased())
                        .font(.system(size: 12, weight: .heavy)).tracking(3).opacity(0.75)
                    Text(title)
                        .font(.system(size: 38, weight: .black, design: .rounded))
                        .lineLimit(3).minimumScaleFactor(0.5)
                }
                content()
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                    Text("Alfie Track").tracking(1)
                }
                .font(.system(size: 13, weight: .bold))
                .opacity(0.8)
            }
            .padding(28)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .foregroundStyle(.white)
        .frame(width: ShareCardMetrics.size.width, height: ShareCardMetrics.size.height)
        .clipped()
    }
}

/// A big number with a small caption, the building block of every card.
struct ShareBigStat: View {
    let value: String
    let label: String
    var valueSize: CGFloat = 54

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value)
                .font(.system(size: valueSize, weight: .black, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.5)
            Text(label.uppercased())
                .font(.system(size: 11, weight: .heavy)).tracking(2).opacity(0.75)
        }
    }
}

/// A frosted row of stats.
struct ShareStatPanel: View {
    let stats: [(value: String, label: String)]

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ForEach(Array(stats.enumerated()), id: \.offset) { _, stat in
                ShareBigStat(value: stat.value, label: stat.label, valueSize: 26)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(0.16)))
    }
}

/// Previews a share card, renders it to a picture, and offers Share plus "Text the app to a friend".
struct ShareCardSheet<Card: View>: View {
    @Environment(\.dismiss) private var dismiss
    let tint: Color
    let shareTitle: String
    @ViewBuilder var card: () -> Card

    @State private var image: Image?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    card()
                        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                        .shadow(color: .black.opacity(0.2), radius: 16, y: 8)
                        .scaleEffect(0.92)
                        .frame(height: ShareCardMetrics.size.height * 0.92)

                    if let image {
                        ShareLink(item: image, preview: SharePreview(shareTitle, image: image)) {
                            Label("Share picture", systemImage: "square.and.arrow.up")
                                .font(.system(size: 16, weight: .bold)).frame(maxWidth: .infinity).padding(.vertical, 14)
                                .background(Capsule().fill(tint)).foregroundStyle(.white)
                        }
                    }
                    InviteFriendButton {
                        Label("Text Alfie Track to a friend", systemImage: "message.fill")
                            .font(.system(size: 15, weight: .semibold)).frame(maxWidth: .infinity).padding(.vertical, 12)
                            .foregroundStyle(tint)
                    }
                }
                .padding(20)
            }
            .background(Color.paper)
            .navigationTitle("Share")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .task { render() }
        }
        .tint(tint)
    }

    @MainActor
    private func render() {
        let renderer = ImageRenderer(content: card())
        renderer.scale = 3
        if let ui = renderer.uiImage { image = Image(uiImage: ui) }
    }
}

/// Toolbar-style button that presents a share sheet for a card.
struct ShareCardButton<Card: View>: View {
    let tint: Color
    let shareTitle: String
    @ViewBuilder var card: () -> Card
    @State private var show = false

    var body: some View {
        Button { show = true } label: { Image(systemName: "square.and.arrow.up") }
            .accessibilityLabel("Share")
            .sheet(isPresented: $show) { ShareCardSheet(tint: tint, shareTitle: shareTitle, card: card) }
    }
}
