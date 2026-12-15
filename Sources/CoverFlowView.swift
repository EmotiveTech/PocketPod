import SwiftUI

struct CoverFlowView: View {
    let tracks: [TrackItem]
    @Binding var selectedIndex: Int

    var body: some View {
        ZStack {
            Color.black
            if tracks.isEmpty {
                Text("No Albums Loaded")
                    .font(.caption.bold())
                    .foregroundStyle(.gray)
            } else {
                GeometryReader { geo in
                    ZStack {
                        ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
                            let offset = index - selectedIndex
                            if abs(offset) <= 4 {
                                AsyncImage(url: track.albumArtURL) { image in
                                    image.resizable().scaledToFill()
                                } placeholder: {
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(Color(white: 0.15))
                                        .overlay(Image(systemName: "music.note").foregroundStyle(.white))
                                }
                                .frame(width: 135, height: 135)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.white.opacity(0.2), lineWidth: 1))
                                .rotation3DEffect(
                                    .degrees(offset == 0 ? 0 : (offset < 0 ? 52 : -52)),
                                    axis: (x: 0, y: 1, z: 0),
                                    perspective: 0.55
                                )
                                .offset(x: CGFloat(offset) * 58 + (offset == 0 ? 0 : (offset < 0 ? -24 : 24)))
                                .scaleEffect(offset == 0 ? 1.0 : 0.82)
                                .zIndex(Double(10 - abs(offset)))
                            }
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                    .animation(.interactiveSpring(response: 0.25, dampingFraction: 0.82), value: selectedIndex)
                }

                VStack {
                    Spacer()
                    let current = tracks[min(max(selectedIndex, 0), tracks.count - 1)]
                    Text(current.albumName)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(current.artist)
                        .font(.system(size: 11))
                        .foregroundStyle(.gray)
                        .lineLimit(1)
                }
                .padding(.bottom, 8)
            }
        }
    }
}
