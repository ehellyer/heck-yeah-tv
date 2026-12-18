//
//  ProgramDetailView.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 1/5/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// One carousel page: the program's image beside its details (or above them on iPhone portrait), scrollable.
struct ProgramDetailView: View {
    
    @State var channelProgram: ChannelProgram
    
#if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
#endif

    var body: some View {
        ScrollView {
            if isPhonePortrait {
                // iPhone portrait: too narrow for side by side, so the image goes above the text.
                VStack(alignment: .leading, spacing: 10) {
                    programImage
                        .layoutPriority(0)
                    
                    ProgramDetailText(channelProgram: channelProgram)
                        .layoutPriority(1)
                        .frame(maxWidth: .infinity)
                }
            } else {
                HStack(alignment: .top, spacing: 10) {
                    ProgramDetailText(channelProgram: channelProgram)
                        .layoutPriority(1)
                        .frame(maxWidth: .infinity)
                    
                    programImage
                        .layoutPriority(0)
                }
            }
        }
    }

    private var isPhonePortrait: Bool {
#if os(iOS)
        return horizontalSizeClass == .compact && verticalSizeClass == .regular
#else
        return false
#endif
    }
    
    @ViewBuilder
    private var programImage: some View {
        if let url = channelProgram.programImageURL {
            // A fixed 16:9 box, with the image fitted inside it, so the page is the same size before and after the image
            // loads.  A page that grew when its image arrived could send the carousel's paging scroll in from the wrong
            // side.
            Color.clear
                .aspectRatio(16 / 9, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .overlay {
                    LoadImageAsync(url: url)
                        .tint(.guideForegroundNoFocus)
                        .foregroundColor(.guideForegroundNoFocus)
                        .cornerRadius(15)
                }
        }
    }
}


#Preview("Portrait", traits: .portrait) {
    // Override the injected AppStateProvider
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    
    InjectedValues[\.sharedAppState] = appState
    InjectedValues[\.analytics] = MockAnalyticsService()
    InjectedValues[\.swiftDataController] = MockSwiftDataController()
    
    let swiftDataController = InjectedValues[\.swiftDataController]
    let channelId = "4cda32dfb986150902c1017db8da2acdfbfbf5f114d6cd4f5cc899102799d6de"
    let channelPrograms = swiftDataController.channelPrograms(for: channelId)
    
    //appState.selectedBundleChannel = channelId
    return TVPreviewView() {
        
        VStack {
            ProgramDetailView(channelProgram: channelPrograms[10])
        }
    }
}

#Preview("Landscape Left", traits: .landscapeLeft) {
    // Override the injected AppStateProvider
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    
    InjectedValues[\.sharedAppState] = appState
    InjectedValues[\.analytics] = MockAnalyticsService()
    InjectedValues[\.swiftDataController] = MockSwiftDataController()
    
    let swiftDataController = InjectedValues[\.swiftDataController]
    let channelId = "4cda32dfb986150902c1017db8da2acdfbfbf5f114d6cd4f5cc899102799d6de"
    let channelPrograms = swiftDataController.channelPrograms(for: channelId)
    
    //appState.selectedBundleChannel = channelId
    return TVPreviewView() {
        
        VStack {
            ProgramDetailView(channelProgram: channelPrograms[10])
        }
    }
}
