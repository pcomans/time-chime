import SwiftUI

/// Bottom sheet for picking (or removing) the target time.
struct TargetSheet: View {
    let current: Date?
    /// Called with the picked time, or nil to remove the target.
    let onDone: (Date?) -> Void

    @State private var picked: Date

    init(current: Date?, onDone: @escaping (Date?) -> Void) {
        self.current = current
        self.onDone = onDone
        _picked = State(initialValue: current ?? Self.suggestedDefault())
    }

    var body: some View {
        VStack(spacing: 16) {
            Text("Target time")
                .font(M3Type.titleLarge)
                .foregroundStyle(M3Color.onSurface.color)
                .padding(.top, 24)
            Text("Spoken with every time check.")
                .font(M3Type.bodyMedium)
                .foregroundStyle(M3Color.onSurfaceVariant.color)

            DatePicker("Target time", selection: $picked, displayedComponents: .hourAndMinute)
                .datePickerStyle(.wheel)
                .labelsHidden()
                .frame(maxHeight: 160)

            HStack(spacing: 12) {
                if current != nil {
                    Button("Remove") { onDone(nil) }
                        .font(M3Type.labelLarge)
                        .foregroundStyle(M3Color.primary.color)
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                Button("Set target") { onDone(picked) }
                    .font(M3Type.labelLarge)
                    .foregroundStyle(M3Color.onPrimary.color)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(M3Color.primary.color, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// Half an hour from now, rounded up to the next 5 minutes.
    private static func suggestedDefault() -> Date {
        let soon = Date().addingTimeInterval(30 * 60)
        let fiveMinutes: TimeInterval = 5 * 60
        return Date(timeIntervalSinceReferenceDate:
            (soon.timeIntervalSinceReferenceDate / fiveMinutes).rounded(.up) * fiveMinutes)
    }
}
