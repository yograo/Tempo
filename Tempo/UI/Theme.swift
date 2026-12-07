import SwiftUI

enum TempoTheme {
    static let paper = Color(red: 0.97, green: 0.96, blue: 0.93)
    static let ink = Color(red: 0.13, green: 0.17, blue: 0.16)
    static let muted = Color(red: 0.32, green: 0.37, blue: 0.34)
    static let line = Color(red: 0.87, green: 0.88, blue: 0.84)
    static let lime = Color(red: 0.82, green: 0.94, blue: 0.42)
    static let mint = Color(red: 0.67, green: 0.87, blue: 0.80)
    static let dark = Color(red: 0.08, green: 0.12, blue: 0.11)
    static let pageInset: CGFloat = 16
    static let sectionSpacing: CGFloat = 16
    static let pageTitle = Font.system(.title2, design: .rounded, weight: .semibold)
}

struct Eyebrow: View {
    let text: String
    var color: Color = TempoTheme.muted
    var body: some View {
        Text(text.uppercased()).font(.system(.caption2, design: .monospaced, weight: .bold))
            .tracking(1).foregroundStyle(color)
    }
}

struct PrimaryButton: View {
    let title: String
    var symbol = "arrow.right"
    var color: Color = TempoTheme.ink
    var foreground: Color = .white
    var minimumHeight: CGFloat = 52
    var textStyle: Font.TextStyle = .subheadline
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title).font(.system(textStyle, design: .rounded, weight: .semibold))
                Spacer()
                Image(systemName: symbol).font(.system(size: 18, weight: .semibold))
            }
            .padding(.horizontal, 18).padding(.vertical, 10).frame(minHeight: minimumHeight)
            .foregroundStyle(foreground).background(color, in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
    }
}

struct TempoMark: View {
    var size: CGFloat = 32
    var color: Color = TempoTheme.ink
    var body: some View {
        ZStack {
            Circle().trim(from: 0.08, to: 0.91).stroke(color, style: StrokeStyle(lineWidth: size * 0.095, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Capsule().fill(color).frame(width: size * 0.09, height: size * 0.30).offset(y: -size * 0.10)
                .rotationEffect(.degrees(35))
        }
        .frame(width: size, height: size).accessibilityHidden(true)
    }
}

struct StepRow: View {
    let step: RoutineStep
    let number: Int
    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(step.kind == .rest ? TempoTheme.mint.opacity(0.35) : TempoTheme.paper)
                StepIconView(step: step, size: 20)
                    .accessibilityLabel(step.kind == .rest ? "Rest" : "\(step.selectedIcon.title) exercise icon")
            }.frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 4) {
                Text(step.displayName).font(.system(.subheadline, design: .rounded, weight: .semibold))
                Text(step.kind == .rest ? "Rest" : "Exercise \(number)").font(.caption).foregroundStyle(TempoTheme.muted)
            }
            Spacer(minLength: 8)
            Text(DurationText.clock(step.seconds)).font(.system(.subheadline, design: .monospaced, weight: .medium))
        }
        .foregroundStyle(TempoTheme.ink).padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}

struct IconChoiceRow: View {
    let title: String
    let icon: ExerciseIcon

    var body: some View {
        HStack(spacing: 12) {
            ExerciseIconView(icon: icon, size: 28).frame(width: 38, height: 40)
                .foregroundStyle(TempoTheme.ink).accessibilityHidden(true)
            Text(title)
            Spacer()
            Text(icon.title).font(.subheadline).foregroundStyle(TempoTheme.muted)
        }.padding(.vertical, 3)
    }
}

struct ExerciseIconPicker: View {
    @Binding var selection: ExerciseIcon
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var query = ""
    @State private var selectedGroup: ExerciseIcon.Group? = nil
    @ScaledMetric(relativeTo: .caption) private var tileWidth: CGFloat = 80
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 32

    private var visibleIcons: [ExerciseIcon] {
        ExerciseIcon.allCases.filter { (selectedGroup == nil || $0.group == selectedGroup) && $0.matches(query) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                let filterLayout = textSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                    : AnyLayout(HStackLayout(spacing: 8))
                filterLayout {
                    Menu {
                        Button("All categories") { selectedGroup = nil }
                        ForEach(ExerciseIcon.Group.allCases) { group in
                            Button(group.rawValue) { selectedGroup = group }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Text(selectedGroup?.rawValue ?? "All categories")
                                .fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.leading)
                            Image(systemName: "chevron.up.chevron.down").font(.caption).accessibilityHidden(true)
                        }.font(.subheadline).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel("Category")
                    .accessibilityValue(selectedGroup?.rawValue ?? "All categories")
                    .accessibilityIdentifier("icon-category")
                    if !textSize.isAccessibilitySize { Spacer(minLength: 8) }
                    Text("\(visibleIcons.count) icons").font(.caption).foregroundStyle(TempoTheme.muted)
                        .accessibilityIdentifier("icon-result-count")
                }
                ForEach(ExerciseIcon.Group.allCases, id: \.self) { group in
                    let icons = visibleIcons.filter { $0.group == group }
                    if !icons.isEmpty {
                        Text(group.rawValue).font(.headline)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: tileWidth), spacing: 8)], spacing: 8) {
                            ForEach(icons) { icon in
                                Button {
                                    selection = icon
                                    dismiss()
                                } label: {
                                    VStack(spacing: 6) {
                                        ExerciseIconView(icon: icon, size: iconSize)
                                        Text(icon.title).font(.system(.caption, design: .rounded, weight: .semibold))
                                            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 72).padding(8)
                                    .background(selection == icon ? TempoTheme.lime : .white, in: RoundedRectangle(cornerRadius: 16))
                                    .overlay(alignment: .topTrailing) {
                                        if selection == icon {
                                            Image(systemName: "checkmark.circle.fill").font(.system(size: 14)).padding(6)
                                        }
                                    }
                                }
                                .buttonStyle(.plain).foregroundStyle(TempoTheme.ink)
                                .accessibilityLabel("\(icon.title) icon")
                                .accessibilityIdentifier("icon-\(icon.rawValue)")
                                .accessibilityAddTraits(selection == icon ? .isSelected : [])
                            }
                        }
                    }
                }
                if visibleIcons.isEmpty {
                    Text("No matching icons. Try another exercise or activity.").font(.subheadline).foregroundStyle(TempoTheme.muted)
                    Button("Clear search and filters") { query = ""; selectedGroup = nil }
                        .frame(minHeight: 44).accessibilityIdentifier("clear-icon-filters")
                }
            }.padding(TempoTheme.pageInset)
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search icons")
        .tempoBackground().navigationTitle("Choose an icon").navigationBarTitleDisplayMode(.inline)
    }
}

extension View {
    func tempoBackground() -> some View { background(TempoTheme.paper.ignoresSafeArea()) }
}
