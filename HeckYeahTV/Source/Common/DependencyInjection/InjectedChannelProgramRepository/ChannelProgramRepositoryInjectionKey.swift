//
//  ChannelProgramRepositoryInjectionKey.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/13/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import Foundation

private struct ChannelProgramRepositoryInjectionKey: InjectionKey {
    // Reads from the same store as the injected SwiftData controller (the mock store in previews, when the mock
    // controller is injected first).
    static var currentValue: any ChannelProgramRepository = LocalChannelProgramRepository(modelContainer: InjectedValues[\.swiftDataController].container)
}

extension InjectedValues {
    /// Where the guide gets its programs.  Local SwiftData today; a guide service someday.
    var channelProgramRepository: any ChannelProgramRepository {
        get { Self[ChannelProgramRepositoryInjectionKey.self] }
        set { Self[ChannelProgramRepositoryInjectionKey.self] = newValue }
    }
}
