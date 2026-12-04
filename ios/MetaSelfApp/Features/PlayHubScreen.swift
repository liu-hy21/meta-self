import SwiftUI

struct PlayHubScreen: View {
    private let showsPlayCommerce = false
    var body: some View {
        MetaSelfHomeScreen(title: "玩转") {
            MetaSelfHomeEntry(title: "财商", symbol: "chart.pie", hint: "资产、买入计划、大额消费", prominence: .featured) {
                FinanceScreen()
            }
            MetaSelfHomePair {
                MetaSelfHomeEntry(title: "视频", symbol: "play.rectangle", hint: "实战、稳住、理念") {
                    PlayVideoScreen()
                }
                MetaSelfHomeEntry(title: "英语", symbol: "text.bubble", hint: "旅行场景口语") {
                    EnglishTravelScreen()
                }
            }
            MetaSelfHomeEntry(title: "名言", symbol: "quote.bubble", hint: "硅谷王川和其他作者的名言", prominence: .compact) {
                PlayQuotesScreen()
            }
            if showsPlayCommerce {
                MetaSelfHomeEntry(title: "玩商", symbol: "map", hint: "搭讪、去哪玩、玩的节奏", prominence: .compact) {
                    PlayCommerceScreen()
                }
            }
        }
    }
}
