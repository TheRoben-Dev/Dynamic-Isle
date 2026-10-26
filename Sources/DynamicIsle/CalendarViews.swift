import SwiftUI

/// The Calendar page of the expanded island: today's next few events.
struct UpNextCard: View {
    @ObservedObject var model: CalendarModel

    private static let maxEvents = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Up next")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.6))

            switch model.access {
            case .unknown:
                placeholder("Waiting for calendar access…")
            case .denied:
                VStack(spacing: 8) {
                    Text("Dynamic Isle can't read your calendars.")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.6))
                    PillButton(title: "Open Privacy Settings", systemImage: "lock.open", tint: .white,
                               action: model.openPrivacySettings)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .granted:
                if model.events.isEmpty {
                    placeholder("No more events today")
                } else {
                    VStack(spacing: 2) {
                        ForEach(model.events.prefix(Self.maxEvents)) { event in
                            EventRow(event: event) { model.join(event) }
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.08)))
        .onAppear(perform: model.requestAccessIfNeeded)
    }

    private func placeholder(_ text: String) -> some View {
        Label(text, systemImage: "calendar")
            .font(.system(size: 12))
            .foregroundStyle(.white.opacity(0.45))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct EventRow: View {
    let event: UpcomingEvent
    let join: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(event.color).frame(width: 8, height: 8)
            Text(event.title)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(timeRange)
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(.white.opacity(0.55))
            if event.joinURL != nil {
                PillButton(title: "Join", systemImage: "video.fill", tint: .green, height: 19, action: join)
            }
        }
        .frame(height: 21)
    }

    private var timeRange: String {
        if event.isAllDay { return "All day" }
        let style = Date.FormatStyle.dateTime.hour().minute()
        return "\(event.start.formatted(style))–\(event.end.formatted(style))"
    }
}

extension IslandActivity {
    /// 5 minutes before an event, and when it starts: color dot and title left, countdown right.
    static func calendar(_ event: UpcomingEvent, _ alert: CalendarAlert) -> IslandActivity {
        IslandActivity(duration: .seconds(8), wingWidth: 110) {
            HStack(spacing: 5) {
                Circle().fill(event.color).frame(width: 7, height: 7)
                Text(event.title).lineLimit(1)
            }
            .font(.system(size: 11, weight: .semibold))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 10)
        } trailing: {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let seconds = event.start.timeIntervalSince(context.date)
                Text(alert == .starting || seconds <= 0 ? "Now" : "in " + TimerModel.format(seconds))
                    .monospacedDigit()
                    .foregroundStyle(event.color)
            }
            .font(.system(size: 11, weight: .semibold))
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 10)
        }
    }
}
