import SwiftUI

/// Effort and effectiveness tiles shown side by side in the summary card.
struct WorkoutScoreTiles: View {
    let averageRPE: Double?
    let assessment: WorkoutAssessment?

    var body: some View {
        HStack(spacing: 10) {
            if let averageRPE {
                tile(label: "Effort") {
                    HStack(spacing: 6) {
                        Image(systemName: "flame.fill").foregroundStyle(Color.training)
                        Text("RPE \(averageRPE.formatted(.number.precision(.fractionLength(0...1))))")
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.ink)
                    }
                }
            }
            if let assessment {
                tile(label: "Effectiveness") {
                    HStack(spacing: 8) {
                        GradeBadge(grade: assessment.grade.foodGrade, size: 24)
                        Text("\(Int(assessment.score.rounded()))")
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.ink)
                        Text("/ 100")
                            .font(.system(size: 12))
                            .foregroundStyle(Color.inkTertiary)
                    }
                }
            }
        }
    }

    private func tile<Content: View>(label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(Color.inkTertiary)
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.fill))
        .accessibilityElement(children: .combine)
    }
}

/// Recommendations, score breakdown, progression, muscle volume and training totals.
struct WorkoutInsightsSection: View {
    let assessment: WorkoutAssessment

    var body: some View {
        VStack(spacing: 14) {
            if !assessment.recommendations.isEmpty { recommendationsCard }
            breakdownCard
            progressionCard
            if !assessment.muscles.isEmpty { muscleCard }
            totalsCard
        }
    }

    // MARK: Recommendations

    private var recommendationsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Recommendations")
                .font(.headline)
                .foregroundStyle(Color.ink)
            ForEach(assessment.recommendations) { rec in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: icon(rec.kind))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(color(rec.kind))
                        .frame(width: 22)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(rec.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.ink)
                        Text(rec.detail)
                            .font(.system(size: 13))
                            .foregroundStyle(Color.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    private func icon(_ kind: WorkoutRecommendation.Kind) -> String {
        switch kind {
        case .win: return "trophy.fill"
        case .focus: return "target"
        case .tip: return "lightbulb.fill"
        }
    }

    private func color(_ kind: WorkoutRecommendation.Kind) -> Color {
        switch kind {
        case .win: return .workoutGold
        case .focus: return .training
        case .tip: return .inkSecondary
        }
    }

    // MARK: Score breakdown

    private var breakdownCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("How It Scored")
                    .font(.headline)
                    .foregroundStyle(Color.ink)
                Spacer()
                Text("\(Int(assessment.score.rounded())) / 100")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.inkSecondary)
            }
            ForEach(assessment.components) { component in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(component.name)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(component.isTracked ? Color.ink : Color.inkTertiary)
                        Spacer()
                        Text(component.detail)
                            .font(.system(size: 12))
                            .foregroundStyle(Color.inkTertiary)
                            .multilineTextAlignment(.trailing)
                    }
                    if component.isTracked {
                        ProgressView(value: min(1, max(0, component.displayProgress)))
                            .tint(Color.training)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            Text("Skipped inputs have no data yet; the rest are re-weighted.")
                .font(.system(size: 11))
                .foregroundStyle(Color.inkTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    // MARK: Progression

    private var progressionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Progression & Frequency")
                .font(.headline)
                .foregroundStyle(Color.ink)
            ForEach(assessment.exercises) { exercise in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(exercise.name)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.ink)
                        Spacer()
                        changeBadge(exercise)
                    }
                    Text(summary(exercise))
                        .font(.system(size: 12))
                        .foregroundStyle(Color.inkTertiary)
                    if let standing = exercise.standing {
                        Text("Strength level: \(standing.level.label)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.inkSecondary)
                    }
                }
                .accessibilityElement(children: .combine)
                if exercise.id != assessment.exercises.last?.id { Divider() }
            }
            if !assessment.usedProfile {
                Text("Enter your sex, age, height and weight in the Nutrition calorie calculator to see strength levels.")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.inkTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    @ViewBuilder
    private func changeBadge(_ exercise: ExerciseInsight) -> some View {
        if let change = exercise.change {
            let percent = Int((change * 100).rounded())
            let tint: Color = change >= 0.02 ? .green : (change >= -0.03 ? .inkSecondary : .red)
            Label(percent == 0 ? "Held" : "\(percent > 0 ? "+" : "")\(percent)%",
                  systemImage: change >= 0.02 ? "arrow.up.right" : (change >= -0.03 ? "equal" : "arrow.down.right"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
        } else {
            Text("First time")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.inkTertiary)
        }
    }

    private func summary(_ exercise: ExerciseInsight) -> String {
        var parts: [String] = []
        switch exercise.measure {
        case .weight:
            parts.append("Est. max \(Int(exercise.best.rounded())) lb")
            parts.append("\(exercise.sets) sets · \(exercise.reps) reps · \(Int(exercise.volume)) lb")
        case .reps:
            parts.append("Best set \(Int(exercise.best)) reps")
            parts.append("\(exercise.sets) sets · \(exercise.reps) reps")
        case .time:
            parts.append("Longest \(Int(exercise.best))s")
            parts.append("\(exercise.sets) sets · \(Int(exercise.volume))s total")
        }
        parts.append("\(exercise.sessionsLast30Days)× in 30 days")
        if let last = exercise.lastDone {
            parts.append("last \(last.formatted(.relative(presentation: .named)))")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: Muscles

    private var muscleCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Weekly Volume by Muscle")
                .font(.headline)
                .foregroundStyle(Color.ink)
            ForEach(assessment.muscles) { load in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(load.muscle.displayName)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color.ink)
                        Spacer()
                        Text("\(load.weeklySets) sets this week · \(load.daysLast14) day\(load.daysLast14 == 1 ? "" : "s") in 14")
                            .font(.system(size: 12))
                            .foregroundStyle(Color.inkTertiary)
                    }
                    ProgressView(value: min(1, Double(load.weeklySets) / Double(WorkoutScorer.weeklySetTarget)))
                        .tint(load.weeklySets >= WorkoutScorer.weeklySetTarget ? Color.training : Color.inkTertiary)
                }
                .accessibilityElement(children: .combine)
            }
            Text("A full bar means \(WorkoutScorer.weeklySetTarget)+ hard sets in the past 7 days.")
                .font(.system(size: 11))
                .foregroundStyle(Color.inkTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    // MARK: Totals

    private var totalsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Training Totals")
                .font(.headline)
                .foregroundStyle(Color.ink)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text("").gridColumnAlignment(.leading)
                    header("7 days")
                    header("Prior 7")
                    header("28 days")
                }
                row("Sessions", assessment.thisWeek.sessions, assessment.lastWeek.sessions, assessment.fourWeeks.sessions)
                row("Sets", assessment.thisWeek.sets, assessment.lastWeek.sets, assessment.fourWeeks.sets)
                row("Reps", assessment.thisWeek.reps, assessment.lastWeek.reps, assessment.fourWeeks.reps)
                row("Volume (lb)", Int(assessment.thisWeek.volume), Int(assessment.lastWeek.volume), Int(assessment.fourWeeks.volume))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    private func header(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Color.inkTertiary)
            .gridColumnAlignment(.trailing)
    }

    private func row(_ label: String, _ a: Int, _ b: Int, _ c: Int) -> some View {
        GridRow {
            Text(label).font(.system(size: 13)).foregroundStyle(Color.inkSecondary)
            value(a, bold: true)
            value(b, bold: false)
            value(c, bold: false)
        }
    }

    private func value(_ number: Int, bold: Bool) -> some View {
        Text(number.formatted())
            .font(.system(size: 13, weight: bold ? .bold : .regular, design: .rounded))
            .foregroundStyle(Color.ink)
    }
}
