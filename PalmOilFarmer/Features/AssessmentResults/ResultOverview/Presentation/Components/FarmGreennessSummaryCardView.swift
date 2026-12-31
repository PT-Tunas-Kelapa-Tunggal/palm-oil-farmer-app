import SwiftUI

/// Summary card displaying tree deficiency metrics over the dummy drone image.
public struct FarmGreennessSummaryCardView: View {
    public let title: String
    public let greenness: FarmGreennessSummary
    private let showsDemoPhoto: Bool
    public var onTap: (() -> Void)?

    public init(
        title: String = "Hasil Pemantauan Drone",
        greenness: FarmGreennessSummary,
        showsDemoPhoto: Bool = false,
        onTap: (() -> Void)? = nil
    ) {
        self.title = title
        self.greenness = greenness
        self.showsDemoPhoto = showsDemoPhoto
        self.onTap = onTap
    }

    public var body: some View {
        Button(action: { onTap?() }) {
            ZStack(alignment: .topLeading) {
                // Background Drone NDVI Map
                Color.clear
                    .overlay {
                        if showsDemoPhoto {
                            DemoOrthomosaicView()
                        } else if let uiImage = UIImage(named: "DummyOrthomosaic") {
                            Image(uiImage: uiImage)
                                .resizable()
                                .scaledToFill()
                        } else {
                            LinearGradient(
                                colors: [KropsTheme.surfaceInverseRaised, KropsTheme.surfaceInverse],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        }
                    }

                // Dark gradient overlay to ensure white text readability
                LinearGradient(
                    colors: [Color.black.opacity(0.65), Color.black.opacity(0.35), Color.black.opacity(0.70)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                // Foreground Content
                VStack(alignment: .leading, spacing: 0) {
                    // Header Row
                    HStack(alignment: .center, spacing: 8) {
                        Image(systemName: "leaf.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color.white)

                        Text(title)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color.white)

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.80))
                    }

                    Spacer(minLength: 24)

                    // Value and Description
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\(greenness.affectedTreeCount)")
                                .font(.system(size: 38, weight: .bold))
                                .foregroundStyle(Color.white)

                            Text("dari \(greenness.totalTreeCount) pohon")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.80))
                        }

                        Text(greenness.statusDescription)
                            .font(.system(size: 14))
                            .foregroundStyle(Color.white.opacity(0.80))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(16)
            }
            .frame(height: 181)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: Color.black.opacity(0.04), radius: 10, x: 0, y: 4)
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    FarmGreennessSummaryCardView(
        greenness: ResultOverviewItem.sample.greenness
    )
    .padding()
    .background(KropsTheme.surfaceBackground)
}
