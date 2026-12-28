import SwiftUI

struct RoutineCatalogView: View {
    @Bindable var store: RoutineStore
    @Environment(RoutineCatalogStore.self) private var catalog
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TempoTheme.sectionSpacing) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Ready-made routines.").font(TempoTheme.pageTitle)
                    Text("Add one to your library, then make it your own.")
                        .font(.footnote).foregroundStyle(TempoTheme.muted)
                }
                if catalog.loading && catalog.catalog == nil { ProgressView("Loading routines…").frame(maxWidth: .infinity) }
                if let message = catalog.message {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(message).font(.subheadline)
                        Button("Try again") { Task { await catalog.refresh() } }
                    }.padding(16).background(.white, in: RoundedRectangle(cornerRadius: 20))
                }
                if let routines = catalog.catalog?.routines, routines.isEmpty {
                    ContentUnavailableView("More routines are on the way", systemImage: "figure.cooldown", description: Text("Check back soon."))
                }
                LazyVGrid(columns: dynamicTypeSize.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 280), spacing: 12)], spacing: 12) {
                    ForEach(catalog.catalog?.routines ?? []) { routine in
                        NavigationLink {
                            RoutineCatalogDetailView(store: store, routine: routine)
                        } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 10) {
                                    ExerciseIconView(icon: routine.selectedIcon, size: 32)
                                    Text(routine.name).font(.system(.headline, design: .rounded))
                                    Spacer(minLength: 0)
                                    Image(systemName: "arrow.up.right").font(.caption.bold())
                                }
                                Text("\(routine.exerciseCount) \(routine.exerciseCount == 1 ? "exercise" : "exercises") · \(DurationText.short(routine.totalSeconds))")
                                    .font(.system(.subheadline, design: .rounded, weight: .medium))
                                if !routine.summary.isEmpty { Text(routine.summary).font(.footnote).foregroundStyle(TempoTheme.muted) }
                            }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                                .background(TempoTheme.lime, in: RoundedRectangle(cornerRadius: 20))
                        }.buttonStyle(.plain).accessibilityIdentifier("routine-catalog-\(routine.id)")
                    }
                }
            }.padding(TempoTheme.pageInset)
        }
        .tempoBackground().foregroundStyle(TempoTheme.ink)
        .navigationTitle("Routines").navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
        .task { await catalog.refresh() }.refreshable { await catalog.refresh() }
    }
}

private struct RoutineCatalogDetailView: View {
    @Bindable var store: RoutineStore
    let routine: RoutineDefinition
    @State private var adding = false
    @State private var addedID: UUID?

    /// Copies already in the library. Adding never replaces or edits them.
    private var existing: [Routine] { store.routines.filter { $0.catalogID == routine.id } }
    private var hasNewerVersion: Bool { !existing.isEmpty && !existing.contains { ($0.catalogRevision ?? 0) >= routine.revision } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TempoTheme.sectionSpacing) {
                HStack(spacing: 10) {
                    ExerciseIconView(icon: routine.selectedIcon, size: 32)
                    Text(routine.name).font(TempoTheme.pageTitle).fixedSize(horizontal: false, vertical: true)
                }.padding(.top, 4)
                if !routine.summary.isEmpty { Text(routine.summary).font(.subheadline).foregroundStyle(TempoTheme.muted) }
                Text("\(routine.exerciseCount) \(routine.exerciseCount == 1 ? "exercise" : "exercises") · \(routine.restCount) \(routine.restCount == 1 ? "rest" : "rests") · \(DurationText.short(routine.totalSeconds))")
                    .font(.system(.subheadline, design: .rounded, weight: .medium))
                VStack(spacing: 8) {
                    ForEach(Array(routine.steps.enumerated()), id: \.offset) { _, step in
                        HStack(spacing: 12) {
                            if step.kind == .exercise {
                                ExerciseIconView(icon: step.icon.flatMap(ExerciseIcon.init(rawValue:)) ?? .strength, size: 28)
                            } else { Image(systemName: "wind").frame(width: 28, height: 28).foregroundStyle(TempoTheme.muted) }
                            Text(step.name.isEmpty ? step.kind.title : step.name).font(.system(.body, design: .rounded))
                            Spacer(minLength: 8)
                            Text(DurationText.short(step.seconds)).font(.system(.subheadline, design: .monospaced))
                        }.padding(12).frame(maxWidth: .infinity, minHeight: 44).background(.white, in: RoundedRectangle(cornerRadius: 14))
                            .accessibilityElement(children: .combine)
                    }
                }
                if let addedID {
                    NavigationLink { RoutineDetailView(store: store, routineID: addedID) } label: {
                        Label("Added to your routines · Open", systemImage: "checkmark.circle.fill")
                            .font(.system(.subheadline, design: .rounded, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 52).background(TempoTheme.mint, in: RoundedRectangle(cornerRadius: 18))
                    }.buttonStyle(.plain).accessibilityIdentifier("open-added-routine")
                } else {
                    if !existing.isEmpty {
                        Text(hasNewerVersion ? "You have an earlier version. Adding makes a new copy; your existing routine isn’t changed." :
                                "This routine is already in your library. Adding makes another copy.")
                            .font(.footnote).foregroundStyle(TempoTheme.muted).accessibilityIdentifier("routine-already-added")
                    }
                    PrimaryButton(title: existing.isEmpty ? "Add to my routines" : "Add another copy", symbol: "plus") {
                        guard !adding else { return }
                        adding = true
                        Task { addedID = await store.addFromCatalog(routine); adding = false }
                    }.disabled(adding).accessibilityIdentifier("add-catalog-routine")
                }
            }.padding(TempoTheme.pageInset)
        }
        .tempoBackground().foregroundStyle(TempoTheme.ink)
        .navigationTitle(routine.name).navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
        .alert("Unable to save routines", isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })) {
            Button("OK") { store.errorMessage = nil }
        } message: { Text(store.errorMessage ?? "") }
    }
}
