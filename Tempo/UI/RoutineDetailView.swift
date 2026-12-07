import SwiftUI

struct RoutineDetailView: View {
    @Bindable var store: RoutineStore
    let routineID: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var showingEditor = false
    @State private var showingDelete = false
    @Environment(WorkoutStore.self) private var workouts
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var routine: Routine? { store.routines.first { $0.id == routineID } }

    var body: some View {
        Group {
            if let routine {
                ScrollView {
                    VStack(alignment: .leading, spacing: TempoTheme.sectionSpacing) {
                        HStack(spacing: 10) {
                            ExerciseIconView(icon: routine.selectedIcon, size: 32)
                                .accessibilityLabel("\(routine.selectedIcon.title) routine icon")
                            Text(routine.name).font(TempoTheme.pageTitle)
                                .fixedSize(horizontal: false, vertical: true)
                        }.padding(.top, 4)

                        let metrics = dynamicTypeSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(spacing: 12))
                            : AnyLayout(HStackLayout(spacing: 0))
                        metrics {
                            metric(DurationText.clock(routine.totalSeconds), label: "TOTAL TIME")
                            if !dynamicTypeSize.isAccessibilitySize {
                                Rectangle().fill(TempoTheme.ink.opacity(0.13)).frame(width: 1, height: 30)
                            }
                            metric("\(routine.exerciseCount)", label: "EXERCISES")
                            if !dynamicTypeSize.isAccessibilitySize {
                                Rectangle().fill(TempoTheme.ink.opacity(0.13)).frame(width: 1, height: 30)
                            }
                            metric(DurationText.short(routine.restSeconds), label: "REST TIME")
                        }
                        .padding(.vertical, 14).background(TempoTheme.lime, in: RoundedRectangle(cornerRadius: 24))

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("The lineup").font(.system(.title3, design: .rounded, weight: .bold))
                                Spacer()
                                Text("\(routine.steps.count) steps").font(.subheadline).foregroundStyle(TempoTheme.muted)
                            }
                            VStack(spacing: 0) {
                                ForEach(Array(routine.steps.enumerated()), id: \.element.id) { index, step in
                                    StepRow(step: step, number: routine.steps.prefix(index + 1).filter { $0.kind == .exercise }.count)
                                    if index < routine.steps.count - 1 { Divider().overlay(TempoTheme.line).padding(.leading, 48) }
                                }
                            }.padding(.horizontal, 14).padding(.vertical, 4)
                                .background(.white, in: RoundedRectangle(cornerRadius: 24))
                        }
                        Label("Spoken cues guide each step. Your timer keeps going when the screen locks.", systemImage: "speaker.wave.2")
                            .font(.footnote).foregroundStyle(TempoTheme.muted).padding(.bottom, 8)
                    }.padding(.horizontal, TempoTheme.pageInset)
                }
                .safeAreaInset(edge: .bottom) {
                    PrimaryButton(title: "Start routine", symbol: "play.fill") { workouts.start(routine) }
                        .accessibilityIdentifier("start-routine")
                        .padding(.horizontal, TempoTheme.pageInset).padding(.vertical, 8).background(TempoTheme.paper)
                }
                .sheet(isPresented: $showingEditor) { RoutineEditorView(store: store, routine: routine, isNew: false) }
            } else {
                ContentUnavailableView("Routine unavailable", systemImage: "timer")
            }
        }
        .tempoBackground().foregroundStyle(TempoTheme.ink)
        .toolbar(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { Eyebrow(text: "Your routine", color: TempoTheme.ink) }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Edit routine", systemImage: "pencil") { showingEditor = true }
                    Button("Duplicate routine", systemImage: "plus.square.on.square") { if let routine { Task { await store.duplicate(routine) } } }
                    Button("Delete routine", systemImage: "trash", role: .destructive) { showingDelete = true }
                } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }
                    .accessibilityLabel("Routine options")
            }
        }
        .confirmationDialog("Delete this routine?", isPresented: $showingDelete, titleVisibility: .visible) {
            Button("Delete routine", role: .destructive) { Task { if await store.delete(routineID) { dismiss() } } }
        } message: { Text("This will remove the routine and all of its steps.") }
    }

    private func metric(_ value: String, label: String) -> some View {
        VStack(spacing: 4) {
            Text(value).font(.system(.title3, design: .rounded, weight: .semibold)).minimumScaleFactor(0.7).lineLimit(1)
            Text(label).font(.system(.caption2, design: .monospaced, weight: .bold)).tracking(0.7)
        }.frame(maxWidth: .infinity)
    }
}
