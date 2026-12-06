import SwiftUI
import PhotosUI
import UIKit

// MARK: - Canvas

struct CanvasView: View {
    @ObservedObject var store: CanvasStore
    @State private var showInspector = false
    @State private var toast: String?
    @State private var picker: PhotosPickerItem?

    var body: some View {
        ZStack {
            backgroundLayer
            panelsLayer
            floatingColumn
        }
        .overlay(alignment: .top) {
            topTitle
        }
        .overlay(alignment: .top) {
            if let toast {
                toastView(toast)
            }
        }
        .sheet(isPresented: $showInspector) {
            if let id = store.selectedPanel, let binding = store.binding(for: id) {
                PanelInspector(panel: binding, store: store, onClose: { showInspector = false })
                    .presentationDetents([.medium, .large])
            }
        }
        .photosPicker(isPresented: Binding(
            get: { pickerPresented },
            set: { if !$0 { pickerPresented = false } }
        ), selection: $picker)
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

    @State private var pickerPresented = false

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
                        Text("Добавьте фото кнопкой внизу слева")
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
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            store.duplicate(id)
                        }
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
            .position(
                x: 34,
                y: (geo.size.height - 90) * 0.5
            )
        }
        .ignoresSafeArea(edges: .bottom)
        .allowsHitTesting(true)
    }

    private func columnButton(icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button {
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 46, height: 46)
                .glassCircle(tint: tint.opacity(0.12))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Toast

    private func toastView(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .glassCapsule(tint: .white.opacity(0.12))
            .padding(.top, 44)
            .transition(.move(edge: .top).combined(with: .opacity))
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

    var onChange: (GlassPanel) -> Void
    var onSelect: () -> Void
    var onEdit: () -> Void

    @State private var startPanel: GlassPanel?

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

            if selected {
                selectionChrome
            }
        }
        .frame(width: width, height: height)
        .position(x: CGFloat(panel.x) * canvas.width, y: CGFloat(panel.y) * canvas.height)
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
            .allowsHitTesting(false)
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

    // Dragging always moves the panel. The drag gesture must come *after*
    // taps/long press and hit-test the whole frame, otherwise the glass
    // layer swallows touches.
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

    private var resizeGesture: some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .onChanged { value in
                guard var updated = panel as GlassPanel? else { return }
                let newWidth = width + value.translation.width
                let newHeight = height + value.translation.height
                updated.width = Double(min(max(newWidth, 80), canvas.width * 0.95) / canvas.width)
                updated.height = Double(min(max(newHeight, 56), canvas.height * 0.95) / canvas.height)
                onChange(updated)
            }
            .onEnded { _ in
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
                    Glass.regular.tint(tintColor),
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
