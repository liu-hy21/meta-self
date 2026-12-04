import SwiftUI

/// All launchpads share one canvas, palette, and layout rhythm.
struct MetaSelfHomeScreen<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(spacing: 16, content: content)
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity, alignment: .top)
        }
        .background(MetaSelfStyle.background)
        .foregroundStyle(MetaSelfStyle.ink)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.large)
        .toolbarBackground(MetaSelfStyle.background, for: .navigationBar)
    }
}

struct MetaSelfHomePair<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ViewBuilder let content: () -> Content

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 16))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
        layout { content() }
    }
}
