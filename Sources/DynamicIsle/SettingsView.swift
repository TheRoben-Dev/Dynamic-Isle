import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: SettingsStore
    let calendar: CalendarModel
    let loginItem: LoginItemController

    var body: some View {
        TabView(selection: $settings.selectedPane) {
            GeneralPane(settings: settings, loginItem: loginItem)
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag(SettingsPane.general)
            WidgetsPane(settings: settings, calendar: calendar)
                .tabItem { Label("Widgets", systemImage: "square.grid.2x2") }
                .tag(SettingsPane.widgets)
            AppearancePane(settings: settings)
                .tabItem { Label("Appearance", systemImage: "paintbrush") }
                .tag(SettingsPane.appearance)
            BehaviorPane(settings: settings)
                .tabItem { Label("Behavior", systemImage: "cursorarrow.motionlines") }
                .tag(SettingsPane.behavior)
            AboutPane()
                .tabItem { Label("About", systemImage: "info.circle") }
                .tag(SettingsPane.about)
        }
        .frame(width: 560, height: 520)
    }
}

// MARK: - General

private struct GeneralPane: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var loginItem: LoginItemController

    var body: some View {
        Form {
            Section("Startup") {
                Toggle("Launch at login", isOn: Binding(get: { loginItem.isEnabled }, set: loginItem.setEnabled))
                VStack(alignment: .leading, spacing: 4) {
                    Text(loginItem.statusText)
                    if let error = loginItem.errorMessage {
                        Text(error).foregroundStyle(.red)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                if loginItem.status == .requiresApproval {
                    Button("Open Login Items Settings…", action: loginItem.openLoginItemsSettings)
                }
            }

            Section("Display") {
                Picker("Show the island on", selection: $settings.displayChoice) {
                    Text("Automatic (built-in notched display)").tag(DisplayChoice.automatic)
                    Text("Main display").tag(DisplayChoice.main)
                    Divider()
                    ForEach(NSScreen.screens.map(\.localizedName), id: \.self) { name in
                        Text(name).tag(DisplayChoice.named(name))
                    }
                }
                Toggle("Show on displays without a notch", isOn: $settings.showOnNonNotchedDisplays)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Widgets

private struct WidgetsPane: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var calendar: CalendarModel

    var body: some View {
        Form {
            Section("Widgets") {
                Toggle("Now Playing", isOn: $settings.nowPlayingEnabled)
                Toggle("Shelf", isOn: $settings.shelfEnabled)
                Toggle("Battery", isOn: $settings.batteryEnabled)
                Toggle("Calendar", isOn: $settings.calendarEnabled)
                Toggle("Timers", isOn: $settings.timersEnabled)
            }

            Section {
                List {
                    ForEach(settings.pageOrder, id: \.self) { page in
                        Label(page.title, systemImage: page.systemImage)
                            .foregroundStyle(settings.visiblePages.contains(page) ? .primary : .tertiary)
                    }
                    .onMove { settings.pageOrder.move(fromOffsets: $0, toOffset: $1) }
                }
                .frame(height: CGFloat(settings.pageOrder.count) * 28)
            } header: {
                Text("Pages")
            } footer: {
                Text("Drag to reorder the pages of the expanded island.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Now Playing") {
                Toggle("Show in the collapsed island while playing", isOn: $settings.nowPlayingShowsWings)
                Picker("Hide after pausing", selection: $settings.nowPlayingHideDelay) {
                    ForEach(SettingsStore.hideDelayChoices, id: \.self) { seconds in
                        Text("\(Int(seconds)) seconds").tag(seconds)
                    }
                }
                .disabled(!settings.nowPlayingShowsWings)
            }
            .disabled(!settings.nowPlayingEnabled)

            Section("Shelf") {
                Toggle("Remove files from the shelf after dragging them out", isOn: $settings.shelfRemovesAfterDragOut)
            }
            .disabled(!settings.shelfEnabled)

            Section("Battery alerts") {
                Toggle("Charger connected", isOn: $settings.batteryAlertsPluggedIn)
                Toggle("Charger disconnected", isOn: $settings.batteryAlertsUnplugged)
                Toggle("Low battery (20% and 10%)", isOn: $settings.batteryAlertsLow)
                Toggle("Fully charged", isOn: $settings.batteryAlertsFull)
            }
            .disabled(!settings.batteryEnabled)

            Section("Calendar") {
                Picker("Remind me before events", selection: $settings.calendarLeadMinutes) {
                    ForEach(SettingsStore.calendarLeadChoices, id: \.self) { minutes in
                        Text("\(minutes) min").tag(minutes)
                    }
                }
                switch calendar.access {
                case .granted:
                    ForEach(calendar.calendars) { info in
                        Toggle(isOn: included(info.id)) {
                            HStack(spacing: 6) {
                                Circle().fill(info.color).frame(width: 8, height: 8)
                                Text(info.title)
                            }
                        }
                    }
                case .unknown:
                    Button("Allow Calendar Access…", action: calendar.requestAccessIfNeeded)
                case .denied:
                    Button("Open Privacy Settings…", action: calendar.openPrivacySettings)
                }
            }
            .disabled(!settings.calendarEnabled)

            Section("Timer") {
                Stepper("Default duration: \(settings.timerDefaultMinutes) min",
                        value: $settings.timerDefaultMinutes, in: 1...180)
                Picker("Finish sound", selection: $settings.timerSound) {
                    Text("None").tag("")
                    ForEach(SettingsStore.systemSounds, id: \.self) { Text($0).tag($0) }
                }
                .onChange(of: settings.timerSound) { settings.playTimerSound() }
            }
            .disabled(!settings.timersEnabled)
        }
        .formStyle(.grouped)
    }

    private func included(_ id: String) -> Binding<Bool> {
        Binding {
            !settings.excludedCalendarIDs.contains(id)
        } set: { isIncluded in
            if isIncluded { settings.excludedCalendarIDs.remove(id) } else { settings.excludedCalendarIDs.insert(id) }
        }
    }
}

// MARK: - Appearance

private struct AppearancePane: View {
    @ObservedObject var settings: SettingsStore

    var body: some View {
        Form {
            Section("Size") {
                Picker("Expanded size", selection: $settings.islandSize) {
                    ForEach(IslandSize.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                LabeledContent("Corner radius") {
                    HStack {
                        Slider(value: $settings.cornerRadius, in: 16...40, step: 1)
                        Text("\(Int(settings.cornerRadius)) pt").monospacedDigit().frame(width: 44, alignment: .trailing)
                    }
                }
            }

            Section("Color") {
                Picker("Accent color", selection: $settings.accentMode) {
                    Text("From artwork").tag(AccentMode.automatic)
                    Text("Fixed").tag(AccentMode.fixed)
                }
                .pickerStyle(.segmented)
                if settings.accentMode == .fixed {
                    ColorPicker("Color", selection: $settings.fixedAccent, supportsOpacity: false)
                }
                Picker("Outline", selection: $settings.outline) {
                    ForEach(IslandOutline.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            Section("Motion") {
                Picker("Animation", selection: $settings.animationStyle) {
                    ForEach(AnimationStyle.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Behavior

private struct BehaviorPane: View {
    @ObservedObject var settings: SettingsStore

    var body: some View {
        Form {
            Section("Opening") {
                Toggle("Open on click instead of hover", isOn: $settings.openOnClick)
                LabeledContent("Hover delay before opening") {
                    HStack {
                        Slider(value: $settings.openDelayMilliseconds, in: 0...400, step: 10)
                        Text("\(Int(settings.openDelayMilliseconds)) ms").monospacedDigit()
                            .frame(width: 56, alignment: .trailing)
                    }
                }
                .disabled(settings.openOnClick)
                LabeledContent("Delay before closing") {
                    HStack {
                        Slider(value: $settings.closeDelayMilliseconds, in: 0...1000, step: 50)
                        Text("\(Int(settings.closeDelayMilliseconds)) ms").monospacedDigit()
                            .frame(width: 56, alignment: .trailing)
                    }
                }
                Toggle("Haptic feedback when opening (Force Touch trackpad)", isOn: $settings.hapticOnOpen)
            }

            Section("Full screen") {
                Toggle("Hide the island while a full-screen app is in front", isOn: $settings.hideInFullScreen)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - About

private struct AboutPane: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "Version \(short) (\(build))"
    }

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "rectangle.topthird.inset.filled")
                .font(.system(size: 48))
                .foregroundStyle(.tint)
            Text("Dynamic Isle").font(.title2.bold())
            Text(version).foregroundStyle(.secondary)
            Text("A customizable Dynamic Island for the Mac notch.")
            Divider().frame(width: 280)
            Text("Now Playing uses [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) by Jonas van den Berg, under the BSD 3-Clause License.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(width: 360)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
