//
//  ContentView.swift
//  FrameLab
//

import AVKit
import CoreImage.CIFilterBuiltins
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

private enum StudioStyle {
    static let background = Color(red: 0.055, green: 0.06, blue: 0.07)
    static let panel = Color(red: 0.105, green: 0.11, blue: 0.12)
    static let panelRaised = Color(red: 0.15, green: 0.16, blue: 0.17)
    static let lime = Color(red: 0.76, green: 0.96, blue: 0.12)
    static let muted = Color.white.opacity(0.54)
}

private struct PickedMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            let folder = FileManager.default.temporaryDirectory
                .appendingPathComponent("FrameLabImports", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let destination = folder.appendingPathComponent(UUID().uuidString + ".mov")
            try FileManager.default.copyItem(at: received.file, to: destination)
            return PickedMovie(url: destination)
        }
    }
}

private struct ExportedMovie: Identifiable {
    let url: URL
    var id: URL { url }
}

struct ContentView: View {
    @State private var isEditing = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var videoURL: URL?
    @State private var player: AVPlayer?
    @State private var titleText = "A moment in motion"
    @State private var selectedTool = "Color"
    @State private var intensity = 0.62
    @State private var playhead = 3.4
    @State private var duration = 12.0
    @State private var isPlaying = false
    @State private var isExporting = false
    @State private var exportedURL: ExportedMovie?
    @State private var alertMessage: String?

    var body: some View {
        ZStack {
            StudioStyle.background.ignoresSafeArea()
            if isEditing {
                editorView
            } else {
                projectsView
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: pickerItem) { _, newItem in
            guard let newItem else { return }
            Task { await importMovie(from: newItem) }
        }
        .alert("FrameLab", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("OK", role: .cancel) { alertMessage = nil }
        } message: {
            Text(alertMessage ?? "")
        }
        .sheet(item: $exportedURL) { movie in
            ActivityView(url: movie.url)
                .presentationDetents([.medium, .large])
        }
    }

    private var projectsView: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 28) {
                HStack {
                    HStack(spacing: 9) {
                        Image(systemName: "viewfinder")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(StudioStyle.lime)
                        Text("FRAMELAB")
                            .font(.system(size: 16, weight: .black, design: .rounded))
                            .tracking(2.2)
                    }
                    Spacer()
                    Button {} label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(.white.opacity(0.8))
                            .frame(width: 42, height: 42)
                            .background(StudioStyle.panel, in: Circle())
                    }
                    .accessibilityLabel("Studio settings")
                }
                .padding(.top, 12)

                VStack(alignment: .leading, spacing: 10) {
                    Text("Make every\nframe count.")
                        .font(.system(size: 38, weight: .bold, design: .rounded))
                        .tracking(-1.2)
                        .lineSpacing(-2)
                    Text("Edit video. Shape the moment.")
                        .font(.subheadline)
                        .foregroundStyle(StudioStyle.muted)
                }

                Button {
                    resetEditor()
                } label: {
                    ZStack(alignment: .bottomLeading) {
                        RoundedRectangle(cornerRadius: 25)
                            .fill(StudioStyle.panel)
                        Circle()
                            .fill(StudioStyle.lime.opacity(0.12))
                            .frame(width: 190, height: 190)
                            .offset(x: 198, y: -18)
                        Image(systemName: "film.stack")
                            .font(.system(size: 92, weight: .ultraLight))
                            .foregroundStyle(StudioStyle.lime.opacity(0.88))
                            .rotationEffect(.degrees(-12))
                            .offset(x: 200, y: -44)
                        VStack(alignment: .leading, spacing: 12) {
                            Image(systemName: "plus")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(StudioStyle.background)
                                .frame(width: 38, height: 38)
                                .background(StudioStyle.lime, in: Circle())
                            Text("New project")
                                .font(.title3.weight(.bold))
                                .foregroundStyle(.white)
                            Text("Start with a clip or a blank canvas")
                                .font(.caption)
                                .foregroundStyle(StudioStyle.muted)
                        }
                        .padding(22)
                    }
                    .frame(height: 190)
                    .clipShape(RoundedRectangle(cornerRadius: 25))
                }
                .buttonStyle(.plain)

                HStack(alignment: .firstTextBaseline) {
                    Text("RECENT PROJECTS")
                        .font(.caption.weight(.bold))
                        .tracking(1.6)
                        .foregroundStyle(StudioStyle.muted)
                    Spacer()
                    Text("1 project")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.36))
                }

                Button {
                    isEditing = true
                } label: {
                    HStack(spacing: 14) {
                        projectThumbnail
                        VStack(alignment: .leading, spacing: 6) {
                            Text("First cut")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                            Text(videoURL == nil ? "Motion study  ·  Draft" : "Imported video  ·  Draft")
                                .font(.caption)
                                .foregroundStyle(StudioStyle.muted)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white.opacity(0.38))
                    }
                    .padding(12)
                    .background(StudioStyle.panel, in: RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(.plain)

                HStack(spacing: 10) {
                    featurePill(icon: "scissors", title: "Precision edits")
                    featurePill(icon: "sparkles", title: "Motion tools")
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 32)
        }
    }

    private var projectThumbnail: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12).fill(StudioStyle.panelRaised)
            Image(systemName: "play.fill")
                .font(.system(size: 17))
                .foregroundStyle(StudioStyle.lime)
        }
        .frame(width: 62, height: 62)
    }

    private func featurePill(icon: String, title: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon).foregroundStyle(StudioStyle.lime)
            Text(title).foregroundStyle(.white.opacity(0.74))
        }
        .font(.caption.weight(.medium))
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(StudioStyle.panel, in: Capsule())
    }

    private var editorView: some View {
        VStack(spacing: 0) {
            editorHeader
            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    previewCanvas
                    playbackControls
                    timelinePanel
                    inspectorPanel
                    toolShelf
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 20)
            }
        }
    }

    private var editorHeader: some View {
        HStack(spacing: 12) {
            Button {
                isEditing = false
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(StudioStyle.panel, in: Circle())
            }
            .accessibilityLabel("Back to projects")
            VStack(alignment: .leading, spacing: 2) {
                Text("First cut").font(.subheadline.weight(.semibold))
                Text("1080p · 30 FPS").font(.caption2).foregroundStyle(StudioStyle.muted)
            }
            Spacer()
            if let exportedURL {
                ShareLink(item: exportedURL.url) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(StudioStyle.background)
                        .frame(width: 40, height: 40)
                        .background(StudioStyle.lime, in: Circle())
                }
                .accessibilityLabel("Share exported video")
            } else {
                Button {
                    Task { await exportMovie() }
                } label: {
                    HStack(spacing: 6) {
                        if isExporting { ProgressView().tint(StudioStyle.background) }
                        else { Image(systemName: "arrow.up.right") }
                        Text(isExporting ? "Rendering" : "Export")
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(StudioStyle.background)
                    .padding(.horizontal, 15)
                    .frame(height: 38)
                    .background(StudioStyle.lime, in: Capsule())
                }
                .disabled(videoURL == nil || isExporting)
                .opacity(videoURL == nil ? 0.45 : 1)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private var previewCanvas: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20).fill(Color.black)
            if let player {
                VideoPlayer(player: player)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 20).fill(Color(red: 0.13, green: 0.15, blue: 0.12))
                    Circle().fill(StudioStyle.lime.opacity(0.11)).frame(width: 210).blur(radius: 1)
                    Image(systemName: "mountain.2.fill")
                        .font(.system(size: 100, weight: .ultraLight))
                        .foregroundStyle(StudioStyle.lime.opacity(0.66))
                        .offset(y: 20)
                    VStack {
                        HStack {
                            Text("PREVIEW")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .tracking(1.5)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(.black.opacity(0.45), in: Capsule())
                            Spacer()
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.caption)
                                .padding(9)
                                .background(.black.opacity(0.45), in: Circle())
                        }
                        Spacer()
                        HStack {
                            Spacer()
                            Image(systemName: "sun.max.fill")
                                .font(.caption)
                                .foregroundStyle(StudioStyle.lime)
                                .padding(9)
                                .background(.black.opacity(0.45), in: Circle())
                        }
                    }
                    .padding(13)
                }
            }
            VStack {
                Spacer()
                Text(titleText.isEmpty ? "Add a title" : titleText)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .shadow(color: .black.opacity(0.75), radius: 5, y: 2)
                    .padding(.bottom, 23)
            }
            .padding(.horizontal, 18)
            .allowsHitTesting(false)
        }
        .frame(height: 228)
        .overlay(alignment: .topLeading) {
            if videoURL != nil {
                Text("CLIP 01")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .tracking(1.2)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(.black.opacity(0.48), in: Capsule())
                    .padding(12)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if videoURL == nil {
                PhotosPicker(selection: $pickerItem, matching: .videos) {
                    Label("Import video", systemImage: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(StudioStyle.background)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 9)
                        .background(StudioStyle.lime, in: Capsule())
                }
                .padding(12)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private var playbackControls: some View {
        HStack(spacing: 12) {
            Text(timecode(playhead))
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.85))
            Slider(value: $playhead, in: 0...max(duration, 0.1)) { editing in
                if !editing { player?.seek(to: CMTime(seconds: playhead, preferredTimescale: 600)) }
            }
            .tint(StudioStyle.lime)
            Text(timecode(duration))
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(StudioStyle.muted)
            Button {
                guard let player else { return }
                if isPlaying { player.pause() } else { player.play() }
                isPlaying.toggle()
            } label: {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(StudioStyle.background)
                    .frame(width: 38, height: 38)
                    .background(StudioStyle.lime, in: Circle())
            }
            .accessibilityLabel(isPlaying ? "Pause preview" : "Play preview")
        }
    }

    private var timelinePanel: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Text("TIMELINE")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.5)
                    .foregroundStyle(StudioStyle.muted)
                Spacer()
                Button {
                    pickerItem = nil
                    // The picker is presented through the import button in the preview.
                    alertMessage = "Tap Import video in the preview to add another clip."
                } label: {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(StudioStyle.lime)
                }
                .accessibilityLabel("Add a video clip")
            }
            timelineTrack(icon: "film", name: "Video 01", color: StudioStyle.lime, height: 40)
            timelineTrack(icon: "textformat", name: "Title", color: Color(red: 0.55, green: 0.63, blue: 1), height: 31)
            timelineTrack(icon: "sparkles", name: "Color grade", color: Color(red: 1, green: 0.62, blue: 0.31), height: 31)
        }
        .padding(14)
        .background(StudioStyle.panel, in: RoundedRectangle(cornerRadius: 18))
    }

    private func timelineTrack(icon: String, name: String, color: Color, height: CGFloat) -> some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 16)
            Text(name)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.73))
                .frame(width: 58, alignment: .leading)
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 7).fill(color.opacity(0.16))
                    HStack(spacing: 2) {
                        ForEach(0..<8, id: \.self) { index in
                            RoundedRectangle(cornerRadius: 3)
                                .fill(color.opacity(index.isMultiple(of: 2) ? 0.8 : 0.52))
                                .overlay {
                                    if icon == "film" {
                                        Image(systemName: "mountain.2.fill")
                                            .font(.system(size: 9))
                                            .foregroundStyle(.black.opacity(0.4))
                                    }
                                }
                        }
                    }
                    .padding(3)
                    .frame(width: max(geometry.size.width * (icon == "film" ? 0.94 : 0.68), 20), alignment: .leading)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                    Rectangle()
                        .fill(.white)
                        .frame(width: 2, height: height + 12)
                        .offset(x: geometry.size.width * min(max(playhead / max(duration, 0.1), 0), 1))
                }
            }
            .frame(height: height)
        }
    }

    private var inspectorPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("INSPECTOR")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.5)
                    .foregroundStyle(StudioStyle.muted)
                Spacer()
                Text("TITLE LAYER")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .tracking(1)
                    .foregroundStyle(StudioStyle.lime)
            }
            TextField("Title text", text: $titleText)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12)
                .frame(height: 42)
                .background(StudioStyle.panelRaised, in: RoundedRectangle(cornerRadius: 11))
            HStack(spacing: 8) {
                ForEach(["Color", "Glow", "Blur"], id: \.self) { tool in
                    Button {
                        selectedTool = tool
                        refreshPreviewEffects()
                    } label: {
                        Text(tool)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(selectedTool == tool ? StudioStyle.background : .white.opacity(0.65))
                            .frame(maxWidth: .infinity)
                            .frame(height: 32)
                            .background(selectedTool == tool ? StudioStyle.lime : StudioStyle.panelRaised, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    alertMessage = "Keyframe added at \(timecode(playhead))."
                } label: {
                    Image(systemName: "diamond.fill")
                        .font(.caption)
                        .foregroundStyle(StudioStyle.lime)
                        .frame(width: 34, height: 32)
                        .background(StudioStyle.panelRaised, in: Capsule())
                }
                .accessibilityLabel("Add keyframe at current time")
            }
            HStack(spacing: 10) {
                Image(systemName: selectedTool == "Color" ? "circle.lefthalf.filled" : selectedTool == "Glow" ? "sun.max.fill" : "drop.halffull")
                    .font(.caption)
                    .foregroundStyle(StudioStyle.lime)
                Slider(value: $intensity, in: 0...1) { editing in
                    if !editing { refreshPreviewEffects() }
                }
                .tint(StudioStyle.lime)
                Text("\(Int(intensity * 100))")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(StudioStyle.muted)
                    .frame(width: 28, alignment: .trailing)
            }
        }
        .padding(14)
        .background(StudioStyle.panel, in: RoundedRectangle(cornerRadius: 18))
    }

    private var toolShelf: some View {
        HStack(spacing: 0) {
            toolButton("scissors", title: "Trim") {
                alertMessage = "Drag the playhead to choose a moment. Clip trimming is coming next."
            }
            toolButton("textformat", title: "Text") {
                alertMessage = "Edit the title directly in the Inspector above."
            }
            toolButton("waveform", title: "Audio") {
                alertMessage = "Audio layering is coming next."
            }
            PhotosPicker(selection: $pickerItem, matching: .videos) {
                VStack(spacing: 6) {
                    Image(systemName: "plus.rectangle.on.folder")
                        .font(.system(size: 17, weight: .medium))
                    Text("Media").font(.system(size: 10, weight: .medium))
                }
                .foregroundStyle(.white.opacity(0.7))
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 13)
        .background(StudioStyle.panel, in: RoundedRectangle(cornerRadius: 17))
    }

    private func toolButton(_ symbol: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 17, weight: .medium))
                Text(title).font(.system(size: 10, weight: .medium))
            }
            .foregroundStyle(.white.opacity(0.7))
            .frame(maxWidth: .infinity)
        }
    }

    private func resetEditor() {
        isEditing = true
        titleText = "A moment in motion"
        selectedTool = "Color"
        intensity = 0.62
        playhead = 3.4
        exportedURL = nil
    }

    @MainActor
    private func importMovie(from item: PhotosPickerItem) async {
        do {
            guard let movie = try await item.loadTransferable(type: PickedMovie.self) else {
                alertMessage = "This video could not be imported. Please choose another clip."
                return
            }
            videoURL = movie.url
            let asset = AVURLAsset(url: movie.url)
            let playerItem = AVPlayerItem(asset: asset)
            playerItem.videoComposition = makeVideoComposition(for: asset)
            let newPlayer = AVPlayer(playerItem: playerItem)
            player = newPlayer
            isPlaying = false
            let assetDuration = try await asset.load(.duration)
            duration = max(assetDuration.seconds.isFinite ? assetDuration.seconds : 12, 0.1)
            playhead = 0
            isEditing = true
        } catch {
            alertMessage = "Could not import this video: \(error.localizedDescription)"
        }
    }

    @MainActor
    private func exportMovie() async {
        guard let videoURL else { return }
        isExporting = true
        defer { isExporting = false }
        do {
            let asset = AVURLAsset(url: videoURL)
            guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
                alertMessage = "The video could not be prepared for export."
                return
            }
            session.videoComposition = makeVideoComposition(for: asset)
            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent("FrameLab-\(UUID().uuidString).mp4")
            try await session.export(to: destination, as: .mp4)
            exportedURL = ExportedMovie(url: destination)
        } catch {
            alertMessage = "Export failed: \(error.localizedDescription)"
        }
    }

    private func refreshPreviewEffects() {
        guard let videoURL, let player else { return }
        let currentTime = player.currentTime()
        let wasPlaying = isPlaying
        let asset = AVURLAsset(url: videoURL)
        let item = AVPlayerItem(asset: asset)
        item.videoComposition = makeVideoComposition(for: asset)
        player.replaceCurrentItem(with: item)
        player.seek(to: currentTime, toleranceBefore: .zero, toleranceAfter: .zero)
        if wasPlaying { player.play() }
    }

    private func makeVideoComposition(for asset: AVAsset) -> AVVideoComposition {
        let tool = selectedTool
        let amount = Float(intensity)
        let title = titleText
        let titleImage: CIImage? = {
            guard !title.isEmpty else { return nil }
            let size = CGSize(width: 1024, height: 128)
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            let shadow = NSShadow()
            shadow.shadowColor = UIColor.black.withAlphaComponent(0.8)
            shadow.shadowBlurRadius = 8
            shadow.shadowOffset = CGSize(width: 0, height: 3)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 58, weight: .bold),
                .foregroundColor: UIColor.white,
                .paragraphStyle: paragraph,
                .shadow: shadow
            ]
            let rendererFormat = UIGraphicsImageRendererFormat()
            rendererFormat.scale = 1
            let image = UIGraphicsImageRenderer(size: size, format: rendererFormat).image { _ in
                (title as NSString).draw(in: CGRect(x: 12, y: 8, width: size.width - 24, height: size.height - 16), withAttributes: attributes)
            }
            guard let cgImage = image.cgImage else { return nil }
            return CIImage(cgImage: cgImage)
        }()

        return AVVideoComposition(asset: asset) { request in
            let source = request.sourceImage
            let filtered: CIImage
            switch tool {
            case "Color":
                let filter = CIFilter.colorControls()
                filter.inputImage = source
                filter.saturation = 0.75 + amount * 0.8
                filter.brightness = (amount - 0.5) * 0.12
                filtered = filter.outputImage ?? source
            case "Glow":
                let filter = CIFilter(name: "CIGloom")
                filter?.setValue(source, forKey: kCIInputImageKey)
                filter?.setValue(amount * 0.9, forKey: kCIInputIntensityKey)
                filter?.setValue(amount * 28, forKey: kCIInputRadiusKey)
                filtered = filter?.outputImage?.cropped(to: source.extent) ?? source
            default:
                let filter = CIFilter(name: "CIGaussianBlur")
                filter?.setValue(source, forKey: kCIInputImageKey)
                filter?.setValue(amount * 14, forKey: kCIInputRadiusKey)
                filtered = filter?.outputImage?.cropped(to: source.extent) ?? source
            }

            guard let titleImage else {
                request.finish(with: filtered, context: nil)
                return
            }
            let scale = source.extent.width * 0.82 / titleImage.extent.width
            let scaledTitle = titleImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            let x = source.extent.minX + (source.extent.width - scaledTitle.extent.width) / 2
            let y = source.extent.minY + source.extent.height * 0.07
            let positionedTitle = scaledTitle.transformed(by: CGAffineTransform(translationX: x - scaledTitle.extent.minX, y: y - scaledTitle.extent.minY))
            let composed = positionedTitle.composited(over: filtered).cropped(to: source.extent)
            request.finish(with: composed, context: nil)
        }
    }

    private func timecode(_ seconds: Double) -> String {
        let value = max(Int(seconds), 0)
        return String(format: "%02d:%02d", value / 60, value % 60)
    }
}

private struct ActivityView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

#Preview {
    ContentView()
}
