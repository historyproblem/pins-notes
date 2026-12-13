import Foundation

enum DesktopLayout {
    static func taskCard(in window: CGSize, expanded: Bool) -> CGSize {
        let available = CGSize(width: max(0, window.width - 20), height: max(0, window.height - 20))
        if expanded { return available }
        return CGSize(width: min(630, available.width), height: min(500, available.height))
    }

    static func inspector(_ preferred: CGFloat, available: CGFloat) -> CGFloat {
        max(0, min(available - 320, max(280, preferred.rounded())))
    }

    static func emptyListCenter(height: CGFloat, today: Bool) -> CGFloat {
        today ? height / 2 + 1 : height * 0.4 + 6
    }
}
