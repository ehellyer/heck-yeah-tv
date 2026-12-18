//
//  UpgradeSchemaMigrationPlan.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 11/29/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import Foundation
import SwiftData

/// How the store gets from one schema version to the next.  With only `SchemaV1`, there's nowhere to go yet.
enum UpgradeSchemaMigrationPlan: SchemaMigrationPlan {
    
    static var schemas: [any VersionedSchema.Type] {
        [
            SchemaV1.self
        ]
    }
    
    static var stages: [MigrationStage] {
        []
    }
    
    //MARK: - Migration stages between versions below.
    
    /*
     Add migration functions to migrate from version n to version n+1 here.  Reference them in the stages array above.
     */
}
