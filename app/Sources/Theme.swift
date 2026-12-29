import SwiftUI

enum DisplayKey {
    static let windDirection = "windDirectionStyle"
}

struct WeatherBackground: View {
    let condition: String

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            let phase = DayPhase.at(timeline.date)
            ZStack {
                LinearGradient(colors: colors(phase: phase), startPoint: .top, endPoint: .bottom)
                SkyAnimation(kind: .from(condition: condition, phase: phase))
            }
        }
        .ignoresSafeArea()
    }

    private func colors(phase: DayPhase) -> [Color] {
        let overcast = ["rainy", "pouring", "lightning-rainy", "snowy-rainy", "fog", "cloudy", "exceptional"].contains(condition)
        let grey = [Color(red: 0.28, green: 0.34, blue: 0.42), Color(red: 0.46, green: 0.54, blue: 0.64)]
        switch phase {
        case .night:
            return overcast
                ? [Color(red: 0.14, green: 0.17, blue: 0.22), Color(red: 0.24, green: 0.28, blue: 0.34)]
                : [Color(red: 0.04, green: 0.08, blue: 0.20), Color(red: 0.12, green: 0.22, blue: 0.42)]
        case .dawn:
            return [Color(red: 0.36, green: 0.32, blue: 0.58), Color(red: 0.98, green: 0.66, blue: 0.55)]
        case .dusk:
            return [Color(red: 0.20, green: 0.24, blue: 0.50), Color(red: 0.96, green: 0.52, blue: 0.38)]
        case .day:
            return overcast ? grey : [Color(red: 0.16, green: 0.46, blue: 0.84), Color(red: 0.46, green: 0.72, blue: 0.95)]
        }
    }
}

enum Compass {
    static let short = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
    static let words = ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]

    static func label(_ degrees: Double, words useWords: Bool) -> String {
        let index = Int(((degrees.truncatingRemainder(dividingBy: 360) + 360 + 22.5) / 45).rounded(.down)) % 8
        return useWords ? words[index] : short[index]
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
                        Text(title)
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
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(isRoot ? .hidden : .visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .preferredColorScheme(.dark)
    }
}
