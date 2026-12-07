import AppKit
import InkcrateCore
import InkcrateLibrary
import SwiftUI

struct ASCIIPlateView: View {
    let seed: String
    var columns = 24
    var rows = 14

    @Environment(\.inkcrateTheme) private var theme

    var body: some View {
        Canvas { context, size in
            let lines = ASCIIArt.plate(seed: seed, columns: columns, rows: rows)
            let cellWidth = size.width / CGFloat(columns)
            let cellHeight = size.height / CGFloat(rows)
            let fontSize = min(cellHeight * 1.02, cellWidth / 0.6)
            let font = Font.system(size: fontSize, weight: .regular, design: .monospaced)
            for (row, line) in lines.enumerated() {
                var resolved = context.resolve(Text(verbatim: line).font(font))
                resolved.shading = .color(theme.coverInk.opacity(0.82))
                context.draw(
                    resolved,
                    at: CGPoint(x: 0, y: CGFloat(row) * cellHeight),
                    anchor: .topLeading
                )
            }
        }
        .accessibilityHidden(true)
    }
}

struct AlbumCoverView: View {
    let artHash: String?
    let seed: String

    @EnvironmentObject private var model: AppModel
    @Environment(\.inkcrateTheme) private var theme
    @State private var image: NSImage?

    var body: some View {
        ZStack {
            theme.coverBackground
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ASCIIPlateView(seed: seed, columns: 22, rows: 13)
                    .padding(10)
            }
        }
        .clipped()
        .overlay(Rectangle().strokeBorder(theme.rule, lineWidth: 1))
        .task(id: artHash) {
            image = nil
            guard let data = await model.artworkData(artHash), let loaded = NSImage(data: data) else {
                return
            }
            image = loaded
        }
        .accessibilityHidden(true)
    }
}

struct MiniCoverView: View {
    let artHash: String?
    let seed: String

    @Environment(\.inkcrateTheme) private var theme

    var body: some View {
        AlbumCoverView(artHash: artHash, seed: seed)
            .frame(width: 48, height: 48)
            .background(theme.panel)
    }
}
