//
//  GuideContextMenu.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/13/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// Long-press (iOS) or right-click (macOS) menu for a guide channel cell or program block.
/// This is where a channel is added to or removed from Favorites.
struct GuideContextMenu: View {
    
    let channel: Channel?
    let isFavorite: Bool
    
    /// The program that was pressed, or `nil` for a channel cell or a row with no guide information.
    let program: ProgramSlot?
    let model: GuideModel
    
    var body: some View {
        button(.watch(channelTitle: channel?.title)) {
            model.watch(channel)
        }
        
        button(.favorite(isFavorite: isFavorite)) {
            model.toggleFavorite(channel?.id)
        }
        
        if model.canRemoveFromBundle(channel) {
            button(.removeFromBundle(bundleName: model.selectedBundleName)) {
                model.requestRemoveFromBundle(channel)
            }
        }
        
        if let program {
            button(.programDetails) {
                model.showDetails(program)
            }
        }
        
        Divider()
        
        button(.jumpToNow) {
            model.jumpToNow()
        }
    }
    
    private func button(_ item: GuideMenuItem, action: @escaping () -> Void) -> some View {
        Button(role: item.isDestructive ? .destructive : nil, action: action) {
            Label(item.title, systemImage: item.systemImage)
        }
    }
}

/// A guide program block's button: tap runs `action`; long-press (iOS) or right-click (macOS) opens the guide menu.
///
/// On iOS the long-press menu shows `preview` instead of the block itself.  By default the system lifts the pressed
/// view and scales it to fit the screen, so a block hours long shrinks to a sliver.  The preview is the block cut to
/// its on-screen part (and a width that fits beside the menu), so nothing is scaled and nothing is drawn over the
/// pinned channel column or ruler.  (macOS shows no preview.)
struct GuideBlockButton<Label: View, MenuItems: View, Preview: View>: View {
    
    /// The block's corner radius, so the preview keeps the block's shape instead of the system's rounder default.
    let cornerRadius: CGFloat
    /// How much of the scroll view's edges the pinned views cover: the channel column (leading) and the ruler (top).
    let pinnedInsets: EdgeInsets
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    @ViewBuilder let menuItems: () -> MenuItems
    /// The long-press preview, given the part of the block on screen (in the block's coordinates; `nil` if unknown).
    /// The system centers the preview on that part, so a preview no bigger than it never covers the pinned views.
    @ViewBuilder let preview: (CGRect?) -> Preview
    
#if os(iOS)
    /// The part of the block on screen, in its own coordinates: inside the scroll view and clear of the pinned views.
    @State private var visibleRect: CGRect?
#endif
    
    var body: some View {
        Button(action: action, label: label)
            .buttonStyle(.plain)
#if os(iOS)
            // A long-press lifts the block out of the grid into a system overlay above everything, starting from the
            // area of this shape.  Limited to the on-screen part, a block that runs under the channel column or the
            // ruler (or off screen) isn't drawn over them as it lifts and drops back.
            .contentShape(.contextMenuPreview, VisibleRoundedRect(visibleRect: visibleRect, cornerRadius: cornerRadius))
            .contextMenu(menuItems: menuItems) {
                preview(visibleRect)
            }
            .onGeometryChange(for: CGRect?.self) { [pinnedInsets] proxy in
                guideBlockVisibleRect(proxy: proxy, pinnedInsets: pinnedInsets)
            } action: { rect in
                visibleRect = rect
            }
#else
            .contextMenu(menuItems: menuItems)
#endif
    }
}

#if os(iOS)
/// A guide block's bounds cut to the scroll view's visible area less the pinned edges, rounded to whole points so
/// blocks fully on screen don't update while scrolling.  `nil` outside a scroll view.
nonisolated private func guideBlockVisibleRect(proxy: GeometryProxy, pinnedInsets: EdgeInsets) -> CGRect? {
    guard let scrollBounds = proxy.bounds(of: .scrollView) else {
        return nil
    }
    let unpinned = CGRect(x: scrollBounds.minX + pinnedInsets.leading,
                          y: scrollBounds.minY + pinnedInsets.top,
                          width: max(scrollBounds.width - pinnedInsets.leading, 0),
                          height: max(scrollBounds.height - pinnedInsets.top, 0))
    let visible = CGRect(origin: .zero, size: proxy.size).intersection(unpinned)
    guard not(visible.isNull) else {
        return .zero
    }
    return CGRect(x: visible.minX.rounded(), y: visible.minY.rounded(),
                  width: visible.width.rounded(), height: visible.height.rounded())
}
#endif

/// A rounded rectangle limited to `visibleRect` (the whole rect when `nil`).
private struct VisibleRoundedRect: Shape {
    
    let visibleRect: CGRect?
    let cornerRadius: CGFloat
    
    func path(in rect: CGRect) -> Path {
        let shown = visibleRect.map { rect.intersection($0) } ?? rect
        guard not(shown.isNull), not(shown.isEmpty) else {
            return Path()
        }
        return Path(roundedRect: shown, cornerRadius: cornerRadius)
    }
}
