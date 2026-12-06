import Foundation
import SwiftData

// SwiftData provider-key support.
//
// V2 keeps the existing Hanime `videoCode` identity for compatibility while
// adding `itemKey`, `providerKind`, and `providerSourceID` to records that
// represent media items. New provider records may therefore use the
// `MediaItemRef.storageKey` format while existing Hanime rows remain stable.
//
// The launch backfill below is intentionally add-only: it fills provider fields
// for existing rows and does not rename or delete attributes. That keeps the
// migration CloudKit-safe for `.automatic` stores.

nonisolated enum HanaSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            WatchHistoryRecord.self,
            SearchHistoryRecord.self,
            AdvancedSearchHistoryRecord.self,
            FavoriteVideoRecord.self,
            WatchLaterRecord.self,
            PlaylistRecord.self,
            PlaylistItemRecord.self,
            DownloadQueueRecord.self,
            DownloadGroupRecord.self,
            HKeyframeRecord.self,
        ]
    }
}

nonisolated enum HanaMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [HanaSchemaV1.self] }

    // Add `.lightweight(fromVersion: HanaSchemaV1.self, toVersion: HanaSchemaV2.self)`
    // here together with HanaSchemaV2.
    static var stages: [MigrationStage] { [] }
}

@MainActor
enum HanaSchemaV2Migration {
    static func backfillProviderKeys(context: ModelContext) {
        backfillWatchHistory(context)
        backfillFavorites(context)
        backfillWatchLater(context)
        backfillPlaylistItems(context)
        backfillDownloads(context)
        backfillKeyframes(context)
        try? context.save()
    }

    private static func backfillWatchHistory(_ context: ModelContext) {
        guard let records = try? context.fetch(FetchDescriptor<WatchHistoryRecord>()) else { return }
        for record in records where record.itemKey == nil {
            record.itemKey = MediaItemRef.legacyHanime(videoCode: record.videoCode).storageKey
            record.providerKind = ProviderKind.hanime.rawValue
        }
    }

    private static func backfillFavorites(_ context: ModelContext) {
        guard let records = try? context.fetch(FetchDescriptor<FavoriteVideoRecord>()) else { return }
        for record in records where record.itemKey == nil {
            record.itemKey = MediaItemRef.legacyHanime(videoCode: record.videoCode).storageKey
            record.providerKind = ProviderKind.hanime.rawValue
        }
    }

    private static func backfillWatchLater(_ context: ModelContext) {
        guard let records = try? context.fetch(FetchDescriptor<WatchLaterRecord>()) else { return }
        for record in records where record.itemKey == nil {
            record.itemKey = MediaItemRef.legacyHanime(videoCode: record.videoCode).storageKey
            record.providerKind = ProviderKind.hanime.rawValue
        }
    }

    private static func backfillPlaylistItems(_ context: ModelContext) {
        guard let records = try? context.fetch(FetchDescriptor<PlaylistItemRecord>()) else { return }
        for record in records where record.itemKey == nil {
            record.itemKey = MediaItemRef.legacyHanime(videoCode: record.videoCode).storageKey
            record.providerKind = ProviderKind.hanime.rawValue
        }
    }

    private static func backfillDownloads(_ context: ModelContext) {
        guard let records = try? context.fetch(FetchDescriptor<DownloadQueueRecord>()) else { return }
        for record in records where record.itemKey == nil {
            record.itemKey = MediaItemRef.legacyHanime(videoCode: record.videoCode).storageKey
            record.providerKind = ProviderKind.hanime.rawValue
        }
    }

    private static func backfillKeyframes(_ context: ModelContext) {
        guard let records = try? context.fetch(FetchDescriptor<HKeyframeRecord>()) else { return }
        for record in records where record.itemKey == nil {
            record.itemKey = MediaItemRef.legacyHanime(videoCode: record.videoCode).storageKey
            record.providerKind = ProviderKind.hanime.rawValue
        }
    }
}
