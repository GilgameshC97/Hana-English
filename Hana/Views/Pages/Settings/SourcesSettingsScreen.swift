import SwiftUI

struct SourcesSettingsScreen: View {
    @State private var manager = HanaSourceManager()
    @State private var editingSource: HanaSource?
    @State private var lookupText = ""
    @State private var lookupResult: HanaSourceSearchResult?
    @State private var testMessage = ""
    @State private var lockSettingsPIN = ""
    @State private var showingEditor = false
    @State private var bookmarkTitle = ""
    @State private var bookmarkURL = ""
    @State private var deviceBookmarks = HanaDeviceBookmarkStore.load()

    var body: some View {
        Form {
            Section("Sources") {
                ForEach(manager.sources) { source in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(source.name).font(.headline)
                            Text("\(source.type.rawValue) · \(source.baseURL)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            if !source.type.isPlayable {
                                Text("Link-only: results open in the browser")
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                            if let connected = source.isConnected {
                                Label(connected ? "Connected" : "Disconnected", systemImage: connected ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    .font(.caption).foregroundStyle(connected ? .green : .red)
                            }
                        }
                        Spacer()
                        Toggle("", isOn: Binding(get: { source.enabled }, set: { value in
                            var updated = source; updated.enabled = value; manager.update(updated)
                        })).labelsHidden()
                        Button("Edit") { editingSource = source; showingEditor = true }
                            .buttonStyle(.borderless)
                    }
                }
                .onDelete(perform: manager.delete)
                .onMove(perform: manager.move)

                Button("Add Source", systemImage: "plus") {
                    editingSource = HanaSource.newDraft()
                    showingEditor = true
                }
            }

            Section("Lookup") {
                TextField("Paste a video URL or ID", text: $lookupText)
                    .hanaTextInputAutocapitalizationNever()
                Button("Resolve URL") {
                    Task { lookupResult = await manager.resolveLookup(lookupText) }
                }
                if let lookupResult {
                    LabeledContent("Source", value: lookupResult.sourceName)
                    if let profileName = lookupResult.profileName {
                        LabeledContent("Site Profile", value: profileName)
                    }
                    if let detailURL = lookupResult.detailURL {
                        Link("Open \(detailURL.host() ?? lookupResult.title)", destination: detailURL)
                    }
                }

                Section("Add Link") {
                    TextField("Title (optional)", text: $bookmarkTitle)
                    TextField("URL", text: $bookmarkURL)
                        .hanaTextInputAutocapitalizationNever()
                        .keyboardType(.URL)
                    Button("Save to This Device") {
                        let normalizedURL = bookmarkURL.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard let url = URL(string: normalizedURL),
                              let scheme = url.scheme?.lowercased(),
                              ["http", "https"].contains(scheme),
                              url.host != nil else { return }
                        HanaDeviceBookmarkStore.add(title: bookmarkTitle, url: url)
                        deviceBookmarks = HanaDeviceBookmarkStore.load()
                        bookmarkTitle = ""
                        bookmarkURL = ""
                    }
                    .disabled(bookmarkURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    ForEach(deviceBookmarks) { bookmark in
                        HStack {
                            Link(destination: bookmark.url) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(bookmark.title).lineLimit(1)
                                    Text(bookmark.url.absoluteString).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                            Spacer()
                            Button(role: .destructive) {
                                HanaDeviceBookmarkStore.delete(bookmark)
                                deviceBookmarks = HanaDeviceBookmarkStore.load()
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
            }

            Section("Built-in H@H") {
                HentaiAtHomeSettingsView(manager: manager)
            }

            Section("Privacy") {
                Toggle("Biometric Lock", isOn: .init(get: { UserDefaults.standard.bool(forKey: HanaSettingsKey.biometricLockEnabled) }, set: { UserDefaults.standard.set($0, forKey: HanaSettingsKey.biometricLockEnabled) }))
                Toggle("Private Mode", isOn: .init(get: { UserDefaults.standard.bool(forKey: HanaSettingsKey.privateMode) }, set: { value in
                    if value && lockSettingsPIN.count < 4 { testMessage = "Set a 4–8 digit PIN before enabling Private Mode." }
                    else { UserDefaults.standard.set(value, forKey: HanaSettingsKey.privateMode) }
                }))
                Toggle("Blur Thumbnails and Titles", isOn: .init(get: { UserDefaults.standard.bool(forKey: HanaSettingsKey.blurThumbnails) }, set: { UserDefaults.standard.set($0, forKey: HanaSettingsKey.blurThumbnails) }))
                Toggle("Hide Watched Items", isOn: .init(get: { UserDefaults.standard.bool(forKey: HanaSettingsKey.hideWatchedItems) }, set: { UserDefaults.standard.set($0, forKey: HanaSettingsKey.hideWatchedItems) }))
                Toggle("Auto-Delete Watched Downloads", isOn: .init(get: { UserDefaults.standard.bool(forKey: HanaSettingsKey.autoDeleteWatchedDownloads) }, set: { UserDefaults.standard.set($0, forKey: HanaSettingsKey.autoDeleteWatchedDownloads) }))
                SecureField("Lock Settings PIN", text: $lockSettingsPIN)
                    .textContentType(.oneTimeCode)
                    .keyboardType(.numberPad)
                    .onChange(of: lockSettingsPIN) { _, value in
                        let digits = value.filter(\.isNumber)
                        lockSettingsPIN = String(digits.prefix(8))
                        if lockSettingsPIN.count >= 4 { HanaKeychain.save(lockSettingsPIN, account: "hana.lockSettingsPin") }
                        else { HanaKeychain.delete(account: "hana.lockSettingsPin") }
                    }
            }

            Section("Playback & Picture-in-Picture") {
                Toggle("Picture-in-Picture", isOn: .init(get: { UserDefaults.standard.object(forKey: HanaSettingsKey.pictureInPictureEnabled) as? Bool ?? true }, set: { UserDefaults.standard.set($0, forKey: HanaSettingsKey.pictureInPictureEnabled) }))
                Toggle("Auto Picture-in-Picture", isOn: .init(get: { UserDefaults.standard.bool(forKey: "hana.autoPiP") }, set: { UserDefaults.standard.set($0, forKey: "hana.autoPiP") }))
                Toggle("Wi-Fi Only Thumbnail Preloading", isOn: .init(get: { UserDefaults.standard.bool(forKey: "hana.thumbnailWifiOnly") }, set: { UserDefaults.standard.set($0, forKey: "hana.thumbnailWifiOnly") }))
            }

            Section("Connection Test") {
                Text(testMessage.isEmpty ? "Select a source and use Test Connection." : testMessage)
            }
        }
        .task {
            lockSettingsPIN = HanaKeychain.read(account: "hana.lockSettingsPin") ?? ""
        }
        .navigationTitle("Sources")
        .sheet(isPresented: $showingEditor) {
            SourceEditorSheet(source: Binding(get: { editingSource ?? HanaSource.newDraft() }, set: { editingSource = $0 }), manager: manager, testMessage: $testMessage)
        }
    }
}

private struct SourceEditorSheet: View {
    @Binding var source: HanaSource
    @Environment(HanaSiteProfileManager.self) private var siteProfiles
    let manager: HanaSourceManager
    @Binding var testMessage: String
    @Environment(\.dismiss) private var dismiss
    @State private var secretDraft = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $source.name)
                TextField("Base URL", text: $source.baseURL)
                    .hanaTextInputAutocapitalizationNever()
                    .keyboardType(.URL)
                Picker("Source Type", selection: $source.type) {
                    ForEach(HanaSourceType.allCases) { Text($0.rawValue).tag($0) }
                }
                .onChange(of: source.type) { _, type in
                    if type == .jellyfin, source.authMethod == .none { source.authMethod = .apiKey }
                }
                Picker("Site Profile", selection: $source.profileID) {
                    Text("None").tag(nil as UUID?)
                    ForEach(siteProfiles.profiles) { profile in
                        Text(profile.displayName).tag(profile.id as UUID?)
                    }
                }
                if source.type == .jellyfin {
                    Section {
                        Picker("Sign-in", selection: $source.authMethod) {
                            Text("API Key").tag(ProviderAuthMethod.apiKey)
                            Text("User Name & Password").tag(ProviderAuthMethod.password)
                        }
                        TextField("User Name", text: Binding(
                            get: { source.username ?? "" },
                            set: { source.username = $0 }
                        ))
                        .hanaTextInputAutocapitalizationNever()
                        .autocorrectionDisabled()
                        if source.authMethod == .apiKey {
                            SecureField(manager.hasSecret(.apiKey, for: source.id) ? "API Key (saved)" : "API Key", text: $secretDraft)
                        } else {
                            SecureField(manager.hasSecret(.password, for: source.id) ? "Password (saved)" : "Password", text: $secretDraft)
                        }
                    } header: {
                        Text("Jellyfin")
                    } footer: {
                        Text("Credentials are stored in the Keychain on this device only. With an API key, the user name picks which Jellyfin user's library and watch progress to use.")
                    }
                } else {
                    TextField("Search Endpoint", text: $source.searchEndpoint)
                    TextField("Browse Endpoint", text: $source.browseEndpoint)
                }
                Toggle("Enabled", isOn: $source.enabled)
                Button("Test Connection") {
                    Task {
                        if source.type == .jellyfin, let normalized = ProviderServerURL.normalized(source.baseURL) {
                            source.baseURL = normalized
                        }
                        storeSecretDraft()
                        let result = await manager.testConnection(source)
                        testMessage = result.1
                    }
                }
                Text(testMessage)
            }
            .navigationTitle(source.id == UUID() ? "Add Source" : "Edit Source")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let normalizedURL = source.type == .jellyfin
                            ? ProviderServerURL.normalized(source.baseURL)
                            : HanaSiteBaseURL.normalized(source.baseURL)
                        guard let normalized = normalizedURL, URL(string: normalized)?.host != nil,
                              !source.name.trimmingCharacters(in: .whitespaces).isEmpty else {
                            testMessage = "Enter a name and valid URL."; return
                        }
                        source.baseURL = normalized
                        if source.type == .jellyfin, source.authMethod == .none { source.authMethod = .apiKey }
                        if manager.sources.contains(where: { $0.id == source.id }) { manager.update(source) } else { manager.add(source) }
                        storeSecretDraft()
                        dismiss()
                    }
                }
            }
        }
    }

    private func storeSecretDraft() {
        guard source.type == .jellyfin, !secretDraft.isEmpty else { return }
        manager.setSecret(secretDraft, source.authMethod == .password ? .password : .apiKey, for: source.id)
        secretDraft = ""
    }
}

private struct HentaiAtHomeSettingsView: View {
    let manager: HanaSourceManager
    @State private var clientID = ""
    @State private var host = ""
    @State private var port = "443"
    @State private var ehUsername = ""
    @State private var exCookies = ""
    @State private var status = "Disconnected"

    var body: some View {
        TextField("Client ID", text: $clientID)
        TextField("Host", text: $host)
            .hanaTextInputAutocapitalizationNever()
        TextField("Port", text: $port).keyboardType(.numberPad)
        TextField("E-Hentai Username", text: $ehUsername)
        SecureField("ExHentai Login / Cookie", text: $exCookies)
        Button("Test H@H Connection") {
            HanaKeychain.save(clientID, account: "hana.hh.clientID")
            HanaKeychain.save(host, account: "hana.hh.host")
            HanaKeychain.save(port, account: "hana.hh.port")
            HanaKeychain.save(ehUsername, account: "hana.hh.ehUsername")
            HanaKeychain.save(exCookies, account: "hana.hh.exCookies")
            Task { await test() }
        }
        Text(status).foregroundStyle(status == "Connected" ? .green : .secondary)
            .task {
                clientID = HanaKeychain.read(account: "hana.hh.clientID") ?? ""
                host = HanaKeychain.read(account: "hana.hh.host") ?? ""
                port = HanaKeychain.read(account: "hana.hh.port") ?? "443"
                ehUsername = HanaKeychain.read(account: "hana.hh.ehUsername") ?? ""
                exCookies = HanaKeychain.read(account: "hana.hh.exCookies") ?? ""
            }
    }

    private func test() async {
        guard let portNumber = UInt16(port), let url = URL(string: "https://\(host):\(portNumber)/") else {
            status = "Invalid H@H host or port"; return
        }
        var request = URLRequest(url: url); request.timeoutInterval = 10
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            if let statusCode = (response as? HTTPURLResponse)?.statusCode {
                status = (200..<500).contains(statusCode) ? "Connected" : "Disconnected (HTTP \(statusCode))"
            } else {
                status = "Disconnected"
            }
            UserDefaults.standard.set(Date(), forKey: "hana.hh.lastCheck")
        } catch { status = "Disconnected: \(error.localizedDescription)" }
    }
}
