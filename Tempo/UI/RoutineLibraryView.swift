import SwiftUI

struct RoutineLibraryView: View {
    @Bindable var store: RoutineStore
    @State private var showingEditor = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: TempoTheme.sectionSpacing) {
                    HStack(spacing: 9) {
                        TempoMark(size: 26)
                        Text("CueFit").font(.system(size: 24, weight: .bold, design: .rounded)).tracking(-1)
                        Spacer()
                        NavigationLink { WorkoutHistoryView() } label: {
                            Image(systemName: "clock.arrow.circlepath").font(.system(size: 20)).frame(width: 44, height: 44)
                        }.accessibilityLabel("Workout history").accessibilityIdentifier("workout-history")
                        NavigationLink { WorkoutSettingsView() } label: {
                            Image(systemName: "slider.horizontal.3").font(.system(size: 20)).frame(width: 44, height: 44)
                        }.accessibilityLabel("Workout settings").accessibilityIdentifier("workout-settings")
                    }.padding(.top, 4)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Your pace. Your practice.").font(TempoTheme.pageTitle)
                        Text("Make room for movement.").font(.footnote).foregroundStyle(TempoTheme.muted)
                    }

                    ChallengeLibrarySection()

                    HStack {
                        Text("Your routines").font(.system(.headline, design: .rounded, weight: .bold))
                        Text("\(store.routines.count)").font(.system(.caption, design: .monospaced, weight: .bold))
                            .padding(.horizontal, 9).padding(.vertical, 5).background(TempoTheme.line, in: Capsule())
                        Spacer()
                        NavigationLink { RoutineCatalogView(store: store) } label: {
                            Text("Browse").font(.subheadline.bold()).frame(minHeight: 44)
                        }.accessibilityIdentifier("browse-routines")
                    }.padding(.bottom, -8)

                    if store.routines.isEmpty {
                        VStack(alignment: .leading, spacing: 16) {
                            Image(systemName: "figure.cooldown").font(.system(size: 28))
                            Text("Start with a little movement.").font(.system(.title2, design: .rounded, weight: .semibold))
                            Text("Add your exercises and a moment to catch your breath. Your first routine starts here.")
                                .foregroundStyle(TempoTheme.muted)
                        }
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        .background(.white, in: RoundedRectangle(cornerRadius: 26))
                    } else {
                        LazyVGrid(columns: dynamicTypeSize.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 280), spacing: 12)], spacing: 12) {
                            ForEach(Array(store.routines.enumerated()), id: \.element.id) { index, routine in
                                NavigationLink {
                                    RoutineDetailView(store: store, routineID: routine.id)
                                } label: {
                                    RoutineCard(routine: routine, featured: index == 0)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("routine-\(routine.name)")
                                .contextMenu {
                                    Button("Duplicate", systemImage: "plus.square.on.square") { Task { await store.duplicate(routine) } }
                                }
                            }
                        }
                    }

                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "waveform").font(.system(size: 15))
                        Text("Audio cues guide every interval.")
                            .font(.system(.footnote, design: .rounded))
                    }
                    .foregroundStyle(TempoTheme.muted).padding(.horizontal, 6).padding(.bottom, 8)
                }
                .padding(.horizontal, TempoTheme.pageInset)
            }
            .tempoBackground()
            .foregroundStyle(TempoTheme.ink)
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(title: "Create routine", symbol: "plus") { showingEditor = true }
                    .accessibilityIdentifier("create-routine")
                    .padding(.horizontal, TempoTheme.pageInset).padding(.vertical, 8)
                    .background(TempoTheme.paper)
            }
            .sheet(isPresented: $showingEditor) {
                RoutineEditorView(store: store, routine: Routine(name: "", steps: []), isNew: true)
            }
            .alert("Unable to save routines", isPresented: Binding(get: { store.errorMessage != nil && !showingEditor }, set: { if !$0 { store.errorMessage = nil } })) {
                Button("OK") { store.errorMessage = nil }
            } message: { Text(store.errorMessage ?? "") }
        }
    }
}

private struct RoutineCard: View {
    let routine: Routine
    let featured: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ExerciseIconView(icon: routine.selectedIcon, size: 32)
                    .font(.system(size: 23, weight: .medium))
                    .accessibilityLabel("\(routine.selectedIcon.title) routine icon")
                    .accessibilityIdentifier("routine-icon-\(routine.selectedIcon.rawValue)")
                    .frame(width: 44, height: 44)
                    .background(TempoTheme.ink.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 4) {
                    Text(routine.name).font(.system(.headline, design: .rounded))
                    Text("\(routine.exerciseCount) \(routine.exerciseCount == 1 ? "exercise" : "exercises") · \(routine.steps.count - routine.exerciseCount) \(routine.steps.count - routine.exerciseCount == 1 ? "rest interval" : "rest intervals")")
                        .font(.caption).foregroundStyle(TempoTheme.muted)
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
            }
            HStack(spacing: 14) {
                Label(DurationText.short(routine.totalSeconds), systemImage: "timer")
                    .font(.system(.footnote, design: .monospaced, weight: .medium))
                    .fixedSize(horizontal: true, vertical: false)
                HStack(spacing: 4) {
                    ForEach(routine.steps.prefix(18)) { step in
                        Capsule().fill(step.kind == .rest ? TempoTheme.ink.opacity(0.15) : TempoTheme.ink)
                            .frame(maxWidth: step.kind == .rest ? 7 : .infinity).frame(height: 4)
                    }
                }.accessibilityHidden(true)
            }
        }
        .padding(16)
        .background(featured ? TempoTheme.lime : .white, in: RoundedRectangle(cornerRadius: 20))
        .foregroundStyle(TempoTheme.ink)
        .accessibilityElement(children: .combine)
    }
}
