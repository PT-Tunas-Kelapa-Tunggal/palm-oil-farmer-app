import Foundation

/// Display-only example. Never inserted into the draft store or submitted for review.
enum DemoGarden {
    static let id = UUID(uuidString: "8C29E065-1B86-4210-A2D3-4B8792777F91")!

    private static let profile = try? DemoAssessmentData.bundled.get().profile

    static let garden = Garden(
        id: id,
        name: "Kebun kandang lembu",
        locationName: "Malang Rapat · Demo",
        boundary: boundary,
        plantingYear: profile?.plantingYear ?? 2010,
        soilType: .mineral,
        fertilizerRecords: profile.map {
            [FertilizerRecord(name: $0.blend, bagWeightKg: $0.bagKg, bagCount: nil, doseKgPerTree: $0.dose)]
        },
        review: GardenReview(
            status: .completed,
            contact: ReviewContactDetails(name: "", phone: "", address: ""),
            stageDates: [],
            resultsDownloaded: true
        ),
        fertilizationFrequencyPerYear: profile?.frequency
    )

    // User-supplied perimeter in survey order. GardenBoundary closes the final edge.
    private static let boundary = GardenBoundary(points: [
        GardenCoordinate(latitude: 1.1100912938487986, longitude: 104.5991033296536),
        GardenCoordinate(latitude: 1.1089794872868188, longitude: 104.59926340551276),
        GardenCoordinate(latitude: 1.108782846731809, longitude: 104.59988490605856),
        GardenCoordinate(latitude: 1.108996791655066, longitude: 104.59989434657324),
        GardenCoordinate(latitude: 1.108996791655066, longitude: 104.60026252664335),
        GardenCoordinate(latitude: 1.1087293604985775, longitude: 104.6002656734816),
        GardenCoordinate(latitude: 1.1086765760435155, longitude: 104.60057001730941),
        GardenCoordinate(latitude: 1.1090879842596906, longitude: 104.60054983123925),
        GardenCoordinate(latitude: 1.1090631445199435, longitude: 104.60083243622212),
        GardenCoordinate(latitude: 1.1099511650857914, longitude: 104.60114143837399),
        GardenCoordinate(latitude: 1.1100769162282669, longitude: 104.60059330892894),
        GardenCoordinate(latitude: 1.1095102598031925, longitude: 104.60052809239431),
        GardenCoordinate(latitude: 1.109441950528191, longitude: 104.60027033180545),
        GardenCoordinate(latitude: 1.1102523468255554, longitude: 104.60010884324365)
    ])
}

extension Garden {
    var isDemo: Bool { id == DemoGarden.id }
}
