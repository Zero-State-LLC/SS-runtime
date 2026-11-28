import SurveillanceCore
import SwiftUI

/// Canonical `run-shell-001` § 4 / § 8a Pause Overlay (`PAUSED`: `RESUME`,
/// `RESTART`, `SETTINGS`, `TITLE`). Every interactive target is at least 44 × 44 pt.
struct PauseOverlayView: View {
    var onResume: () -> Void
    var onRestart: () -> Void
    var onSettings: () -> Void
    var onTitle: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.68)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                Text(HUDLayout.pauseTitleCopy)
                    .font(.system(size: 24, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(white: 0.95))
                    .padding(.bottom, 4)

                pauseButton(HUDLayout.resumeControlCopy, prominent: true, hint: "Resumes the paused run", action: onResume)
                pauseButton(HUDLayout.restartControlCopy, prominent: false, hint: "Restarts the current run from tick zero", action: onRestart)
                pauseButton(HUDLayout.settingsControlCopy, prominent: false, hint: "Opens presentation and audio settings", action: onSettings)
                pauseButton(HUDLayout.titleControlCopy, prominent: false, hint: "Abandons the current run and returns to the title screen", action: onTitle)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: 320)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(red: 0.11, green: 0.13, blue: 0.16).opacity(0.96))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color(white: 0.78).opacity(0.65), lineWidth: 1.5)
            )
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Run paused")
    }

    private func pauseButton(_ label: String, prominent: Bool, hint: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 15, weight: .bold, design: .monospaced))
                .foregroundStyle(prominent ? Color(red: 0.08, green: 0.10, blue: 0.12) : Color(white: 0.95))
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(prominent ? Color(red: 0.55, green: 0.85, blue: 0.70) : Color(white: 0.22))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .strokeBorder(Color(white: 0.82).opacity(0.6), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label.capitalized)
        .accessibilityHint(hint)
    }
}
