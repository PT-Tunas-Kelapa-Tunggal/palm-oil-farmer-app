import SwiftUI

struct ContentView: View {
    @Namespace private var fertilizerScheduleTransition
    @State private var store: GardenStore
    @State private var dashboardViewModel: DashboardViewModel
    @State private var coordinator: AppCoordinator
    @State private var identityGarden: Garden?
    private let registrationFactory: GardenRegistrationFactory
    private let mappingFactory: GardenMappingFactory
    private let profileFactory: GardenProfileFactory

    init(store: GardenStore, dashboardViewModel: DashboardViewModel, coordinator: AppCoordinator,
         registrationFactory: GardenRegistrationFactory, mappingFactory: GardenMappingFactory,
         profileFactory: GardenProfileFactory) {
        _store = State(initialValue: store)
        _dashboardViewModel = State(initialValue: dashboardViewModel)
        _coordinator = State(initialValue: coordinator)
        self.registrationFactory = registrationFactory
        self.mappingFactory = mappingFactory
        self.profileFactory = profileFactory
    }

    var body: some View {
        @Bindable var coordinator = coordinator
        NavigationStack(path: $coordinator.path) {
            DashboardView(viewModel: dashboardViewModel)
                .safeAreaInset(edge: .bottom) {
                    if store.remoteLoadFailed && store.gardens.isEmpty && store.drafts.isEmpty {
                        Text("Kebun dari iCloud belum termuat. Tarik ke bawah untuk mencoba lagi.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding()
                    }
                }
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: AppRoute.self) { route in
                    destination(for: route)
                        .toolbar(.hidden, for: .tabBar)
                }
        }
        .task {
            await dashboardViewModel.refresh()
        }
        .environment(store)
        .environment(coordinator)
        .sheet(item: $coordinator.registrationSheet, onDismiss: coordinator.registrationDidDismiss) { sheet in
            RegistrationIntroView(viewModel: registrationFactory.makeViewModel(
                initialStep: sheet == .guide ? .guide : .search,
                onLocate: coordinator.locatedGarden, onCancel: coordinator.cancelRegistration
            ))
        }
        .fullScreenCover(item: $coordinator.mappingLocation, onDismiss: coordinator.mappingDidDismiss) { location in
            GardenBoundaryView(viewModel: mappingFactory.makeViewModel(location: location, onFinish: coordinator.mappingFinished))
        }
        .alert("Data kebun", isPresented: Binding(
            get: { store.errorMessage != nil && coordinator.mappingLocation == nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("Mengerti", role: .cancel) { store.errorMessage = nil }
        } message: {
            Text(store.errorMessage ?? "")
        }
    }

    // A remote refresh can replace the dashboard example while its profile is still open.
    private func displayGarden(_ id: UUID) -> Garden? {
        id == DemoGarden.id ? DemoGarden.garden : store.gardens.first { $0.id == id }
    }

    @ViewBuilder
    private func destination(for route: AppRoute) -> some View {
        switch route {
        case .gardenProfile(let id):
            if let garden = displayGarden(id) {
                GardenProfileScreen(
                    viewModel: profileFactory.makeViewModel(garden: garden),
                    onOpenRequestAssessment: {
                        coordinator.openRequestAssessment(id)
                    },
                    onOpenResultOverview: {
                        coordinator.openResultOverview(gardenId: id.uuidString)
                    },
                    onOpenNutrientCondition: {
                        coordinator.openNutrientCondition(gardenId: id.uuidString)
                    },
                    onOpenFertilizerEstimation: {
                        coordinator.openFertilizerEstimation(gardenId: id.uuidString)
                    }
                )
            } else {
                ContentUnavailableView("Kebun Tidak Ditemukan", systemImage: "leaf.fill")
            }
        case .gardenHistory(let id):
            if let garden = displayGarden(id) {
                GardenHistoryDestination(
                    garden: garden,
                    onBack: { coordinator.pop() },
                    onSave: { store.update($0) }
                )
            } else {
                ContentUnavailableView("Kebun Tidak Ditemukan", systemImage: "leaf.fill")
            }
        case .requestAssessment(let id):
            if let garden = store.gardens.first(where: { $0.id == id }) {
                AssessmentRequestFlow(
                    gardenID: garden.id,
                    gardenName: garden.name,
                    areaHectares: max(garden.boundary.areaHectares, 0.1),
                    contactRepository: DeviceAssessmentContactRepository(),
                    submissionRepository: CloudKitAssessmentSubmissionRepository(gardenStore: store),
                    onSubmitted: {},
                    onClose: {
                        coordinator.pop()
                    }
                )
            } else {
                ContentUnavailableView("Kebun Tidak Ditemukan", systemImage: "leaf.fill")
            }
        case .resultOverview(let gardenId):
            let garden = UUID(uuidString: gardenId).flatMap(displayGarden)
            ResultOverviewView(
                viewModel: ResultOverviewViewModel(
                    repository: gardenId == DemoGarden.id.uuidString ? DemoAssessmentRepository.shared : CloudKitResultOverviewRepository(
                        containerIdentifier: AppConfiguration.cloudKitContainerIdentifier
                    ),
                    farmGreenIndexRepository: gardenId == DemoGarden.id.uuidString ? DemoAssessmentRepository.shared : CloudKitFarmGreenIndexRepository(
                        containerIdentifier: AppConfiguration.cloudKitContainerIdentifier,
                        loadsOrthomosaicImage: true
                    ),
                    gardenId: gardenId,
                    gardenName: garden?.name,
                    locationName: garden?.locationName
                ),
                gardenBoundaryCoordinates: garden?
                    .boundary.points.map { FarmMapCoordinate(latitude: $0.latitude, longitude: $0.longitude) } ?? [],
                onBack: {
                    coordinator.pop()
                },
                onOpenFertilizerSchedule: {
                    coordinator.openFertilizerSchedule(gardenId: gardenId)
                },
                fertilizerScheduleTransitionNamespace: fertilizerScheduleTransition,
                onOpenNutrientCondition: {
                    coordinator.openNutrientCondition(gardenId: gardenId)
                },
                onOpenFarmGreenness: {
                    coordinator.openFarmGreenIndex(gardenId: gardenId)
                },
                onOpenFertilizerEstimation: {
                    coordinator.openFertilizerEstimation(gardenId: gardenId)
                },
                onOpenGardenIdentity: {
                    identityGarden = garden
                },
                onOpenGardenLogs: {
                    guard let id = UUID(uuidString: gardenId) else { return }
                    coordinator.openGardenHistory(id)
                }
            )
            // Results are based on this data, so it opens read-only (Sketch "Identitas Kebun / Locked").
            .navigationDestination(isPresented: Binding(
                get: { identityGarden != nil },
                set: { if !$0 { identityGarden = nil } }
            )) {
                if let identityGarden {
                    GardenIdentityView(garden: identityGarden, isLocked: true, onBack: { self.identityGarden = nil })
                }
            }
        case .fertilizerSchedule(let gardenId):
            if let gardenID = UUID(uuidString: gardenId) {
                FertilizerScheduleView(
                    viewModel: FertilizerScheduleViewModel(
                        gardenID: gardenID,
                        repository: gardenID == DemoGarden.id ? DemoAssessmentRepository.shared : CloudKitFertilizerScheduleRepository(
                            containerIdentifier: AppConfiguration.cloudKitContainerIdentifier
                        )
                    ),
                    mapRepository: gardenID == DemoGarden.id ? DemoAssessmentRepository.shared : CloudKitFertilizingMapRepository(
                        containerIdentifier: AppConfiguration.cloudKitContainerIdentifier
                    ),
                    garden: displayGarden(gardenID)
                )
                .navigationTransition(.zoom(sourceID: gardenId, in: fertilizerScheduleTransition))
            } else {
                ContentUnavailableView("Kebun Tidak Ditemukan", systemImage: "leaf.fill")
            }
        case .nutrientCondition(let gardenId):
            NutrientConditionView(
                viewModel: NutrientConditionViewModel(
                    repository: gardenId == DemoGarden.id.uuidString ? DemoAssessmentRepository.shared : CloudKitNutrientConditionRepository(
                        containerIdentifier: AppConfiguration.cloudKitContainerIdentifier
                    ),
                    gardenId: gardenId
                ),
                onBack: {
                    coordinator.pop()
                },
                onOpenFertilizerEstimation: {
                    coordinator.openFertilizerEstimation(gardenId: gardenId)
                }
            )
        case .farmGreenIndex(let gardenId):
            FarmGreenIndexView(
                viewModel: FarmGreenIndexViewModel(
                    gardenId: gardenId,
                    repository: gardenId == DemoGarden.id.uuidString ? DemoAssessmentRepository.shared : CloudKitFarmGreenIndexRepository(
                        containerIdentifier: AppConfiguration.cloudKitContainerIdentifier,
                        loadsOrthomosaicImage: true
                    )
                ),
                onBack: {
                    coordinator.pop()
                }
            )
        case .fertilizerEstimation(let gardenId):
            FertilizerEstimationView(
                viewModel: FertilizerEstimationViewModel(
                    repository: gardenId == DemoGarden.id.uuidString ? DemoAssessmentRepository.shared : CloudKitFertilizerEstimationRepository(
                        containerIdentifier: AppConfiguration.cloudKitContainerIdentifier
                    ),
                    gardenId: gardenId
                ),
                onBack: {
                    coordinator.pop()
                }
            )
        #if DEBUG
        case .developerMode:
            DeveloperModeView(gardenCount: store.gardens.count, draftCount: store.drafts.count) {
                coordinator.returnHome()
                store.eraseAll()
            }
        #endif
        }
    }
}

private struct GardenHistoryDestination: View {
    let garden: Garden
    let onBack: () -> Void
    let onSave: (Garden) -> Bool
    @State private var isEditing = false

    var body: some View {
        GardenProfileSummaryView(garden: garden, onClose: onBack, onEdit: { isEditing = true })
            .navigationDestination(isPresented: $isEditing) {
                GardenProfileEditorView(
                    viewModel: GardenProfileEditorViewModel(
                        garden: garden,
                        onSave: { harvest, frequency, fertilizers in
                            var updated = garden
                            updated.harvestRecord = harvest
                            updated.fertilizationFrequencyPerYear = frequency
                            updated.fertilizerRecords = fertilizers
                            updated.profileUpdatedAt = .now
                            return onSave(updated)
                        },
                        onSaved: { isEditing = false }
                    ),
                    onClose: { isEditing = false }
                )
            }
    }
}

#if DEBUG
#Preview {
    let dependencies = AppDependencies.preview()
    ContentView(store: dependencies.gardenStore,
                dashboardViewModel: dependencies.dashboardViewModel,
                coordinator: dependencies.coordinator,
                registrationFactory: dependencies.registrationFactory,
                mappingFactory: dependencies.mappingFactory,
                profileFactory: dependencies.profileFactory)
        .environment(\.farmerReviewRepository, dependencies.reviewRepository)
}
#endif
