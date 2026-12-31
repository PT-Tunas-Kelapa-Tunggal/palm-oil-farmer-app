import Foundation

/// One offline operator report. Demo selections never reach CloudKit or the farmer's preferences.
@MainActor
final class DemoAssessmentRepository: ResultOverviewRepositoryProtocol, FertilizerScheduleRepositoryProtocol,
    NutrientConditionRepositoryProtocol, FarmGreenIndexRepositoryProtocol, FertilizerEstimationRepositoryProtocol,
    FertilizingMapRepositoryProtocol {
    static let shared = DemoAssessmentRepository()
    private let garden = DemoGarden.garden
    private var selectedNPK: String?
    private var selectedProduct = "dolomit"
    private var completedProducts: Set<String> = []
    private lazy var farm = Result { try makeFarm() }

    private func makeFarm() throws -> FarmGreenIndexItem {
        let data = try DemoAssessmentData.bundled.get()
        guard let photo = DemoAssessmentData.photo else { throw CocoaError(.fileNoSuchFile) }
        let map = FarmOrthomosaicMapData(
            imageURL: photo, zoneBoundaryURL: DemoAssessmentData.zoneBoundaries,
            imagePixelWidth: data.width, imagePixelHeight: data.height,
            farmBoundary: garden.boundary.points.map {
                FarmMapCoordinate(latitude: $0.latitude, longitude: $0.longitude)
            },
            zones: data.zones, trees: data.trees
        )
        return CloudKitFarmGreenIndexRepository.makeItem(
            gardenId: garden.id.uuidString, gardenName: garden.name, locationName: garden.locationName, mapData: map
        )
    }

    func fetchFarmGreenIndex(for gardenId: String) async throws -> FarmGreenIndexItem {
        try farm.get()
    }

    func fetchOverview(for gardenId: String) async throws -> ResultOverviewItem {
        let schedule = try await fetchSchedule(gardenID: garden.id)
        let nutrient = try await fetchNutrientCondition(for: gardenId)
        let estimation = try await fetchEstimation(for: gardenId)
        return CloudKitResultOverviewRepository.makeOverview(
            gardenId: gardenId, gardenName: garden.name, locationName: garden.locationName,
            schedule: schedule, nutrient: nutrient, estimation: estimation
        )
    }

    func fetchNutrientCondition(for gardenId: String) async throws -> NutrientConditionOverview {
        try CloudKitNutrientConditionRepository.makeOverview(
            gardenId: gardenId, comparisons: DemoAssessmentData.bundled.get().nutrients
        )
    }

    func fetchSchedule(gardenID: UUID) async throws -> FertilizerSchedule {
        let data = try DemoAssessmentData.bundled.get()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Jakarta")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        let periods = try data.rounds.map { round in
            guard let start = formatter.date(from: round.start + " 12:00"),
                  let end = formatter.date(from: round.end + " 12:00") else {
                throw CocoaError(.fileReadCorruptFile)
            }
            let steps = round.steps.enumerated().map { index, step in
                let wait = index > 0 ? round.steps[index - 1].wait : nil
                let isNPK = data.annualNPK[step.product.rawValue] != nil
                let product = isNPK ? selectedNPK ?? step.product.rawValue : step.product.rawValue
                var kg = step.kg
                if product != step.product.rawValue, let annual = data.annualNPK[product] {
                    kg = annual / Double(data.rounds.count)
                }
                return FertilizerStep(
                    id: UUID(), order: step.order, name: displayName(product), quantityKg: kg,
                    gapBefore: wait.map { FertilizerGap(minDays: $0.minimum, maxDays: $0.maximum) },
                    givenDate: nil
                )
            }
            return FertilizerPeriod(id: UUID(), sequence: round.order, startDate: start, endDate: end, steps: steps)
        }
        return FertilizerSchedule(gardenName: garden.name, locationName: garden.locationName, periods: periods)
    }

    func fetchEstimation(for gardenId: String) async throws -> FertilizerEstimationOverview {
        try estimate(gardenId: gardenId, option: selectedNPK)
    }

    func selectNPK(optionId: String, for gardenId: String) async throws -> FertilizerEstimationOverview {
        try estimate(gardenId: gardenId, option: optionId)
    }

    func saveNPK(optionId: String, for gardenId: String) async throws {
        guard try DemoAssessmentData.bundled.get().annualNPK[optionId] != nil else {
            throw CloudKitAssessmentDataError.missingField("pilihan NPK")
        }
        selectedNPK = optionId
    }

    private func estimate(gardenId: String, option: String?) throws -> FertilizerEstimationOverview {
        let data = try DemoAssessmentData.bundled.get()
        return try CloudKitFertilizerEstimationRepository.makeOverview(
            gardenId: gardenId, gardenName: garden.name + " (Demo)", budget: data.budget,
            predictions: data.costs, selectedID: option ?? data.scheduledNPK
        )
    }

    private func displayName(_ product: String) -> String {
        product == "Dolomite" ? "Dolomit" : product.replacingOccurrences(of: "NPK-", with: "NPK ")
    }

    func fetchMap(for gardenId: String) async throws -> FertilizingMapItem {
        let data = try DemoAssessmentData.bundled.get()
        let index = try farm.get()
        guard let map = index.orthomosaic, let npk = selectedNPK ?? data.scheduledNPK,
              let annualNPK = data.annualNPK[npk], !data.rounds.isEmpty, index.totalTrees > 0 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        // Per-round quantities on this map come from VARI zone totals. The exported
        // schedule contains different amounts and is shown verbatim on the schedule page.
        let rounds = Double(data.rounds.count)
        let trees = Double(index.totalTrees)
        let doses = [
            "dolomit": data.zoneKg["Dolomite", default: [:]].mapValues { $0 / rounds },
            "urea": data.zoneKg["Urea", default: [:]].mapValues { $0 / rounds },
            "npk": Dictionary(uniqueKeysWithValues: map.zones.map {
                (Int($0.id), annualNPK / rounds * Double($0.treeCount) / trees)
            })
        ]
        func kg(_ value: Double) -> String {
            value.formatted(.number.precision(.fractionLength(0...2))) + " kg"
        }
        let options = [("dolomit", "Dolomite"), ("npk", displayName(npk)), ("urea", "Urea")].map { id, name in
            let total = doses[id, default: [:]].values.reduce(0, +)
            return FertilizerPeriodOption(
                id: id, name: name, timingSubtitle: "Analisis VARI per pemupukan",
                totalDose: kg(total), perTreeDose: kg(total / trees),
                defaultDivision: id == "npk" ? .wholeFarm : .perZona
            )
        }
        guard let option = options.first(where: { $0.id == selectedProduct }),
              let amounts = doses[selectedProduct], amounts.count == map.zones.count else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let done = completedProducts.contains(selectedProduct)
        let zones = try map.zones.map { zone in
            let id = Int(zone.id)
            guard let amount = amounts[id], zone.boundingBox.count == 4 else {
                throw CocoaError(.fileReadCorruptFile)
            }
            let a = zone.boundingBox[0], b = zone.boundingBox[2]
            return FertilizingZoneDetail(
                id: id, name: "Zona \(id)", doseKg: amount,
                relativeX: (a.x + b.x) / 2 / Double(map.imagePixelWidth),
                relativeY: (a.y + b.y) / 2 / Double(map.imagePixelHeight), isFertilized: done
            )
        }
        return FertilizingMapItem(gardenId: gardenId, gardenName: garden.name,
                                  selectedFertilizer: option, availableFertilizers: options,
                                  zones: zones, isMarkedDone: done, orthomosaic: map)
    }

    func selectFertilizer(fertilizerId: String, for gardenId: String) async throws -> FertilizingMapItem {
        selectedProduct = fertilizerId
        return try await fetchMap(for: gardenId)
    }

    func markAsFertilized(for gardenId: String, isDone: Bool) async throws -> FertilizingMapItem {
        if isDone { completedProducts.insert(selectedProduct) } else { completedProducts.remove(selectedProduct) }
        return try await fetchMap(for: gardenId)
    }
}
