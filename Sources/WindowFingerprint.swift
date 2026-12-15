import Foundation
import CoreGraphics

/// Lo que se recuerda de una ventana que DockToggle minimizó, para reconocerla si DockToggle
/// se reinicia (al actualizarla, al reiniciar el Mac) antes de que vuelvas a abrir la app.
struct WindowFingerprint: Codable, Equatable {
    var frame: CGRect
    var title: String?

    /// Empareja cada huella con una ventana distinta: primero por marco (±2 pt), y si hay varias
    /// con el mismo marco, la del mismo título. Devuelve, para cada huella, el índice elegido.
    static func match(_ prints: [WindowFingerprint], in candidates: [WindowFingerprint]) -> [Int?] {
        var used = Set<Int>()
        return prints.map { print in
            let sameFrame = candidates.indices.filter { index in
                !used.contains(index) && candidates[index].frame.isAlmostEqual(to: print.frame)
            }
            let chosen = sameFrame.first { candidates[$0].title == print.title } ?? sameFrame.first
            if let chosen { used.insert(chosen) }
            return chosen
        }
    }
}

/// Huellas guardadas por app (identificador del paquete), en las preferencias de DockToggle.
enum ClosedWindowStore {
    private static let key = "closedWindows"
    private static let defaults = UserDefaults.standard

    static func load(_ bundleID: String) -> [WindowFingerprint] {
        guard let data = (defaults.dictionary(forKey: key) as? [String: Data])?[bundleID] else { return [] }
        return (try? JSONDecoder().decode([WindowFingerprint].self, from: data)) ?? []
    }

    static func save(_ prints: [WindowFingerprint], for bundleID: String) {
        var all = defaults.dictionary(forKey: key) as? [String: Data] ?? [:]
        all[bundleID] = prints.isEmpty ? nil : try? JSONEncoder().encode(prints)
        defaults.set(all, forKey: key)
    }

    static func clear(_ bundleID: String) {
        save([], for: bundleID)
    }
}
