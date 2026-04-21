//
//  ContentView.swift
//  cleanmac
//
//  Created by Minh Chiến on 21/4/26.
//

import SwiftUI
#if canImport(AppKit)
import AppKit
#endif

private struct ProjectItem: Identifiable, Hashable {
    enum CleanupType: String, CaseIterable {
        case nodeModules = "node_modules"
        case pods = "ios/Pods"
    }

    let type: CleanupType
    let url: URL
    let sizeInBytes: UInt64

    var id: String {
        "\(url.path)-\(type.rawValue)"
    }
}

private struct ProjectEntry: Identifiable, Hashable {
    let id: String
    let name: String
    let url: URL
    let modifiedDate: Date
    let items: [ProjectItem]
}

private struct CachedProjectItem: Codable {
    let typeRawValue: String
    let urlPath: String
    let sizeInBytes: UInt64
}

private struct CachedProjectEntry: Codable {
    let id: String
    let name: String
    let urlPath: String
    let modifiedDate: Date
    let items: [CachedProjectItem]
}

private struct FailedDeleteItem {
    let path: String
    let reason: String
}

struct ContentView: View {
    private let whitelistKey = "cleanupWhitelistPaths"
    private let cachedRootFolderPathKey = "cachedRootFolderPath"
    private let cachedRootFolderBookmarkKey = "cachedRootFolderBookmarkData"
    private let cachedProjectsKey = "cachedProjects"
    private let cachedSelectedItemIDsKey = "cachedSelectedItemIDs"

    @Environment(\.scenePhase) private var scenePhase
    @State private var rootFolderURL: URL?
    @State private var projects: [ProjectEntry] = []
    @State private var selectedItemIDs: Set<String> = []
    @State private var whitelistPaths: Set<String> = []
    @State private var isScanning = false
    @State private var isCleaning = false
    @State private var currentScanningPath: String?
    @State private var currentDeletingPath: String?
    @State private var showCleanResultPopup = false
    @State private var cleanResultPopupMessage = ""
    @State private var statusMessage = "Select a folder to scan projects."

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if rootFolderURL == nil {
                Spacer()
                VStack(spacing: 14) {
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: 42))
                        .foregroundStyle(.secondary)

                    Text("Select a folder to start")
                        .font(.title3.weight(.semibold))

                    Text("Pick a parent folder and cleanmac will scan projects for `node_modules` and `ios/Pods`.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 520)

                    Button("Select Folder") {
                        selectFolderAndScan()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isScanning || isCleaning)
                }
                .frame(maxWidth: .infinity)
                Spacer()
            } else {
                HStack(spacing: 12) {
                    Button("Select Folder") {
                        selectFolderAndScan()
                    }
                    .disabled(isScanning || isCleaning)

                    Text(rootFolderURL?.path ?? "No folder selected")
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(.secondary)
                }

                Text(statusMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                if isScanning || isCleaning {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text(isCleaning ? "Cleaning selected folders..." : "Scanning projects...")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                if isCleaning {
                    VStack(spacing: 14) {
                        ProgressView()
                            .controlSize(.regular)
                        Text("Cleaning selected folders...")
                            .font(.headline)
                        if let currentDeletingPath {
                            VStack(spacing: 4) {
                                Text("Deleting:")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Text(currentDeletingPath)
                                    .font(.subheadline)
                                    .lineLimit(2)
                                    .truncationMode(.middle)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: 620)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if isScanning {
                    VStack(spacing: 14) {
                        ProgressView()
                            .controlSize(.regular)
                        Text("Scanning projects...")
                            .font(.headline)
                        Text("Please wait while we find `node_modules` and `ios/Pods`.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if let currentScanningPath {
                            VStack(spacing: 4) {
                                Text("Scanning:")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Text(currentScanningPath)
                                    .font(.subheadline)
                                    .lineLimit(2)
                                    .truncationMode(.middle)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: 620)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if projects.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "checkmark.circle")
                            .font(.system(size: 36))
                            .foregroundStyle(.secondary)
                        Text("No cleanup items found")
                            .font(.title3.weight(.semibold))
                        Text("This folder currently has no `node_modules` or `ios/Pods` to clean.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 560)
                        if let rootFolderURL {
                            Button("Scan Again") {
                                scanProjectsAsync(in: rootFolderURL)
                            }
                            .buttonStyle(.bordered)
                            .disabled(isScanning || isCleaning)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                        ForEach(projects) { project in
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Toggle(isOn: bindingForProject(project)) {
                                        Text(project.name)
                                            .font(.headline)
                                    }

                                    Spacer()

                                    Button("Add to whitelist") {
                                        addProjectToWhitelist(project)
                                    }
                                    .font(.caption)
                                    .disabled(isProjectWhitelisted(project))

                                    Text("Last changed: \(formattedDate(project.modifiedDate))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                ForEach(project.items) { item in
                                    Toggle(isOn: bindingForItem(item.id)) {
                                        HStack(alignment: .top, spacing: 8) {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(item.type.rawValue)
                                                Text(item.url.path)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                                    .truncationMode(.middle)
                                                Text(formattedSize(for: item.sizeInBytes))
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }

                                            Spacer()

                                            Button {
                                                openInFinder(item.url)
                                            } label: {
                                                Image(systemName: "arrow.right.circle")
                                            }
                                            .buttonStyle(.plain)
                                            .help("Open folder")

                                        }
                                    }
                                }
                            }
                            .padding(12)
                            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(.quaternary, lineWidth: 1)
                            )
                        }
                    }
                    }
                }

                HStack {
                    Text("Selected items: \(selectedItemIDs.count) (\(formattedSize(for: selectedTotalBytes)))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button("Clean Selected", role: .destructive) {
                        cleanSelectedItems()
                    }
                    .disabled(selectedItemIDs.isEmpty || isScanning || isCleaning)
                }
            }
        }
        .padding(16)
        .frame(minWidth: 700, minHeight: 500)
        .onAppear {
            whitelistPaths = loadWhitelistPaths()
            restoreCachedState()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background || newPhase == .inactive {
                saveCachedState()
            }
        }
        .alert("Clean Completed", isPresented: $showCleanResultPopup) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(cleanResultPopupMessage)
        }
    }

    private func bindingForItem(_ id: String) -> Binding<Bool> {
        Binding {
            selectedItemIDs.contains(id)
        } set: { isSelected in
            if isSelected {
                selectedItemIDs.insert(id)
            } else {
                selectedItemIDs.remove(id)
            }
        }
    }

    private func bindingForProject(_ project: ProjectEntry) -> Binding<Bool> {
        Binding {
            project.items.allSatisfy { selectedItemIDs.contains($0.id) }
        } set: { isSelected in
            if isSelected {
                for item in project.items {
                    selectedItemIDs.insert(item.id)
                }
            } else {
                for item in project.items {
                    selectedItemIDs.remove(item.id)
                }
            }
        }
    }

    private func selectFolderAndScan() {
        #if canImport(AppKit)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Select"

        guard panel.runModal() == .OK, let selectedURL = panel.url else { return }

        rootFolderURL = selectedURL
        saveRootFolderBookmark(for: selectedURL)
        scanProjectsAsync(in: selectedURL)
        #endif
    }

    private func scanProjectsAsync(in rootURL: URL) {
        isScanning = true
        currentScanningPath = nil
        statusMessage = "Scanning projects..."

        DispatchQueue.global(qos: .userInitiated).async {
            let scannedProjects = scanProjectsSync(in: rootURL)
            DispatchQueue.main.async {
                projects = scannedProjects.sorted { $0.modifiedDate > $1.modifiedDate }
                let defaultSelectedIDs = projects
                    .filter { !whitelistPaths.contains($0.url.path) }
                    .flatMap { $0.items.map(\.id) }
                selectedItemIDs = Set(defaultSelectedIDs)
                statusMessage = "Found \(projects.count) project(s). All items are selected by default."
                currentScanningPath = nil
                isScanning = false
            }
        }
    }

    private func scanProjectsSync(in rootURL: URL) -> [ProjectEntry] {
        let fileManager = FileManager.default
        var scannedProjects: [ProjectEntry] = []

        _ = rootURL.startAccessingSecurityScopedResource()
        defer { rootURL.stopAccessingSecurityScopedResource() }

        if let enumerator = fileManager.enumerator(
            at: rootURL,
            includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) {
            for case let candidateURL as URL in enumerator {
                DispatchQueue.main.async {
                    currentScanningPath = candidateURL.path
                }
                do {
                    let values = try candidateURL.resourceValues(forKeys: [.isDirectoryKey])
                    guard values.isDirectory == true else { continue }

                    let nodeModulesURL = candidateURL.appendingPathComponent("node_modules", isDirectory: true)
                    let podsURL = candidateURL
                        .appendingPathComponent("ios", isDirectory: true)
                        .appendingPathComponent("Pods", isDirectory: true)

                    var items: [ProjectItem] = []
                    if fileManager.fileExists(atPath: nodeModulesURL.path) {
                        items.append(
                            ProjectItem(
                                type: .nodeModules,
                                url: nodeModulesURL,
                                sizeInBytes: folderSizeSync(at: nodeModulesURL)
                            )
                        )
                    }
                    if fileManager.fileExists(atPath: podsURL.path) {
                        items.append(
                            ProjectItem(
                                type: .pods,
                                url: podsURL,
                                sizeInBytes: folderSizeSync(at: podsURL)
                            )
                        )
                    }

                    guard !items.isEmpty else { continue }

                    let modifiedDate = (try? candidateURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    scannedProjects.append(
                        ProjectEntry(
                            id: candidateURL.path,
                            name: candidateURL.lastPathComponent,
                            url: candidateURL,
                            modifiedDate: modifiedDate,
                            items: items
                        )
                    )

                    enumerator.skipDescendants()
                } catch {
                    continue
                }
            }
        }

        return scannedProjects
    }

    private func cleanSelectedItems() {
        guard !isScanning && !isCleaning else { return }
        guard let rootFolderURL else {
            statusMessage = "Please select folder again before cleaning."
            return
        }

        let fileManager = FileManager.default
        let selectedItems = projects
            .flatMap(\.items)
            .filter { selectedItemIDs.contains($0.id) }

        guard !selectedItems.isEmpty else { return }

        isCleaning = true
        currentDeletingPath = nil
        statusMessage = "Cleaning selected folders..."

        DispatchQueue.global(qos: .userInitiated).async {
            let didAccessRoot = rootFolderURL.startAccessingSecurityScopedResource()
            defer {
                if didAccessRoot {
                    rootFolderURL.stopAccessingSecurityScopedResource()
                }
            }

            guard didAccessRoot else {
                DispatchQueue.main.async {
                    isCleaning = false
                    currentDeletingPath = nil
                    statusMessage = "No permission for this folder. Please re-select it and try again."
                    cleanResultPopupMessage = "Clean failed: app has no permission for selected folder.\n\nPlease click `Select Folder` and choose the same root folder again."
                    showCleanResultPopup = true
                }
                return
            }

            var removedCount = 0
            var failedCount = 0
            var reclaimedBytes: UInt64 = 0
            var successPaths: [String] = []
            var failedItems: [FailedDeleteItem] = []

            for item in selectedItems {
                DispatchQueue.main.async {
                    currentDeletingPath = item.url.path
                }

                let didAccessItem = item.url.startAccessingSecurityScopedResource()
                do {
                    try deleteFolderWithRetry(item.url, fileManager: fileManager)
                    removedCount += 1
                    reclaimedBytes += item.sizeInBytes
                    successPaths.append(item.url.path)
                } catch {
                    failedCount += 1
                    failedItems.append(
                        FailedDeleteItem(
                            path: item.url.path,
                            reason: error.localizedDescription
                        )
                    )
                }
                if didAccessItem {
                    item.url.stopAccessingSecurityScopedResource()
                }
            }

            let rescannedProjects: [ProjectEntry]
            rescannedProjects = scanProjectsSync(in: rootFolderURL)

            DispatchQueue.main.async {
                projects = rescannedProjects.sorted { $0.modifiedDate > $1.modifiedDate }
                let defaultSelectedIDs = projects
                    .filter { !whitelistPaths.contains($0.url.path) }
                    .flatMap { $0.items.map(\.id) }
                selectedItemIDs = Set(defaultSelectedIDs)
                statusMessage = "Cleaned \(removedCount) item(s). Failed: \(failedCount). Saved: \(formattedSize(for: reclaimedBytes))."
                cleanResultPopupMessage = buildCleanResultMessage(
                    successPaths: successPaths,
                    failedItems: failedItems,
                    reclaimedBytes: reclaimedBytes
                )
                showCleanResultPopup = true
                currentDeletingPath = nil
                isCleaning = false
            }
        }
    }

    private func buildCleanResultMessage(
        successPaths: [String],
        failedItems: [FailedDeleteItem],
        reclaimedBytes: UInt64
    ) -> String {
        let successPreview = successPaths.prefix(5).map { "- \($0)" }.joined(separator: "\n")
        let failedPreview = failedItems.prefix(5)
            .map { "- \($0.path)\n  reason: \($0.reason)" }
            .joined(separator: "\n")

        var sections: [String] = []
        sections.append("Success: \(successPaths.count)")
        sections.append("Saved: \(formattedSize(for: reclaimedBytes))")
        if !successPreview.isEmpty {
            sections.append(successPreview)
        }
        if successPaths.count > 5 {
            sections.append("... and \(successPaths.count - 5) more")
        }

        sections.append("")
        sections.append("Failed: \(failedItems.count)")
        if !failedPreview.isEmpty {
            sections.append(failedPreview)
        }
        if failedItems.count > 5 {
            sections.append("... and \(failedItems.count - 5) more")
        }

        return sections.joined(separator: "\n")
    }

    private var selectedTotalBytes: UInt64 {
        projects
            .flatMap(\.items)
            .filter { selectedItemIDs.contains($0.id) }
            .reduce(0) { $0 + $1.sizeInBytes }
    }

    private func deleteFolderWithRetry(_ folderURL: URL, fileManager: FileManager) throws {
        var lastError: Error?
        for attempt in 1...5 {
            do {
                if fileManager.fileExists(atPath: folderURL.path) {
                    try fileManager.removeItem(at: folderURL)
                }
                return
            } catch {
                lastError = error
                try? makeFolderContentsWritable(folderURL, fileManager: fileManager)
                if attempt < 5 {
                    Thread.sleep(forTimeInterval: 0.2)
                }
            }
        }

        if let lastError {
            throw lastError
        }
    }

    private func makeFolderContentsWritable(_ folderURL: URL, fileManager: FileManager) throws {
        guard fileManager.fileExists(atPath: folderURL.path) else { return }

        guard let enumerator = fileManager.enumerator(
            at: folderURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }

        for case let itemURL as URL in enumerator {
            let isDir = (try? itemURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDir {
                try? fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: itemURL.path)
            } else {
                try? fileManager.setAttributes([.posixPermissions: 0o644], ofItemAtPath: itemURL.path)
            }
        }

        try? fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folderURL.path)
    }

    private func isProjectWhitelisted(_ project: ProjectEntry) -> Bool {
        whitelistPaths.contains(project.url.path)
    }

    private func addProjectToWhitelist(_ project: ProjectEntry) {
        whitelistPaths.insert(project.url.path)
        for item in project.items {
            selectedItemIDs.remove(item.id)
        }
        saveWhitelistPaths()
        saveCachedState()
    }

    private func loadWhitelistPaths() -> Set<String> {
        let raw = UserDefaults.standard.array(forKey: whitelistKey) as? [String] ?? []
        return Set(raw)
    }

    private func saveWhitelistPaths() {
        UserDefaults.standard.set(Array(whitelistPaths), forKey: whitelistKey)
    }

    private func saveCachedState() {
        if let rootFolderURL {
            UserDefaults.standard.set(rootFolderURL.path, forKey: cachedRootFolderPathKey)
            saveRootFolderBookmark(for: rootFolderURL)
        } else {
            UserDefaults.standard.removeObject(forKey: cachedRootFolderPathKey)
            UserDefaults.standard.removeObject(forKey: cachedRootFolderBookmarkKey)
        }

        UserDefaults.standard.set(Array(selectedItemIDs), forKey: cachedSelectedItemIDsKey)

        let cachedProjects = projects.map { project in
            CachedProjectEntry(
                id: project.id,
                name: project.name,
                urlPath: project.url.path,
                modifiedDate: project.modifiedDate,
                items: project.items.map { item in
                    CachedProjectItem(
                        typeRawValue: item.type.rawValue,
                        urlPath: item.url.path,
                        sizeInBytes: item.sizeInBytes
                    )
                }
            )
        }

        if let data = try? JSONEncoder().encode(cachedProjects) {
            UserDefaults.standard.set(data, forKey: cachedProjectsKey)
        }
    }

    private func restoreCachedState() {
        if
            let bookmarkData = UserDefaults.standard.data(forKey: cachedRootFolderBookmarkKey),
            let resolvedURL = resolveRootFolderBookmark(from: bookmarkData)
        {
            rootFolderURL = resolvedURL
        } else if UserDefaults.standard.string(forKey: cachedRootFolderPathKey) != nil {
            rootFolderURL = nil
            statusMessage = "Please select folder again to grant permission."
        }

        let cachedSelectedIDs = UserDefaults.standard.array(forKey: cachedSelectedItemIDsKey) as? [String] ?? []
        selectedItemIDs = Set(cachedSelectedIDs)

        guard
            let data = UserDefaults.standard.data(forKey: cachedProjectsKey),
            let cachedProjects = try? JSONDecoder().decode([CachedProjectEntry].self, from: data)
        else {
            return
        }

        projects = cachedProjects.compactMap { cachedProject in
            let items: [ProjectItem] = cachedProject.items.compactMap { cachedItem in
                guard let type = ProjectItem.CleanupType(rawValue: cachedItem.typeRawValue) else {
                    return nil
                }
                return ProjectItem(
                    type: type,
                    url: URL(fileURLWithPath: cachedItem.urlPath),
                    sizeInBytes: cachedItem.sizeInBytes
                )
            }

            guard !items.isEmpty else { return nil }

            return ProjectEntry(
                id: cachedProject.id,
                name: cachedProject.name,
                url: URL(fileURLWithPath: cachedProject.urlPath),
                modifiedDate: cachedProject.modifiedDate,
                items: items
            )
        }
    }

    private func saveRootFolderBookmark(for url: URL) {
        do {
            let bookmarkData = try url.bookmarkData(
                options: .withSecurityScope,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            UserDefaults.standard.set(bookmarkData, forKey: cachedRootFolderBookmarkKey)
        } catch {
            UserDefaults.standard.removeObject(forKey: cachedRootFolderBookmarkKey)
        }
    }

    private func resolveRootFolderBookmark(from bookmarkData: Data) -> URL? {
        var isStale = false
        do {
            let url = try URL(
                resolvingBookmarkData: bookmarkData,
                options: [.withSecurityScope],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )
            if isStale {
                saveRootFolderBookmark(for: url)
            }
            return url
        } catch {
            return nil
        }
    }

    private func formattedDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    private func formattedSize(for bytes: UInt64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB, .useTB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: Int64(bytes))
    }

    private func folderSizeSync(at folderURL: URL) -> UInt64 {
        let fileManager = FileManager.default
        var totalSize: UInt64 = 0

        guard let enumerator = fileManager.enumerator(
            at: folderURL,
            includingPropertiesForKeys: [.isRegularFileKey, .fileAllocatedSizeKey, .totalFileAllocatedSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return 0
        }

        for case let fileURL as URL in enumerator {
            do {
                let values = try fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileAllocatedSizeKey, .totalFileAllocatedSizeKey])
                guard values.isRegularFile == true else { continue }

                if let fileSize = values.totalFileAllocatedSize ?? values.fileAllocatedSize {
                    totalSize += UInt64(fileSize)
                }
            } catch {
                continue
            }
        }

        return totalSize
    }

    private func openInFinder(_ folderURL: URL) {
        #if canImport(AppKit)
        NSWorkspace.shared.activateFileViewerSelecting([folderURL])
        #endif
    }
}

#Preview {
    ContentView()
}
