import SwiftUI

/// Bottom tab bar: Edit, Templates, Inbox, Me.
struct RootView: View {
    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("Edit", systemImage: "scissors") }

            ComingSoonView(title: "Templates", systemImage: "square.grid.2x2")
                .tabItem { Label("Templates", systemImage: "square.grid.2x2") }

            ComingSoonView(title: "Inbox", systemImage: "bell")
                .tabItem { Label("Inbox", systemImage: "bell") }

            ComingSoonView(title: "Me", systemImage: "person")
                .tabItem { Label("Me", systemImage: "person") }
        }
        .toolbarBackground(Theme.bg, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
    }
}

struct ComingSoonView: View {
    let title: LocalizedStringKey
    let systemImage: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 36, weight: .regular))
                .foregroundStyle(Theme.accent)
            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.text)
            Text("Coming soon")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
    }
}
