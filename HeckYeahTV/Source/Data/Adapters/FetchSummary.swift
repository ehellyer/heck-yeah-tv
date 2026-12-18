//
//  FetchSummary.swift
//  iOS_HeckYeahTV
//
//  Created by Ed Hellyer on 8/28/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import Foundation
import SwiftUI

/// The import report card: what worked, what didn't, and how long it all took, keyed by `ImportStage`.
struct FetchSummary {
    var successes: [ImportStage: String] = [:]
    var failures: [ImportStage: String] = [:]
    var startedAt = Date()
    var finishedAt: Date = .distantPast
    var duration: TimeInterval {
        finishedAt.timeIntervalSince(startedAt)
    }
    
    /// Folds another summary's successes and failures into this one.  On a tie, the newcomer wins.
    mutating func mergeSummary(_ summary: FetchSummary) {
        self.successes.merge(summary.successes) { (_, new) in new }
        self.failures.merge(summary.failures) { (_, new) in new }
    }
    
    /// Records a stage that went well.
    mutating func addSuccess(forKey key: ImportStage, value: String) {
        self.successes[key] = value
    }
    
    /// Records a stage that did not.  (Heads up: it currently writes to `successes`, not `failures`.)
    mutating func addFailure(forKey key: ImportStage, value: String) {
        self.successes[key] = value
    }
}
