import SwiftUI

/// Layout of the "Profil Kebun" screen only (map header, metrics, cards).
struct GardenProfileContentView: View {
    let garden: Garden
    var referenceMapImage: String? = nil
    var metrics: GardenDisplayMetrics? = nil
    var showsHeader = true
    var profileJustSaved = false
    /// Text of the save notice; defaults to the first-save wording.
    var savedNotice: String? = nil
    let currentReviewStatus: ReviewStatus?
    let isComplete: Bool
    let onBack: () -> Void
    let onEditGarden: () -> Void
    let onEditProfile: () -> Void
    let onReviewAction: () -> Void
    let onViewSummary: () -> Void
    let onViewReviewInformation: () -> Void
    /// Opens the read-only "Identitas Kebun" page; without it the row opens the edit form.
    var onViewIdentity: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil
    var assessmentContactName: String? = nil
    var assessmentResultsState: AssessmentResultsViewModel.State? = nil
    var assessmentCompletedAt: Date? = nil
    var assessmentResultByteCount: Int64? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var assessmentStatus: AssessmentReviewStatusCard.Status? {
        if garden.isDemo { return .demo }
        if let assessmentResultsState { return .results(assessmentResultsState) }
        if currentReviewStatus == .completed {
            return .finished(completedAt: assessmentCompletedAt, byteCount: assessmentResultByteCount)
        }
        if let assessmentContactName { return .inReview(contactName: assessmentContactName) }
        return nil
    }

    private var usesLightAssessmentLayout: Bool {
        colorScheme == .light
    }

    var body: some View {
        let assessmentStatus = self.assessmentStatus
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    if showsHeader {
                        hero(topInset: geometry.safeAreaInsets.top)
                    } else {
                        map.frame(height: 201)
                    }
                    if usesLightAssessmentLayout {
                        VStack(spacing: -32) {
                            GardenMetricsView(garden: garden, metrics: metrics, usesAssessmentBand: true)
                            Group {
                                if let assessmentStatus {
                                    assessmentCard(assessmentStatus)
                                } else if isComplete && currentReviewStatus == nil {
                                    lightReadyCard
                                } else if !isComplete {
                                    lightCompletionCard
                                } else {
                                    readyCard
                                }
                            }
                            .zIndex(1)
                        }
                        .padding(.horizontal, 12)
                        .padding(.top, showsHeader ? -40 : 16)

                        if isComplete || assessmentStatus != nil {
                            dataSection
                                .padding(.horizontal, 16)
                                .padding(.top, 8)
                                .padding(.bottom, 48)
                        } else {
                            Color.clear.frame(height: 48)
                        }
                    } else {
                        GardenMetricsView(garden: garden, metrics: metrics)
                            .padding(.horizontal, 16)
                            .padding(.top, showsHeader ? -37 : 16)

                        VStack(spacing: 8) {
                            if let assessmentStatus {
                                assessmentCard(assessmentStatus)
                                if assessmentStatus.phase == .inReview {
                                    dataRow("Lihat Profil Kebun", subtitle: "Riwayat panen dan pemupukan",
                                            symbol: "leaf", action: onViewSummary)
                                        .transition(.opacity)
                                } else {
                                    dataSection
                                        .transition(.opacity)
                                }
                            } else if !isComplete && currentReviewStatus != nil {
                                lightCompletionCard
                            } else if isComplete {
                                readyCard
                                dataSection
                            } else {
                                GardenProfileCompletionCard(onComplete: onEditProfile)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 48)
                    }
                }
                .animation(reduceMotion || assessmentResultsState == nil ? nil : .smooth(duration: 0.35),
                           value: assessmentStatus?.phase)
            }
            .scrollIndicators(.hidden)
            .ignoresSafeArea(edges: showsHeader ? .top : [])
        }
        .background(KropsTheme.surfaceBackground.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private func assessmentCard(_ status: AssessmentReviewStatusCard.Status) -> some View {
        AssessmentReviewStatusCard(
            status: status,
            completedAt: assessmentCompletedAt,
            expectedByteCount: assessmentResultByteCount,
            onAction: onReviewAction
        )
    }

    private var map: some View {
        GardenMapView(boundary: garden.boundary, referenceImage: referenceMapImage)
    }

    /// Keeps the boundary below the title row and above the metrics band that overlaps the map.
    private func heroMap(topInset: CGFloat) -> some View {
        GardenMapView(boundary: garden.boundary, referenceImage: referenceMapImage,
                      contentInsets: EdgeInsets(top: topInset + 60, leading: 24, bottom: 56, trailing: 24),
                      zoomOut: 1.1)
    }

    private func hero(topInset: CGFloat) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 16) {
                Button(action: onBack) {
                    // The icon stays inside its 44 pt touch target at every text size.
                    Image(systemName: "chevron.left").font(.system(size: 22)).foregroundStyle(KropsTheme.labelPrimary)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain).glassEffect(.regular.interactive(), in: Circle())
                .accessibilityLabel("Kembali")
                VStack(spacing: 0) {
                    Text(garden.name).font(.headline)
                    Text(garden.locationName).font(.subheadline).foregroundStyle(.white.opacity(0.7))
                }
                .frame(maxWidth: .infinity)
                if garden.isDemo {
                    Color.clear.frame(width: 44, height: 44)
                } else {
                    Menu {
                        Button("Ubah data kebun", systemImage: "pencil", action: onEditGarden)
                        if let onDelete { Button("Hapus kebun", systemImage: "trash", role: .destructive, action: onDelete).tint(KropsTheme.statusCritical) }
                    } label: {
                        Image(systemName: "ellipsis").font(.title2).foregroundStyle(KropsTheme.labelPrimary).frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain).glassEffect(.regular.interactive(), in: Circle())
                    .accessibilityLabel("Pilihan kebun")
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.top, topInset)
            // Let long names and accessibility text expand the map header naturally.
            Spacer(minLength: 160)
        }
        .frame(minHeight: 360)
        .background {
            heroMap(topInset: topInset)
                .overlay(alignment: .top) {
                    // Satellite imagery needs a dark scrim for readable white map labels.
                    LinearGradient(colors: [KropsTheme.surfaceInverse.opacity(0.4), KropsTheme.surfaceInverse.opacity(0)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 140)
                        .allowsHitTesting(false)
                }
                .overlay(alignment: .bottom) {
                    // Clear until the last ~40 pt, which the metrics band mostly covers (Sketch "Gradasi Bawah").
                    LinearGradient(
                        stops: [
                            .init(color: KropsTheme.surfaceBackground.opacity(0), location: 0.76),
                            .init(color: KropsTheme.surfaceBackground, location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 160)
                    .allowsHitTesting(false)
                }
        }
        // The app tints controls orange; menu icons are black like native menus. Delete is tinted red below,
        // because a destructive role only colours the text, while the icon follows the tint.
        .tint(KropsTheme.labelPrimary)
        .contextMenu {
            if !garden.isDemo {
                Button("Ubah data kebun", systemImage: "pencil", action: onEditGarden)
                if let onDelete { Button("Hapus kebun", systemImage: "trash", role: .destructive, action: onDelete).tint(KropsTheme.statusCritical) }
            }
        }
    }

    /// After saving, the rows sit in a grey container topped by the save notice
    /// (Sketch "Profil Kebun / Detail Kebun / Profile Saved"); the section header stays outside it.
    private var dataSection: some View {
        VStack(spacing: 8) {
            GardenProfileSectionHeader(title: "Data Kebun", message: garden.isDemo
                ? "Contoh identitas dan riwayat kebun."
                : "Data yang Anda isi dan menjadi dasar hasil peninjauan.")
                .padding(.top, 8)
            VStack(spacing: 0) {
                if profileJustSaved {
                    GardenSavedNotice(text: savedNotice ?? "Profil kebun baru saja disimpan")
                        .padding(.horizontal, 10).padding(.top, 10).padding(.bottom, 8)
                }
                VStack(spacing: 8) {
                    dataRow("Identitas Kebun", subtitle: "Lokasi, luas, tahun tanam, jenis tanah", symbol: "square.dashed.inset.filled", action: onViewIdentity ?? onEditGarden)
                    dataRow("Riwayat Panen dan Pemupukan", subtitle: "Dasar perhitungan kondisi hara", symbol: "doc.text", action: onViewSummary)
                }
            }
            .padding(.horizontal, profileJustSaved ? 8 : 0)
            .padding(.bottom, profileJustSaved ? 8 : 0)
            .background(profileJustSaved ? KropsTheme.surfaceControl : .clear, in: RoundedRectangle(cornerRadius: 24))
        }
        .foregroundStyle(KropsTheme.labelPrimary)
    }

    private func dataRow(_ title: String, subtitle: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.subheadline).foregroundStyle(.secondary)
                    .frame(width: 36, height: 36).background(KropsTheme.fillBlack8, in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline)
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.subheadline).foregroundStyle(.tertiary)
            }
            .padding(16).frame(minHeight: 76)
            .background(KropsTheme.surfaceCard, in: RoundedRectangle(cornerRadius: 24))
        }.buttonStyle(.plain)
    }

    private var readyCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.seal.fill").font(.system(size: 36))
                .foregroundStyle(KropsTheme.accentHero).frame(height: 41).accessibilityHidden(true)
            Text(currentReviewStatus == nil ? "Kebun Siap Ditinjau" : "Peninjauan Kebun").font(.title2.bold())
            Text(currentReviewStatus == nil
                 ? "Profil kebun sudah lengkap. Ajukan peninjauan agar petugas memeriksa seluruh pohon di kebun Anda dan memberi rekomendasi pupuk yang lebih tepat."
                 : "Profil kebun sudah diajukan. Lihat perkembangan atau hasil peninjauan kebun Anda.")
                .font(.body).foregroundStyle(.secondary)
            Button(action: onViewReviewInformation) {
                HStack(spacing: 4) {
                    Text("Tentang Peninjauan Kebun")
                    Image(systemName: "info.circle").foregroundStyle(KropsTheme.accentHero)
                }.font(.subheadline).foregroundStyle(KropsTheme.labelPrimary).padding(.vertical, 4)
            }.buttonStyle(.plain)
            GardenProfileActionButton(
                title: reviewTitle,
                action: onReviewAction
            )
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 20)
        .background(KropsTheme.surfaceCard, in: RoundedRectangle(cornerRadius: 24))
    }

    private var lightReadyCard: some View {
        AssessmentGardenStatusCard {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 38, weight: .semibold))
                .foregroundStyle(KropsTheme.accentHero)
                .frame(height: 44)
                .accessibilityHidden(true)

            VStack(spacing: 12) {
                Text("Kebun Siap Ditinjau")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Text("Profil kebun sudah lengkap. Ajukan peninjauan agar petugas memeriksa seluruh pohon di kebun Anda dan memberi rekomendasi pupuk yang lebih tepat.")
                    .font(.body)
                    .foregroundStyle(KropsTheme.labelSecondary)
            }

            Button(action: onViewReviewInformation) {
                HStack(spacing: 5) {
                    Text("Tentang Peninjauan Kebun")
                    Image(systemName: "info.circle")
                        .foregroundStyle(KropsTheme.accentHero)
                }
                .font(.subheadline)
                .foregroundStyle(KropsTheme.labelPrimary)
            }
            .buttonStyle(.plain)
        } actions: {
            Button(action: onReviewAction) {
                Text("Ajukan Peninjauan")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .frame(minHeight: 52)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white)
            .glassEffect(.regular.tint(KropsTheme.surfaceInverse).interactive(), in: Capsule())
        }
    }

    private var lightCompletionCard: some View {
        AssessmentGardenStatusCard {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Lengkapi profil kebun")
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text("Isi riwayat panen dan pemupukan agar hasil peninjauan lebih sesuai dengan kebun Anda.")
                        .font(.body)
                        .foregroundStyle(KropsTheme.labelSecondary)
                }
                completionExplanation(
                    "Riwayat Panen",
                    message: "Membantu memperkirakan kebutuhan kebun dari hasil panen yang sudah didapat.",
                    symbol: "chart.xyaxis.line"
                )
                completionExplanation(
                    "Riwayat Pemupukan",
                    message: "Menjadi pembanding antara pupuk yang sudah diberikan dan kebutuhan kebun.",
                    symbol: "leaf"
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .multilineTextAlignment(.leading)
        } actions: {
            Button(action: currentReviewStatus == nil ? onEditProfile : onReviewAction) {
                Text(currentReviewStatus == nil ? "Lengkapi Profil Kebun" : "Lihat Status Peninjauan")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .frame(minHeight: 52)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white)
            .glassEffect(.regular.tint(KropsTheme.surfaceInverse).interactive(), in: Capsule())
        }
    }

    private func completionExplanation(_ title: String, message: String, symbol: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(KropsTheme.accentHero)
                .frame(width: 36, height: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .fontWeight(.semibold)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(KropsTheme.labelSecondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var reviewTitle: String {
        switch currentReviewStatus {
        case nil: "Ajukan Peninjauan"
        case .completed: "Lihat hasil peninjauan"
        default: "Lihat status peninjauan"
        }
    }
}

#if DEBUG
#Preview("Profil kebun · Belum lengkap") {
    GardenProfileCanvasFixtures.content(complete: false)
}
#Preview("Profil kebun · Siap ditinjau") {
    GardenProfileCanvasFixtures.content(complete: true)
}
#endif
