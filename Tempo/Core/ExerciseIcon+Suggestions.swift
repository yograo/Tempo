import Foundation

extension ExerciseIcon {
    /// Automatic selection requires a complete exercise name. Picker search is
    /// intentionally broader: equipment and muscle keywords are useful there,
    /// but should not silently select an arbitrary exercise while typing.
    static func suggested(forExerciseName name: String) -> ExerciseIcon? {
        let key = nameKey(name)
        guard !key.isEmpty else { return nil }
        let matches = allCases.filter { icon in
            ([icon.title] + icon.nameAliases).contains { nameKey($0) == key }
        }
        return matches.count == 1 ? matches.first : nil
    }

    private var nameAliases: [String] {
        switch self {
        case .plank: return ["forearm plank"]
        case .sidePlank: return ["side bridge"]
        case .gluteBridge: return ["pelvic lift"]
        case .wallSit: return ["wall seating", "wall sitting", "wall squat"]
        case .squat: return ["bodyweight squat"]
        case .lunge: return ["forward lunge"]
        case .calfRaise: return ["heel raise"]
        case .pushUp: return ["press up"]
        case .jumpingJacks: return ["star jump"]
        case .burpee: return ["squat thrust"]
        case .legRaise: return ["leg lift"]
        case .russianTwist: return ["seated twist"]
        case .superman: return ["superman", "back extension"]
        case .hollowHold: return ["hollow body", "hollow body hold"]
        case .stepUp: return ["box step"]
        case .splitSquat: return ["split squat", "rear foot elevated lunge"]
        case .sideLunge: return ["lateral lunge"]
        case .sumoSquat: return ["wide squat"]
        case .donkeyKick: return ["glute kickback"]
        case .fireHydrant: return ["hip abduction"]
        case .hipThrust: return ["bench bridge"]
        case .pullUp: return ["chin up"]
        case .tricepsDip: return ["tricep dip", "chair dip", "bench dip", "dip"]
        case .bicepsCurl: return ["bicep curl", "dumbbell curl", "dumbbell biceps curl"]
        case .shoulderPress: return ["overhead press", "dumbbell shoulder press", "military press"]
        case .benchPress: return ["chest press"]
        case .resistanceBandRow: return ["band row", "seated row"]
        case .lateralRaise: return ["side raise"]
        case .bentOverRow: return ["dumbbell row"]
        case .buttKicks: return ["heel kick"]
        case .skaterHops: return ["skater jump", "lateral bound"]
        case .rowingMachine: return ["rowing", "rower", "ergometer"]
        case .downwardDog: return ["down dog", "adho mukha svanasana"]
        case .childPose: return ["child pose", "balasana"]
        case .cobra: return ["cobra", "cobra pose", "bhujangasana"]
        case .seatedForwardFold: return ["forward fold", "forward bend", "paschimottanasana"]
        case .quadStretch: return ["quad stretch", "quadriceps stretch", "thigh stretch"]
        case .hipFlexorStretch: return ["kneeling lunge", "low lunge"]
        case .running: return ["run", "jog", "jogging"]
        case .cycling: return ["cycle", "biking"]
        case .walking: return ["walk"]
        case .swimming: return ["swim"]
        case .dance: return ["dancing"]
        case .jumpRope: return ["jumping rope", "skipping rope"]
        default: return []
        }
    }

    private static func nameKey(_ value: String) -> String {
        let key = value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(String.init).joined()
        // Normalize common English plurals without treating incomplete prefixes
        // as matches (e.g. "pl" must not select plank).
        if key.hasSuffix("ies") { return String(key.dropLast(3)) + "y" }
        if ["ches", "shes", "sses", "xes"].contains(where: key.hasSuffix) { return String(key.dropLast(2)) }
        if key.hasSuffix("s") && !key.hasSuffix("ss") { return String(key.dropLast()) }
        return key
    }
}
