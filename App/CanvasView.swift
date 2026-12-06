import SwiftUI

// MARK: - Canvas

struct CanvasView: View {
    @ObservedObject var store: CanvasStore
    @State private var showInspector = false
    @State private var toast: String?

    var body: some View {
        ZStack {
            backgroundLayer
            panelsLayer
            overlayControls
        }
        .ignoresSafeArea(edges: .bottom)
        .sheet(isPresented: $showInspector) {
            if let id = store.selectedPanel, let binding = store.binding(for: id) {
                PanelInspector(panel: binding, store: store, onClose: { showInspector = false })
                    .presentationDetents([.medium, .large])
            }
        }
        .overlay(alignment: .top) {
            if let toast {
                Text(toast)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(.black.opacity(0.55)))
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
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
                        Text("Выберите фото в настройках")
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

    private var panelsLayer: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(store.panels) { panel in
                    GlassPanelView(
                        panel: panel,
                        canvas: geo.size,
                        selected: store.selectedPanel == panel.id,
                        editMode: store.editMode,
                        snap: store.snapToCenter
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
        }
    }

    // MARK: Controls

    private var overlayControls: some View {
        VStack {
            HStack {
                Text("Glass Canvas")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.5), radius: 6)

                Spacer()

                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        store.editMode.toggle()
                    }
                    Haptics.soft()
                    toast = store.editMode ? "Режим редактирования" : "Режим просмотра"
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                        withAnimation { toast = nil }
                    }
                } label: {
                    Image(systemName: store.editMode ? "checkmark.circle.fill" : "slider.horizontal.3")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 42, height: 42)
                        .glassCircle()
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.top, 6)

            Spacer()

            HStack(spacing: 12) {
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                        store.addPanel()
                    }
                    Haptics.tap()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus")
                            .font(.system(size: 14, weight: .bold))
                        Text("Стекло")
                            .font(.system(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 13)
                    .glassCapsule()
                }
                .buttonStyle(.plain)

                if let id = store.selectedPanel {
                    Button {
                        showInspector = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 46, height: 46)
                            .glassCircle()
                    }
                    .buttonStyle(.plain)
                    .transition(.scale.combined(with: .opacity))

                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                            store.remove(id)
                        }
                        Haptics.warning()
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.red.opacity(0.9))
                            .frame(width: 46, height: 46)
                            .glassCircle(tint: .red.opacity(0.25))
                    }
                    .buttonStyle(.plain)
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.bottom, 18)
        }
    }
}

// MARK: - One panel

struct GlassPanelView: View {
    let panel: GlassPanel
    let canvas: CGSize
    let selected: Bool
    let editMode: Bool
    let snap: Bool

    var onChange: (GlassPanel) -> Void
    var onSelect: () -> Void
    var onEdit: () -> Void

    @State private var startPanel: GlassPanel?
    @State private var startSize: CGSize?

    private var width: CGFloat { max(80, CGFloat(panel.width) * canvas.width) }
    private var height: CGFloat { max(56, CGFloat(panel.height) * canvas.height) }
    private var radius: CGFloat {
        switch panel.shape {
        case .circle: return min(width, height) / 2
        case .capsule: return min(width, height) / 2
        case .rounded: return min(width, height) * 0.5 * CGFloat(panel.corner)
        }
    }

    var body: some View {
        ZStack {
            glassBody
            if panel.showLabel {
                Text(panel.label)
                    .font(.system(size: CGFloat(panel.fontSize), weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.95))
                    .shadow(color: .black.opacity(0.35), radius: 4)
                    .padding(.horizontal, 10)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .allowsHitTesting(false)
            }

            if selected && editMode {
                selectionChrome
            }
        }
        .frame(width: width, height: height)
        .position(x: CGFloat(panel.x) * canvas.width, y: CGFloat(panel.y) * canvas.height)
        .onTapGesture {
            onSelect()
            Haptics.soft()
        }
        .onLongPressGesture {
            onSelect()
            onEdit()
            Haptics.rigid()
        }
        .gesture(editMode ? moveGesture : nil)
    }

    private var glassBody: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(.clear)
            .modifier(RealGlass(panel: panel, radius: radius))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.45), .white.opacity(0.05)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.8
                    )
            }
            .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
    }

    private var selectionChrome: some View {
        ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(.cyan.opacity(0.9), style: StrokeStyle(lineWidth: 1.4, dash: [6, 4]))
                .allowsHitTesting(false)

            Circle()
                .fill(.cyan)
                .frame(width: 18, height: 18)
                .overlay {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.black)
                }
                .offset(x: 9, y: 9)
                .gesture(resizeGesture)
        }
    }

    private var moveGesture: some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                if startPanel == nil { startPanel = panel; onSelect() }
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

    private var resizeGesture: some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                if startSize == nil { startSize = CGSize(width: width, height: height); onSelect() }
                guard let base = startSize, var updated = startPanel ?? panel as GlassPanel? else { return }
                let newWidth = base.width + value.translation.width
                let newHeight = base.height + value.translation.height
                updated.width = Double(min(max(newWidth, 80), canvas.width * 0.95) / canvas.width)
                updated.height = Double(min(max(newHeight, 56), canvas.height * 0.95) / canvas.height)
                onChange(updated)
            }
            .onEnded { _ in
                startSize = nil
                Haptics.soft()
            }
    }
}

// MARK: - Real system glass

struct RealGlass: ViewModifier {
    let panel: GlassPanel
    let radius: CGFloat

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .glassEffect(
                    panel.interactive
                        ? Glass.regular.tint(tintColor).interactive(true)
                        : Glass.regular.tint(tintColor),
                    in: RoundedRectangle(cornerRadius: radius, style: .continuous)
                )
        } else {
            content
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(tintColor)
                }
        }
    }

    private var tintColor: Color {
        guard panel.tintAmount > 0.01 else { return .clear }
        return Color(hue: panel.tintHue, saturation: 0.65, brightness: 1)
            .opacity(panel.tintAmount * 0.5)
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
                    slider("Ширина", value: $panel.width, range: 0.15...0.95)
                    slider("Высота", value: $panel.height, range: 0.06...0.8)
                    slider("Скругление", value: $panel.corner, range: 0...1)

                    Picker("Форма", selection: $panel.shape) {
                        ForEach(PanelShape.allCases, id: \.self) { shape in
                            Text(shape.label).tag(shape)
                        }
                    }
                }

                Section("Положение") {
                    slider("По горизонтали", value: $panel.x, range: 0.05...0.95)
                    slider("По вертикали", value: $panel.y, range: 0.05...0.95)
                }

                Section("Материал") {
                    Toggle("Реагирует на касание", isOn: $panel.interactive)
                    slider("Тонировка", value: $panel.tintAmount, range: 0...1)
                    slider("Оттенок", value: $panel.tintHue, range: 0...1)
                }

                Section("Подпись") {
                    Toggle("Показывать текст", isOn: $panel.showLabel)
                    TextField("Текст", text: $panel.label)
                    slider("Размер текста", value: $panel.fontSize, range: 9...34)
                }

                Section {
                    Button("Дублировать панель") {
                        store.duplicate(panel.id)
                    }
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

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(String(format: "%.2f", value.wrappedValue))
                    .foregroundStyle(.secondary)
                    .font(.system(size: 12, design: .monospaced))
            }
            Slider(value: value, in: range)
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
            self.glassEffect(.regular.tint(tint).interactive(), in: .capsule)
        } else {
            self.background(.ultraThinMaterial, in: Capsule())
        }
    }
}
