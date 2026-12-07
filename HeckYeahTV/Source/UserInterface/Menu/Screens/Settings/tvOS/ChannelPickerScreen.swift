//
//  ChannelPickerScreen.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/7/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

#if os(tvOS)
import SwiftUI

/// tvOS Choose Channels: the filters and bulk actions on the left, so they stay in view while the channel list on the
/// right scrolls.
struct ChannelPickerScreen: View {

    @State private var model: ChannelPickerModel

    init(bundle: ChannelBundle) {
        _model = State(initialValue: ChannelPickerModel(bundle: bundle))
    }

    var body: some View {
        SettingsSplitLayout {
            List {
                ChannelFilterSections(model: model)
            }
        } trailing: {
            List {
                ChannelPickerSection(model: model)
            }
        }
        .trackScreen(.channelPicker)
        .onAppear(perform: model.load)
        // Search reloads when the keyboard's Search is pressed (see ChannelFilterSections), not on every letter.
        .onChange(of: model.filter.selectedCountry) { _, _ in model.reload() }
        .onChange(of: model.filter.selectedCategory) { _, _ in model.reload() }
    }
}

// MARK: - Previews

#Preview {
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    InjectedValues[\.sharedAppState] = appState

    let swiftDataController = MockSwiftDataController()
    InjectedValues[\.swiftDataController] = swiftDataController
    let bundle = swiftDataController.channelBundles().first!

    return TVPreviewView {
        NavigationStack {
            ChannelPickerScreen(bundle: bundle)
                .modelContext(swiftDataController.viewContext)
        }
        .background(SettingsStyle.background)
    }
}
#endif
