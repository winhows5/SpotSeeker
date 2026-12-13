//
//  SpotSeekerApp.swift
//  SpotSeeker
//
//  Created by Wenhao.Wang on 7/5/25.
//

import SwiftUI

@main
struct SpotSeekerApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                // Every screen is designed on a dark background; without this, a
                // light-mode device renders navigation titles and system text in black.
                .preferredColorScheme(.dark)
        }
    }
}

struct RootView: View {
    @State private var showSplash = true
    @AppStorage("isLoggedIn") private var isLoggedIn = false

    var body: some View {
        ZStack {
            if showSplash {
                SplashView()
                    .transition(.opacity)
            } else if isLoggedIn {
                ContentView()
                    .transition(.opacity)
            } else {
                LoginView()
                    .transition(.opacity)
            }
        }
        .onAppear {
            // Ask for location up front, over the splash, rather than on the camera page
            LocationProvider.shared.requestPermission()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                withAnimation(.easeOut(duration: 0.6)) {
                    showSplash = false
                }
            }
        }
    }
}
