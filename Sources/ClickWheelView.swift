import SwiftUI

struct ClickWheelView: View {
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
            let center = CGPoint(x: size / 2, y: size / 2)

            ZStack {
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

                VStack {
                    Button(action: {
                        HapticClickManager.shared.playButtonPress()
                        onMenu()
                    }) {
                        Text("MENU")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.85))
                            .padding(.top, 18)
                    }
                    Spacer()
                    Button(action: {
                        HapticClickManager.shared.playButtonPress()
                        onPlayPause()
                    }) {
                        Image(systemName: "playpause.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white.opacity(0.85))
                            .padding(.bottom, 18)
                    }
                }

                HStack {
                    Button(action: {
                        HapticClickManager.shared.playButtonPress()
                        onPrevious()
                    }) {
                        Image(systemName: "backward.end.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white.opacity(0.85))
                            .padding(.leading, 18)
                    }
                    Spacer()
                    Button(action: {
                        HapticClickManager.shared.playButtonPress()
                        onNext()
                    }) {
                        Image(systemName: "forward.end.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white.opacity(0.85))
                            .padding(.trailing, 18)
                    }
                }

                Button(action: {
                    HapticClickManager.shared.playButtonPress()
                    onSelect()
                }) {
                    Circle()
                        .fill(Color.black)
                        .frame(width: size * 0.36, height: size * 0.36)
                        .overlay(Circle().stroke(Color(white: 0.22), lineWidth: 1))
                }
            }
            .frame(width: size, height: size)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let dx = value.location.x - center.x
                        let dy = value.location.y - center.y
                        let distance = hypot(dx, dy)
                        guard distance > size * 0.18 else { return }

                        let angle = atan2(dy, dx) * 180 / .pi
                        if let prev = lastAngle {
                            var delta = angle - prev
                            if delta > 180 { delta -= 360 }
                            if delta < -180 { delta += 360 }

                            if abs(delta) >= 14 {
                                HapticClickManager.shared.playScrollTick()
                                onScroll(delta > 0 ? 1 : -1)
                                lastAngle = angle
                            }
                        } else {
                            lastAngle = angle
                        }
                    }
                    .onEnded { _ in
                        lastAngle = nil
                    }
            )
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }
}
