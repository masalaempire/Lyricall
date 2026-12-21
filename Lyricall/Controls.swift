import SwiftUI

struct Controls: View {
    @Bindable var player: Player
    @State private var showOptions = false

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Label("Lyricall", systemImage: "quote.bubble.fill").font(.headline)
                Spacer()
                Button(player.previewing ? "End Preview" : "Preview",
                       systemImage: player.previewing ? "stop.fill" : "play.fill") {
                    player.togglePreview()
                }
                .buttonStyle(.glass).controlSize(.small)
            }
            song
            HStack(spacing: 10) {
                Button { player.toggleVisibility() } label: {
                    Label(player.hidden ? "Show Lyrics" : "Hide Lyrics",
                          systemImage: player.hidden ? "eye" : "eye.slash")
                        .frame(maxWidth: .infinity)
                }
                Button { player.moving.toggle() } label: {
                    Label(player.moving ? "Done Moving" : "Move Lyrics",
                          systemImage: player.moving ? "checkmark" : "arrow.up.and.down.and.arrow.left.and.right")
                        .frame(maxWidth: .infinity)
                }
                .disabled(!player.panelVisible)
            }
            .buttonStyle(.glass)
            if player.moving {
                Text("Drag the lyrics once to set their position.").font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Label("Timing", systemImage: "clock")
                Spacer()
                Button { player.offset = max(-10, player.offset - 0.1) } label: { Image(systemName: "minus") }
                    .help("Show lyrics later")
                Button(String(format: "%+.1f s", abs(player.offset) < 0.05 ? 0 : player.offset)) { player.offset = 0 }
                    .frame(width: 54).buttonStyle(.plain).monospacedDigit().help("Reset timing for this song")
                Button { player.offset = min(10, player.offset + 0.1) } label: { Image(systemName: "plus") }
                    .help("Show lyrics earlier")
            }.controlSize(.small)
            DisclosureGroup("Appearance", isExpanded: $showOptions) {
                VStack(alignment: .leading, spacing: 12) {
                    Picker("Style", selection: $player.preferences.style) {
                        ForEach(Style.allCases) { style in
                            Text(style.rawValue.capitalized).tag(style)
                        }
                    }
                    .labelsHidden().pickerStyle(.segmented)
                    if player.preferences.style == .immersive {
                        Picker("Lines", selection: $player.preferences.visibleLines) {
                            ForEach([3, 5, 7], id: \.self) { Text("\($0)").tag($0) }
                        }.pickerStyle(.segmented)
                    }
                    adjustment("Text size", "textformat.size", $player.preferences.fontSize, 16...34, 1,
                               "\(Int(player.preferences.fontSize)) pt")
                    adjustment(player.preferences.style == .compact ? "Min width" : "Width",
                               "arrow.left.and.right", $player.preferences.width, 340...800, 10,
                               "\(Int(player.preferences.width)) pt")
                    if player.preferences.style != .minimal {
                        adjustment("Shade", "circle.lefthalf.filled", $player.preferences.shade, 0...1, 0.05,
                                   "\(Int((player.preferences.shade * 100).rounded()))%")
                        Toggle("Use album colors", isOn: $player.preferences.artworkColors)
                    }
                }.padding(.top, 10)
            }
            Divider()
            HStack {
                Button("Reset Position") { player.centerPanel() }
                Spacer()
                Button("Quit Lyricall") { NSApp.terminate(nil) }.keyboardShortcut("q")
            }
            .buttonStyle(.plain).foregroundStyle(.secondary)
        }.padding(18).frame(width: 348)
    }

    private var song: some View {
        HStack(spacing: 12) {
            Group {
                if let art = player.artwork.image {
                    Image(decorative: art, scale: 1).resizable().scaledToFill()
                } else {
                    LinearGradient(colors: [Artwork.fallback.primary, Artwork.fallback.secondary],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                        .overlay(Image(systemName: "music.note").font(.title2).foregroundStyle(.white))
                }
            }
            .frame(width: 50, height: 50).clipShape(.rect(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 3) {
                Text(player.track?.title ?? player.status).fontWeight(.semibold)
                if let artist = player.track?.artist, !artist.isEmpty { Text(artist).foregroundStyle(.secondary) }
                if player.track != nil { Text(player.status).font(.caption).foregroundStyle(.secondary) }
            }.lineLimit(1)
            Spacer(minLength: 0)
            if !player.previewing {
                Button { player.refresh() } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.plain).help("Retry lyrics or reconnect player")
            }
        }
    }

    private func adjustment(_ name: String, _ symbol: String, _ value: Binding<Double>,
                            _ range: ClosedRange<Double>, _ step: Double, _ readout: String) -> some View {
        HStack {
            Label(name, systemImage: symbol).frame(width: 88, alignment: .leading)
            Slider(value: value, in: range, step: step) { Text(name) }.labelsHidden().controlSize(.small)
            Text(readout).monospacedDigit().font(.caption).foregroundStyle(.secondary)
                .frame(width: 44, alignment: .trailing)
        }
    }
}
