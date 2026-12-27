import AppKit
import Foundation

struct TerminalColors: Decodable {
    let background: String
    let foreground: String
    let bold: String
    let cursor: String
    let selection: String
    let ansi: [String]
}

struct Theme: Decodable {
    let id: String
    let terminal_profile: String
    let terminal_alpha: Double
    let terminal_colors: TerminalColors
}

struct Manifest: Decodable {
    let themes: [Theme]
}

func archiveColor(_ hex: String, alpha: CGFloat = 1.0) -> Data {
    let h = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
    let val = UInt32(h, radix: 16) ?? 0
    let r = CGFloat((val >> 16) & 0xFF) / 255.0
    let g = CGFloat((val >> 8) & 0xFF) / 255.0
    let b = CGFloat(val & 0xFF) / 255.0
    let color = NSColor(srgbRed: r, green: g, blue: b, alpha: alpha)
    return try! NSKeyedArchiver.archivedData(withRootObject: color, requiringSecureCoding: false)
}

func archiveFont(_ name: String, size: CGFloat) -> Data {
    let font = NSFont(name: name, size: size) ?? NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
    return try! NSKeyedArchiver.archivedData(withRootObject: font, requiringSecureCoding: false)
}

let home = FileManager.default.homeDirectoryForCurrentUser
let manifestURL = home.appendingPathComponent(".config/tai-themes/themes.json")
let outDir = home.appendingPathComponent(".config/tai-themes/terminal-profiles")
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let data = try Data(contentsOf: manifestURL)
let manifest = try JSONDecoder().decode(Manifest.self, from: data)

let ansiKeys = [
    "ANSIBlackColor", "ANSIRedColor", "ANSIGreenColor", "ANSIYellowColor",
    "ANSIBlueColor", "ANSIMagentaColor", "ANSICyanColor", "ANSIWhiteColor",
    "ANSIBrightBlackColor", "ANSIBrightRedColor", "ANSIBrightGreenColor", "ANSIBrightYellowColor",
    "ANSIBrightBlueColor", "ANSIBrightMagentaColor", "ANSIBrightCyanColor", "ANSIBrightWhiteColor"
]

for t in manifest.themes {
    var dict: [String: Any] = [
        "name": t.terminal_profile,
        "type": "Window Settings",
        "ProfileCurrentVersion": 2.07,
        "BackgroundColor": archiveColor(t.terminal_colors.background, alpha: CGFloat(t.terminal_alpha)),
        "BackgroundBlur": 0.35,
        "BackgroundBlurInactive": 0.2,
        "TextColor": archiveColor(t.terminal_colors.foreground),
        "TextBoldColor": archiveColor(t.terminal_colors.bold),
        "CursorColor": archiveColor(t.terminal_colors.cursor),
        "SelectionColor": archiveColor(t.terminal_colors.selection),
        "Font": archiveFont("SFMono-Regular", size: 13.0),
        "FontAntialias": true,
        "LineSpacing": 1.05,
        "UseBrightBold": true,
        "ShowWindowSettingsNameInTitle": false,
        "ShowCommandKeyInTitle": false,
        "columnCount": 110,
        "rowCount": 32,
        "shellExitAction": 1
    ]
    for (i, key) in ansiKeys.enumerated() where i < t.terminal_colors.ansi.count {
        dict[key] = archiveColor(t.terminal_colors.ansi[i])
    }
    let plistData = try PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0)
    let outURL = outDir.appendingPathComponent("\(t.terminal_profile).terminal")
    try plistData.write(to: outURL)
    print("Generated:", outURL.path)
}
