//
//  ProgramDetailText.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 1/19/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// A carousel page's words: title, air time, original air date, episode, synopsis and category tags.
struct ProgramDetailText: View {
    
    @State var channelProgram: ChannelProgram
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            
            Text(channelProgram.title.trim())
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .font(.largeTitle)
                .foregroundStyle(.lightContent)
                .layoutPriority(1)
            
            Text(channelProgram.formattedDayTimeSlot)
                .font(AppStyle.Fonts.gridRowFont)
                .foregroundStyle(.lightContent)
            
            if let originalAirDate = channelProgram.formattedOriginalAirDate {
                Text("Original air date: \(originalAirDate)")
                    .font(AppStyle.Fonts.gridRowFont)
                    .foregroundStyle(Color.lightContent)
            }
            
            VStack(alignment: .leading, spacing: 0) {
                if let episodeTitle = channelProgram.episodeTitle?.nilIfEmpty() {
                    Text(episodeTitle.trim())
                        .font(.title3)
                        .foregroundStyle(Color.lightContent)
                }
                
                if let episodeNumber = channelProgram.episodeNumber?.nilIfEmpty() {
                    Text(episodeNumber)
                        .font(.title3)
                        .foregroundStyle(Color.lightContent)
                }
            }
            
            if let synopsis = channelProgram.synopsis?.nilIfEmpty() {
                Text(synopsis)
                    .multilineTextAlignment(.leading)
                    .font(.body)
                    .foregroundStyle(Color.lightContent)
                    .layoutPriority(2)
            }
            
            if !channelProgram.categories.isEmpty {
                HStack(spacing: 15) {
                    ForEach(channelProgram.categories) { category in
                        Text(category.localizedName)
                            .font(AppStyle.Fonts.gridRowFont)
                            .foregroundStyle(.lightContent)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .init(horizontal: .leading, vertical: .top))
    }
}

#Preview {
    // Override the injected AppStateProvider
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    
    InjectedValues[\.sharedAppState] = appState
    InjectedValues[\.analytics] = MockAnalyticsService()
    InjectedValues[\.swiftDataController] = MockSwiftDataController()
    
    let swiftDataController = InjectedValues[\.swiftDataController]
    let channelId = "4cda32dfb986150902c1017db8da2acdfbfbf5f114d6cd4f5cc899102799d6de"
    let channelPrograms = swiftDataController.channelPrograms(for: channelId)
    
    return TVPreviewView() {
        
        VStack {
            let channelProgram = channelPrograms[10]
//            if let channelProgram = channelPrograms.first {
                ProgramDetailText(channelProgram: channelProgram)
//            }
        }
    }
}
