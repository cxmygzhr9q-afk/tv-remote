import Foundation

/// Android key codes understood by Google TV / Android TV.
enum KeyCode: Int {
    case home = 3
    case back = 4
    case num0 = 7, num1, num2, num3, num4, num5, num6, num7, num8, num9
    case up = 19
    case down = 20
    case left = 21
    case right = 22
    case ok = 23
    case volumeUp = 24
    case volumeDown = 25
    case power = 26
    case comma = 55
    case period = 56
    case space = 62
    case enter = 66
    case delete = 67
    case minus = 69
    case equals = 70
    case apostrophe = 75
    case slash = 76
    case at = 77
    case menu = 82
    case playPause = 85
    case next = 87
    case previous = 88
    case rewind = 89
    case fastForward = 90
    case mute = 164
    case info = 165
    case channelUp = 166
    case channelDown = 167
    case guide = 172
    case settings = 176
    case input = 178

    static let digits: [KeyCode] = [.num0, .num1, .num2, .num3, .num4, .num5, .num6, .num7, .num8, .num9]

    /// Android key code for a typed character (used when the TV hasn't opened its text-input channel).
    static func code(for char: Character) -> Int? {
        let c = Character(char.lowercased())
        if let ascii = c.asciiValue {
            if ascii >= 97 && ascii <= 122 { return 29 + Int(ascii - 97) }   // a–z
            if ascii >= 48 && ascii <= 57 { return 7 + Int(ascii - 48) }     // 0–9
        }
        switch c {
        case " ": return KeyCode.space.rawValue
        case ".": return KeyCode.period.rawValue
        case ",": return KeyCode.comma.rawValue
        case "-": return KeyCode.minus.rawValue
        case "=": return KeyCode.equals.rawValue
        case "/": return KeyCode.slash.rawValue
        case "@": return KeyCode.at.rawValue
        case "'": return KeyCode.apostrophe.rawValue
        default: return nil
        }
    }
}

/// How a key is sent: a quick tap, or held down / released (lets the TV detect long presses).
enum KeyDirection: Int {
    case down = 1    // START_LONG
    case up = 2      // END_LONG
    case tap = 3     // SHORT
}

struct TVApp: Identifiable {
    let id: String
    let name: String
    let link: String
    let color: (Double, Double, Double)

    static let all: [TVApp] = [
        TVApp(id: "netflix", name: "Netflix", link: "https://www.netflix.com/title", color: (0.77, 0.07, 0.10)),
        TVApp(id: "youtube", name: "YouTube", link: "https://www.youtube.com", color: (0.85, 0.15, 0.15)),
    ]
}
