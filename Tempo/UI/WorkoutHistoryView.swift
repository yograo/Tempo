import SwiftUI

struct WorkoutHistoryView: View {
    @Environment(WorkoutStore.self) private var workouts
    @State private var deleting: WorkoutRecord?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var records: [WorkoutRecord] { workouts.archive.records.sorted { $0.endedAt > $1.endedAt } }
    private var weekly: [WorkoutRecord] { workouts.archive.thisWeek() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TempoTheme.sectionSpacing) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Your progress").font(TempoTheme.pageTitle)
                    Text("Active time includes rest, but excludes preparation and pauses.")
                        .font(.caption).foregroundStyle(TempoTheme.muted)
                }
                if !workouts.historyUnavailable {
                    let layout = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                        : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
                    layout {
                        VStack(alignment: .leading, spacing: 6) {
                            Eyebrow(text: "This week")
                            Text("\(weekly.count) \(weekly.count == 1 ? "workout" : "workouts")").font(.system(.title3, design: .rounded, weight: .semibold))
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: 6) {
                            Eyebrow(text: "Workout time")
                            Text(DurationText.short(DurationText.wholeSeconds(weekly.reduce(0) { $0 + $1.activeSeconds })))
                                .font(.system(.title3, design: .rounded, weight: .semibold)).minimumScaleFactor(0.7).lineLimit(1)
                            Text("including rest").font(.caption)
                        }.frame(maxWidth: .infinity, alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
                    }.padding(TempoTheme.pageInset).background(TempoTheme.lime, in: RoundedRectangle(cornerRadius: 20))
                }

                if let error = workouts.errorMessage {
                    VStack(alignment: .leading, spacing: 10) {
                        Label(error, systemImage: "exclamationmark.triangle")
                        Button("Retry saving") { workouts.retrySave() }
                    }.font(.subheadline).padding(16).background(.white, in: RoundedRectangle(cornerRadius: 20))
                }

                if records.isEmpty && !workouts.historyUnavailable {
                    ContentUnavailableView("Your first workout starts here", systemImage: "figure.cooldown",
                        description: Text("Finish a routine to see it here. Workouts you end early are saved too."))
                } else if !records.isEmpty {
                    Text("Recent workouts").font(.system(.title3, design: .rounded, weight: .bold))
                    LazyVGrid(columns: dynamicTypeSize.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 280), spacing: 10)], spacing: 10) {
                        ForEach(records) { record in
                            HStack(alignment: .top, spacing: 10) {
                                ExerciseIconView(icon: record.icon, size: 24)
                                    .frame(width: 38, height: 40).background(TempoTheme.paper, in: RoundedRectangle(cornerRadius: 14))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(record.routineName).font(.system(.headline, design: .rounded))
                                    Text(record.endedAt.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption).foregroundStyle(TempoTheme.muted)
                                    Text("\(record.outcome == .finished ? "Finished" : "Ended early") · \(DurationText.short(record.durationSeconds))\(record.skippedSteps > 0 ? " · \(record.skippedSteps) skipped" : "")")
                                        .font(.caption).foregroundStyle(TempoTheme.muted)
                                }
                                Spacer(minLength: 0)
                                Menu {
                                    Button("Delete workout", systemImage: "trash", role: .destructive) { deleting = record }
                                } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }
                                    .accessibilityLabel("Options for \(record.routineName) workout")
                            }
                            .padding(14).background(.white, in: RoundedRectangle(cornerRadius: 18))
                            .accessibilityElement(children: .contain)
                            .accessibilityIdentifier("history-\(record.routineName)")
                        }
                    }
                }
            }.padding(TempoTheme.pageInset)
        }
        .tempoBackground().foregroundStyle(TempoTheme.ink)
        .navigationTitle("Workout history").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .confirmationDialog("Delete this workout from history?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Delete workout", role: .destructive) {
                if let deleting { workouts.delete(deleting.id) }
                deleting = nil
            }
        }
    }
}
