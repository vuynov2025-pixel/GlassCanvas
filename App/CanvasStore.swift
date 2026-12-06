import SwiftUI
import PhotosUI

// MARK: - Model for one glass panel

struct GlassPanel: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String = "Панель"
    var x: Double = 0.5
    var y: Double = 0.45
    var width: Double = 0.68
    var height: Double = 0.24
    var corner: Double = 0.5
    var refraction: Double = 0.55
    var softness: Double = 0.25
    var interactive: Bool = true
    var label: String = "Verity Glass"
    var fontSize: Double = 15
    var showLabel: Bool = true
    var shape: PanelShape = .rounded
    var tintHue: Double = 0.55
    var tintAmount: Double = 0.0
    var style: PanelStyle = .regular
}

/// Variants of the panel surface.
enum PanelStyle: String, Codable, CaseIterable, Identifiable {
    case regular, clear, frosted, tinted, chrome, smoke, milk, neon

    var id: String { rawValue }

    var title: String {
        switch self {
        case .regular: return "Liquid Glass"
        case .clear: return "Прозрачное"
        case .frosted: return "Матовое (frosted)"
        case .tinted: return "Тонированное"
        case .chrome: return "Хром"
        case .smoke: return "Дымчатое"
        case .milk: return "Молочное"
        case .neon: return "Неон"
        }
    }

    var subtitle: String {
        switch self {
        case .regular: return "Системное стекло Apple"
        case .clear: return "Почти без матовости, чистое преломление"
        case .frosted: return "Сильная матовость, как ultraThinMaterial"
        case .tinted: return "Стекло с цветным оттенком"
        case .chrome: return "Металлический блеск"
        case .smoke: return "Тёмное дымчатое"
        case .milk: return "Плотное белое"
        case .neon: return "Светящаяся кромка"
        }
    }
}

enum PanelShape: String, Codable, CaseIterable {
    case rounded, capsule, circle

    var label: String {
        switch self {
        case .rounded: return "Скруглённый"
        case .capsule: return "Капсула"
        case .circle: return "Круг"
        }
    }
}

// MARK: - Store

@MainActor
final class CanvasStore: ObservableObject {
    @Published var panels: [GlassPanel] = []
    @Published var selectedPanel: UUID?
    @Published var background: UIImage?
    @Published var editMode = false
    @Published var showGrid = false
    @Published var snapToCenter = true
    @Published var previewToast: String?

    init() {
        load()
    }

    func addPanel() {
        var panel = GlassPanel()
        panel.name = "Панель \(panels.count + 1)"
        panel.y = 0.35 + Double(panels.count % 5) * 0.08
        panels.append(panel)
        selectedPanel = panel.id
        editMode = true
        save()
    }

    func duplicate(_ id: UUID) {
        guard let index = panels.firstIndex(where: { $0.id == id }) else { return }
        var copy = panels[index]
        copy.id = UUID()
        copy.x = min(0.9, copy.x + 0.05)
        copy.y = min(0.9, copy.y + 0.05)
        panels.append(copy)
        selectedPanel = copy.id
        save()
    }

    func remove(_ id: UUID) {
        panels.removeAll { $0.id == id }
        if selectedPanel == id { selectedPanel = panels.last?.id }
        save()
    }

    func binding(for id: UUID) -> Binding<GlassPanel>? {
        guard let index = panels.firstIndex(where: { $0.id == id }) else { return nil }
        return Binding(
            get: { self.panels[index] },
            set: { self.panels[index] = $0; self.save() }
        )
    }

    func save() {
        if let data = try? JSONEncoder().encode(panels) {
            UserDefaults.standard.set(data, forKey: "canvas.panels")
        }
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: "canvas.panels"),
           let decoded = try? JSONDecoder().decode([GlassPanel].self, from: data) {
            panels = decoded
        } else {
            panels = [GlassPanel()]
        }
        selectedPanel = panels.first?.id
        if let path = UserDefaults.standard.string(forKey: "canvas.background"),
           FileManager.default.fileExists(atPath: path),
           let image = UIImage(contentsOfFile: path) {
            background = image
        }
    }

    func setBackground(_ image: UIImage?) {
        background = image
        if let old = UserDefaults.standard.string(forKey: "canvas.background") {
            try? FileManager.default.removeItem(atPath: old)
        }
        guard let image, let data = image.jpegData(compressionQuality: 0.9) else {
            UserDefaults.standard.removeObject(forKey: "canvas.background")
            return
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("canvas-bg.jpg")
        try? data.write(to: url)
        UserDefaults.standard.set(url.path, forKey: "canvas.background")
    }

    func reset() {
        panels = [GlassPanel()]
        selectedPanel = panels.first?.id
        setBackground(nil)
        save()
    }
}
