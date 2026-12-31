import ImageIO
import SwiftUI

/// Preview the operator's tree colors without decoding the full survey image.
struct DemoOrthomosaicView: View {
    var showsZones = false
    var treeMap: FarmGreenIndexItem?
    @State private var preview: CGImage?

    private static let treePreview = thumbnail(at: DemoAssessmentData.treeQuartiles ?? DemoAssessmentData.photo)
    private static let photoPreview = thumbnail(at: DemoAssessmentData.photo)
    private static let zonePreview = thumbnail(at: DemoAssessmentData.zoneBoundaries)

    private static func thumbnail(at url: URL?) -> Task<CGImage?, Never> {
        Task.detached(priority: .userInitiated) {
            guard let url, let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 1_600,
                kCGImageSourceShouldCacheImmediately: true
            ]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        }
    }

    var body: some View {
        Color.black
            .overlay {
                if let preview {
                    Image(decorative: preview, scale: 1)
                        .resizable().scaledToFill()
                        .overlay {
                            if let treeMap, let map = treeMap.orthomosaic {
                                treeBoxes(map, pins: treeMap.pins)
                            }
                        }
                        .scaleEffect(1.55) // Crop the black edges outside the drone survey.
                }
            }
            .clipped()
            .task(id: previewURL) {
                if showsZones {
                    preview = await Self.zonePreview.value
                } else if treeMap != nil {
                    preview = await Self.photoPreview.value
                } else {
                    preview = await Self.treePreview.value
                }
            }
    }

    private var previewURL: URL? {
        if showsZones { return DemoAssessmentData.zoneBoundaries }
        return treeMap == nil ? DemoAssessmentData.treeQuartiles : DemoAssessmentData.photo
    }

    private func treeBoxes(_ map: FarmOrthomosaicMapData, pins: [TreePinItem]) -> some View {
        let colors = Dictionary(uniqueKeysWithValues: pins.map { ($0.id, $0.category.color) })
        return Canvas { context, size in
            let sx = size.width / CGFloat(map.imagePixelWidth)
            let sy = size.height / CGFloat(map.imagePixelHeight)
            for tree in map.trees {
                guard let color = colors["tree-\(tree.id)"], tree.boundingBox.count == 4 else { continue }
                let a = tree.boundingBox[0], b = tree.boundingBox[2]
                let path = Path(CGRect(x: a.x * sx, y: a.y * sy, width: (b.x - a.x) * sx, height: (b.y - a.y) * sy))
                context.fill(path, with: .color(color.opacity(0.58)))
                context.stroke(path, with: .color(color), lineWidth: 0.6)
            }
        }
    }
}
