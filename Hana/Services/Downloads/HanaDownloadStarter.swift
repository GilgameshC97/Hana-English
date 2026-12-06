import Foundation
import SwiftData

@MainActor
enum HanaDownloadStarter {
    static func start(
        _ item: DownloadQueueRecord,
        downloadClient: HanimeDownloadClient,
        siteSession: SiteWebSession,
        modelContext: ModelContext
    ) async {
        guard !UserDefaults.standard.bool(forKey: HanaSettingsKey.privateMode) else { return }
        guard !downloadClient.isDownloading(id: item.id) else { return }
        guard let mediaURL = URL(string: item.mediaURLString) else {
            item.status = "Download Failed"
            item.errorMessage = "Invalid URL"
            try? modelContext.save()
            return
        }

        await HanaDownloadNotifications.requestAuthorizationIfNeeded()
        item.status = "Queued"
        item.errorMessage = nil
        item.completedAt = nil
        item.retryCount += 1
        try? modelContext.save()

        let request = HanimeDownloadRequest(
            id: item.id,
            videoCode: item.videoCode,
            title: item.title,
            coverURLString: item.coverURLString,
            quality: item.quality,
            mediaURL: mediaURL
        )

        do {
            let file = try await downloadClient.download(request) { snapshot in
                HanaDownloadRecordSynchronizer.apply(snapshot, to: item)
                try? modelContext.save()
            }
            item.status = "Completed"
            item.localFileURLString = file.fileURL.absoluteString
            item.completedAt = .now
            item.progress = 1
            item.downloadedByteCount = file.byteCount
            item.expectedByteCount = file.byteCount
            item.backgroundTaskUpdatedAt = .now
            item.errorMessage = file.byteCount.map { ByteCountFormatStyle().format($0) }
        } catch {
            if let snapshot = downloadClient.persistedTask(id: item.id) {
                HanaDownloadRecordSynchronizer.apply(snapshot, to: item)
            } else if siteSession.handle(error) {
                item.status = "Cloudflare required"
            } else if error is CancellationError
                        || (error as? URLError)?.code == .cancelled {
                item.status = "Cancelled"
                item.errorMessage = nil
            } else {
                item.status = "Download Failed"
                item.errorMessage = error.localizedDescription
            }
        }
        try? modelContext.save()
    }
}
