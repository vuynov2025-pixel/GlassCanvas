import SwiftUI
import PhotosUI
import UIKit

// MARK: - Canvas

struct CanvasView: View {
    @ObservedObject var store: CanvasStore
    @State private var showInspector = false
    @State private var toast: String?
    @State private var picker: PhotosPickerItem?
    @State private var pickerPresented = false
    @State private var canvasSize: CGSize = .zero

    var body: some View {
        GeometryReader { geo in
            ZStack {
                backgroundLayer
                panelsLayer(size: geo.size)
                floatingColumn
            }
            .onAppear { canvasSize = geo.size }
            .onChange(of: geo.size) { canvasSize = $0 }
        }
        .overlay(alignment: .top) { topTitle }
        .overlay(alignment: .top) { toastView }
        .sheet(isPresented: $showInspector) {
            if let id = store.selectedPanel, let binding = store.binding(for: id) {
                PanelInspector(panel: binding, store: store, onClose: { showInspector = false })
                    .presentationDetents([.medium, .large])
            }
        }
        .photosPicker(isPresented: $pickerPresented, selection: $picker)
        .onChange(of: picker) { item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    await MainActor.run {
                        store.setBackground(image)
                        Haptics.success()
                        flash("Фон обновлён")
                    }
                }
                await MainActor.run { picker = nil }
            }
        }
    }

    // MARK: Background

    private var backgroundLayer: some View {
        GeometryReader { geo in
            ZStack {
                if let image = store.background {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                } else {
                    LinearGradient(
                        colors: [
                            Color(red: 0.10, green: 0.06, blue: 0.20),
                            Color(red: 0.03, green: 0.10, blue: 0.22),
                            Color(red: 0.25, green: 0.05, blue: 0.16)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    VStack(spacing: 8) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 34))
                            .foregroundStyle(.white.opacity(0.5))
                        Text("Добавьте фото кнопкой слева")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                }

                if store.showGrid {
                    GridOverlay()
                }
            }
        }
        .ignoresSafeArea()
    }

    // MARK: Panels

    private func panelsLayer(size: CGSize) -> some View {
        ZStack {
            ForEach(store.panels) { panel in
                GlassPanelView(
                    panel: panel,
                    canvas: size,
                    selected: store.selectedPanel == panel.id,
                    snap: store.snapToCenter,
                    background: store.background
                ) { updated in
                    if let binding = store.binding(for: panel.id) {
                        binding.wrappedValue = updated
                    }
                } onSelect: {
                    store.selectedPanel = panel.id
                } onEdit: {
                    store.selectedPanel = panel.id
                    showInspector = true
                }
            }
        }
        .frame(width: size.width, height: size.height)
    }

    // MARK: Title

    private var topTitle: some View {
        HStack {
            Text("Glass Canvas")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.55), radius: 8)
            Spacer()
        }
        .padding(.horizontal, 18)
        .padding(.top, 6)
    }

    // MARK: Floating column (middle left)

    private var floatingColumn: some View {
        GeometryReader { geo in
            VStack(spacing: 10) {
                columnButton(icon: "plus", tint: .white) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                        store.addPanel()
                    }
                    Haptics.tap()
                    flash("Новая панель")
                }

                columnButton(icon: "photo.fill", tint: .cyan) {
                    Haptics.soft()
                    pickerPresented = true
                }

                if let id = store.selectedPanel {
                    columnButton(icon: "slider.horizontal.3", tint: .mint) {
                        Haptics.soft()
                        showInspector = true
                    }
                    columnButton(icon: "square.on.square", tint: .purple) {
                        store.duplicate(id)
                        Haptics.soft()
                        flash("Дублировано")
                    }
                    columnButton(icon: "trash", tint: .red) {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                            store.remove(id)
                        }
                        Haptics.warning()
                        flash("Удалено")
                    }
                }

                columnButton(icon: store.showGrid ? "grid.circle.fill" : "grid", tint: .white) {
                    withAnimation(.snappy) { store.showGrid.toggle() }
                    Haptics.soft()
                }
            }
            .padding(8)
            .glassColumn()
            .position(x: 34, y: (geo.size.height - 110) * 0.5)
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private func columnButton(icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 46, height: 46)
                .glassCircle(tint: tint.opacity(0.12))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var toastView: some View {
        if let toast {
            Text(toast)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .glassCapsule(tint: .white.opacity(0.12))
                .padding(.top, 44)
                .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    private func flash(_ text: String) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            withAnimation(.easeOut(duration: 0.25)) { toast = nil }
        }
    }
}

// MARK: - One panel

struct GlassPanelView: View {
    let panel: GlassPanel
    let canvas: CGSize
    let selected: Bool
    let snap: Bool
    let background: UIImage?

    var onChange: (GlassPanel) -> Void
    var onSelect: () -> Void
    var onEdit: () -> Void

    @State private var startPanel: GlassPanel?
    @State private var startSize: CGSize?
    @State private var lens: UIImage?

    private var width: CGFloat { max(80, CGFloat(panel.width) * canvas.width) }
    private var height: CGFloat { max(56, CGFloat(panel.height) * canvas.height) }
    private var center: CGPoint {
        CGPoint(x: CGFloat(panel.x) * canvas.width, y: CGFloat(panel.y) * canvas.height)
    }

    private var refractionX100: Double { panel.refraction * 100 }

    private var radius: CGFloat {
        switch panel.shape {
        case .circle: return min(width, height) / 2
        case .capsule: return min(width, height) / 2
        case .rounded: return min(width, height) * 0.5 * CGFloat(panel.corner)
        }
    }

    private var tintColor: Color {
        guard panel.tintAmount > 0.01 else { return .clear }
        return Color(hue: panel.tintHue, saturation: 0.65, brightness: 1)
            .opacity(panel.tintAmount * 0.5)
    }

    var body: some View {
        ZStack {
            glassContent

            if panel.showLabel {
                Text(panel.label)
                    .font(.system(size: CGFloat(panel.fontSize), weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.45), radius: 5)
                    .padding(.horizontal, 10)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .allowsHitTesting(false)
            }

            if selected {
                selectionChrome
            }
        }
        .frame(width: width, height: height)
        .position(center)
        .contentShape(Rectangle())
        .gesture(dragGesture)
        .simultaneousGesture(
            TapGesture(count: 1).onEnded {
                onSelect()
                Haptics.soft()
            }
        )
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                onSelect()
                onEdit()
                Haptics.rigid()
            }
        )
        .shadow(color: .black.opacity(0.32), radius: 16, y: 8)
    }

    @ViewBuilder
    private var glassContent: some View {
        if let background {
            // Baked lens slice: the photo is warped once on the CPU and cached,
            // so the effect survives unsigned builds with no Metal runtime.
            Color.clear
                .frame(width: width, height: height)
                .overlay {
                    if let lens {
                        Image(uiImage: lens)
                            .resizable()
                            .scaledToFill()
                            .frame(width: width, height: height)
                    } else {
                        Image(uiImage: background)
                            .resizable()
                            .scaledToFill()
                            .frame(width: canvas.width, height: canvas.height)
                            .offset(x: -(center.x - width / 2), y: -(center.y - height / 2))
                            .frame(width: width, height: height, alignment: .topLeading)
                    }
                }
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay { GlassChrome(radius: radius, tint: tintColor, edgeGlow: 0.6 + panel.refraction) }
                .task(id: "\(Int(width))-\(Int(height))-\(Int(refractionX100))-\(Int(panel.softness * 100))-\(panel.tintAmount * 100)") {
                    let size = CGSize(width: width, height: height)
                    let r = self.radius
                    let refr = panel.refraction
                    let soft = panel.softness
                    let imageRef = background
                    lens = await Task.detached(priority: .userInitiated) {
                        LensBaker.shared.lens(for: imageRef, size: size, radius: r, refraction: refr, softness: soft)
                    }.value
                }
                .allowsHitTesting(false)
        } else {
            // No photo: fall back to the system glass material.
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(.clear)
                .modifier(RealGlass(tint: tintColor, radius: radius))
                .overlay { GlassChrome(radius: radius, tint: tintColor) }
                .allowsHitTesting(false)
        }
    }

    private var selectionChrome: some View {
        ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(.cyan.opacity(0.95), style: StrokeStyle(lineWidth: 1.4, dash: [6, 4]))
                .allowsHitTesting(false)

            Circle()
                .fill(.cyan)
                .frame(width: 20, height: 20)
                .overlay {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.black)
                }
                .offset(x: 10, y: 10)
                .gesture(resizeGesture)
        }
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .local)
            .onChanged { value in
                if startPanel == nil {
                    startPanel = panel
                    onSelect()
                }
                guard var updated = startPanel else { return }
                var nx = updated.x + Double(value.translation.width / max(canvas.width, 1))
                var ny = updated.y + Double(value.translation.height / max(canvas.height, 1))
                if snap {
                    if abs(nx - 0.5) < 0.03 { nx = 0.5 }
                    if abs(ny - 0.5) < 0.03 { ny = 0.5 }
                }
                updated.x = min(max(nx, 0.05), 0.95)
                updated.y = min(max(ny, 0.05), 0.95)
                onChange(updated)
            }
            .onEnded { _ in
                startPanel = nil
                Haptics.soft()
            }
    }

    /// Resize is delta-based: the size captured when the finger lands plus the
    /// raw translation. A short drag therefore moves the edge by that distance
    /// only — it no longer compounds on every frame.
    private var resizeGesture: some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .onChanged { value in
                if startSize == nil {
                    startSize = CGSize(width: width, height: height)
                    startPanel = panel
                    onSelect()
                }
                guard let base = startSize, var updated = startPanel else { return }
                let newWidth = min(max(base.width + value.translation.width, 80), canvas.width * 0.95)
                let newHeight = min(max(base.height + value.translation.height, 56), canvas.height * 0.95)
                updated.width = Double(newWidth / canvas.width)
                updated.height = Double(newHeight / canvas.height)
                onChange(updated)
            }
            .onEnded { _ in
                startSize = nil
                startPanel = nil
                Haptics.soft()
            }
    }
}

// MARK: - System glass fallback

struct RealGlass: ViewModifier {
    let tint: Color
    let radius: CGFloat

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular.tint(tint), in: .rect(cornerRadius: radius))
        } else {
            content.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
    }
}

// MARK: - Inspector

struct PanelInspector: View {
    @Binding var panel: GlassPanel
    @ObservedObject var store: CanvasStore
    var onClose: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("Размер и форма") {
                    ValueRow(title: "Ширина", value: $panel.width, range: 0.15...0.95)
                    ValueRow(title: "Высота", value: $panel.height, range: 0.06...0.8)
                    ValueRow(title: "Скругление", value: $panel.corner, range: 0...1)

                    Picker("Форма", selection: $panel.shape) {
                        ForEach(PanelShape.allCases, id: \.self) { shape in
                            Text(shape.label).tag(shape)
                        }
                    }
                }

                Section("Положение") {
                    ValueRow(title: "По горизонтали", value: $panel.x, range: 0.05...0.95)
                    ValueRow(title: "По вертикали", value: $panel.y, range: 0.05...0.95)
                }

                Section("Стекло") {
                    ValueRow(title: "Сила преломления", value: $panel.refraction, range: 0...1.5)
                    ValueRow(title: "Сила блюра", value: $panel.softness, range: 0...1)
                    ValueRow(title: "Оттенок", value: $panel.tintHue, range: 0...1)
                }

                Section("Подпись") {
                    Toggle("Показывать текст", isOn: $panel.showLabel)
                    TextField("Текст", text: $panel.label)
                    ValueRow(title: "Размер текста", value: $panel.fontSize, range: 9...34, step: 1, format: "%.0f")
                }

                Section {
                    Button("Дублировать панель") { store.duplicate(panel.id) }
                    Button("Удалить панель", role: .destructive) {
                        store.remove(panel.id)
                        onClose()
                    }
                }
            }
            .navigationTitle(panel.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { onClose() }
                }
            }
        }
    }
}

// MARK: - Helpers

struct GridOverlay: View {
    var body: some View {
        GeometryReader { geo in
            Path { path in
                let step: CGFloat = 40
                var x: CGFloat = 0
                while x < geo.size.width {
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: geo.size.height))
                    x += step
                }
                var y: CGFloat = 0
                while y < geo.size.height {
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: geo.size.width, y: y))
                    y += step
                }
            }
            .stroke(.white.opacity(0.08), lineWidth: 0.5)
        }
        .allowsHitTesting(false)
    }
}

extension View {
    @ViewBuilder
    func glassCircle(tint: Color = .white.opacity(0.1)) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.tint(tint).interactive(), in: .circle)
        } else {
            self.background(.ultraThinMaterial, in: Circle())
        }
    }

    @ViewBuilder
    func glassCapsule(tint: Color = .white.opacity(0.1)) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.tint(tint), in: .capsule)
        } else {
            self.background(.ultraThinMaterial, in: Capsule())
        }
    }

    @ViewBuilder
    func glassColumn() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: .rect(cornerRadius: 26))
        } else {
            self.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
    }
}
