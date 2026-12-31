import SwiftUI

enum DisplayKey {
    static let windDirection = "windDirectionStyle"
}

struct WeatherBackground: View {
    let condition: String
    @AppStorage("currentRainRate") private var rainRate = 0.0

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            let phase = DayPhase.at(timeline.date)
            ZStack {
                LinearGradient(colors: colors(phase: phase), startPoint: .top, endPoint: .bottom)
                SkyAnimation(kind: .from(condition: condition, phase: phase), rainRate: rainRate)
            }
        }
        .ignoresSafeArea()
    }

    private func colors(phase: DayPhase) -> [Color] {
        SkyPalette.colors(phase: phase, condition: condition)
    }
}

enum Compass {
    static let short = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
    static let words = ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]

    static func label(_ degrees: Double, words useWords: Bool) -> String {
        let index = Int(((degrees.truncatingRemainder(dividingBy: 360) + 360 + 22.5) / 45).rounded(.down)) % 8
        if useWords { return L10n.tr(words[index]) }
        switch short[index] {
        case "SW", "W", "NW": return L10n.tr(short[index])
        default: return short[index]
        }
    }
}

struct WeatherPage<Content: View>: View {
    let title: String
    let condition: String
    var isRoot: Bool = false
    let onRefresh: () async -> Void
    @ViewBuilder let content: Content

    var body: some View {
        ZStack(alignment: .top) {
            WeatherBackground(condition: condition)
            ScrollView {
                VStack(spacing: 14) {
                    if isRoot {
                        Text(L10n.tr(title))
                            .font(.largeTitle.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 8)
                    }
                    content
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .refreshable { await onRefresh() }
        }
        .navigationTitle(L10n.tr(title))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(isRoot ? .hidden : .visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .preferredColorScheme(.dark)
    }
}
