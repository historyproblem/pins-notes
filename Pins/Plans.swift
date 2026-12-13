#if os(macOS)
import SwiftUI

struct PlanStrip: View {
    @Bindable var board: Board

    var body: some View {
        HStack(spacing: 6) {
            Button { board.choosePlan(nil) } label: {
                Image(systemName: "list.bullet").frame(width: 30, height: 30)
            }.buttonStyle(FlatButton(selected: board.planDay == nil)).help("Все планы")
                .accessibilityLabel("Все планы")
            ScrollViewReader { scroll in
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 4) {
                        ForEach(board.stripDays, id: \.self) { day in
                            Button { board.choosePlan(day) } label: {
                                if day == board.today {
                                    Image(systemName: "star.fill").frame(width: 30, height: 30)
                                } else {
                                    Text("\(day.weekdayName). \(day.day)").frame(width: 64, height: 30)
                                }
                            }.buttonStyle(FlatButton())
                                .overlay(RoundedRectangle(cornerRadius: 4).stroke(board.planDay == day ? Palette.accent : .clear))
                                .foregroundStyle(board.planDay == day || day == board.today ? Palette.accent : Palette.muted)
                                .accessibilityLabel(day.text).help(day.text).id(day)
                        }
                    }
                }.scrollIndicators(.hidden)
                    .onChange(of: board.planDay, initial: true) { _, value in
                        scroll.scrollTo(value ?? board.today)
                    }
            }
        }.padding(.leading, 48).padding(.trailing, 12).frame(height: 43)
            .overlay(alignment: .bottom) { Palette.divider.frame(height: 1) }
    }
}

struct PlanHeading: View {
    @Bindable var board: Board
    let day: Day
    private var title: String {
        if day == board.today { return "Сегодня" }
        if day == board.today.adding(1) { return "Завтра" }
        return day.year == board.today.year ? day.shortText : day.text
    }
    var body: some View {
        HStack(spacing: 0) {
            Button { board.choosePlan(day) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(title).font(.system(size: 18))
                    if day.year == board.today.year {
                        Text(day.date.formatted(.dateTime.weekday(.wide).locale(Locale(identifier: "ru_RU"))))
                            .fontWeight(.semibold).foregroundStyle(Palette.muted)
                    }
                    Spacer()
                }.padding(.leading, 40).frame(height: 32).contentShape(Rectangle())
            }.buttonStyle(.plain).foregroundStyle(day < board.today ? Color.orange : .white)
            tool("plus", "Новая задача на \(day.text)") { board.compose(on: day) }
        }.background(Palette.selected, in: RoundedRectangle(cornerRadius: 4))
            .padding(.horizontal, 8).padding(.vertical, 5)
    }
}
#endif
