import Foundation
import ImageIO
import MapKit
import Testing
@testable import PalmOilFarmer

@MainActor
struct DemoGardenTests {
    @Test func emptyDashboardOffersOneLocalResultBeforeAndAfterRefresh() async throws {
        let dependencies = AppDependencies(
            modelContainer: AppConfiguration.makeModelContainer(inMemory: true),
            reviewRepository: ReviewRepositoryStub(),
            registrationServices: makeTestRegistrationServices,
            mappingAuthorization: makeTestMappingAuthorization
        )
        let store = dependencies.gardenStore
        let dashboard = dependencies.dashboardViewModel
        let garden = DemoGarden.garden
        #expect(dashboard.viewState(showsFilter: false).items.map(\.id) == [garden.id])
        #expect(garden.boundary.isValid)
        let report = try DemoAssessmentData.bundled.get().profile
        let points = garden.boundary.points
        #expect(points.count == 14)
        #expect(points.first == GardenCoordinate(latitude: 1.1100912938487986, longitude: 104.5991033296536))
        #expect(points.last == GardenCoordinate(latitude: 1.1102523468255554, longitude: 104.60010884324365))
        #expect(abs(garden.boundary.areaHectares - report.areaHa) < 0.000001)
        let latitude = points.map(\.latitude).reduce(0, +) / Double(points.count)
        let longitude = points.map(\.longitude).reduce(0, +) / Double(points.count)
        #expect(abs(latitude - report.scheduleCenter.latitude) < 1e-10)
        #expect(abs(longitude - report.scheduleCenter.longitude) < 1e-10)
        #expect(garden.plantingYear == 2010)
        #expect(garden.harvestRecord == nil)
        #expect(garden.fertilizationFrequencyPerYear == 2)
        #expect(garden.fertilizerRecords?.first?.name == "NPK 16-16-16")
        #expect(garden.fertilizerRecords?.first?.doseKgPerTree == 0.8)
        #expect(abs(garden.boundary.perimeterMeters - 866.52) < 0.1)
        await dashboard.refresh()
        await dashboard.refresh()
        let items = dashboard.viewState(showsFilter: false).items
        #expect(items.count == 1)
        guard case .garden(let card) = try #require(items.first) else {
            Issue.record("Expected a ready-to-open garden")
            return
        }
        #expect(card.stage == .results(downloaded: true))
        #expect(!card.requiresOnlineConnection)
        let offline = NetworkMonitor()
        offline.mockConnectionStatus = false
        let offlineDashboard = DashboardViewModel(
            repository: DashboardRepository(store: store), networkMonitor: offline,
            onEvent: dependencies.coordinator.handle
        )
        offlineDashboard.selectGarden(card)
        #expect(!offlineDashboard.showsNoConnectionSheet)
        #expect(dependencies.coordinator.path == [.gardenProfile(garden.id)])
        let profile = dependencies.profileFactory.makeViewModel(garden: garden)
        #expect(!profile.canDelete)
        #expect(profile.observeReviewUpdates() == nil)
        #expect(profile.reviewViewModel.action(for: garden) == .results)
        #expect(store.gardens.isEmpty && store.drafts.isEmpty)
        #expect(store.garden(for: garden.id) == nil)
    }

    @Test func userDraftsAndRemoteGardensReplaceTheExample() async {
        let garden = Garden(id: UUID(), name: "Asli", locationName: "Riau",
                            boundary: DemoGarden.garden.boundary, plantingYear: 2015, soilType: .mineral)
        let remote = PlantationReviewRequest(garden: garden, contact: .init(name: "Uji", phone: "", address: ""))
        let store = makeTestGardenStore(in: AppConfiguration.makeModelContainer(inMemory: true),
                                        repository: ReviewRepositoryStub(requests: [remote]))
        let dashboard = DashboardRepository(store: store)
        let draft = GardenDraft(name: "Draf", subtitle: "Riau", coordinate: .init(latitude: 1, longitude: 104))
        #expect(store.addDraft(draft))
        #expect(dashboard.gardens.isEmpty)
        #expect(dashboard.deleteDraft(id: draft.id))
        #expect(dashboard.gardens.map(\.id) == [DemoGarden.id])
        #expect(store.add(garden))
        #expect(dashboard.gardens.map(\.id) == [garden.id])
        await dashboard.refresh()
        #expect(dashboard.gardens.map(\.id) == [garden.id])
        #expect(dashboard.gardens.first?.reviewStatus == .submitted)
    }

    @Test func bundledAssessmentMatchesTheMapAndDetailScreens() async throws {
        let repository = DemoAssessmentRepository()
        let id = DemoGarden.id.uuidString
        let model = ResultOverviewViewModel(repository: repository, farmGreenIndexRepository: repository, gardenId: id)
        await model.load()
        let overview = try #require(model.overview)
        #expect(overview.periods.map(\.month) == ["Mar", "Sep"])
        #expect(overview.nutrients.map(\.status) == [.berlebih, .berlebih, .kurang, .kurang])
        let farm = try await repository.fetchFarmGreenIndex(for: id)
        let map = try #require(farm.orthomosaic)
        let url = try #require(map.imageURL)
        #expect(FileManager.default.fileExists(atPath: url.path))
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let props = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        #expect(props[kCGImagePropertyPixelWidth] as? Int == map.imagePixelWidth)
        #expect(props[kCGImagePropertyPixelHeight] as? Int == map.imagePixelHeight)
        #expect(map.imagePixelWidth == 13038 && map.imagePixelHeight == 14216)
        #expect(map.trees.count == 296 && map.zones.count == 46)
        #expect(Set(map.trees.map(\.id)).count == 296)
        #expect(farm.treesToPayAttentionCount == 222)
        #expect(farm.categories.filter { $0.treeCount == 74 }.count == 4)
        #expect(farm.pins.allSatisfy { (0...1).contains($0.coordinateX) && (0...1).contains($0.coordinateY) })
        #expect(farm.pins.count == map.trees.count)
        #expect(overview.greenness.totalTreeCount == map.trees.count)
        #expect(overview.greenness.affectedTreeCount == 148)
        let fertilizing = try await repository.fetchMap(for: id)
        #expect(fertilizing.orthomosaic == map)
        #expect(fertilizing.totalZoneCount == 46)
        #expect(abs(fertilizing.totalDoseKg * 2 - 603.105717) < 0.000001)
        let urea = try await repository.selectFertilizer(fertilizerId: "urea", for: id)
        #expect(abs(urea.totalDoseKg * 2 - 319.488774) < 0.000001)
        let estimate = try await repository.fetchEstimation(for: id)
        #expect(overview.fertilizerEstimation.totalCost == estimate.totalCost)
        #expect(estimate.totalCost == 10_470_000 && estimate.budgetLimit == 9_623_308)
        #expect(estimate.npkOptions.count == 4 && estimate.selectedNPKId == "NPK-12-6-22-3")
    }

    @Test func monitoringLayersMatchTheSurveyAndAllowTreeFiltering() async throws {
        let model = FarmGreenIndexViewModel(gardenId: DemoGarden.id.uuidString, repository: DemoAssessmentRepository())
        await model.load()
        let farm = try #require(model.item)
        let map = try #require(farm.orthomosaic)
        #expect(map.farmBoundary.map { GardenCoordinate(latitude: $0.latitude, longitude: $0.longitude) }
                == DemoGarden.garden.boundary.points)
        let trees = try #require(DemoAssessmentData.treeQuartiles)
        let zones = try #require(map.zoneBoundaryURL)
        #expect(map.imageURL?.lastPathComponent == "DemoOrthomosaic.jpeg")
        #expect(trees.lastPathComponent == "DemoTreeQuartiles.jpeg")
        #expect(zones.lastPathComponent == "DemoZoneBoundaries.jpeg")
        for url in [trees, zones] {
            let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
            let props = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
            let width = try #require(props[kCGImagePropertyPixelWidth] as? Int)
            let height = try #require(props[kCGImagePropertyPixelHeight] as? Int)
            #expect(height == 4096)
            #expect(abs(Double(width) - Double(map.imagePixelWidth * height) / Double(map.imagePixelHeight)) < 1)
        }
        let pin = try #require(farm.pins.first)
        model.selectPin(pin)
        #expect(model.sheetState == .detail(pin.category))
        model.selectAreaDivision(.perZona)
        #expect(model.selectedPin == nil)
        model.selectCategory(pin.category)
        #expect(model.selectedAreaDivision == .perPohon)
    }

    @Test func defaultTreeMapDrawsAllBoxesAndRestoresThemAfterSwitchingZones() async throws {
        let farm = try await DemoAssessmentRepository().fetchFarmGreenIndex(for: DemoGarden.id.uuidString)
        let data = try #require(farm.orthomosaic)
        let view = MKMapView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let coordinator = OrthomosaicMapKitView.Coordinator()
        func draw(zones: Bool) -> [MKPolygon] {
            coordinator.update(view, data: data, pins: farm.pins, selectedPin: nil, selectedCategory: nil,
                               showsZones: zones, showsTrees: !zones, onSelectPin: { _ in })
            return view.overlays.compactMap { $0 as? MKPolygon }
        }
        let boxes = draw(zones: false)
        #expect(boxes.count == 296)
        #expect(boxes.allSatisfy { $0.pointCount == 4 })
        #expect(Set(boxes.compactMap(\.title)) == Set(farm.pins.map(\.id)))
        #expect(draw(zones: true).isEmpty)
        #expect(draw(zones: false).count == 296)
    }

    @Test func exportedScheduleAndNutrientsRetainOriginalUnits() async throws {
        let repository = DemoAssessmentRepository()
        let schedule = try await repository.fetchSchedule(gardenID: DemoGarden.id)
        let date = DateFormatter()
        date.locale = Locale(identifier: "en_US_POSIX")
        date.timeZone = TimeZone(identifier: "Asia/Jakarta")
        date.dateFormat = "yyyy-MM-dd"
        #expect(schedule.periods.map { date.string(from: $0.startDate) } == ["2027-03-01", "2027-09-01"])
        #expect(schedule.periods.map { date.string(from: $0.endDate) } == ["2027-04-30", "2027-10-31"])
        for period in schedule.periods {
            #expect(period.steps.map(\.quantityKg) == [596.5, 225, 307.5])
            #expect(period.steps.map(\.name) == ["Dolomit", "NPK 12-6-22-3", "Urea"])
            #expect(period.steps[1].gapBefore == FertilizerGap(minDays: 14, maxDays: 28))
            #expect(period.steps[2].gapBefore == FertilizerGap(minDays: 1, maxDays: nil))
        }
        let hara = try await repository.fetchNutrientCondition(for: DemoGarden.id.uuidString)
        #expect(hara.nutrients.compactMap { $0.comparison?.currentPracticeValue } == [31, 14, 26, 0])
        #expect(hara.nutrients.compactMap { $0.comparison?.requiredValue } == [22, 2, 27, 3])
    }

    @Test func secondPeriodOpensZonedSpreaderForDolomiteAndUrea() async throws {
        let repository = DemoAssessmentRepository()
        let schedule = FertilizerScheduleViewModel(gardenID: DemoGarden.id, repository: repository)
        await schedule.load()
        guard case .loaded(let presentation) = schedule.state else {
            Issue.record("Demo schedule should load")
            return
        }
        let period = try #require(presentation.sheets.values.first { $0.title == "Pemupukan 2" })
        for row in period.rows {
            guard case .step(let step) = row else { continue }
            schedule.openPeriod(period.id)
            schedule.closePeriod()
            schedule.selectStep(step.id)
            guard case .fertilizingMap(let id, let name, let active) = schedule.destination else {
                Issue.record("Expected a dose map for \(step.name)")
                return
            }
            #expect(id == DemoGarden.id && name == step.name)
            let model = FertilizingMapViewModel(repository: repository, gardenId: id,
                                               initialFertilizerName: name, isInPeriod: active)
            await model.load()
            let item = try #require(model.item)
            if name.hasPrefix("NPK") {
                #expect(!item.hasZoneSpecificDoses && model.areaDivision == .wholeFarm)
                continue
            }
            #expect(item.selectedFertilizer.name == (name == "Dolomit" ? "Dolomite" : "Urea"))
            #expect(item.hasZoneSpecificDoses && model.areaDivision == .perZona)
            let assessment = SpreaderAssessmentZones.make(from: item)
            #expect(assessment.zones.map(\.id) == Array(1...46))
            #expect(assessment.plans.values.reduce(0) { $0 + $1.treeCount } == 296)
            for zone in item.zones {
                #expect(assessment.plans[zone.id]?.totalKg == zone.doseKg)
            }
        }
    }

    @Test func demoSpreaderUsesOnlyItsSimulatedDeviceAndStopsOnExit() throws {
        let session = DemoSpreaderSession()
        #expect(SpreaderModePanelState(session) == .notConnected)
        session.startScan()
        #expect(SpreaderModePanelState(session) == .found)
        let device = try #require(session.discovered.first)
        session.connect(to: UUID())
        #expect(session.connection != .ready)
        session.connect(to: device.id)
        #expect(SpreaderModePanelState(session) == .ready)
        #expect(session.dispense(liters: 0.1, zoneID: 12))
        #expect(SpreaderModePanelState(session) == .dispensing)
        session.disconnect()
        #expect(session.lastFinished?.completed == false)
        #expect(session.lastFinished?.zoneID == 12)
        #expect(session.run == nil && session.connection == .idle)
    }

    @Test func savedDemoChoiceMatchesScheduleAndMapWithoutChangingOtherSessions() async throws {
        let repository = DemoAssessmentRepository()
        let id = DemoGarden.id.uuidString
        let original = try await repository.fetchEstimation(for: id)
        let option = try #require(original.npkOptions.first { $0.id != original.selectedNPKId })
        try await repository.saveNPK(optionId: option.id, for: id)
        let schedule = try await repository.fetchSchedule(gardenID: DemoGarden.id)
        let step = try #require(schedule.periods.first?.steps.first { $0.name == option.name })
        let map = try await repository.selectFertilizer(fertilizerId: "npk", for: id)
        #expect(map.selectedFertilizer.name == option.name)
        #expect(abs(map.totalDoseKg - step.quantityKg) < 0.001)
        let other = try await DemoAssessmentRepository().fetchEstimation(for: id)
        #expect(other.selectedNPKId == original.selectedNPKId)
    }
}
