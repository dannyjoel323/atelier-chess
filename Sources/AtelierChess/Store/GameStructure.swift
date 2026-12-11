import Foundation
import SwiftUI

// MARK: - Screens & sessions

public enum AppScreen: String, Sendable {
    case hub
    case game
}

public enum GameSession: Equatable, Sendable {
    case quickMatch
    case gauntlet(stage: Int)
    case puzzleRush
    case passAndPlay
    case training

    public var title: String {
        switch self {
        case .quickMatch: return "QUICK MATCH"
        case .gauntlet(let s): return "GAUNTLET · STAGE \(s + 1)/\(Gauntlet.bosses.count)"
        case .puzzleRush: return "PUZZLE RUSH"
        case .passAndPlay: return "PASS & PLAY"
        case .training: return "TRAINING"
        }
    }
}

// MARK: - Piece sets & board themes

public enum PieceSet: String, CaseIterable, Codable, Identifiable, Sendable {
    case chrome
    case holo

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .chrome: return "Pearl Chrome × Grape Candy"
        case .holo: return "Ice Jelly × Black Holo"
        }
    }

    public var unlockLevel: Int {
        switch self {
        case .chrome: return 1
        case .holo: return 3
        }
    }
}

extension BoardEdition {
    public var unlockLevel: Int {
        switch self {
        case .cyber, .bubblegum, .studio: return 1
        case .ice: return 2
        case .acid: return 4
        }
    }

    /// Two swatch colours used by the hub's theme picker.
    public var swatch: (Color, Color) {
        switch self {
        case .cyber: return (Color(red: 0.10, green: 0.07, blue: 0.24), Color(red: 0.36, green: 0.95, blue: 1.0))
        case .bubblegum: return (Color(red: 1.0, green: 0.86, blue: 0.95), Color(red: 1.0, green: 0.38, blue: 0.78))
        case .ice: return (Color(red: 0.90, green: 0.95, blue: 1.0), Color(red: 0.55, green: 0.66, blue: 0.86))
        case .acid: return (Color(red: 0.80, green: 1.0, blue: 0.25), Color(red: 0.36, green: 0.13, blue: 0.62))
        case .studio: return (Color(red: 0.97, green: 0.96, blue: 0.94), Color(red: 0.09, green: 0.09, blue: 0.08))
        }
    }
}

// MARK: - Bosses (Gauntlet)

public enum Gauntlet {
    public static let bosses: [AIPersonalityID] = [
        .beginnerCoach, .defender, .aggressor, .strategist, .tactician, .grandmaster,
    ]
    public static let timeControl: TimeControlOption = .rapid10
}

extension AIPersonalityID {
    public var symbol: String {
        switch self {
        case .beginnerCoach: return "sparkles"
        case .defender: return "shield.lefthalf.filled"
        case .aggressor: return "flame.fill"
        case .strategist: return "brain.head.profile"
        case .tactician: return "bolt.fill"
        case .grandmaster: return "crown.fill"
        }
    }

    public var bossTitle: String {
        switch self {
        case .beginnerCoach: return "THE MENTOR"
        case .defender: return "THE WALL"
        case .aggressor: return "THE INFERNO"
        case .strategist: return "THE ARCHITECT"
        case .tactician: return "THE STORM"
        case .grandmaster: return "THE FINAL BOSS"
        }
    }

    public var taunt: String {
        switch self {
        case .beginnerCoach: return "Take your time. Every move tells a story."
        case .defender: return "You'll break before my pawns do."
        case .aggressor: return "I'm coming straight for your king."
        case .strategist: return "I planned this game three moves before you sat down."
        case .tactician: return "Blink and the forks start flying."
        case .grandmaster: return "Nobody walks out of here with the crown."
        }
    }

    public var defeatLine: String {
        switch self {
        case .beginnerCoach: return "Lovely! You're ready for the real fights."
        case .defender: return "The wall... has fallen."
        case .aggressor: return "Burned out. Respect."
        case .strategist: return "That was not in my plans."
        case .tactician: return "Outcalculated. Impressive."
        case .grandmaster: return "The crown is yours. Legendary."
        }
    }

    public var accent: (Color, Color) {
        switch self {
        case .beginnerCoach: return (Color(red: 0.55, green: 1.0, blue: 0.75), Color(red: 0.25, green: 0.75, blue: 0.95))
        case .defender: return (Color(red: 0.55, green: 0.75, blue: 1.0), Color(red: 0.35, green: 0.35, blue: 0.95))
        case .aggressor: return (Color(red: 1.0, green: 0.55, blue: 0.25), Color(red: 1.0, green: 0.2, blue: 0.45))
        case .strategist: return (Color(red: 0.75, green: 0.55, blue: 1.0), Color(red: 0.45, green: 0.25, blue: 0.95))
        case .tactician: return (Color(red: 1.0, green: 0.95, blue: 0.35), Color(red: 1.0, green: 0.45, blue: 0.85))
        case .grandmaster: return (Color(red: 1.0, green: 0.85, blue: 0.35), Color(red: 1.0, green: 0.35, blue: 0.75))
        }
    }
}

// MARK: - Progression

public enum Progression {
    /// Level n starts at 60 * n * (n - 1) XP  → L2 @ 120, L3 @ 360, L4 @ 720, L5 @ 1200 ...
    public static func level(forXP xp: Int) -> Int {
        var lvl = 1
        while xp >= threshold(level: lvl + 1) { lvl += 1 }
        return lvl
    }

    public static func threshold(level: Int) -> Int { 60 * level * (level - 1) }

    public static func progress(xp: Int) -> (level: Int, into: Int, needed: Int) {
        let lvl = level(forXP: xp)
        let base = threshold(level: lvl)
        let next = threshold(level: lvl + 1)
        return (lvl, xp - base, next - base)
    }

    public static func rank(for level: Int) -> String {
        switch level {
        case ..<2: return "ROOKIE"
        case 2..<4: return "CHALLENGER"
        case 4..<6: return "PRO"
        case 6..<9: return "ELITE"
        case 9..<13: return "MASTER"
        default: return "LEGEND"
        }
    }
}

public struct Achievement: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let detail: String
    public let symbol: String

    public static let all: [Achievement] = [
        Achievement(id: "first-win", title: "First Blood", detail: "Win your first match vs the AI", symbol: "star.fill"),
        Achievement(id: "combo-5", title: "Flow State", detail: "Hit a ×5 move combo", symbol: "waveform.path.ecg"),
        Achievement(id: "gauntlet-3", title: "Halfway There", detail: "Clear Gauntlet stage 3", symbol: "flag.checkered"),
        Achievement(id: "gauntlet-6", title: "Crowned", detail: "Defeat the Final Boss", symbol: "crown.fill"),
        Achievement(id: "rush-5", title: "Speed Demon", detail: "Score 5+ in Puzzle Rush", symbol: "timer"),
        Achievement(id: "rush-12", title: "Hyperdrive", detail: "Score 12+ in Puzzle Rush", symbol: "bolt.horizontal.fill"),
        Achievement(id: "smother", title: "Queen Sacrifice", detail: "Win a game after losing your queen", symbol: "sparkle"),
        Achievement(id: "level-5", title: "Pro Status", detail: "Reach level 5", symbol: "rosette"),
    ]
}

// MARK: - In-game feedback

public struct MoveToast: Identifiable, Equatable, Sendable {
    public enum Style: Sendable { case great, good, warn, bad, combo, info }
    public let id = UUID()
    public let title: String
    public let subtitle: String?
    public let style: Style
}

public struct MoveFX: Equatable, Sendable {
    public let id: UUID
    public let to: SquareCoord
    public let isCapture: Bool
    public let isCheck: Bool
    public let isMate: Bool
    public let capturedColor: PieceColor?
}

public struct MatchResult: Identifiable, Sendable {
    public enum Kind: Sendable { case win, loss, draw, rushOver }
    public let id = UUID()
    public let kind: Kind
    public let headline: String
    public let detail: String
    public let xpGained: Int
    public let leveledUpTo: Int?
    public let unlocked: [String]
    public let newAchievements: [String]
    public let nextBoss: AIPersonalityID?
}

public struct RushState: Sendable {
    public var timeLeft: TimeInterval = 180
    public var score: Int = 0
    public var strikes: Int = 0
    public var order: [Int] = []
    public var cursor: Int = 0
    public var step: Int = 0
    public var isOver = false

    public static let maxStrikes = 3
}
