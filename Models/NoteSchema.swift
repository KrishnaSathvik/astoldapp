import Foundation
import SwiftData

// MARK: - V1 (shipping through M2.1)

/// Schema as shipped before Projects. Nested `Note` is a historical snapshot for migration matching —
/// app code uses the top-level `Note` (V2).
enum NoteSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] { [Note.self] }

    @Model
    final class Note {
        @Attribute(.unique) var id: UUID
        var title: String?
        var body: String
        var createdAt: Date
        var updatedAt: Date
        var deletedAt: Date?

        init(id: UUID = UUID(),
             title: String? = nil,
             body: String = "",
             createdAt: Date = .now,
             updatedAt: Date = .now,
             deletedAt: Date? = nil) {
            self.id = id
            self.title = title
            self.body = body
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.deletedAt = deletedAt
        }
    }
}

// MARK: - V2 (M3 Projects)

/// Current schema: Notes gain optional `projectID`; `Project` model is introduced.
enum NoteSchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }
    static var models: [any PersistentModel.Type] { [Note.self, Project.self] }
}

/// Ordered schema versions and the migration stages between them.
enum NoteMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [NoteSchemaV1.self, NoteSchemaV2.self]
    }

    /// Lightweight: adds optional `Note.projectID` and the `Project` entity.
    /// Existing rows keep identity, titles, bodies, and timestamps; `projectID` defaults to `nil`
    /// (standalone). SwiftData/Core Data apply lightweight migrations transactionally — a failed
    /// open leaves the prior store untouched; the app must not wipe and recreate on failure.
    static var stages: [MigrationStage] {
        [
            .lightweight(
                fromVersion: NoteSchemaV1.self,
                toVersion: NoteSchemaV2.self
            )
        ]
    }
}

enum NoteStoreContainer {
    /// Builds the app's ModelContainer with the versioned schema + migration plan.
    static func make(inMemory: Bool = false) throws -> ModelContainer {
        try make(inMemory: inMemory, url: nil)
    }

    /// Test / tooling entry that can point at an on-disk store URL.
    static func make(inMemory: Bool, url: URL?) throws -> ModelContainer {
        let schema = Schema(versionedSchema: NoteSchemaV2.self)
        let config: ModelConfiguration
        if let url {
            config = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        } else {
            config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        }
        return try ModelContainer(
            for: schema,
            migrationPlan: NoteMigrationPlan.self,
            configurations: config
        )
    }

    /// Opens a **V1-only** store (no migration plan). Used to plant realistic pre-M3 fixtures for
    /// migration tests. Production apps always use `make`.
    static func makeV1Fixture(url: URL) throws -> ModelContainer {
        let schema = Schema(versionedSchema: NoteSchemaV1.self)
        let config = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: config)
    }
}
