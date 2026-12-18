//
//  SchemaVersion.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/1/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import SwiftData

// Added as extension to HeckYeahSchema so the model is always in current active Schema, allowing the schema version to be read offline from the SQLite DB directly.
extension HeckYeahSchema {
    
    /// A one-row table holding the store's schema version, so `SwiftDataStack` can spot a legacy store with plain SQLite.
    @Model final class SchemaVersion {
        #Unique<SchemaVersion>([\.id])
        #Index<SchemaVersion>([\.id])
        
        init() {
            // There will always only be one instance of SchemaVersion that holds the schema version of the database.  Used at dev time when opening the SQLite DB directly.
            // Dev note: Change this UUID in Heck_Yeah_TVApp.swift and every existing store gets treated as legacy, deleted, and rebuilt.  Handle with care.
            self.id = swiftDataSchemaVersionPK
            self.version = HeckYeahSchema.versionIdentifier.description
        }
        
        /// Unique identifier for the only instance
        private(set) var id: UUID
        
        /// Version of the current schema
        private(set) var version: String
    }
}
