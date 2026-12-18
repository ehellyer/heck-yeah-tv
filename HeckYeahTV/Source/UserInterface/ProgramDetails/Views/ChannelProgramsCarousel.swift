//
//  ChannelProgramsCarousel.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 1/6/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// Full-screen program details, one page per program on the channel, opened on `channelProgram`.  Swipe for what's
/// on next (left / right on the Siri Remote).  Menu (tvOS) or the close button (iOS, macOS) dismisses it.
struct ChannelProgramsCarousel: View {
    
    let channelProgram: ChannelProgram
    
    @State private var channelPrograms: [ChannelProgram] = []
    @State private var channel: Channel? = nil
    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @State private var scrollPositionId: Int?
    @State private var sideSafeAreaInsets = EdgeInsets()

    /// Space between a page's content and the safe area edge.
    private static let edgeMargin: CGFloat = 20

    /// A page's inset from one screen edge.  tvOS's safe area already includes the overscan margin, so it isn't added to.
    private static func pageInset(safeArea inset: CGFloat) -> CGFloat {
#if os(tvOS)
        max(edgeMargin, inset)
#else
        inset + edgeMargin
#endif
    }

    var body: some View {
        
        VStack(spacing: 0) {
            
            HStack {
                Spacer()
                ChannelName(channel: channel)
                    .foregroundStyle(.lightContent)
                Spacer()
#if !os(tvOS)
                Button {
                    withAnimation {
                        appState.showProgramDetailCarousel = nil
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(.programDetailsCloseButton)
                }
                .buttonStyle(.plain)
                .padding()
#endif
            }
            .padding(.bottom, AppStyle.ProgramCarousel.channelNameBottomPadding)
            
            // The pages scroll edge to edge, but each page's content is inset by its own side's safe area plus a margin,
            // so nothing sits under the notch / rounded corners or touches the screen edge.
            ScrollView(.horizontal, showsIndicators: false) {
                CarouselPages(channelPrograms: channelPrograms,
                              leadingInset: Self.pageInset(safeArea: sideSafeAreaInsets.leading),
                              trailingInset: Self.pageInset(safeArea: sideSafeAreaInsets.trailing))
            }
            .scrollTargetBehavior(.paging)
            .ignoresSafeArea(.all)
            .scrollPosition(id: $scrollPositionId)
            .background {
                // Measured from a view that respects the safe area, so these are the real side insets.
                Color.clear
                    .onGeometryChange(for: EdgeInsets.self) { proxy in
                        proxy.safeAreaInsets
                    } action: { newValue in
                        sideSafeAreaInsets = newValue
                    }
            }
            
            CarouselPageControl(channelPrograms: channelPrograms,
                                scrollPositionId: $scrollPositionId)
            .fixedSize(horizontal: false, vertical: true)
            .tint(.lightContent)
            .foregroundStyle(Color.lightContent)
            .padding(.top, 10)
#if os(macOS)
            .padding(.bottom, 10)
#endif
        }
        .frame(maxHeight: .infinity)
        .background(.programDetailsBackground)
        .focusable()
        .onAppear() {
            
            guard let _channel = swiftDataController.channel(for: channelProgram.channelId) else {
                return
            }
            
            let _programs = swiftDataController.channelPrograms(for: channelProgram.channelId)
            
            channelPrograms = _programs
            channel = _channel
            
            let initialIndex = channelPrograms.firstIndex(where: {
                $0.id == channelProgram.id
            })
            self.scrollPositionId = initialIndex
        }
#if os(tvOS)
        .onMoveCommand { direction in
            withAnimation {
                switch direction {
                    case .right:
                        if scrollPositionId ?? 0 < channelPrograms.count - 1 {
                            scrollPositionId = (scrollPositionId ?? 0) + 1
                        }
                    case .left:
                        if scrollPositionId ?? 0 > 0 {
                            scrollPositionId = (scrollPositionId ?? 0) - 1
                        }
                    default:
                        break
                }
            }
        }
        
        // Support for dismissing the tabview by tapping menu on Siri remote for tvOS.
        .onExitCommand {
            withAnimation {
                appState.showProgramDetailCarousel = nil
            }
        }
#endif
    }
}

/// The carousel's pages.  This is its own Equatable view so that when the carousel's body re-runs on a page change,
/// SwiftUI sees the same inputs and skips this body, instead of re-running the ForEach for every page in the lazy
/// stack's window.
private struct CarouselPages: View, Equatable {

    let channelPrograms: [ChannelProgram]
    let leadingInset: CGFloat
    let trailingInset: CGFloat

    static func == (lhs: CarouselPages, rhs: CarouselPages) -> Bool {
        lhs.leadingInset == rhs.leadingInset
            && lhs.trailingInset == rhs.trailingInset
            && lhs.channelPrograms.map(\.id) == rhs.channelPrograms.map(\.id)
    }

    var body: some View {
        LazyHStack(spacing: 0) {
            ForEach(0..<channelPrograms.count, id: \.self) { index in
                let channelProgram = channelPrograms[index]
                ProgramDetailView(channelProgram: channelProgram)
                    .padding(.leading, leadingInset)
                    .padding(.trailing, trailingInset)
                    .containerRelativeFrame(.horizontal)
                    .id(index)
            }
        }
        .scrollTargetLayout()
    }
}

/// The carousel's page dots.  Shows the active page from the scroll position (a page index), and tapping a dot scrolls
/// to that page.
private struct CarouselPageControl: View {

    let channelPrograms: [ChannelProgram]

    @Binding var scrollPositionId: Int?

    var body: some View {
        PageControlView(numberOfPages: channelPrograms.count,
                        activePage: scrollPositionId,
                        onPageChange: { index in
            scrollPositionId = index
        })
    }
}

#Preview("Landscape Left", traits: .landscapeLeft) {
    // Override the injected AppStateProvider
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()

    InjectedValues[\.sharedAppState] = appState
    InjectedValues[\.analytics] = MockAnalyticsService()
    InjectedValues[\.swiftDataController] = MockSwiftDataController()
    
    let swiftDataController = InjectedValues[\.swiftDataController]
    let channelId = swiftDataController.channelBundleMap.channelIds[1]
    let channelPrograms = swiftDataController.channelPrograms(for: channelId)

    let channelProgram = channelPrograms.first!
    
    return TVPreviewView() {
        VStack {
            ChannelProgramsCarousel(channelProgram: channelProgram)
        }
    }
}
