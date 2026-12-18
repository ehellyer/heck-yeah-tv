//
//  SharedAppStateInjectionKey.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 1/31/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import Foundation

private struct SharedAppStateInjectionKey: InjectionKey {
    static var currentValue: AppStateProvider = SharedAppState.shared
}

extension InjectedValues {
    /// This device's app state (`SharedAppState`), or `MockSharedAppState` in previews.
    var sharedAppState: AppStateProvider {
        get { Self[SharedAppStateInjectionKey.self] }
        set { Self[SharedAppStateInjectionKey.self] = newValue }
    }
}
