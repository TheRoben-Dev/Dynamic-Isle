import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: SettingsStore
    let calendar: CalendarModel
    let loginItem: LoginItemController

    var body: some View {
        NavigationSplitView {
            List(selection: Binding<SettingsPane?>(get: { settings.selectedPane },
                                                   set: { if let pane = $0 { settings.selectedPane = pane } })) {
                ForEach(SettingsPane.allCases) { pane in
                    Label {
                        Text(pane.title)
                    } icon: {
                        IconBadge(systemImage: pane.systemImage, color: pane.color, size: 20)
                    }
                    .padding(.vertical, 2)
                    .tag(pane)
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 190, max: 220)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            VStack(alignment: .leading, spacing: 0) {
                PaneHeader(pane: settings.selectedPane)
                    .padding(.horizontal, 28)
                    .padding(.top, 18)
                    .padding(.bottom, settings.selectedPane == .about ? 0 : 2)
                    .opacity(settings.selectedPane == .about ? 0 : 1)
                    .frame(height: settings.selectedPane == .about ? 0 : nil)
                pane
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(minWidth: 720, minHeight: 520)
    }

    @ViewBuilder
    private var pane: some View {
        switch settings.selectedPane {
        case .general: GeneralPane(settings: settings, loginItem: loginItem)
        case .widgets: WidgetsPane(settings: settings, calendar: calendar)
        case .appearance: AppearancePane(settings: settings)
        case .behavior: BehaviorPane(settings: settings)
        case .about: AboutPane()
        }
    }
}

private extension ExpandedTab {
    var color: Color {
        switch self {
        case .home: .pink
        case .calendar: .red
        case .timer: .orange
        }
    }
}

// MARK: - General

private struct GeneralPane: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var loginItem: LoginItemController

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { loginItem.isEnabled }, set: loginItem.setEnabled)) {
                    BadgeLabel(title: "Launch at login", subtitle: loginItem.statusText,
                               systemImage: "power", color: .green)
                }
                if loginItem.status == .requiresApproval {
                    Button("Open Login Items Settings…", action: loginItem.openLoginItemsSettings)
                }
            } header: {
                Text("Startup")
            } footer: {
                if let error = loginItem.errorMessage {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
            }

            Section {
                Picker(selection: $settings.displayChoice) {
                    Text("Automatic").tag(DisplayChoice.automatic)
                    Text("Main display").tag(DisplayChoice.main)
                    Divider()
                    ForEach(NSScreen.screens.map(\.localizedName), id: \.self) { name in
                        Text(name).tag(DisplayChoice.named(name))
                    }
                } label: {
                    BadgeLabel(title: "Show the island on", systemImage: "display", color: .blue)
                }
                Toggle(isOn: $settings.showOnNonNotchedDisplays) {
                    BadgeLabel(title: "Displays without a notch", subtitle: "Shows a pill at the top center instead.",
                               systemImage: "rectangle.dashed", color: .gray)
                }
            } header: {
                Text("Display")
            } footer: {
                Text("Automatic picks the built-in display with the notch, or your main display if there isn't one.")
                    .font(.caption).foregroundStyle(.secondary)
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
            Section {
                WidgetRow(title: "Now Playing", subtitle: "Artwork and controls for whatever's playing",
                          systemImage: "music.note", color: .pink, isOn: $settings.nowPlayingEnabled) {
                    Toggle("Show in the collapsed island while playing", isOn: $settings.nowPlayingShowsWings)
                    Picker("Hide after pausing", selection: $settings.nowPlayingHideDelay) {
                        ForEach(SettingsStore.hideDelayChoices, id: \.self) { Text("\(Int($0)) seconds").tag($0) }
                    }
                    .disabled(!settings.nowPlayingShowsWings)
                }
                WidgetRow(title: "Shelf", subtitle: "Park files in the notch and drag them out later",
                          systemImage: "tray.full.fill", color: .blue, isOn: $settings.shelfEnabled) {
                    Toggle("Remove files after dragging them out", isOn: $settings.shelfRemovesAfterDragOut)
                }
                WidgetRow(title: "Battery", subtitle: "Charge level and charging alerts",
                          systemImage: "battery.75percent", color: .green, isOn: $settings.batteryEnabled) {
                    Toggle("Charger connected", isOn: $settings.batteryAlertsPluggedIn)
                    Toggle("Charger disconnected", isOn: $settings.batteryAlertsUnplugged)
                    Toggle("Low battery at 20% and 10%", isOn: $settings.batteryAlertsLow)
                    Toggle("Fully charged", isOn: $settings.batteryAlertsFull)
                }
                WidgetRow(title: "Calendar", subtitle: "Your next events, with a heads-up before they start",
                          systemImage: "calendar", color: .red, isOn: $settings.calendarEnabled) {
                    Picker("Remind me", selection: $settings.calendarLeadMinutes) {
                        ForEach(SettingsStore.calendarLeadChoices, id: \.self) { Text("\($0) min before").tag($0) }
                    }
                    calendarList
                }
                WidgetRow(title: "Timer", subtitle: "Quick countdowns that live in the notch",
                          systemImage: "timer", color: .orange, isOn: $settings.timersEnabled) {
                    Stepper("Default length: \(settings.timerDefaultMinutes) min",
                            value: $settings.timerDefaultMinutes, in: 1...180)
                    Picker("Sound when done", selection: $settings.timerSound) {
                        Text("None").tag("")
                        Divider()
                        ForEach(SettingsStore.systemSounds, id: \.self) { Text($0).tag($0) }
                    }
                    .onChange(of: settings.timerSound) { settings.playTimerSound() }
                }
            } header: {
                Text("Widgets")
            } footer: {
                Text("Turned-off widgets disappear from the island completely. Expand a widget for its options.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section {
                ForEach(settings.pageOrder, id: \.self) { page in
                    HStack {
                        BadgeLabel(title: page.title, systemImage: page.systemImage, color: page.color)
                            .opacity(settings.visiblePages.contains(page) ? 1 : 0.45)
                        Spacer()
                        if !settings.visiblePages.contains(page) {
                            Text("Off").font(.caption).foregroundStyle(.secondary)
                        }
                        Image(systemName: "line.3.horizontal")
                            .foregroundStyle(.tertiary)
                            .help("Drag to reorder")
                    }
                }
                .onMove { settings.pageOrder.move(fromOffsets: $0, toOffset: $1) }
            } header: {
                Text("Page order")
            } footer: {
                Text("Drag pages to change their order in the expanded island.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private var calendarList: some View {
        switch calendar.access {
        case .granted:
            ForEach(calendar.calendars) { info in
                Toggle(isOn: included(info.id)) {
                    HStack(spacing: 8) {
                        Circle().fill(info.color).frame(width: 9, height: 9)
                        Text(info.title)
                    }
                }
            }
        case .unknown:
            LabeledContent("Calendars") {
                Button("Allow Access…", action: calendar.requestAccessIfNeeded)
            }
        case .denied:
            LabeledContent("Calendar access is off") {
                Button("Open Privacy Settings…", action: calendar.openPrivacySettings)
            }
        }
    }

    private func included(_ id: String) -> Binding<Bool> {
        Binding {
            !settings.excludedCalendarIDs.contains(id)
        } set: { isIncluded in
            if isIncluded { settings.excludedCalendarIDs.remove(id) } else { settings.excludedCalendarIDs.insert(id) }
        }
    }
}

/// A widget's on/off switch with its options tucked into a disclosure below.
private struct WidgetRow<Options: View>: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let color: Color
    @Binding var isOn: Bool
    @ViewBuilder let options: Options

    var body: some View {
        DisclosureGroup {
            options.disabled(!isOn)
        } label: {
            HStack {
                BadgeLabel(title: title, subtitle: subtitle, systemImage: systemImage, color: color)
                Spacer()
                Toggle("", isOn: $isOn)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
            }
        }
    }
}

// MARK: - Appearance

private struct AppearancePane: View {
    @ObservedObject var settings: SettingsStore

    var body: some View {
        Form {
            Section {
                IslandPreview(settings: settings)
                    .listRowInsets(EdgeInsets())
            } footer: {
                Text("Click the preview to play the open and close animation.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Shape") {
                Picker(selection: $settings.islandSize) {
                    ForEach(IslandSize.allCases) { Text($0.title).tag($0) }
                } label: {
                    BadgeLabel(title: "Expanded size", systemImage: "arrow.up.left.and.arrow.down.right",
                               color: .blue)
                }
                .pickerStyle(.segmented)
                LabeledContent {
                    ValueSlider(value: $settings.cornerRadius, range: 16...40) { "\(Int($0)) pt" }
                } label: {
                    BadgeLabel(title: "Corner radius", systemImage: "square.on.circle", color: .indigo)
                }
            }

            Section("Color") {
                LabeledContent {
                    AccentSwatches(settings: settings)
                } label: {
                    BadgeLabel(title: "Accent", systemImage: "drop.fill", color: .pink)
                }
                Picker(selection: $settings.outline) {
                    ForEach(IslandOutline.allCases) { Text($0.title).tag($0) }
                } label: {
                    BadgeLabel(title: "Outline", systemImage: "circle.dashed", color: .gray)
                }
                .pickerStyle(.segmented)
            }

            Section {
                Picker(selection: $settings.animationStyle) {
                    ForEach(AnimationStyle.allCases) { Text($0.title).tag($0) }
                } label: {
                    BadgeLabel(title: "Animation", systemImage: "wand.and.stars", color: .purple)
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Motion")
            } footer: {
                Text("With Reduce Motion turned on in Accessibility settings, the island fades instead of springing.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

/// "From artwork", a few preset colours, and a custom colour well.
private struct AccentSwatches: View {
    @ObservedObject var settings: SettingsStore

    private static let presets: [Color] = [.orange, .pink, .purple, .blue, .teal, .green]

    var body: some View {
        HStack(spacing: 8) {
            Button {
                settings.accentMode = .automatic
            } label: {
                Text("From artwork")
                    .font(.system(size: 11, weight: .medium))
                    .padding(.horizontal, 9)
                    .frame(height: 22)
                    .background(Capsule().fill(settings.accentMode == .automatic
                                               ? Color.accentColor.opacity(0.2) : Color.primary.opacity(0.06)))
                    .overlay(Capsule().strokeBorder(settings.accentMode == .automatic ? Color.accentColor : .clear,
                                                    lineWidth: 1.5))
            }
            .buttonStyle(.plain)

            ForEach(Self.presets, id: \.self) { color in
                let isSelected = settings.accentMode == .fixed && Self.matches(settings.fixedAccent, color)
                Button {
                    settings.fixedAccent = color
                    settings.accentMode = .fixed
                } label: {
                    Circle()
                        .fill(color.gradient)
                        .frame(width: 18, height: 18)
                        .padding(2)
                        .overlay(Circle().strokeBorder(isSelected ? Color.primary.opacity(0.6) : .clear, lineWidth: 2))
                }
                .buttonStyle(.plain)
            }

            ColorPicker("", selection: Binding(get: { settings.fixedAccent }, set: {
                settings.fixedAccent = $0
                settings.accentMode = .fixed
            }), supportsOpacity: false)
            .labelsHidden()
            .help("Custom color")
        }
    }

    private static func matches(_ a: Color, _ b: Color) -> Bool {
        guard let x = NSColor(a).usingColorSpace(.sRGB), let y = NSColor(b).usingColorSpace(.sRGB) else { return false }
        return abs(x.redComponent - y.redComponent) < 0.02 && abs(x.greenComponent - y.greenComponent) < 0.02
            && abs(x.blueComponent - y.blueComponent) < 0.02
    }
}

/// A scaled-down island on a desktop backdrop that reflects the appearance settings as they change.
private struct IslandPreview: View {
    @ObservedObject var settings: SettingsStore
    @StateObject private var expanded = Flag()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let scale: CGFloat = 0.42
    private static let notch = CGSize(width: 185, height: 32)

    var body: some View {
        let isExpanded = expanded.value
        let expandedSize = settings.islandSize.expandedSize
        let accent = settings.accent(artwork: Color(red: 0.95, green: 0.35, blue: 0.55))
        let scale = Self.scale
        let size = isExpanded
            ? CGSize(width: expandedSize.width * scale, height: expandedSize.height * scale)
            : CGSize(width: (Self.notch.width + 140) * scale, height: Self.notch.height * scale)
        let shape = NotchShape(topRadius: isExpanded ? 6 : 3,
                               bottomRadius: isExpanded ? settings.cornerRadius * scale : 4)

        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(red: 0.42, green: 0.62, blue: 0.92), Color(red: 0.78, green: 0.66, blue: 0.9)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)

            ZStack {
                if isExpanded {
                    expandedContent(accent: accent).transition(.opacity)
                } else {
                    collapsedContent(accent: accent).transition(.opacity)
                }
            }
            .frame(width: size.width, height: size.height)
            .background(shape.fill(.black))
            .clipShape(shape)
            .overlay(outline(shape, accent: accent))
            .frame(width: size.width + 12)
        }
        .frame(height: 112)
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(reduceMotion ? .easeInOut(duration: 0.2)
                          : (isExpanded ? settings.animationStyle.close : settings.animationStyle.open)) {
                expanded.value.toggle()
            }
        }
        .animation(reduceMotion ? nil : settings.animationStyle.open, value: settings.islandSize)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: settings.cornerRadius)
        .onAppear {
            // Open shortly after appearing so the expanded look is visible right away.
            withAnimation(reduceMotion ? nil : settings.animationStyle.open.delay(0.3)) { expanded.value = true }
        }
        .help("Click to open or close")
    }

    private func collapsedContent(accent: Color) -> some View {
        HStack {
            RoundedRectangle(cornerRadius: 2).fill(accent.gradient).frame(width: 8, height: 8)
            Spacer()
            HStack(spacing: 1.5) {
                ForEach([0.5, 1, 0.7, 0.4], id: \.self) { level in
                    Capsule().fill(accent).frame(width: 2, height: 8 * level)
                }
            }
        }
        .padding(.horizontal, 14)
    }

    private func expandedContent(accent: Color) -> some View {
        VStack(spacing: 4) {
            HStack {
                HStack(spacing: 3) {
                    ForEach(0..<3) { _ in Circle().fill(.white.opacity(0.5)).frame(width: 4, height: 4) }
                }
                Spacer()
                Capsule().fill(.white.opacity(0.6)).frame(width: 18, height: 4)
            }
            .frame(height: Self.notch.height * Self.scale)
            HStack(spacing: 4) {
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 3).fill(accent.gradient).frame(width: 24, height: 24)
                    VStack(alignment: .leading, spacing: 3) {
                        Capsule().fill(.white.opacity(0.85)).frame(width: 46, height: 4)
                        Capsule().fill(.white.opacity(0.4)).frame(width: 30, height: 3)
                        Capsule().fill(accent).frame(width: 60, height: 2)
                    }
                    Spacer(minLength: 0)
                }
                .padding(5)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 5).fill(.white.opacity(0.1)))
                RoundedRectangle(cornerRadius: 5)
                    .strokeBorder(.white.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                    .frame(width: settings.islandSize.shelfWidth * Self.scale)
            }
        }
        .padding(.horizontal, 9)
        .padding(.bottom, 7)
    }

    @ViewBuilder
    private func outline(_ shape: NotchShape, accent: Color) -> some View {
        switch settings.outline {
        case .none: EmptyView()
        case .border: shape.stroke(.white.opacity(0.35), lineWidth: 1)
        case .glow: shape.stroke(accent.opacity(0.7), lineWidth: 1).shadow(color: accent, radius: 5)
        }
    }
}

// MARK: - Behavior

private struct BehaviorPane: View {
    @ObservedObject var settings: SettingsStore

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $settings.openOnClick) {
                    BadgeLabel(title: "Open on click", subtitle: "Hovering only nudges the island.",
                               systemImage: "cursorarrow.click.2", color: .blue)
                }
                LabeledContent {
                    ValueSlider(value: $settings.openDelayMilliseconds, range: 0...400, step: 20) { "\(Int($0)) ms" }
                } label: {
                    BadgeLabel(title: "Delay before opening", systemImage: "hourglass.bottomhalf.filled",
                               color: .orange)
                }
                .disabled(settings.openOnClick)
                LabeledContent {
                    ValueSlider(value: $settings.closeDelayMilliseconds, range: 0...1000, step: 50) { "\(Int($0)) ms" }
                } label: {
                    BadgeLabel(title: "Delay before closing", systemImage: "hourglass.tophalf.filled", color: .orange)
                }
                Toggle(isOn: $settings.hapticOnOpen) {
                    BadgeLabel(title: "Haptic tap when opening", subtitle: "Force Touch trackpads only.",
                               systemImage: "hand.tap.fill", color: .pink)
                }
            } header: {
                Text("Opening and closing")
            } footer: {
                Text("A short opening delay keeps the island from popping open when you pass the menu bar.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Full screen") {
                Toggle(isOn: $settings.hideInFullScreen) {
                    BadgeLabel(title: "Hide in full screen", subtitle: "Out of the way while you watch or present.",
                               systemImage: "arrow.up.left.and.arrow.down.right", color: .gray)
                }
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
        VStack(spacing: 14) {
            Spacer()
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.42, green: 0.62, blue: 0.95),
                                              Color(red: 0.62, green: 0.45, blue: 0.92)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 104, height: 104)
                .overlay(alignment: .top) {
                    MiniIsland(width: 58, height: 18, cornerRadius: 8)
                        .frame(height: 18)
                }
                .shadow(color: .black.opacity(0.18), radius: 10, y: 5)
            VStack(spacing: 4) {
                Text("Dynamic Isle").font(.system(size: 26, weight: .bold))
                Text(version).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Text("A friendly Dynamic Island for your Mac's notch.")
                .font(.system(size: 13))
            Spacer()
            VStack(spacing: 4) {
                Text("Now Playing is powered by")
                Link("mediaremote-adapter", destination: URL(string: "https://github.com/ungive/mediaremote-adapter")!)
                Text("by Jonas van den Berg · BSD 3-Clause License")
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
