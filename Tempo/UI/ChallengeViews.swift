import SwiftUI

struct ChallengeLibrarySection: View {
    @Environment(WorkoutStore.self) private var workouts

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Daily challenges").font(.system(.headline, design: .rounded, weight: .bold))
                Spacer()
                NavigationLink { ChallengeCatalogView() } label: { Text("Explore").font(.subheadline.bold()).frame(minHeight: 44) }
                    .accessibilityIdentifier("explore-challenges")
            }
            if workouts.challenges.isEmpty {
                NavigationLink { ChallengeCatalogView() } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "medal").font(.system(size: 26))
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Small steps. Stronger days.").font(.system(.headline, design: .rounded))
                            Text("30-day wall sit and plank plans.").font(.caption)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.right")
                    }.padding(14).background(TempoTheme.mint, in: RoundedRectangle(cornerRadius: 20))
                }.buttonStyle(.plain)
            } else {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    ForEach(workouts.challenges.reversed()) { enrollment in
                        NavigationLink { ChallengeProgressView(enrollmentID: enrollment.id) } label: {
                            HStack(spacing: 12) {
                                ExerciseIconView(icon: enrollment.challenge.selectedIcon, size: 32)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(enrollment.challenge.name).font(.system(.headline, design: .rounded))
                                    Text(challengeStatus(enrollment, now: context.date)).font(.caption).foregroundStyle(TempoTheme.muted)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.caption.bold())
                            }.padding(14).background(.white, in: RoundedRectangle(cornerRadius: 20))
                        }.buttonStyle(.plain).accessibilityIdentifier("joined-\(enrollment.challenge.id)")
                    }
                }
            }
        }
    }
}

private func challengeStatus(_ enrollment: ChallengeEnrollment, now: Date) -> String {
    if enrollment.stoppedAt != nil { return "Stopped · \(enrollment.completions.count) days completed" }
    guard enrollment.isActive(at: now) else { return "Finished · \(enrollment.completions.count) of \(enrollment.challenge.days) days completed" }
    let day = enrollment.day(at: now)
    if enrollment.isComplete(day) {
        return day == enrollment.challenge.days ? "Final day complete · Well done" : "Day \(day) complete · See you tomorrow"
    }
    return "Day \(day) of \(enrollment.challenge.days) · \(DurationText.short(enrollment.challenge.daySeconds[day - 1])) today"
}

struct ChallengeCatalogView: View {
    @Environment(ChallengeCatalogStore.self) private var catalog
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TempoTheme.sectionSpacing) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Build your next habit.").font(TempoTheme.pageTitle)
                    Text("A little more time each day. Missed days are okay.")
                        .font(.footnote).foregroundStyle(TempoTheme.muted)
                }
                if catalog.loading && catalog.catalog == nil { ProgressView("Loading challenges…").frame(maxWidth: .infinity) }
                if let message = catalog.message {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(message).font(.subheadline)
                        Button("Try again") { Task { await catalog.refresh() } }
                    }.padding(16).background(.white, in: RoundedRectangle(cornerRadius: 20))
                }
                if let challenges = catalog.catalog?.challenges, challenges.isEmpty {
                    ContentUnavailableView("More movement is on the way", systemImage: "figure.cooldown", description: Text("Check back soon for new challenges."))
                }
                LazyVGrid(columns: dynamicTypeSize.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 280), spacing: 12)], spacing: 12) {
                    ForEach(catalog.catalog?.challenges ?? []) { challenge in
                        NavigationLink {
                            ChallengeDestinationView(challenge: challenge)
                        } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 10) {
                                    ExerciseIconView(icon: challenge.selectedIcon, size: 32)
                                    Text(challenge.name).font(.system(.headline, design: .rounded))
                                    Spacer(minLength: 0)
                                    Image(systemName: "arrow.up.right").font(.caption.bold())
                                }
                                Text("\(challenge.days) days · \(DurationText.short(challenge.daySeconds.first ?? 0)) → \(DurationText.short(challenge.daySeconds.last ?? 0))")
                                    .font(.system(.subheadline, design: .rounded, weight: .medium))
                                Text(challenge.summary).font(.footnote).foregroundStyle(TempoTheme.muted)
                            }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                                .background(challenge.selectedIcon == .core || challenge.selectedIcon.group == .core ? TempoTheme.mint : TempoTheme.lime, in: RoundedRectangle(cornerRadius: 20))
                        }.buttonStyle(.plain).accessibilityIdentifier("catalog-\(challenge.id)")
                    }
                }
            }.padding(TempoTheme.pageInset)
        }
        .tempoBackground().foregroundStyle(TempoTheme.ink)
        .navigationTitle("Challenges").navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
        .task { await catalog.refresh() }.refreshable { await catalog.refresh() }
    }
}

/// Keep the selected destination stable while an asynchronous join publishes
/// its saved enrollment. Re-evaluating the route then would discard the preview's
/// navigation state before it can open progress and the reminder prompt.
private struct ChallengeDestinationView: View {
    let challenge: ChallengeDefinition
    @Environment(WorkoutStore.self) private var workouts
    @State private var resolved = false
    @State private var existingEnrollmentID: UUID?

    var body: some View {
        Group {
            if resolved {
                if let existingEnrollmentID { ChallengeProgressView(enrollmentID: existingEnrollmentID) }
                else { ChallengePreviewView(challenge: challenge) }
            } else { ProgressView() }
        }.onAppear {
            guard !resolved else { return }
            existingEnrollmentID = workouts.challenges.first {
                $0.challenge.id == challenge.id && $0.isActive(at: Date())
            }?.id
            resolved = true
        }
    }
}

private struct ChallengePreviewView: View {
    let challenge: ChallengeDefinition
    @Environment(WorkoutStore.self) private var workouts
    @State private var joining = false
    @State private var joinedID: UUID?
    @State private var promptForReminders = false

    var body: some View {
        let existingEnrollmentID = workouts.challenges.first {
            $0.challenge.id == challenge.id && $0.isActive(at: Date())
        }?.id
        ScrollView {
            VStack(alignment: .leading, spacing: TempoTheme.sectionSpacing) {
                HStack(spacing: 10) {
                    ExerciseIconView(icon: challenge.selectedIcon, size: 32)
                    Text(challenge.name).font(TempoTheme.pageTitle)
                }
                Text(challenge.summary).font(.footnote).foregroundStyle(TempoTheme.muted)
                Label("\(challenge.days) calendar days · Starts today", systemImage: "calendar").font(.subheadline)
                Text("Complete one workout each day. Missed days stay incomplete. Finish days \(challenge.badgeDays.sorted().map(String.init).joined(separator: ", ")) to earn badges.")
                    .font(.footnote).foregroundStyle(TempoTheme.muted)
                Text("To improve challenges, Tempo reports joins and earned milestones using a random enrollment ID, without your name or email. Workout history stays on your device.")
                    .font(.footnote).foregroundStyle(TempoTheme.muted)
                    .accessibilityIdentifier("challenge-reporting-disclosure")
                Text("Your daily targets").font(.system(.headline, design: .rounded, weight: .bold))
                ChallengeDayGrid(challenge: challenge, enrollment: nil, now: Date())
                if let message = workouts.errorMessage { Text(message).font(.footnote).foregroundStyle(.red) }
            }.padding(TempoTheme.pageInset)
        }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: joining ? "Adding…" : existingEnrollmentID == nil ? "Add to my routines" : "View my challenge", symbol: existingEnrollmentID == nil ? "plus" : "arrow.right") {
                promptForReminders = existingEnrollmentID == nil
                if let existingEnrollmentID { joinedID = existingEnrollmentID }
                else {
                    joining = true
                    Task { joinedID = await workouts.join(challenge); joining = false }
                }
            }.disabled(joining)
                .accessibilityIdentifier("join-challenge").padding(.horizontal, TempoTheme.pageInset).padding(.vertical, 8).background(TempoTheme.paper)
        }
        .navigationDestination(item: $joinedID) { id in ChallengeProgressView(enrollmentID: id, promptForReminders: promptForReminders) }
        .tempoBackground().foregroundStyle(TempoTheme.ink)
        .navigationTitle("The challenge").navigationBarTitleDisplayMode(.inline)
    }
}

struct ChallengeProgressView: View {
    let enrollmentID: UUID
    var promptForReminders = false
    @Environment(WorkoutStore.self) private var workouts
    @State private var showingReminders = false
    @State private var didPrompt = false
    @State private var confirmingStop = false
    @State private var stopping = false
    @ScaledMetric(relativeTo: .caption) private var badgeWidth: CGFloat = 80

    var body: some View {
        // Read observable state in this view's body. Reading it only inside
        // TimelineView can leave controls stale until the next scheduled tick.
        let enrollment = workouts.challenges.first(where: { $0.id == enrollmentID })
        let historyError = workouts.errorMessage
        TimelineView(.periodic(from: .now, by: 30)) { context in
            if let enrollment {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(enrollment.challenge.name).font(TempoTheme.pageTitle)
                        VStack(alignment: .leading, spacing: 8) {
                            Label(challengeStatus(enrollment, now: context.date), systemImage: enrollment.isComplete(enrollment.day(at: context.date)) ? "checkmark.circle.fill" : "timer")
                                .font(.system(.subheadline, design: .rounded, weight: .semibold)).accessibilityIdentifier("challenge-status")
                            ProgressView(value: Double(enrollment.completions.count), total: Double(enrollment.challenge.days)).tint(TempoTheme.ink)
                            Text("\(enrollment.completions.count) of \(enrollment.challenge.days) days completed").font(.caption)
                        }.padding(14).frame(maxWidth: .infinity, alignment: .leading).background(TempoTheme.lime, in: RoundedRectangle(cornerRadius: 20))
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Little milestones").font(.system(.headline, design: .rounded, weight: .bold))
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: badgeWidth))], spacing: 12) {
                                ForEach(enrollment.challenge.badgeDays.sorted(), id: \.self) { day in
                                    let earned = enrollment.isComplete(day)
                                    VStack(spacing: 4) {
                                        Image(systemName: earned ? "medal.fill" : "medal").font(.system(size: 22))
                                            .frame(width: 44, height: 44).background(earned ? TempoTheme.lime : TempoTheme.line.opacity(0.55), in: Circle())
                                        Text("Day \(day)").font(.caption.bold())
                                        Text(earned ? "Earned" : "Unearned").font(.caption2).foregroundStyle(TempoTheme.muted)
                                    }.accessibilityElement(children: .combine).accessibilityIdentifier("badge-\(day)-\(earned ? "earned" : "unearned")")
                                }
                            }
                            Text("Missed days won’t block later badges.").font(.caption).foregroundStyle(TempoTheme.muted)
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            ViewThatFits(in: .horizontal) {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text("Your days").font(.system(.headline, design: .rounded))
                                    Spacer(minLength: 8)
                                    Text("\(enrollment.dateLabel(for: 1)) – \(enrollment.dateLabel(for: enrollment.challenge.days))")
                                        .font(.caption).foregroundStyle(TempoTheme.muted).fixedSize()
                                }
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Your days").font(.system(.headline, design: .rounded))
                                    Text("\(enrollment.dateLabel(for: 1)) – \(enrollment.dateLabel(for: enrollment.challenge.days))")
                                        .font(.caption).foregroundStyle(TempoTheme.muted)
                                }
                            }
                            ChallengeDayGrid(challenge: enrollment.challenge, enrollment: enrollment, now: context.date)
                            Text("✓ Done   − Missed   ○ Upcoming").font(.caption).foregroundStyle(TempoTheme.muted)
                            Text("Days follow \(enrollment.timeZoneID.replacingOccurrences(of: "_", with: " ")). Finish before midnight to complete the scheduled day.")
                                .font(.caption).foregroundStyle(TempoTheme.muted)
                        }
                        Button { showingReminders = true } label: { Label("Daily reminder", systemImage: "bell") }
                            .frame(minHeight: 44).accessibilityIdentifier("challenge-reminder")
                        if enrollment.isActive(at: context.date) {
                            Button("Stop this challenge", role: .destructive) { confirmingStop = true }.font(.subheadline).frame(minHeight: 44)
                        }
                        if let message = historyError {
                            Text(message).font(.footnote).foregroundStyle(.red)
                            Button("Retry saving") { workouts.retrySave() }
                        }
                    }.padding(TempoTheme.pageInset)
                }
                .safeAreaInset(edge: .bottom) {
                    if let routine = enrollment.routine(at: context.date) {
                        PrimaryButton(title: "Start day \(enrollment.day(at: context.date))", symbol: "play.fill") { workouts.start(routine) }
                            .accessibilityIdentifier("start-challenge").padding(.horizontal, TempoTheme.pageInset).padding(.vertical, 8).background(TempoTheme.paper)
                    }
                }
                .confirmationDialog("Stop this challenge?", isPresented: $confirmingStop, titleVisibility: .visible) {
                    Button("Stop challenge", role: .destructive) {
                        stopping = true
                        Task { await workouts.stopChallenge(enrollment.id); stopping = false }
                    }
                } message: { Text("Your completed days and badges will stay saved. You can join again from Explore.") }
            } else { ContentUnavailableView("Challenge unavailable", systemImage: "calendar") }
        }
        .tempoBackground().foregroundStyle(TempoTheme.ink)
        .navigationTitle("Your challenge").navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
        .disabled(stopping)
        .sheet(isPresented: $showingReminders) { NavigationStack { ChallengeReminderView() } }
        .onAppear {
            if promptForReminders && !didPrompt {
                didPrompt = true
                if !workouts.reminderPreference.enabled { showingReminders = true }
            }
        }
    }
}

private struct ChallengeDayGrid: View {
    let challenge: ChallengeDefinition
    let enrollment: ChallengeEnrollment?
    let now: Date
    @ScaledMetric(relativeTo: .caption) private var cellWidth: CGFloat = 48
    @ScaledMetric(relativeTo: .caption2) private var statusHeight: CGFloat = 14

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: cellWidth), spacing: 6)], spacing: 6) {
            ForEach(1...challenge.days, id: \.self) { day in
                let done = enrollment?.isComplete(day) ?? false
                let today = enrollment?.day(at: now)
                let stopped = enrollment?.stoppedAt.map { enrollment!.day(at: $0) } ?? Int.max
                let missed = !done && day < (today ?? 0) && day < stopped
                let isToday = day == today && enrollment?.stoppedAt == nil
                let status = done ? "Done" : day >= stopped ? "Stopped" : missed ? "Missed" : isToday ? "Today" : "Upcoming"
                VStack(spacing: 2) {
                    Text("\(day)").font(.system(.subheadline, design: .rounded, weight: .semibold))
                    Text(DurationText.short(challenge.daySeconds[day - 1])).font(.caption)
                    Image(systemName: done ? "checkmark" : missed ? "minus" : "circle").font(.caption2.bold())
                        .frame(height: statusHeight)
                }.frame(maxWidth: .infinity).padding(.vertical, 6)
                    .background(done ? TempoTheme.lime : missed ? TempoTheme.line.opacity(0.65) : .white, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(isToday ? TempoTheme.ink : .clear, lineWidth: 2))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Day \(day), \(challenge.daySeconds[day - 1]) seconds, \(status)")
                    .accessibilityIdentifier("challenge-day-\(day)-\(status.lowercased())")
            }
        }
    }
}
