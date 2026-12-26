#if os(macOS)
import SwiftUI
import EventKit

enum AppView { case record, library }

// MARK: - Content View

struct ContentView: View {
    var manager: MeetingManager
    @StateObject private var calendar = CalendarManager.shared
    @State private var activeView: AppView = .record
    @State private var isSettingsOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack(spacing: NBDesign.smallPadding) {
                Image("deepStateRobot01")
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 32, height: 32)
                Text("deep state Meeting Agent")
                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                    .foregroundStyle(NBDesign.background)
                Spacer()
                HStack(spacing: 0) {
                    tabButton("RECORD", tab: .record)
                    tabButton("LIBRARY", tab: .library)
                }
                Button {
                    isSettingsOpen = true
                } label: {
                    Image(systemName: "gear")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(NBDesign.background)
                }
                .buttonStyle(.plain)
                .padding(8)
                .overlay(Rectangle().stroke(NBDesign.background.opacity(0.3), lineWidth: NBDesign.thinBorder))
                .padding(.leading, 8)
            }
            .padding(NBDesign.padding)
            .background(NBDesign.foreground)
            .sheet(isPresented: $isSettingsOpen) {
                LLMSettingsView(settings: manager.llmSettings)
            }

            switch activeView {
            case .record:
                RecordingView(manager: manager)
            case .library:
                LibraryView(manager: manager)
            }

            VersionFooter()
        }
        .frame(minWidth: 640, minHeight: 480, alignment: .top)
        .background(NBDesign.background)
        // Here rather than in RecordingView, which is unmounted while the Library is
        // open: a due auto-start would be missed, then fire later out of nowhere.
        .onChange(of: calendar.shouldAutoStart) { autoStartIfDue() }
        .onChange(of: manager.isBusy) { autoStartIfDue() }
    }

    /// Runs a calendar auto-start. One that comes due while the previous recording is
    /// still being saved waits for it; one that comes due mid-recording is dropped, so
    /// it can't fire by surprise when that recording ends.
    private func autoStartIfDue() {
        guard calendar.shouldAutoStart else { return }
        let alreadyRecording = manager.isStarting || (manager.isRecording && !manager.isStopping)
        guard alreadyRecording || !manager.isBusy else { return }
        calendar.shouldAutoStart = false
        guard !alreadyRecording else { return }
        activeView = .record
        Task { await manager.start() }
    }

    @ViewBuilder
    private func tabButton(_ label: String, tab: AppView) -> some View {
        Button(label) {
            if tab == .library { manager.loadLibrary() }
            activeView = tab
        }
        .font(NBDesign.captionFont)
        .foregroundStyle(activeView == tab ? Color.primary : Color.primary.opacity(0.5))
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(activeView == tab ? NBDesign.background : Color.clear)
        .overlay(
            Rectangle()
                .stroke(NBDesign.border, lineWidth: activeView == tab ? NBDesign.thinBorder : 0)
        )
        .buttonStyle(.plain)
    }
}

// MARK: - Recording View

struct RecordingView: View {
    /// `@Bindable`, not a plain property: the notes panel binds
    /// `$manager.meetingTitle` / `$manager.meetingNotes`, and `@Observable` types
    /// get their `$` projection from `@Bindable` rather than `@ObservedObject`.
    @Bindable var manager: MeetingManager
    @StateObject private var calendar = CalendarManager.shared
    @State private var isStorageSettingsOpen = false

    private var saveLocationLabel: String {
        let storage = StorageManager.shared
        if storage.storageMode == .iCloud {
            return "iCloud / \(storage.iCloudSubfolder)"
        }
        return storage.localBookmarkURL?.lastPathComponent ?? "No Folder Selected"
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView(.vertical) {
                recorderContent
                    .padding(NBDesign.padding)
                    .frame(
                        maxWidth: .infinity,
                        minHeight: proxy.size.height,
                        alignment: .topLeading
                    )
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var recorderContent: some View {
        VStack(alignment: .leading, spacing: NBDesign.padding) {

            // Recording Mode Picker
            VStack(alignment: .leading, spacing: NBDesign.smallPadding) {
                Text("MODE")
                    .font(NBDesign.captionFont)
                    .foregroundStyle(.secondary)

                HStack(spacing: 0) {
                    ForEach(RecordingMode.allCases, id: \.self) { mode in
                        Button(mode.rawValue.uppercased()) {
                            manager.recordingMode = mode
                        }
                        .font(NBDesign.captionFont)
                        .foregroundStyle(
                            manager.recordingMode == mode
                                ? NBDesign.background
                                : NBDesign.foreground
                        )
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            manager.recordingMode == mode
                                ? NBDesign.foreground
                                : NBDesign.surface
                        )
                        .overlay(
                            Rectangle()
                                .stroke(NBDesign.border, lineWidth: NBDesign.thinBorder)
                        )
                    }
                }
            }
            .disabled(manager.isBusy)
            .opacity(manager.isBusy ? 0.5 : 1.0)
            .task(id: manager.recordingMode) {
                if manager.recordingMode == .screenAndAudio {
                    await manager.refreshAvailableDisplays()
                }
            }

            // Screen Picker (only shown when there's an actual choice to make)
            if manager.recordingMode == .screenAndAudio && manager.availableDisplays.count > 1 {
                VStack(alignment: .leading, spacing: NBDesign.smallPadding) {
                    Text("SCREEN")
                        .font(NBDesign.captionFont)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 0) {
                        ForEach(manager.availableDisplays) { option in
                            Button(option.label) {
                                manager.selectedDisplayID = option.id
                            }
                            .font(NBDesign.captionFont)
                            .foregroundStyle(
                                manager.selectedDisplayID == option.id
                                    ? NBDesign.background
                                    : NBDesign.foreground
                            )
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                manager.selectedDisplayID == option.id
                                    ? NBDesign.foreground
                                    : NBDesign.surface
                            )
                            .overlay(
                                Rectangle()
                                    .stroke(NBDesign.border, lineWidth: NBDesign.thinBorder)
                            )
                        }
                    }
                }
                .disabled(manager.isBusy)
                .opacity(manager.isBusy ? 0.5 : 1.0)
            }

            // Call audio (Audio Only): also record what plays through the Mac, so the
            // other side of a call is captured even on headphones.
            if manager.recordingMode == .audioOnly {
                VStack(alignment: .leading, spacing: NBDesign.smallPadding) {
                    Text("CALL AUDIO")
                        .font(NBDesign.captionFont)
                        .foregroundStyle(.secondary)

                    Button(manager.shouldRecordSystemAudio ? "INCLUDED" : "MIC ONLY") {
                        manager.shouldRecordSystemAudio.toggle()
                    }
                    .font(NBDesign.captionFont)
                    .foregroundStyle(
                        manager.shouldRecordSystemAudio
                            ? NBDesign.background
                            : NBDesign.foreground
                    )
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        manager.shouldRecordSystemAudio
                            ? NBDesign.foreground
                            : NBDesign.surface
                    )
                    .overlay(
                        Rectangle()
                            .stroke(NBDesign.border, lineWidth: NBDesign.thinBorder)
                    )

                    if manager.shouldRecordSystemAudio
                        && manager.screenRecordingPermissionStatus() != .granted {
                        Text("NEEDS SCREEN RECORDING PERMISSION — WITHOUT IT ONLY YOUR MIC IS RECORDED")
                            .font(NBDesign.captionFont)
                            .foregroundStyle(.secondary)
                    }
                }
                // Only the control is locked mid-recording. The note below stays at
                // full strength: it appears when the far side has stopped being
                // captured, which is precisely when it must not be greyed out.
                .disabled(manager.isBusy)
                .opacity(manager.isBusy ? 0.5 : 1.0)

                if let note = manager.systemAudioNote {
                    Text("NO CALL AUDIO — \(note)".uppercased())
                        .font(NBDesign.captionFont)
                        .foregroundStyle(NBDesign.accent)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            // Screenshots — shown in both modes, unlike the screen picker: an
            // audio-only recording is exactly the case this feature exists for.
            screenshotsPanel

            // Save Location
            VStack(alignment: .leading, spacing: 4) {
                Text("SAVE TO")
                    .font(NBDesign.captionFont)
                    .foregroundStyle(.secondary)

                HStack {
                    Image(systemName: manager.storage.storageMode == .iCloud ? "icloud.fill" : "folder.fill")
                        .font(.system(size: 16, weight: .bold))
                    Text(saveLocationLabel)
                        .font(NBDesign.bodyFont)
                        .lineLimit(1)
                    Spacer()
                    Button("CHANGE") {
                        isStorageSettingsOpen = true
                    }
                    .font(NBDesign.captionFont)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .overlay(
                        Rectangle()
                            .stroke(NBDesign.border, lineWidth: NBDesign.thinBorder)
                    )
                }
            }
            .nbCard()
            .sheet(isPresented: $isStorageSettingsOpen) {
                StorageSettingsView()
            }

            // Upcoming Calendar Events (hidden while recording or when not authorized)
            if !manager.isBusy && calendar.authorizationStatus == .granted && !calendar.todayEvents.isEmpty {
                upcomingEventsPanel
            }

            // Divider
            Rectangle()
                .fill(NBDesign.border)
                .frame(height: NBDesign.thinBorder)

            // Status / Recording Area
            if manager.isRecording {
                VStack(alignment: .leading, spacing: NBDesign.smallPadding) {
                    HStack {
                        Circle()
                            .fill(manager.isPaused ? Color.secondary : NBDesign.accent)
                            .frame(width: 10, height: 10)
                        Text(manager.isPaused ? "PAUSED" : "RECORDING")
                            .font(NBDesign.captionFont)
                            .foregroundStyle(manager.isPaused ? Color.secondary : NBDesign.accent)
                    }

                    VoiceVisualizer(amplitudes: manager.amplitudes)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .transition(.opacity)
            } else if manager.isImporting {
                VStack(spacing: NBDesign.smallPadding) {
                    Spacer()
                    ProgressView()
                        .controlSize(.small)
                    Text(manager.importProgress.uppercased())
                        .font(NBDesign.bodyFont)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                    Spacer()
                }
                .frame(maxWidth: .infinity, minHeight: 60, maxHeight: .infinity)
            } else {
                VStack {
                    Spacer()
                    Text(manager.status.message.uppercased())
                        .font(NBDesign.bodyFont)
                        .foregroundStyle(statusColor(manager.status.severity))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                    Spacer()
                }
                .frame(maxWidth: .infinity, minHeight: 60, maxHeight: .infinity)
            }

            // Inline Notes Panel
            if manager.isRecording && manager.isNotesSheetOpen {
                inlineNotesPanel
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            // Auto-start countdown banner
            if let countdown = calendar.autoStartCountdown, !manager.isRecording {
                HStack {
                    Text("AUTO-STARTING IN \(countdown)s")
                        .font(NBDesign.captionFont)
                        .foregroundStyle(NBDesign.background)
                    Spacer()
                    Button("CANCEL") {
                        calendar.disarmAutoStart()
                    }
                    .font(NBDesign.captionFont)
                    .foregroundStyle(NBDesign.background)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .overlay(Rectangle().stroke(NBDesign.background, lineWidth: NBDesign.thinBorder))
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, NBDesign.padding)
                .padding(.vertical, NBDesign.smallPadding)
                .background(NBDesign.accent)
            }

            // Record Buttons
            HStack {
                Spacer()
                if manager.isRecording {
                    Button("NOTES") {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            manager.isNotesSheetOpen.toggle()
                        }
                    }
                    .buttonStyle(NBButtonStyle(
                        color: manager.isNotesSheetOpen ? NBDesign.foreground : NBDesign.surface,
                        textColor: manager.isNotesSheetOpen ? NBDesign.background : NBDesign.foreground
                    ))

                    Button(manager.isPaused ? "RESUME" : "PAUSE") {
                        Task {
                            if manager.isPaused {
                                await manager.resumeRecording()
                            } else {
                                await manager.pauseRecording()
                            }
                        }
                    }
                    .buttonStyle(NBButtonStyle(color: NBDesign.surface, textColor: NBDesign.foreground))
                    .disabled(manager.isStopping)

                    Button(manager.isStopping ? "SAVING…" : "STOP & SAVE") {
                        Task {
                            await manager.stopAndTranscribe()
                        }
                    }
                    .buttonStyle(NBButtonStyle(color: NBDesign.accent, textColor: NBDesign.background))
                    .disabled(manager.isStopping)
                } else {
                    Button("IMPORT") {
                        Task { await manager.importFiles() }
                    }
                    .buttonStyle(NBButtonStyle(color: NBDesign.surface, textColor: NBDesign.foreground))
                    .disabled(manager.isBusy || manager.savedFolderURL == nil)

                    Button(manager.isStopping ? "SAVING…" : "START RECORDING") {
                        Task {
                            await manager.start()
                        }
                    }
                    .buttonStyle(NBButtonStyle(color: NBDesign.foreground, textColor: NBDesign.background))
                    .disabled(manager.isBusy)
                }
                Spacer()
            }
        }
    }

    // MARK: - Screenshots Panel

    private var screenshotsPanel: some View {
        VStack(alignment: .leading, spacing: NBDesign.smallPadding) {
            HStack {
                Text("SCREENSHOTS")
                    .font(NBDesign.captionFont)
                    .foregroundStyle(.secondary)

                Spacer()

                // Stays enabled while recording — flipping this mid-recording is the
                // whole point of the feature.
                Button(manager.screenshotsEnabled ? "ON" : "OFF") {
                    Task { await manager.toggleScreenshots() }
                }
                .font(NBDesign.captionFont)
                .foregroundStyle(manager.screenshotsEnabled ? NBDesign.background : NBDesign.foreground)
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(manager.screenshotsEnabled ? NBDesign.secondaryAccent : NBDesign.surface)
                .overlay(Rectangle().stroke(NBDesign.border, lineWidth: NBDesign.thinBorder))
                .buttonStyle(.plain)
                .disabled(manager.isStopping || manager.isImporting)
            }

            HStack(spacing: 0) {
                ForEach(ScreenshotInterval.allCases) { option in
                    Button(option.label) {
                        manager.screenshotInterval = option
                    }
                    .font(NBDesign.captionFont)
                    .foregroundStyle(
                        manager.screenshotInterval == option
                            ? NBDesign.background
                            : NBDesign.foreground
                    )
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        manager.screenshotInterval == option
                            ? NBDesign.foreground
                            : NBDesign.surface
                    )
                    .overlay(Rectangle().stroke(NBDesign.border, lineWidth: NBDesign.thinBorder))
                    .buttonStyle(.plain)
                }
            }
            // The interval is fixed for the duration of a recording — changing it
            // partway would make the manifest's stated interval a lie.
            .disabled(manager.isBusy)
            .opacity(manager.isBusy ? 0.5 : 1.0)

            // On-demand capture. Available for the whole recording, including with the
            // interval switched off — the shortcut is the useful form, since reaching
            // this window means leaving whatever was worth capturing.
            if manager.isRecording {
                HStack(spacing: NBDesign.smallPadding) {
                    Button("CAPTURE NOW") {
                        Task { await manager.captureScreenshotNow() }
                    }
                    .font(NBDesign.captionFont)
                    .foregroundStyle(NBDesign.background)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(NBDesign.secondaryAccent)
                    .overlay(Rectangle().stroke(NBDesign.border, lineWidth: NBDesign.thinBorder))
                    .buttonStyle(.plain)
                    .disabled(manager.isStopping)

                    if manager.screenshotHotkeyActive {
                        Text(GlobalHotkey.defaultDisplayName)
                            .font(NBDesign.captionFont)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if manager.screenshotsEnabled {
                        Text("\(manager.screenshotCount) CAPTURED")
                            .font(NBDesign.captionFont)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if let note = manager.screenshotNote {
                HStack(spacing: NBDesign.smallPadding) {
                    Text(note.uppercased())
                        .font(NBDesign.captionFont)
                        .foregroundStyle(NBDesign.accent)
                        .fixedSize(horizontal: false, vertical: true)

                    if manager.screenshotNeedsPermission {
                        Button("OPEN SETTINGS") {
                            PermissionsService.openScreenRecordingSettings()
                        }
                        .font(NBDesign.captionFont)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .overlay(Rectangle().stroke(NBDesign.border, lineWidth: NBDesign.thinBorder))
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Upcoming Events Panel

    private var upcomingEventsPanel: some View {
        VStack(alignment: .leading, spacing: NBDesign.smallPadding) {
            Text("UPCOMING MEETINGS")
                .font(NBDesign.captionFont)
                .foregroundStyle(.secondary)

            VStack(spacing: 4) {
                ForEach(calendar.todayEvents, id: \.eventIdentifier) { event in
                    eventRow(event)
                }
            }
        }
    }

    private func eventRow(_ event: EKEvent) -> some View {
        let isSelected = calendar.selectedEvent?.eventIdentifier == event.eventIdentifier
        let isArmed = calendar.armedEventID == event.eventIdentifier

        return HStack(spacing: NBDesign.smallPadding) {
            // Calendar color dot
            Circle()
                .fill(Color(cgColor: event.calendar.cgColor))
                .frame(width: 8, height: 8)

            // Title + time
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title ?? "Untitled")
                    .font(NBDesign.bodyFont)
                    .lineLimit(1)
                Text(formatEventTime(event))
                    .font(NBDesign.captionFont)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Auto-start toggle
            Button(isArmed ? "ARMED" : "AUTO-START") {
                if isArmed {
                    calendar.disarmAutoStart()
                } else {
                    calendar.armAutoStart(eventID: event.eventIdentifier)
                }
            }
            .font(NBDesign.captionFont)
            .foregroundStyle(isArmed ? NBDesign.background : NBDesign.foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(isArmed ? NBDesign.foreground : NBDesign.surface)
            .overlay(Rectangle().stroke(NBDesign.border, lineWidth: NBDesign.thinBorder))
            .buttonStyle(.plain)
        }
        .padding(.horizontal, NBDesign.smallPadding)
        .padding(.vertical, 6)
        .background(isSelected ? NBDesign.surface : NBDesign.background)
        .overlay(Rectangle().stroke(isSelected ? NBDesign.foreground : NBDesign.border, lineWidth: isSelected ? 2 : NBDesign.thinBorder))
        .contentShape(Rectangle())
        .onTapGesture {
            if isSelected {
                calendar.selectedEvent = nil
                manager.meetingTitle = ""
            } else {
                calendar.selectedEvent = event
                manager.meetingTitle = event.title ?? ""
            }
        }
    }

    private func formatEventTime(_ event: EKEvent) -> String {
        let fmt = DateFormatter()
        fmt.timeStyle = .short
        fmt.dateStyle = .none
        return fmt.string(from: event.startDate)
    }

    // MARK: - Notes Panel

    private var inlineNotesPanel: some View {
        VStack(spacing: 0) {
            TextField("Meeting title (optional)", text: $manager.meetingTitle)
                .font(NBDesign.bodyFont)
                .textFieldStyle(.plain)
                .padding(.horizontal, NBDesign.smallPadding)
                .padding(.vertical, 6)
                .background(NBDesign.surface)
                .overlay(Rectangle().stroke(NBDesign.border, lineWidth: NBDesign.thinBorder))

            ZStack(alignment: .topLeading) {
                TextEditor(text: $manager.meetingNotes)
                    .font(NBDesign.bodyFont)
                    .scrollContentBackground(.hidden)
                    .padding(4)

                if manager.meetingNotes.isEmpty {
                    Text("Meeting notes...")
                        .font(NBDesign.bodyFont)
                        .foregroundStyle(.secondary.opacity(0.5))
                        .padding(8)
                        .allowsHitTesting(false)
                }
            }
            .frame(minHeight: 72, maxHeight: 240)
            .background(NBDesign.background)
            .overlay(Rectangle().stroke(NBDesign.border, lineWidth: NBDesign.thinBorder))
        }
    }

    /// Status text colour by severity. A failure and a "Saved" must not read the
    /// same — that was the practical cost of the old single-String status channel.
    private func statusColor(_ severity: AppStatus.Severity) -> Color {
        switch severity {
        case .neutral: return .secondary
        case .active:  return .secondary
        case .success: return NBDesign.foreground
        case .failure: return NBDesign.accent
        }
    }

}

// MARK: - Library View

struct LibraryView: View {
    var manager: MeetingManager
    @State private var selectedRecord: MeetingRecord? = nil
    @State private var isSelectionMode = false
    @State private var selectedFolderURLs: Set<String> = []

    var body: some View {
        VStack(spacing: 0) {
            // Library toolbar
            HStack {
                if isSelectionMode {
                    Text("\(selectedFolderURLs.count) SELECTED")
                        .font(NBDesign.captionFont)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if !selectedFolderURLs.isEmpty {
                        Button(manager.isRetranscribing ? "RETRANSCRIBING..." : "RETRANSCRIBE SELECTED") {
                            let records = manager.meetingLibrary.filter {
                                selectedFolderURLs.contains($0.folderURL.path)
                            }
                            Task { await manager.retranscribeBatch(records: records) }
                        }
                        .font(NBDesign.captionFont)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .foregroundStyle(NBDesign.background)
                        .background(NBDesign.foreground)
                        .overlay(Rectangle().stroke(NBDesign.border, lineWidth: NBDesign.thinBorder))
                        .buttonStyle(.plain)
                        .disabled(manager.isRetranscribing)
                    }
                    Button("DONE") {
                        isSelectionMode = false
                        selectedFolderURLs = []
                    }
                    .font(NBDesign.captionFont)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .overlay(Rectangle().stroke(NBDesign.border, lineWidth: NBDesign.thinBorder))
                    .buttonStyle(.plain)
                } else {
                    Spacer()
                    if !manager.meetingLibrary.isEmpty {
                        Button("SELECT") {
                            isSelectionMode = true
                        }
                        .font(NBDesign.captionFont)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .overlay(Rectangle().stroke(NBDesign.border, lineWidth: NBDesign.thinBorder))
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, NBDesign.padding)
            .padding(.vertical, NBDesign.smallPadding)

            // Retranscribe progress bar
            if manager.isRetranscribing {
                HStack(spacing: NBDesign.smallPadding) {
                    ProgressView()
                        .controlSize(.small)
                    Text(manager.retranscribeProgress.uppercased())
                        .font(NBDesign.captionFont)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, NBDesign.padding)
                .padding(.bottom, NBDesign.smallPadding)
            }

            // Failures otherwise show only on the RECORD tab, so a retranscribe that
            // kept the old transcript would look like it did nothing.
            if !manager.isRetranscribing, let failure = manager.status.failure {
                Text(failure.message)
                    .font(NBDesign.captionFont)
                    .foregroundStyle(NBDesign.accent)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, NBDesign.padding)
                    .padding(.bottom, NBDesign.smallPadding)
            }

            // Frame-extraction progress bar
            if manager.isExtractingFrames {
                HStack(spacing: NBDesign.smallPadding) {
                    ProgressView()
                        .controlSize(.small)
                    Text(manager.extractionProgress.uppercased())
                        .font(NBDesign.captionFont)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, NBDesign.padding)
                .padding(.bottom, NBDesign.smallPadding)
            }

            Rectangle()
                .fill(NBDesign.border)
                .frame(height: NBDesign.thinBorder)

            if manager.meetingLibrary.isEmpty {
                VStack {
                    Spacer()
                    Text("NO RECORDINGS YET")
                        .font(NBDesign.bodyFont)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(manager.meetingLibrary) { record in
                            HStack(spacing: 0) {
                                if isSelectionMode {
                                    Button {
                                        let path = record.folderURL.path
                                        if selectedFolderURLs.contains(path) {
                                            selectedFolderURLs.remove(path)
                                        } else {
                                            selectedFolderURLs.insert(path)
                                        }
                                    } label: {
                                        Image(systemName: selectedFolderURLs.contains(record.folderURL.path)
                                              ? "checkmark.square.fill" : "square")
                                            .font(.system(size: 16, weight: .bold))
                                            .foregroundStyle(NBDesign.foreground)
                                    }
                                    .buttonStyle(.plain)
                                    .padding(.leading, NBDesign.padding)
                                }

                                MeetingRecordRow(
                                    record: record,
                                    isRetranscribing: manager.isRetranscribing,
                                    isExtractingFrames: manager.isExtractingFrames,
                                    onViewTranscript: { selectedRecord = record },
                                    onOpen: { manager.openInFinder(record.folderURL) },
                                    onRetranscribe: {
                                        Task { await manager.retranscribe(record: record) }
                                    },
                                    onExtractFrames: {
                                        Task {
                                            await manager.extractScreenshots(
                                                record: record,
                                                interval: manager.screenshotInterval
                                            )
                                        }
                                    }
                                )
                            }
                            Rectangle()
                                .fill(NBDesign.border)
                                .frame(height: NBDesign.thinBorder)
                        }
                    }
                }
            }
        }
        .sheet(item: $selectedRecord) { record in
            TranscriptSheetView(record: record, savedFolderURL: manager.savedFolderURL) {
                Task { await manager.retranscribe(record: record) }
            }
        }
    }
}

// MARK: - Meeting Record Row

struct MeetingRecordRow: View {
    let record: MeetingRecord
    let isRetranscribing: Bool
    let isExtractingFrames: Bool
    let onViewTranscript: () -> Void
    let onOpen: () -> Void
    let onRetranscribe: () -> Void
    let onExtractFrames: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: NBDesign.padding) {
            VStack(alignment: .leading, spacing: 4) {
                Text(record.displayTitle)
                    .font(NBDesign.bodyFont)
                Text(record.formattedDate)
                    .font(NBDesign.captionFont)
                    .foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    if record.hasAudio { badge("AUDIO") }
                    if record.hasVideo { badge("VIDEO") }
                    if record.hasScreenshots { badge("SHOTS \(record.screenshotCount)") }
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                Button("VIEW") { onViewTranscript() }
                    .buttonStyle(NBButtonStyle(color: NBDesign.foreground, textColor: NBDesign.background))
                HStack(spacing: 6) {
                    Button(isRetranscribing ? "..." : "RETRANSCRIBE") { onRetranscribe() }
                        .font(NBDesign.captionFont)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .overlay(Rectangle().stroke(NBDesign.border, lineWidth: NBDesign.thinBorder))
                        .buttonStyle(.plain)
                        .disabled(isRetranscribing || !record.hasAudio)
                    // Only offered for a video the folder has no screenshots for —
                    // extraction will not merge with or overwrite an existing set.
                    if record.hasVideo && !record.hasScreenshots {
                        Button(isExtractingFrames ? "..." : "EXTRACT FRAMES") { onExtractFrames() }
                            .font(NBDesign.captionFont)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .overlay(Rectangle().stroke(NBDesign.border, lineWidth: NBDesign.thinBorder))
                            .buttonStyle(.plain)
                            .disabled(isExtractingFrames)
                    }
                    Button("OPEN") { onOpen() }
                        .font(NBDesign.captionFont)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .overlay(Rectangle().stroke(NBDesign.border, lineWidth: NBDesign.thinBorder))
                        .buttonStyle(.plain)
                    if let audioURL = record.audioURL {
                        ShareLink(item: audioURL) {
                            Text("SHARE")
                                .font(NBDesign.captionFont)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .overlay(Rectangle().stroke(NBDesign.border, lineWidth: NBDesign.thinBorder))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(NBDesign.padding)
    }

    private func badge(_ text: String) -> some View {
        Text(text)
            .font(NBDesign.captionFont)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .overlay(Rectangle().stroke(NBDesign.border, lineWidth: NBDesign.thinBorder))
    }
}

// MARK: - Transcript Sheet

struct TranscriptSheetView: View {
    let record: MeetingRecord
    let savedFolderURL: URL?
    let onRetranscribe: (() -> Void)?
    @Environment(\.dismiss) var dismiss
    @StateObject private var vm = TranscriptSheetViewModel()

    init(record: MeetingRecord, savedFolderURL: URL? = nil, onRetranscribe: (() -> Void)? = nil) {
        self.record = record
        self.savedFolderURL = savedFolderURL
        self.onRetranscribe = onRetranscribe
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(record.displayTitle)
                        .font(NBDesign.headlineFont)
                    Text(record.formattedDate)
                        .font(NBDesign.captionFont)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let onRetranscribe = onRetranscribe, record.hasAudio {
                    Button("RETRANSCRIBE") {
                        onRetranscribe()
                        dismiss()
                    }
                    .buttonStyle(NBButtonStyle(color: NBDesign.surface, textColor: NBDesign.foreground))
                }
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                }
                .buttonStyle(.plain)
                .padding(8)
                .overlay(Rectangle().stroke(NBDesign.border, lineWidth: NBDesign.thinBorder))
            }
            .padding(NBDesign.padding)
            .background(NBDesign.surface)
            .overlay(Rectangle().stroke(NBDesign.border, lineWidth: NBDesign.thinBorder))

            ScrollView {
                VStack(alignment: .leading, spacing: NBDesign.padding) {
                    // Audio file
                    if let audioURL = record.audioURL {
                        HStack {
                            Image(systemName: "waveform")
                                .font(.system(size: 16, weight: .bold))
                            Text(audioURL.lastPathComponent)
                                .font(NBDesign.bodyFont)
                                .lineLimit(1)
                            Spacer()
                            ShareLink(item: audioURL) {
                                Text("SHARE")
                                    .font(NBDesign.captionFont)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .overlay(Rectangle().stroke(NBDesign.border, lineWidth: NBDesign.thinBorder))
                            }
                            .buttonStyle(.plain)
                        }
                        .nbCard()
                    }

                    // Meeting notes (only written when the user took notes)
                    if let notes = record.meetingNotes {
                        VStack(alignment: .leading, spacing: NBDesign.smallPadding) {
                            NBSectionHeader(title: "MEETING NOTES", copyText: notes)
                            Text(notes)
                                .font(NBDesign.bodyFont)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    // Transcript content
                    VStack(alignment: .leading, spacing: NBDesign.smallPadding) {
                        NBSectionHeader(title: "TRANSCRIPT", copyText: record.displayTranscript)
                        Text(record.displayTranscript ?? "No transcript available")
                            .font(NBDesign.bodyFont)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    // Summarize section
                    VStack(alignment: .leading, spacing: NBDesign.smallPadding) {
                        Text("SUMMARIZE")
                            .font(NBDesign.captionFont)
                            .foregroundStyle(.secondary)

                        // Template picker
                        HStack(spacing: 0) {
                            ForEach(SummaryTemplate.allCases) { template in
                                Button(template.rawValue.uppercased()) {
                                    vm.selectedTemplate = template
                                }
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 5)
                                .foregroundStyle(vm.selectedTemplate == template ? NBDesign.background : NBDesign.foreground)
                                .background(vm.selectedTemplate == template ? NBDesign.foreground : NBDesign.surface)
                                .overlay(Rectangle().stroke(NBDesign.border, lineWidth: NBDesign.thinBorder))
                            }
                        }

                        HStack {
                            Button(vm.isSummarizing ? "SUMMARIZING..." : "RUN SUMMARY") {
                                guard let transcript = record.transcriptContent else { return }
                                Task {
                                    await vm.summarize(
                                        transcript: transcript,
                                        folderURL: record.folderURL,
                                        savedFolderURL: savedFolderURL
                                    )
                                }
                            }
                            .buttonStyle(NBButtonStyle(color: NBDesign.foreground, textColor: NBDesign.background))
                            .disabled(vm.isSummarizing || record.transcriptContent == nil)
                        }

                        if let error = vm.error {
                            Text(error)
                                .font(NBDesign.captionFont)
                                .foregroundStyle(NBDesign.accent)
                                .nbCard()
                        }

                        if let summary = vm.summaryResult {
                            VStack(alignment: .leading, spacing: 4) {
                                NBSectionHeader(
                                    title: "SUMMARY (\(vm.selectedTemplate.rawValue.uppercased()))",
                                    copyText: summary
                                )
                                Text(summary)
                                    .font(NBDesign.bodyFont)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .nbCard()
                        }
                    }
                }
                .padding(NBDesign.padding)
            }
            .background(NBDesign.background)

            VersionFooter()
        }
        .frame(width: 640, height: 600)
        .background(NBDesign.background)
    }
}
#endif
