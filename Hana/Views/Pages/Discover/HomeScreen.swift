import AVKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct HomeScreen: View {
    @Environment(HanaServices.self) private var services
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var state: LoadableState<HanimeHomePage> = .idle

    var body: some View {
        Group {
            switch state {
            case .idle, .loading:
                ProgressView("Loading Home")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .loaded(let homePage):
                if homePage.sections.isEmpty {
                    ContentUnavailableView("No content", systemImage: "film")
                } else if let banner = homePage.banner {
                    HomeHeroContentTransition(
                        banner: banner,
                        sections: homePage.sections
                    )
                } else {
                    ScrollView {
                        HomeSectionsView(sections: homePage.sections)
                            .padding(.top, 16)
                        .padding(.bottom)
                    }
                    .hanaHomeTopScrollEdgeSoft()
                    .hanaSystemBackground()
                }
            case .failed(let message):
                ContentUnavailableView {
                    Label(message, systemImage: "exclamationmark.triangle")
                } actions: {
                    Button("Retry") {
                        Task { await loadHome() }
                    }
                }
            }
        }
        .frame(maxWidth: horizontalSizeClass == .regular ? 1200 : .infinity, alignment: .top)
        .navigationTitle("Hana")
        .hanaMobileNavigationChrome()
        .task {
            if case .idle = state {
                await loadHome()
            }
        }
        .onChange(of: services.siteSession.lastCookieSyncAt) {
            Task { await loadHome() }
        }
    }

    private func loadHome() async {
        state = .loading
        do {
            let sections = try await services.providerRegistry.home(for: .builtInHanime)
            state = .loaded(HanimeHomePage(
                banner: nil,
                sections: sections.map { section in
                    HanimeHomeSection(
                        key: section.id,
                        title: section.title,
                        videos: section.items.map { item in
                            HanimeInfo(
                                title: item.title,
                                coverURL: item.coverURL,
                                videoCode: item.ref.itemID,
                                duration: item.durationSeconds.flatMap(Self.durationText),
                                views: nil,
                                uploadTime: nil,
                                artist: item.subtitle,
                                style: .normal
                            )
                        }
                    )
                }
            ))
        } catch {
            if services.siteSession.handle(error) {
                state = .failed("Cloudflare required")
            } else {
                state = .failed(error.localizedDescription)
            }
        }
    }

    private static func durationText(_ seconds: TimeInterval) -> String? {
        guard seconds.isFinite, seconds >= 0 else { return nil }
        let totalSeconds = Int(seconds.rounded())
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let remainder = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, remainder)
        }
        return String(format: "%d:%02d", minutes, remainder)
    }
}
