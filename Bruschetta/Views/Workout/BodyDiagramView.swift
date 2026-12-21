import SwiftUI

/// Closed Catmull-Rom spline through the points, scaled into `rect`.
private func smoothPath(_ points: [CGPoint]) -> Path {
    var path = Path()
    let n = points.count
    guard n > 2 else { return path }
    path.move(to: points[0])
    for i in 0..<n {
        let p0 = points[(i - 1 + n) % n], p1 = points[i], p2 = points[(i + 1) % n], p3 = points[(i + 2) % n]
        let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
        let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
        path.addCurve(to: p2, control1: c1, control2: c2)
    }
    path.closeSubpath()
    return path
}

private struct BodyPartShape: Shape {
    let part: BodyPart

    func path(in rect: CGRect) -> Path {
        let sx = rect.width / BodyGeometry.size.width
        let sy = rect.height / BodyGeometry.size.height
        func scaled(_ p: (Double, Double)) -> CGPoint { CGPoint(x: rect.minX + p.0 * sx, y: rect.minY + p.1 * sy) }
        switch part {
        case let .ellipse(cx, cy, rx, ry):
            return Path(ellipseIn: CGRect(x: rect.minX + (cx - rx) * sx, y: rect.minY + (cy - ry) * sy, width: 2 * rx * sx, height: 2 * ry * sy))
        case let .poly(points, symmetry):
            let mirror = points.reversed().map { (100 - $0.0, $0.1) }
            switch symmetry {
            case .full:
                return smoothPath(points.map(scaled))
            case .centered:
                return smoothPath((points + mirror.dropFirst().dropLast()).map(scaled))
            case .mirrored:
                var path = smoothPath(points.map(scaled))
                path.addPath(smoothPath(mirror.map(scaled)))
                return path
            }
        }
    }
}

/// A stylized human figure with the worked muscles highlighted. Swipe or tap to rotate between
/// front, side and back views.
struct BodyDiagramView: View {
    let activation: MuscleActivation

    @State private var pose: BodyPose
    @State private var angle: Double = 0
    @State private var isRotating = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(activation: MuscleActivation) {
        self.activation = activation
        _pose = State(initialValue: activation.bestPose)
    }

    var body: some View {
        VStack(spacing: 14) {
            figure
                .frame(height: 360)
                .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 24).onEnded { value in
                        rotate(to: value.translation.width < 0 ? pose.next : previous(pose))
                    }
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Muscles worked, \(pose.title) view")
                .accessibilityValue(activation.workedMuscles.map(\.displayName).joined(separator: ", "))

            Picker("View", selection: Binding(get: { pose }, set: { rotate(to: $0) })) {
                ForEach(BodyPose.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)

            Text("Swipe the figure to rotate")
                .font(.caption)
                .foregroundStyle(Color.inkTertiary)
        }
    }

    private var figure: some View {
        let aspect = BodyGeometry.size.width / BodyGeometry.size.height
        return ZStack {
            ForEach(Array(BodyGeometry.silhouette(for: pose).enumerated()), id: \.offset) { _, part in
                BodyPartShape(part: part).fill(Color.fill.opacity(2.2))
            }
            ForEach(Array(BodyGeometry.muscles(for: pose).enumerated()), id: \.offset) { _, entry in
                let intensity = activation.intensity(entry.0)
                BodyPartShape(part: entry.1)
                    .fill(intensity > 0 ? Color.training.opacity(intensity) : Color.fill.opacity(1.2))
                BodyPartShape(part: entry.1)
                    .stroke(intensity > 0 ? Color.training : Color.inkTertiary.opacity(0.25), lineWidth: 0.8)
            }
        }
        .aspectRatio(aspect, contentMode: .fit)
        .frame(maxWidth: .infinity)
    }

    private func previous(_ pose: BodyPose) -> BodyPose {
        switch pose {
        case .front: return .back
        case .side: return .front
        case .back: return .side
        }
    }

    private func rotate(to newPose: BodyPose) {
        guard newPose != pose, !isRotating else { return }
        if reduceMotion { pose = newPose; return }
        isRotating = true
        withAnimation(.easeIn(duration: 0.16)) { angle = 90 } completion: {
            pose = newPose
            angle = -90
            withAnimation(.easeOut(duration: 0.2)) { angle = 0 } completion: { isRotating = false }
        }
    }
}

/// Card with the diagram and a list of muscles worked.
struct MusclesWorkedCard: View {
    let session: WorkoutSession

    var body: some View {
        let activation = MuscleActivation(session: session)
        if !activation.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                Text("Muscles Worked")
                    .font(.headline)
                    .foregroundStyle(Color.ink)

                BodyDiagramView(activation: activation)

                FlowChips(items: activation.workedMuscles.map { muscle in
                    (muscle.displayName, activation.intensity(muscle))
                })
            }
            .cardStyle()
        }
    }
}

private struct FlowChips: View {
    let items: [(String, Double)]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(items, id: \.0) { name, intensity in
                Text(name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(intensity > 0.6 ? Color.white : Color.ink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity)
                    .background(Capsule().fill(Color.training.opacity(max(0.15, intensity))))
            }
        }
    }
}
