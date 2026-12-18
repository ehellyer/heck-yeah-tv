//
//  FocusedButton.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 1/1/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import Foundation

/// Which button in a channel row has focus, for `@FocusState`.
enum FocusedButton: Hashable {
        case favorite
        case channel
        case guide
    }
