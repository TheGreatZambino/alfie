import SwiftUI

/// The More tab: every tracked module that isn't pinned to the tab bar.
struct MoreView: View {
    let modules: [TrackedModule]
    /// Whether the Finances row also covers Retirement.
    let financesIncludesRetirement: Bool
    let open: (TrackedModule) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("MORE")
                            .eyebrowStyle()
                        Text("Everything else")
                            .font(.screenHeadline)
                            .foregroundStyle(Color.ink)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(minHeight: 84)
                    .padding(.top, 8)

                    VStack(spacing: 0) {
                        ForEach(Array(modules.enumerated()), id: \.element) { index, module in
                            if index > 0 { Divider().overlay(Color.hairline) }
                            row(for: module)
                        }
                    }
                    .cardStyle()

                    Text("Choose which sections get a tab from Customize on the Overview.")
                        .font(.rowDetail)
                        .foregroundStyle(Color.inkTertiary)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 90)
            }
            .background(Color.paper)
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private func row(for module: TrackedModule) -> some View {
        Button { open(module) } label: {
            HStack(spacing: 14) {
                IconBadge(systemName: module.icon, color: module.pillarColor, size: 40, shape: .roundedSquare(radius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    Text(module.displayName)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.ink)
                    if module == .finance && financesIncludesRetirement {
                        Text("Includes Retirement")
                            .font(.rowDetail)
                            .foregroundStyle(Color.inkTertiary)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.inkQuaternary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

extension TrackedModule {
    /// The module's pillar color.
    var pillarColor: Color {
        self == .retirement ? .retirement : tab.pillarColor
    }
}
