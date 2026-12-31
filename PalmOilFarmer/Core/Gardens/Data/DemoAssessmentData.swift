import Foundation

/// The subset of the operator exports produced by Scripts/import_demo.py.
struct DemoAssessmentData: Decodable {
    struct Profile: Decodable {
        let areaHa: Double
        let scheduleCenter: GardenCoordinate
        let plantingYear: Int
        let blend: String
        let bagKg: Double
        let dose: Double
        let frequency: Int
    }

    struct Round: Decodable {
        struct Step: Decodable {
            struct Wait: Decodable {
                let minimum: Int
                let maximum: Int?
            }
            let product: ContractFertilizerType
            let kg: Double
            let order: Int
            let wait: Wait?
        }
        let order: Int
        let start: String
        let end: String
        let steps: [Step]
    }

    let profile: Profile
    let width: Int
    let height: Int
    let zones: [FertilizingZoneItem]
    let trees: [TreeIdentificationItem]
    let nutrients: [FarmNutrientComparisonStatusItem]
    let costs: FertilizerCostPredictions
    let budget: Int
    let annualNPK: [String: Double]
    let zoneKg: [String: [Int: Double]]
    let rounds: [Round]

    var scheduledNPK: String? {
        rounds.first?.steps.map { $0.product.rawValue }.first { annualNPK[$0] != nil }
    }

    static let photo = Bundle.main.url(forResource: "DemoOrthomosaic", withExtension: "jpeg")
    static let treeQuartiles = Bundle.main.url(forResource: "DemoTreeQuartiles", withExtension: "jpeg")
    static let zoneBoundaries = Bundle.main.url(forResource: "DemoZoneBoundaries", withExtension: "jpeg")
    static let bundled = Result {
        guard let url = Bundle.main.url(forResource: "DemoAssessment", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }
}
