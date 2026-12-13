import SwiftUI

// Pages pushed on top of the camera page (the navigation root)
enum AppRoute: Hashable {
    case feeds
    case account
    case seriesList
    case series
    case userSeries(UUID)
}

// Owns the navigation path so any page can jump to another,
// e.g. the bottom bar switching between feeds, camera and account
final class AppRouter: ObservableObject {
    @Published var path: [AppRoute] = []

    func show(_ route: AppRoute?) {
        path = route.map { [$0] } ?? []
    }
}

// Bottom bar on the feeds and account pages: feeds, camera, account
struct MainTabBar: View {
    @EnvironmentObject private var router: AppRouter
    let current: AppRoute?

    var body: some View {
        HStack {
            tab(icon: "house", route: .feeds)
            tab(icon: "camera", route: nil)
            tab(icon: "person", route: .account)
        }
        .padding(.top, 10)
        .padding(.bottom, 4)
        .background(
            Color(red: 0.08, green: 0.08, blue: 0.11)
                .overlay(Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5), alignment: .top)
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private func tab(icon: String, route: AppRoute?) -> some View {
        let isCurrent = route == current
        return Button {
            if !isCurrent { router.show(route) }
        } label: {
            Image(systemName: isCurrent ? "\(icon).fill" : icon)
                .font(.system(size: 24, weight: .medium))
                .foregroundColor(isCurrent ? .white : .white.opacity(0.55))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
    }
}
