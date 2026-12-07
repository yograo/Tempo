#!/usr/bin/env python3
"""Original Tempo exercise vectors. Generate identical app/widget and web assets."""
from pathlib import Path
import json
import html
from exercise_icon_library import EXTRA_ICONS, KEYWORDS

ROOT = Path(__file__).resolve().parent.parent
# Original silhouettes, optically matched to the app's activity symbols:
# detached round heads, tapered solid torsos, heavier legs and rounded arms.
# Per-pose view boxes remove excess whitespace around horizontal figures.
# id, label, group, head, torso, limbs (width/path), environment, view box
ICONS = [
    ("plank", "Plank", "Core", (54, 24),
     "M44 27 C48 27 49 32 45 35 L29 40 Q24 40 24 36 Q24 33 28 32 Z",
     [(7, "M28 36 L10 41 L5 45"), (6, "M29 38 L15 46 L11 48"),
      (5.5, "M44 31 L43 44 L56 44")], [], (1, 17, 62, 35)),
    ("sidePlank", "Side plank", "Core", (42, 12, 7),
     "M37 21 Q41 19 44 23 Q46 26 42 29 L29 42 Q25 45 22 41 Q20 38 24 34 Z",
     [(7, "M26 39 L10 52 L5 53"), (5.5, "M26 39 L17 52 L11 55"),
      (5.5, "M40 24 L44 51 H55"), (5.5, "M38 24 L29 7")], [], (0, 2, 62, 58)),
    ("deadBug", "Dead bug", "Core", (10, 45),
     "M20 40 Q17 42 19 48 Q20 51 26 51 L39 50 Q44 49 42 44 Q41 41 36 41 Z",
     [(7, "M38 46 L43 29 H56"), (6, "M36 45 L32 32 L41 22"),
      (5, "M23 43 L23 24"), (5, "M20 43 L13 28")], [], (2, 17, 60, 39)),
    ("gluteBridge", "Glute bridge", "Core", (10, 46),
     "M19 42 L31 29 Q35 25 40 30 Q43 34 38 38 L25 49 Q21 52 18 48 Q16 45 19 42 Z",
     [(7.5, "M36 33 L47 34 L53 51 H59"), (5.5, "M35 35 L44 38 L48 52"),
      (5, "M22 45 L31 51 H38")], [], (1, 23, 63, 34)),
    ("wallSit", "Wall sit", "Legs", (25, 10, 7),
     "M22 20 Q25 17 29 21 Q31 23 30 28 L29 38 Q29 43 24 43 Q20 43 20 39 L20 25 Q20 22 22 20 Z",
     [(7.5, "M25 39 H45 V55 H53"), (5.5, "M26 24 L35 31 H44")],
     ["M17 4 V60"], (12, 2, 47, 60)),
    ("squat", "Squat", "Legs", (35, 9, 7),
     "M30 18 Q34 17 36 21 Q37 23 34 27 L28 38 Q25 43 20 40 Q17 38 20 33 L27 21 Q28 19 30 18 Z",
     [(7.5, "M23 38 L43 40 L34 55 H44"), (5.5, "M30 23 L43 27 H56")], [], (14, 1, 49, 60)),
    ("lunge", "Lunge", "Legs", (31, 8, 7),
     "M27 18 Q31 16 35 19 L35 32 Q36 38 31 40 Q26 40 26 35 L25 23 Q24 20 27 18 Z",
     [(7.5, "M31 36 L48 36 V55 H56"), (7, "M30 37 L19 53 L8 43"),
      (5.5, "M29 23 L18 31 L9 24"), (4.5, "M33 23 L43 28")], [], (2, 0, 60, 61)),
    ("calfRaise", "Calf raise", "Legs", (30, 8, 7),
     "M26 18 Q30 16 34 19 L35 33 Q36 38 31 40 Q26 41 25 36 L24 23 Q23 20 26 18 Z",
     [(7, "M29 37 L25 50 L38 57"), (6, "M33 37 L35 49 L43 54"),
      (5.5, "M31 23 L42 31 L49 24")], [], (18, 0, 37, 62)),
    ("pushUp", "Push-up", "Upper body", (54, 21),
     "M43 25 Q48 25 48 30 Q48 33 44 35 L28 40 Q23 41 23 36 Q23 33 27 32 Z",
     [(7, "M27 36 L10 44 L5 45"), (5.5, "M29 38 L16 47 L11 49"),
      (5.5, "M44 29 L52 37 L44 48 H55")], [], (0, 14, 64, 40)),
    ("jumpingJacks", "Jumping jacks", "Cardio & full body", (32, 11, 7),
     "M27 22 Q32 19 37 22 L36 35 Q36 40 32 41 Q28 40 28 35 Z",
     [(5.5, "M29 24 L19 19 L10 7"), (5.5, "M35 24 L45 19 L54 7"),
      (7, "M30 38 L18 55 L13 57"), (7, "M34 38 L46 55 L51 57")], [], (4, 1, 56, 62)),
    ("mountainClimbers", "Mountain climbers", "Cardio & full body", (53, 14),
     "M44 20 Q49 20 48 26 Q47 30 42 30 L29 32 Q24 33 24 28 Q24 24 29 23 Z",
     [(7, "M28 28 L9 49 L4 51"), (7, "M29 29 L40 40 L30 50"),
      (5.5, "M45 25 L48 49 H57")], [], (0, 7, 64, 49)),
    ("burpee", "Burpee", "Cardio & full body", (32, 13, 7),
     "M27 24 Q32 21 37 24 L36 35 Q36 39 32 41 Q28 40 28 35 Z",
     [(7, "M30 38 L20 44 L27 53"), (7, "M34 38 L44 44 L37 53"),
      (5.5, "M29 26 L19 20 L23 7"), (5.5, "M35 26 L45 20 L41 7")], [], (13, 1, 38, 58)),
]

ICONS += EXTRA_ICONS
GROUPS = [
    ("core", "Core", "figure.core.training"),
    ("legs", "Legs", "figure.strengthtraining.traditional"),
    ("upperBody", "Upper body", "figure.strengthtraining.traditional"),
    ("fullBody", "Cardio & full body", "figure.highintensity.intervaltraining"),
    ("mobility", "Mobility & yoga", "figure.flexibility"),
    ("activities", "Activities", "figure.strengthtraining.traditional"),
]
ACTIVITIES = [
    ("intervals", "Intervals", "figure.highintensity.intervaltraining"),
    ("strength", "Strength", "figure.strengthtraining.traditional"),
    ("running", "Running", "figure.run"), ("cycling", "Cycling", "figure.outdoor.cycle"),
    ("yoga", "Yoga", "figure.yoga"), ("stretching", "Stretching", "figure.flexibility"),
    ("walking", "Walking", "figure.walk"), ("core", "Core", "figure.core.training"),
    ("swimming", "Swimming", "figure.pool.swim"), ("boxing", "Boxing", "figure.boxing"),
    ("dance", "Dance", "figure.dance"), ("jumpRope", "Jump rope", "figure.jumprope"),
]

def swift_model():
    group_by_title = {title: (key, symbol) for key, title, symbol in GROUPS}
    metadata = [(key, title, "activities", symbol, []) for key, title, symbol in ACTIVITIES]
    metadata += [(key, title, group_by_title[group][0], group_by_title[group][1], KEYWORDS.get(key, []))
                 for key, title, group, *_ in ICONS]
    lines = ["// Generated by scripts/generate_exercise_icons.py. Keep persisted raw values stable.",
             "import Foundation", "", "enum ExerciseIcon: String, Codable, CaseIterable, Identifiable, Sendable {"]
    for key, *_ in metadata: lines.append(f"    case {key}")
    lines += ["", "    enum Group: String, CaseIterable, Identifiable {", "        var id: String { rawValue }"]
    for key, title, _ in GROUPS: lines.append(f"        case {key} = {json.dumps(title, ensure_ascii=False)}")
    lines += ["    }", "", "    var id: String { rawValue }", '    var assetName: String? { group == .activities ? nil : "exercise-\(rawValue)" }']
    for prop in ["title", "group", "symbol", "keywords"]:
        typ = {"group": "Group", "keywords": "[String]"}.get(prop, "String")
        lines += [f"    var {prop}: {typ} {{", "        switch self {"]
        for key, title, group, symbol, keywords in metadata:
            value = {"title": json.dumps(title, ensure_ascii=False), "group": "." + group,
                     "symbol": json.dumps(symbol), "keywords": json.dumps(keywords, ensure_ascii=False)}[prop]
            lines.append(f"        case .{key}: return {value}")
        lines += ["        }", "    }"]
    lines += ["", "    func matches(_ query: String) -> Bool {",
              "        let term = Self.searchKey(query)", "        guard !term.isEmpty else { return true }",
              "        return ([title] + keywords).contains { Self.searchKey($0).contains(term) }", "    }", "",
              "    private static func searchKey(_ value: String) -> String {",
              '        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))',
              "            .unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(String.init).joined()",
              "    }", "}"]
    (ROOT / "Tempo/Core/ExerciseIcon.swift").write_text("\n".join(lines) + "\n")


def drawing(head, torso, limbs, environment):
    x, y, *radius = head
    head_radius = radius[0] if radius else 5.5
    return (f'<circle cx="{x}" cy="{y}" r="{head_radius}" fill="currentColor"/>'
            + ''.join(f'<path d="{p}" fill="none" stroke="currentColor" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round"/>' for width, p in limbs)
            + f'<path d="{torso}" fill="currentColor"/>'
            + ''.join(f'<path d="{p}" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round"/>' for p in environment))

def generate():
    ids = [key for key, *_ in ICONS]
    assert len(ids) == len(set(ids)), "Exercise IDs must be unique"
    assert not set(ids).intersection(key for key, *_ in ACTIVITIES), "Activity IDs are already persisted"
    assert all(group in [g[1] for g in GROUPS] for _, _, group, *_ in ICONS)
    catalog = ROOT / "Shared/ExerciseIcons.xcassets"
    catalog.mkdir(parents=True, exist_ok=True)
    (catalog / "Contents.json").write_text(json.dumps({"info": {"author": "xcode", "version": 1}}, indent=2) + "\n")
    web = ROOT / "backend/dashboard/icons"
    web.mkdir(exist_ok=True)
    sprite = ['<svg xmlns="http://www.w3.org/2000/svg"><defs>']
    bodies = {}
    for key, title, group, head, torso, limbs, environment, bounds in ICONS:
        body = drawing(head, torso, limbs, environment)
        bodies[key] = body
        vx, vy, vw, vh = bounds
        svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="{vw}" height="{vh}" viewBox="{vx} {vy} {vw} {vh}">' + body.replace('currentColor', '#212b29') + '</svg>\n'
        folder = catalog / f"exercise-{key}.imageset"
        folder.mkdir(exist_ok=True)
        (folder / "icon.svg").write_text(svg)
        (folder / "Contents.json").write_text(json.dumps({"images": [{"filename": "icon.svg", "idiom": "universal"}],
            "info": {"author": "xcode", "version": 1}, "properties": {"preserves-vector-representation": True, "template-rendering-intent": "template"}}, indent=2) + "\n")
        (web / f"{key}.svg").write_text(svg)
        sprite.append(f'<g id="{key}">{body}</g>')
    sprite.append('</defs></svg>')
    (ROOT / "backend/dashboard/exercise-icons.svg").write_text("\n".join(sprite) + "\n")

    def gallery(entries, title, filename):
        height = max(960, 132 + ((len(entries) + 3) // 4) * 242)
        parts = [f'<svg xmlns="http://www.w3.org/2000/svg" width="960" height="{height}" viewBox="0 0 960 {height}">',
                 f'<rect width="960" height="{height}" fill="#f7f5ec"/>',
                 f'<g fill="#212b29" font-family="Helvetica,Arial,sans-serif"><text x="36" y="51" font-size="28" font-weight="700">{html.escape(title)}</text>',
                 '<text x="36" y="80" font-size="16">Original vector artwork · workout, picker and compact sizes</text></g>']
        for index, entry in enumerate(entries):
            key, title, group, *_, bounds = entry
            vx, vy, vw, vh = bounds
            def preview(center_x, py, size):
                width = size * min(1.5, max(1, vw / vh))
                return f'<svg x="{center_x - width / 2}" y="{py}" width="{width}" height="{size}" viewBox="{vx} {vy} {vw} {vh}">{bodies[key]}</svg>'
            x, y = 24 + index % 4 * 234, 109 + index // 4 * 242
            parts += [f'<g transform="translate({x} {y})" color="#212b29">', '<rect width="210" height="222" rx="20" fill="white"/>',
                      preview(105, 18, 96), preview(85, 125, 32), preview(135, 133, 24),
                      f'<text x="105" y="181" text-anchor="middle" font-family="Helvetica,Arial,sans-serif" font-size="{13 if len(title) > 19 else 15}" font-weight="700" fill="#212b29">{html.escape(title)}</text>',
                      f'<text x="105" y="205" text-anchor="middle" font-family="Helvetica,Arial,sans-serif" font-size="12" fill="#525e57">{html.escape(group)}</text></g>']
        parts.append('</svg>')
        (ROOT / f"design/{filename}.svg").write_text("\n".join(parts) + "\n")

    ordered = [entry for _, group, _ in GROUPS for entry in ICONS if entry[2] == group]
    gallery(ordered, "Tempo · Exercise library", "exercise-icons")
    for key, group, _ in GROUPS[:-1]:
        gallery([entry for entry in ICONS if entry[2] == group], f"Tempo · {group}", f"exercise-library-{key}")
    metadata = [{"id": key, "title": title, "group": group, "keywords": KEYWORDS.get(key, []), "viewBox": " ".join(map(str, bounds))}
                for key, title, group, *_, bounds in ICONS]
    (ROOT / "backend/src/exercise-icons.ts").write_text(
        '// Generated by scripts/generate_exercise_icons.py; original Tempo artwork.\n'
        + 'export const exerciseIcons = ' + json.dumps(metadata, indent=2, ensure_ascii=False) + ' as const;\n'
        + 'export const exerciseIconGroups = ' + json.dumps([g[1] for g in GROUPS], ensure_ascii=False) + ' as const;\n')
    swift_model()
    docs = ["# Tempo icon library", "", f"{len(ICONS) + len(ACTIVITIES)} choices: {len(ICONS)} exercise illustrations and {len(ACTIVITIES)} activity symbols.", "",
            "Generated from `scripts/generate_exercise_icons.py` and `scripts/exercise_icon_library.py`. Search supports the listed exercise names and common aliases; use the category menu to browse a group. All app artwork works offline."]
    for key, group, _ in GROUPS:
        docs += ["", f"## {group}", ""]
        rows = [(title, ", ".join(KEYWORDS.get(id, []))) for id, title, g, *_ in ICONS if g == group]
        if key == "activities": rows = [(title, "") for _, title, _ in ACTIVITIES]
        docs += ["| Icon | Also searchable by |", "| --- | --- |"]
        docs += [f"| {title} | {aliases or '—'} |" for title, aliases in rows]
        if key != "activities": docs += ["", f"[Preview this group](design/exercise-library-{key}.svg)"]
    (ROOT / "EXERCISE_ICONS.md").write_text("\n".join(docs) + "\n")

if __name__ == "__main__":
    generate()
    print(f"Generated {len(ICONS)} exercise vectors and {len(ACTIVITIES)} activity definitions for app, widget and dashboard.")
