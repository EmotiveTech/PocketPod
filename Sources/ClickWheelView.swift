import SwiftUI

struct ClickWheelView: View {
    /// Degrees of rotation per scroll tick. Lower = more sensitive.
    var stepAngle: Double = 14.0

    var onScroll: (Int) -> Void
    var onSelect: () -> Void
    var onMenu: () -> Void
    var onPlayPause: () -> Void
    var onNext: () -> Void
    var onPrevious: () -> Void

    @State private var lastAngle: Double?

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)

            ZStack {
                wheelBackground(size: size)

                // MENU (top) and play/pause (bottom)
                VStack {
                    wheelButton(action: onMenu) {
                        Text("MENU")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                    }
                    .padding(.top, 18)

                    Spacer()

                    wheelButton(action: onPlayPause) {
                        Image(systemName: "playpause.fill")
                            .font(.system(size: 14, weight: .bold))
                    }
                    .padding(.bottom, 18)
                }

                // Previous (left) and next (right)
                HStack {
                    wheelButton(action: onPrevious) {
                        Image(systemName: "backward.end.fill")
                            .font(.system(size: 14, weight: .bold))
                    }
                    .padding(.leading, 18)

                    Spacer()

                    wheelButton(action: onNext) {
                        Image(systemName: "forward.end.fill")
                            .font(.system(size: 14, weight: .bold))
                    }
                    .padding(.trailing, 18)
                }

                // Center select button
                Button {
                    HapticClickManager.shared.playButtonPress()
                    onSelect()
                } label: {
                    Circle()
                        .fill(Color.black)
                        .frame(width: size * 0.36, height: size * 0.36)
                        .overlay(Circle().stroke(Color(white: 0.22), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
            // simultaneousGesture so the drag doesn't swallow taps on the buttons above
            .simultaneousGesture(rotationGesture(size: size))
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }

    // MARK: Pieces

    private func wheelBackground(size: CGFloat) -> some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [Color(white: 0.16), Color(white: 0.10)],
                    center: .center,
                    startRadius: size * 0.18,
                    endRadius: size * 0.5
                )
            )
            .overlay(Circle().stroke(Color(white: 0.24), lineWidth: 1.5))
    }

    private func wheelButton<Label: View>(action: @escaping () -> Void,
                                          @ViewBuilder label: () -> Label) -> some View {
        Button {
            HapticClickManager.shared.playButtonPress()
            action()
        } label: {
            label()
                .foregroundStyle(.white.opacity(0.85))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Rotation

    private func rotationGesture(size: CGFloat) -> some Gesture {
        let center = CGPoint(x: size / 2, y: size / 2)

        return DragGesture(minimumDistance: 0)
            .onChanged { value in
                let dx = value.location.x - center.x
                let dy = value.location.y - center.y

                // Ignore touches on the center button
                guard hypot(dx, dy) > size * 0.18 else { return }

                let angle = atan2(dy, dx) * 180 / .pi

                guard let prev = lastAngle else {
                    lastAngle = angle
                    return
                }

                var delta = angle - prev
                if delta > 180 { delta -= 360 }
                if delta < -180 { delta += 360 }

                if abs(delta) >= stepAngle {
                    HapticClickManager.shared.playScrollTick()
                    onScroll(delta > 0 ? 1 : -1)   // clockwise = down the list
                    lastAngle = angle
                }
            }
            .onEnded { _ in
                lastAngle = nil
            }
    }
}
