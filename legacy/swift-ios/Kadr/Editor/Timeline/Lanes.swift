import SwiftUI
import PhotosUI

// MARK: - Video

struct VideoLane: View {
    @ObservedObject var vm: EditorViewModel
    let offset: CGFloat
    let pps: CGFloat

    @State private var pickerItems: [PhotosPickerItem] = []

    var body: some View {
        let starts = vm.project.clipStarts

        ZStack(alignment: .topLeading) {
            ForEach(Array(vm.project.clips.enumerated()), id: \.element.id) { index, clip in
                let width = max(4, CGFloat(clip.duration) * pps - 2)
                ClipStrip(clip: clip, width: width, isSelected: vm.selectedClipID == clip.id)
                    .frame(width: width, height: 56)
                    .offset(x: offset + CGFloat(starts[index]) * pps)
                    .onTapGesture { vm.select(clip) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .trailing) {
            PhotosPicker(
                selection: $pickerItems,
                maxSelectionCount: 30,
                selectionBehavior: .ordered,
                matching: .videos,
                photoLibrary: .shared()
            ) {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.onAccent)
                    .frame(width: 40, height: 40)
                    .background(Theme.text, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .shadow(color: Theme.bg, radius: 8, x: -6)
            }
            .buttonStyle(.plain)
            .padding(.trailing, 10)
            .accessibilityLabel(Text("Add media"))
        }
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                var names: [String] = []
                for item in items {
                    if let movie = try? await item.loadTransferable(type: PickedMovie.self) {
                        names.append(movie.fileName)
                    }
                }
                pickerItems = []
                await vm.appendClips(fileNames: names)
            }
        }
    }
}

/// One clip on the video track: a strip of frames, with handles when selected.
struct ClipStrip: View {
    let clip: VideoClip
    let width: CGFloat
    let isSelected: Bool

    private let frameWidth: CGFloat = 32

    var body: some View {
        let count = min(80, max(1, Int((width / frameWidth).rounded(.up))))

        HStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { i in
                let time = clip.sourceStart + clip.duration * (Double(i) + 0.5) / Double(count)
                ThumbFrame(fileName: clip.fileName, time: time)
                    .frame(width: frameWidth, height: 56)
            }
        }
        .frame(width: width, height: 56, alignment: .leading)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay {
            if isSelected {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(Color.white, lineWidth: 2)
                    HStack {
                        handle
                        Spacer()
                        handle
                    }
                    Text(verbatim: String(format: "%.1fs", clip.duration))
                        .font(.system(size: 10).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 4))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(.leading, 14)
                        .padding(.top, 4)
                }
            }
        }
        .contentShape(Rectangle())
    }

    private var handle: some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(Color.white)
            .frame(width: 10)
            .overlay(
                RoundedRectangle(cornerRadius: 1)
                    .fill(Theme.bg)
                    .frame(width: 2, height: 16)
            )
    }
}

struct ThumbFrame: View {
    let fileName: String
    let time: Double

    @State private var image: UIImage?

    var body: some View {
        Rectangle()
            .fill(Theme.surface)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
            }
            .clipped()
            .task(id: "\(fileName)-\(Int(time * 4))") {
                image = await ThumbnailCache.shared.image(fileName: fileName, at: time)
            }
    }
}

// MARK: - Audio (voiceover and music)

struct AudioLane: View {
    @ObservedObject var vm: EditorViewModel
    let kind: AudioKind
    let offset: CGFloat
    let pps: CGFloat

    private var items: [AudioItem] { vm.project.audio.filter { $0.kind == kind } }
    private var fill: Color { kind == .music ? Theme.Track.musicFill : Theme.Track.voiceFill }
    private var stroke: Color { kind == .music ? Theme.Track.musicStroke : Theme.Track.voiceStroke }
    private var labelColor: Color { kind == .music ? Theme.Track.musicLabel : Theme.Track.voiceLabel }
    private var addTitle: LocalizedStringKey { kind == .music ? "Add music" : "Add voiceover" }

    var body: some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.lane)

            ForEach(items) { item in
                AudioBlock(item: item, fill: fill, stroke: stroke, labelColor: labelColor)
                    .frame(width: max(4, CGFloat(item.duration) * pps), height: 34)
                    .offset(x: offset + CGFloat(item.start) * pps)
                    .contextMenu {
                        Button(role: .destructive) {
                            vm.deleteAudio(item)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
            }

            if items.isEmpty {
                AddChip(title: addTitle, tint: stroke) { vm.requestAudio(kind) }
            }
        }
    }
}

struct AudioBlock: View {
    let item: AudioItem
    let fill: Color
    let stroke: Color
    let labelColor: Color

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(fill)
            WaveformShape(seed: item.id.stableSeed)
                .stroke(stroke, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .padding(.vertical, 4)
            Text(item.name)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(labelColor)
                .lineLimit(1)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 4))
                .padding(3)
        }
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(stroke.opacity(0.45), lineWidth: 1)
        )
    }
}

// MARK: - Text

struct TextLane: View {
    @ObservedObject var vm: EditorViewModel
    let offset: CGFloat
    let pps: CGFloat

    var body: some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.lane)

            ForEach(vm.project.texts) { item in
                ItemBar(text: item.text, fill: Theme.Track.text, ink: Theme.Track.onText, fontSize: 12)
                    .frame(width: max(4, CGFloat(item.duration) * pps), height: 30)
                    .offset(x: offset + CGFloat(item.start) * pps)
                    .onTapGesture { vm.editingText = item }
            }

            if vm.project.texts.isEmpty {
                AddChip(title: "Add text", tint: Theme.Track.text) { vm.addText() }
            }
        }
    }
}

// MARK: - Captions

struct CaptionLane: View {
    @ObservedObject var vm: EditorViewModel
    let offset: CGFloat
    let pps: CGFloat

    var body: some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.lane)

            ForEach(vm.project.captions) { item in
                ItemBar(text: item.text, fill: Theme.Track.caption, ink: Theme.Track.onCaption, fontSize: 10)
                    .frame(width: max(4, CGFloat(item.duration) * pps - 3), height: 26)
                    .offset(x: offset + CGFloat(item.start) * pps)
            }

            if vm.project.captions.isEmpty {
                AddChip(title: "Auto captions", tint: Theme.Track.caption) { vm.showComingSoon = true }
            }
        }
    }
}

/// Solid coloured bar with a label, used for text and captions.
struct ItemBar: View {
    let text: String
    let fill: Color
    let ink: Color
    let fontSize: CGFloat

    var body: some View {
        Text(text)
            .font(.system(size: fontSize, weight: .bold))
            .foregroundStyle(ink)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(fill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
    }
}
