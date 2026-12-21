import Foundation

/// Specific muscles drawn on the body diagram.
enum Muscle: String, CaseIterable, Identifiable {
    case chest, shoulders, traps, lats, lowerBack
    case biceps, triceps, forearms
    case abs, obliques
    case glutes, quads, hamstrings, calves

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .chest: return "Chest"
        case .shoulders: return "Shoulders"
        case .traps: return "Traps"
        case .lats: return "Lats"
        case .lowerBack: return "Lower Back"
        case .biceps: return "Biceps"
        case .triceps: return "Triceps"
        case .forearms: return "Forearms"
        case .abs: return "Abs"
        case .obliques: return "Obliques"
        case .glutes: return "Glutes"
        case .quads: return "Quads"
        case .hamstrings: return "Hamstrings"
        case .calves: return "Calves"
        }
    }
}

enum BodyPose: String, CaseIterable, Identifiable {
    case front, side, back
    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    /// Muscles that are visible from this angle.
    var visibleMuscles: Set<Muscle> {
        switch self {
        case .front: return [.chest, .shoulders, .traps, .biceps, .forearms, .abs, .obliques, .quads, .calves]
        case .back: return [.traps, .shoulders, .triceps, .forearms, .lats, .lowerBack, .glutes, .hamstrings, .calves]
        case .side: return Set(Muscle.allCases.filter { $0 != .obliques })
        }
    }

    var next: BodyPose {
        switch self {
        case .front: return .side
        case .side: return .back
        case .back: return .front
        }
    }
}

/// How hard each muscle was worked in a session, derived from the exercises and sets logged.
struct MuscleActivation {
    /// Weighted working-set score per muscle.
    private(set) var scores: [Muscle: Double] = [:]
    /// Working sets that hit the muscle as a primary mover.
    private(set) var primarySets: [Muscle: Int] = [:]

    init(session: WorkoutSession) {
        var setsByExercise: [ObjectIdentifier: (exercise: Exercise, sets: Int)] = [:]
        for loggedSet in session.sets ?? [] {
            guard let exercise = loggedSet.exercise else { continue }
            let key = ObjectIdentifier(exercise)
            setsByExercise[key, default: (exercise, 0)].sets += 1
        }
        for (exercise, sets) in setsByExercise.values {
            let targets = Self.targets(for: exercise)
            for muscle in targets.primary {
                scores[muscle, default: 0] += Double(sets)
                primarySets[muscle, default: 0] += sets
            }
            for muscle in targets.secondary {
                scores[muscle, default: 0] += Double(sets) * 0.4
            }
        }
    }

    var isEmpty: Bool { scores.isEmpty }

    /// 0...1 relative intensity; 0 means not worked.
    func intensity(_ muscle: Muscle) -> Double {
        guard let score = scores[muscle], let maxScore = scores.values.max(), maxScore > 0 else { return 0 }
        return min(1, 0.3 + 0.7 * score / maxScore)
    }

    var workedMuscles: [Muscle] {
        scores.sorted { $0.value > $1.value }.map(\.key)
    }

    /// The angle that shows the most work, so the diagram opens on the most relevant side.
    var bestPose: BodyPose {
        let totals = BodyPose.allCases.filter { $0 != .side }.map { pose in
            (pose, pose.visibleMuscles.reduce(0.0) { $0 + (scores[$1] ?? 0) })
        }
        return totals.max { $0.1 < $1.1 }.flatMap { $0.1 > 0 ? $0.0 : nil } ?? .front
    }

    static func targets(for exercise: Exercise) -> (primary: [Muscle], secondary: [Muscle]) {
        let name = exercise.name.lowercased()
        func has(_ words: String...) -> Bool { words.contains { name.contains($0) } }

        switch exercise.muscleGroup {
        case .chest:
            return ([.chest], [.shoulders, .triceps])
        case .back:
            var secondary: [Muscle] = [.biceps, .forearms]
            if has("deadlift", "row", "good morning", "extension") { secondary.append(.lowerBack) }
            if has("shrug", "face pull", "rear") { return ([.traps], [.shoulders]) }
            return ([.lats, .traps], secondary)
        case .shoulders:
            if has("shrug") { return ([.traps], [.shoulders]) }
            return ([.shoulders], [.triceps, .traps])
        case .arms:
            if has("tricep", "pushdown", "skull", "dip", "kickback", "close-grip", "close grip") { return ([.triceps], [.forearms]) }
            if has("curl", "bicep", "chin") { return ([.biceps, .forearms], []) }
            if has("wrist", "forearm", "grip") { return ([.forearms], []) }
            return ([.biceps, .triceps], [.forearms])
        case .legs:
            if has("calf", "calves") { return ([.calves], []) }
            if has("leg curl", "hamstring", "romanian", "stiff", "good morning") { return ([.hamstrings, .glutes], [.lowerBack]) }
            if has("hip thrust", "glute", "bridge", "kickback", "abduct") { return ([.glutes], [.hamstrings]) }
            if has("leg extension") { return ([.quads], []) }
            if has("deadlift") { return ([.hamstrings, .glutes], [.quads, .lowerBack, .traps, .forearms]) }
            return ([.quads, .glutes], [.hamstrings, .calves])
        case .core:
            if has("back extension", "superman", "bird dog") { return ([.lowerBack], [.glutes]) }
            if has("twist", "woodchop", "side", "oblique", "carry") { return ([.obliques, .abs], []) }
            return ([.abs], [.obliques])
        case .fullBody:
            return (Muscle.allCases.filter { $0 != .obliques }, [])
        case .other:
            return ([], [])
        }
    }
}

// MARK: - Diagram geometry (100 × 222 coordinate space)

enum BodyPart {
    enum Symmetry { case mirrored, centered, full }
    case ellipse(cx: Double, cy: Double, rx: Double, ry: Double)
    case poly([(Double, Double)], Symmetry)
}

enum BodyGeometry {
    static let size = CGSize(width: 100, height: 222)

    static func silhouette(for pose: BodyPose) -> [BodyPart] {
        pose == .side ? sideSilhouette : frontSilhouette
    }

    static func muscles(for pose: BodyPose) -> [(Muscle, BodyPart)] {
        switch pose {
        case .front: return frontMuscles
        case .side: return sideMuscles
        case .back: return backMuscles
        }
    }

    static let frontSilhouette: [BodyPart] = [
        .ellipse(cx: 50, cy: 15, rx: 9, ry: 11),
        .poly([(45, 24), (55, 24), (56, 36), (44, 36)], .full),
        .poly([(50, 34), (40, 35), (31, 38), (28, 46), (30, 60), (33, 72), (35, 88), (34, 100), (35, 108), (50, 112)], .centered),
        .poly([(29, 39), (24, 50), (22, 66), (21, 80), (18, 96), (15, 112), (14, 124), (19, 126), (22, 114), (25, 98), (28, 82), (30, 66), (31, 50)], .mirrored),
        .poly([(36, 106), (34, 125), (34, 145), (35, 160), (36, 172), (35, 190), (34, 206), (32, 216), (33, 220), (43, 220), (43, 214), (44, 200), (45, 185), (46, 170), (48, 150), (50, 128), (50, 108)], .mirrored),
    ]

    static let sideSilhouette: [BodyPart] = [
        .ellipse(cx: 52, cy: 15, rx: 10, ry: 11),
        .poly([(46, 24), (57, 24), (59, 37), (45, 37)], .full),
        .poly([(40, 36), (36, 48), (35, 64), (37, 80), (36, 94), (33, 108), (35, 118), (62, 118), (67, 108), (66, 92), (64, 78), (65, 62), (67, 48), (63, 38), (55, 34)], .full),
        .poly([(44, 40), (57, 40), (60, 56), (60, 74), (59, 84), (61, 98), (62, 112), (60, 124), (52, 124), (51, 110), (50, 96), (48, 82), (45, 68), (44, 54)], .full),
        .poly([(36, 112), (66, 110), (68, 130), (66, 152), (63, 166), (60, 190), (61, 208), (76, 216), (76, 220), (42, 220), (43, 210), (44, 190), (43, 170), (39, 152), (35, 130)], .full),
    ]

    static let frontMuscles: [(Muscle, BodyPart)] = [
        (.chest, .poly([(49, 42), (40, 41), (33, 44), (32, 52), (36, 58), (44, 58), (49, 55)], .mirrored)),
        (.shoulders, .poly([(30, 38), (26, 41), (24, 50), (26, 58), (31, 54), (32, 45)], .mirrored)),
        (.biceps, .poly([(27, 60), (24, 62), (23, 74), (26, 80), (29, 76), (30, 64)], .mirrored)),
        (.forearms, .poly([(24, 86), (21, 86), (18, 100), (16, 114), (20, 116), (23, 104), (26, 92)], .mirrored)),
        (.abs, .poly([(50, 60), (45, 60), (44, 72), (44, 86), (45, 100), (50, 102)], .centered)),
        (.obliques, .poly([(42, 62), (37, 62), (34, 76), (36, 92), (40, 98), (43, 88), (43, 74)], .mirrored)),
        (.quads, .poly([(49, 114), (42, 112), (37, 116), (35, 130), (36, 146), (41, 156), (47, 152), (49, 134)], .mirrored)),
        (.calves, .poly([(43, 166), (38, 166), (36, 180), (37, 196), (41, 196), (44, 182)], .mirrored)),
        (.traps, .poly([(50, 34), (44, 35), (38, 38), (43, 42), (50, 41)], .centered)),
    ]

    static let sideMuscles: [(Muscle, BodyPart)] = [
        (.shoulders, .poly([(44, 38), (56, 38), (60, 48), (57, 58), (48, 60), (44, 50)], .full)),
        (.chest, .poly([(60, 48), (66, 52), (67, 60), (63, 66), (59, 62), (59, 52)], .full)),
        (.biceps, .poly([(55, 62), (60, 64), (60, 78), (55, 82), (54, 70)], .full)),
        (.triceps, .poly([(46, 60), (52, 62), (53, 80), (47, 82), (44, 70)], .full)),
        (.forearms, .poly([(50, 88), (60, 88), (61, 102), (60, 120), (52, 120), (50, 104)], .full)),
        (.abs, .poly([(59, 68), (65, 68), (64, 86), (63, 102), (57, 102), (56, 86)], .full)),
        (.traps, .poly([(40, 38), (48, 35), (47, 50), (40, 60), (37, 50)], .full)),
        (.lats, .poly([(37, 60), (44, 62), (44, 80), (39, 90), (36, 76)], .full)),
        (.lowerBack, .poly([(37, 90), (43, 90), (42, 104), (36, 106)], .full)),
        (.glutes, .poly([(34, 106), (44, 104), (50, 114), (48, 128), (38, 128), (33, 118)], .full)),
        (.quads, .poly([(53, 120), (65, 118), (67, 134), (64, 150), (58, 158), (54, 140)], .full)),
        (.hamstrings, .poly([(37, 130), (47, 130), (49, 144), (48, 158), (41, 156), (36, 142)], .full)),
        (.calves, .poly([(43, 170), (50, 170), (53, 184), (51, 198), (45, 200), (42, 186)], .full)),
    ]

    static let backMuscles: [(Muscle, BodyPart)] = [
        (.traps, .poly([(50, 32), (43, 35), (35, 40), (40, 50), (50, 66)], .centered)),
        (.shoulders, .poly([(30, 38), (26, 41), (24, 50), (26, 58), (31, 54), (32, 45)], .mirrored)),
        (.triceps, .poly([(27, 60), (24, 62), (23, 74), (26, 80), (29, 76), (30, 64)], .mirrored)),
        (.forearms, .poly([(24, 86), (21, 86), (18, 100), (16, 114), (20, 116), (23, 104), (26, 92)], .mirrored)),
        (.lats, .poly([(46, 64), (38, 54), (32, 56), (33, 68), (38, 80), (46, 88)], .mirrored)),
        (.lowerBack, .poly([(50, 88), (43, 88), (40, 98), (44, 104), (50, 104)], .centered)),
        (.glutes, .poly([(50, 106), (41, 105), (35, 110), (35, 122), (42, 127), (50, 123)], .centered)),
        (.hamstrings, .poly([(49, 130), (42, 129), (36, 131), (35, 146), (40, 158), (46, 154), (49, 142)], .mirrored)),
        (.calves, .poly([(43, 164), (38, 164), (36, 178), (38, 194), (43, 190), (44, 176)], .mirrored)),
    ]
}
