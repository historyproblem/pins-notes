import Foundation

@main
struct LayoutChecks {
    static func main() {
        let menu: CGFloat = 250
        for (width, expectedList) in [(1366, 558), (1146, 338), (910, 320)] {
            let available = CGFloat(width) - menu
            let panel = DesktopLayout.inspector(558, available: available)
            precondition(available - panel == CGFloat(expectedList))
        }
        precondition(DesktopLayout.inspector(369, available: 1116) == 369)
        precondition(DesktopLayout.inspector(200, available: 900) == 280)
        precondition(DesktopLayout.inspector(620, available: 660) == 340)
        for height: CGFloat in [658, 768] {
            let listHeight = height - 85 - 56
            let center = DesktopLayout.emptyListCenter(height: listHeight, today: true)
            precondition(abs(85 + center - (height / 2 + 16)) < 1)
        }
        for window in [CGSize(width: 1366, height: 768), CGSize(width: 1146, height: 658),
                       CGSize(width: 910, height: 560)] {
            let card = DesktopLayout.taskCard(in: window, expanded: false)
            let expanded = DesktopLayout.taskCard(in: window, expanded: true)
            precondition(card.width == 630 && card.height == 500)
            precondition(expanded.width == window.width - 20 && expanded.height == window.height - 20)
        }
        print("Desktop layout checks passed")
    }
}
