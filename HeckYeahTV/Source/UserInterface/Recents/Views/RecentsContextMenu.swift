//
//  RecentsContextMenu.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/18/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// Long-press (iOS), right-click (macOS) or Hold Select (tvOS) menu for a Recents card: Watch, Add/Remove Favorites,
/// Program Details… (with guide information), then Remove from Recents (not on the playing card).
struct RecentsContextMenu: View {
    
    let channel: Channel
    let program: ProgramSlot?
    let isFavorite: Bool
    let isPlaying: Bool
    let model: RecentsModel
    
    var body: some View {
        button(.watch(channelTitle: channel.title)) {
            model.watch(channel)
        }
        
        button(.favorite(isFavorite: isFavorite)) {
            model.toggleFavorite(channel.id)
        }
        
        if let program {
            button(.programDetails) {
                model.showDetails(program)
            }
        }
        
        // The playing channel is the newest history entry (it plays at launch), so it can't be removed.
        if not(isPlaying) {
            Divider()
            
            button(.removeFromRecents, role: .destructive) {
                model.removeFromRecents(channel.id)
            }
        }
    }
    
    private func button(_ item: RecentsMenuItem, role: ButtonRole? = nil, action: @escaping () -> Void) -> some View {
        Button(role: role, action: action) {
            Label(item.title, systemImage: item.systemImage)
        }
    }
}
