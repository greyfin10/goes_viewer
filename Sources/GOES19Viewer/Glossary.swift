import Foundation

struct GlossaryEntry: Codable, Sendable {
    let title: String
    let detail: String
}

struct GlossaryData: Codable, Sendable {
    var band: [String: GlossaryEntry]
    var product: [String: GlossaryEntry]
}

/// Human-readable descriptions for each GOES image type, keyed by ABI band
/// number (from `G19_<n>_…` filenames) or product name (`abi_rgb_<name>`).
/// Loaded from a user-editable JSON file; a starter is written on first launch.
struct Glossary: Sendable {
    private let data: GlossaryData

    /// Description for an image file, or nil if its type isn't recognised.
    func describe(_ url: URL) -> GlossaryEntry? {
        let stem = url.deletingPathExtension().lastPathComponent

        // ABI single-band image: G19_<band>_<timestamp>Z
        if let match = stem.firstMatch(of: #/^G\d+_(\d+)_/#) {
            let band = String(match.output.1)
            return data.band[band] ?? GlossaryEntry(title: "ABI Band \(band)", detail: "")
        }

        // Named RGB / derived product: abi_rgb_<name> (optionally _map).
        if stem.hasPrefix("abi_rgb_") {
            var key = stem
            if key.hasSuffix("_map") { key.removeLast(4) }
            if let entry = data.product[key] { return entry }
            // Not in the glossary yet — fall back to a readable name.
            let humanized = key.dropFirst("abi_rgb_".count).replacingOccurrences(of: "_", with: " ")
            return GlossaryEntry(title: String(humanized), detail: "")
        }

        return nil
    }

    // MARK: - Loading

    /// The editable file: ~/Library/Application Support/GOES19Viewer/glossary.json
    static var fileURL: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory,
                                               in: .userDomainMask)[0]
        return support.appendingPathComponent("GOES19Viewer/glossary.json")
    }

    /// Loads the glossary, writing the starter file the first time it's missing.
    static func loadOrSeed() -> Glossary {
        let url = fileURL
        if let bytes = try? Data(contentsOf: url),
           let parsed = try? JSONDecoder().decode(GlossaryData.self, from: bytes) {
            return Glossary(data: parsed)
        }
        let starter = Data(starterJSON.utf8)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        try? starter.write(to: url)
        let parsed = (try? JSONDecoder().decode(GlossaryData.self, from: starter))
            ?? GlossaryData(band: [:], product: [:])
        return Glossary(data: parsed)
    }
}

extension Glossary {
    /// Seed content written to glossary.json on first launch. Edit the file —
    /// not this — to change wording; the app reads it fresh on each launch.
    static let starterJSON = """
    {
      "band": {
        "1":  { "title": "Band 1 — Blue (Visible)",          "detail": "0.47 µm. Aerosols and haze; contributes to true-color imagery. Daytime only." },
        "2":  { "title": "Band 2 — Red (Visible)",           "detail": "0.64 µm. Highest-resolution band (0.5 km). Cloud and surface detail. Daytime only." },
        "3":  { "title": "Band 3 — Veggie (Near-IR)",        "detail": "0.86 µm. Vegetation health and land/water contrast. Daytime only." },
        "4":  { "title": "Band 4 — Cirrus (Near-IR)",        "detail": "1.37 µm. Highlights thin, high cirrus cloud." },
        "5":  { "title": "Band 5 — Snow/Ice (Near-IR)",      "detail": "1.6 µm. Separates snow and ice from liquid-water cloud." },
        "6":  { "title": "Band 6 — Cloud Particle Size (Near-IR)", "detail": "2.2 µm. Cloud-top particle size and phase; aids fire detection." },
        "7":  { "title": "Band 7 — Shortwave Window (IR)",   "detail": "3.9 µm. Night fog and low cloud; fire hot spots during the day." },
        "8":  { "title": "Band 8 — Upper-Level Water Vapor", "detail": "6.2 µm. Moisture and circulation in the upper troposphere." },
        "9":  { "title": "Band 9 — Mid-Level Water Vapor",   "detail": "6.9 µm. Moisture and flow through the middle troposphere." },
        "10": { "title": "Band 10 — Lower-Level Water Vapor","detail": "7.3 µm. Low-level moisture, jet streaks and dry intrusions." },
        "11": { "title": "Band 11 — Cloud-Top Phase (IR)",   "detail": "8.4 µm. Cloud-top phase (ice vs. water) and airborne dust." },
        "12": { "title": "Band 12 — Ozone (IR)",             "detail": "9.6 µm. Total-column ozone; tracks upper-level dynamics." },
        "13": { "title": "Band 13 — Clean Longwave IR Window","detail": "10.3 µm. Primary IR band: cloud-top temperature day and night. Cold = high tops." },
        "14": { "title": "Band 14 — Longwave IR Window",     "detail": "11.2 µm. General-purpose IR window for cloud and surface temperature." },
        "15": { "title": "Band 15 — Dirty Longwave IR Window","detail": "12.3 µm. Sensitive to low-level moisture and dust; paired with Bands 13–14." },
        "16": { "title": "Band 16 — CO2 Longwave IR",        "detail": "13.3 µm. Cloud-top height and air-mass discrimination." }
      },
      "product": {
        "abi_rgb_ABI_False_Color":                      { "title": "False Color RGB",                "detail": "Multi-band composite separating cloud, snow and land by colour. Daytime." },
        "abi_rgb_Clean_Longwave_IR_Window_Band":        { "title": "Clean Longwave IR Window",       "detail": "Band 13 (10.3 µm). Cloud-top temperature day and night; coldest tops mark the strongest storms." },
        "abi_rgb_Infrared_Longwave_Window_Band":        { "title": "Longwave IR Window",             "detail": "Band 14 (11.2 µm). General-purpose infrared view of cloud and surface temperature." },
        "abi_rgb_Shortwave_Window_Band":                { "title": "Shortwave Window",               "detail": "Band 7 (3.9 µm). Night fog and low cloud; fire hot spots by day." },
        "abi_rgb_Dirty_Longwave_Window":                { "title": "Dirty Longwave IR Window",       "detail": "Band 15 (12.3 µm). IR window sensitive to low-level moisture and airborne dust." },
        "abi_rgb_Dirty_Longwave_Window_-_CIRA":         { "title": "Dirty Longwave IR Window (CIRA)","detail": "Band 15 with the CIRA colour enhancement for clearer moisture and dust contrast." },
        "abi_rgb_Upper-Level_Tropospheric_Water_Vapor": { "title": "Upper-Level Water Vapor",        "detail": "Band 8 (6.2 µm). Upper-tropospheric moisture and circulation." }
      }
    }
    """
}
