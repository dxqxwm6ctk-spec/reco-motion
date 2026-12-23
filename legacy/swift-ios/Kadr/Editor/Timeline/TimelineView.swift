import SwiftUI

/// Multi-track timeline: ruler, video, voiceover, music, text and captions.
/// The playhead stays in the centre and the tracks move under it.
/// Drag to scrub, pinch to zoom, tap a clip to select it.
struct TimelineView: View {
    @ObservedObject var vm: EditorViewModel

    @State private var dragStartTime: Double?
    @State private var zoomStart: CGFloat?

    private let headerWidth: CGFloat = 44
    private let gap: CGFloat = 8
    private let leadingInset: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            let laneWidth = max(0, geo.size.width - leadingInset - headerWidth - gap)
            let pps = vm.pixelsPerSecond
            let offset = laneWidth / 2 - CGFloat(vm.currentTime) * pps

            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 6) {
                    trackRow(height: 16, laneWidth: laneWidth) {
                        Color.clear
                    } lane: {
                        TimeRuler(offset: offset, pps: pps, duration: vm.duration)
                    }

                    trackRow(height: 56, laneWidth: laneWidth) {
                        CoverHeader(firstClip: vm.project.clips.first)
                    } lane: {
                        VideoLane(vm: vm, offset: offset, pps: pps)
                    }

                    trackRow(height: 34, laneWidth: laneWidth) {
                        TrackHeader(systemImage: "mic.fill", tint: Theme.Track.voiceStroke, label: "Voiceover track")
                    } lane: {
                        AudioLane(vm: vm, kind: .voiceover, offset: offset, pps: pps)
                    }

                    trackRow(height: 34, laneWidth: laneWidth) {
                        TrackHeader(systemImage: "music.note", tint: Theme.Track.musicStroke, label: "Music track")
                    } lane: {
                        AudioLane(vm: vm, kind: .music, offset: offset, pps: pps)
                    }

                    trackRow(height: 30, laneWidth: laneWidth) {
                        TrackHeader(systemImage: "textformat", tint: Theme.Track.text, label: "Text track")
                    } lane: {
                        TextLane(vm: vm, offset: offset, pps: pps)
                    }

                    trackRow(height: 26, laneWidth: laneWidth) {
                        TrackHeader(systemImage: "captions.bubble", tint: Theme.Track.caption, label: "Captions track")
                    } lane: {
                        CaptionLane(vm: vm, offset: offset, pps: pps)
                    }
                }
                .padding(.leading, leadingInset)
                .padding(.top, 4)

                // Playhead
                Rectangle()
                    .fill(Color.white)
                    .frame(width: 2)
                    .shadow(color: .black.opacity(0.5), radius: 1)
                    .padding(.top, 20)
                    .padding(.bottom, 4)
                    .offset(x: leadingInset + headerWidth + gap + laneWidth / 2 - 1)
                    .allowsHitTesting(false)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(scrubGesture(pps: pps))
            .simultaneousGesture(zoomGesture)
        }
        .environment(\.layoutDirection, .leftToRight)
        .clipped()
    }

    private func trackRow<Header: View, Lane: View>(
        height: CGFloat,
        laneWidth: CGFloat,
        @ViewBuilder header: () -> Header,
        @ViewBuilder lane: () -> Lane
    ) -> some View {
        HStack(spacing: gap) {
            header()
                .frame(width: headerWidth, height: height)
            lane()
                .frame(width: laneWidth, height: height, alignment: .topLeading)
                .clipped()
        }
    }

    private func scrubGesture(pps: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                if dragStartTime == nil {
                    dragStartTime = vm.currentTime
                    vm.beginScrub()
                }
                let start = dragStartTime ?? vm.currentTime
                vm.scrub(to: start - Double(value.translation.width / pps))
            }
            .onEnded { _ in
                dragStartTime = nil
                vm.endScrub()
            }
    }

    private var zoomGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                if zoomStart == nil { zoomStart = vm.pixelsPerSecond }
                let base = zoomStart ?? vm.pixelsPerSecond
                vm.pixelsPerSecond = min(320, max(16, base * value.magnification))
            }
            .onEnded { _ in
                zoomStart = nil
            }
    }
}

// MARK: - Headers

struct TrackHeader: View {
    let systemImage: String
    let tint: Color
    let label: LocalizedStringKey

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .accessibilityLabel(Text(label))
    }
}

struct CoverHeader: View {
    let firstClip: VideoClip?

    var body: some View {
        ZStack {
            Theme.surface
            if let firstClip {
                ThumbFrame(fileName: firstClip.fileName, time: firstClip.sourceStart + 0.2)
                    .opacity(0.45)
            }
            VStack(spacing: 2) {
                Image(systemName: "pencil")
                    .font(.system(size: 14, weight: .medium))
                Text("Cover")
                    .font(.system(size: 9))
            }
            .foregroundStyle(Theme.text)
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

// MARK: - Ruler

struct TimeRuler: View {
    let offset: CGFloat
    let pps: CGFloat
    let duration: Double

    var body: some View {
        Canvas { context, size in
            let step: Double = pps >= 90 ? 1 : (pps >= 40 ? 2 : 5)
            let firstVisible = max(0, Double(-offset / pps))
            var t = (firstVisible / step).rounded(.down) * step
            while t <= duration + step {
                let x = offset + CGFloat(t) * pps
                if x > size.width + 30 { break }
                let label = context.resolve(
                    Text(verbatim: timecode(t))
                        .font(.system(size: 10).monospacedDigit())
                        .foregroundStyle(Theme.textMuted)
                )
                context.draw(label, at: CGPoint(x: x, y: size.height / 2))
                let mid = x + CGFloat(step / 2) * pps
                context.fill(
                    Path(ellipseIn: CGRect(x: mid - 1.5, y: size.height / 2 - 1.5, width: 3, height: 3)),
                    with: .color(Theme.textMuted)
                )
                t += step
            }
        }
    }
}

// MARK: - Shared pieces

/// "+ Add ..." chip shown inside an empty track.
struct AddChip: View {
    let title: LocalizedStringKey
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "plus").font(.system(size: 10, weight: .bold))
                Text(title).font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .frame(maxHeight: .infinity)
        }
        .buttonStyle(.plain)
    }
}

/// Simple bar waveform. Uses a fixed pattern per item until real audio levels are read.
struct WaveformShape: Shape {
    var seed: UInt64
    var spacing: CGFloat = 5

    func path(in rect: CGRect) -> Path {
        var path = Path()
        var state = seed | 1
        var x: CGFloat = 2
        while x < rect.width {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            let level = CGFloat((state >> 33) % 1000) / 1000
            let height = max(2, rect.height * (0.2 + 0.8 * level))
            path.move(to: CGPoint(x: x, y: rect.midY - height / 2))
            path.addLine(to: CGPoint(x: x, y: rect.midY + height / 2))
            x += spacing
        }
        return path
    }
}

extension UUID {
    /// Stable number made from the id, used to seed the waveform pattern.
    var stableSeed: UInt64 {
        uuidString.unicodeScalars.reduce(UInt64(5381)) { ($0 &* 33) &+ UInt64($1.value) }
    }
}
