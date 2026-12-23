//
//  SwiftDataProvider.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/10/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import Foundation
import SwiftData

/// Everything the UI needs from SwiftData in one protocol: the stack, channel management and filtering.
/// `SwiftDataController` is the real one; previews use a mock.
@MainActor
protocol SwiftDataProvider: ChannelManageable, ChannelFilterable, SwiftDataStackProvider { }
