import SwiftUI

/// The system's About panel, which already shows the icon, the version and the copyright, with our text added.
@MainActor
enum AboutPanel {
    static func show() {
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
        NSApp.activate()
    }

    private static var credits: NSAttributedString {
        let text = NSMutableAttributedString()
        text.append(line(String(localized: "Cleans developer caches, project folders and Docker leftovers, and keeps quick controls for your Mac at hand.")))
        text.append(line("\n\n"))
        text.append(line("GitHub: yigit433/tamarind", link: "https://github.com/yigit433/tamarind"))
        text.append(line("\n"))
        text.append(line("MIT License", link: "https://github.com/yigit433/tamarind/blob/main/LICENSE"))
        text.append(line("\n"))
        text.append(line(String(localized: "Updates use Sparkle"), link: "https://sparkle-project.org"))

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineSpacing = 2
        text.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: text.length))
        return text
    }

    private static func line(_ string: String, link: String? = nil) -> NSAttributedString {
        var attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.labelColor,
        ]
        attributes[.link] = link.flatMap(URL.init(string:))
        return NSAttributedString(string: string, attributes: attributes)
    }
}
