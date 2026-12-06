import SwiftUI
import PhotosUI

// MARK: - Settings

struct SettingsScreen: View {
    @ObservedObject var store: CanvasStore
    @State private var picker: PhotosPickerItem?
    @State private var confirmReset = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    PhotosPicker(selection: $picker, matching: .images, photoLibrary: .shared()) {
                        HStack(spacing: 14) {
                            Image(systemName: "photo.stack")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(.cyan)
                                .frame(width: 46, height: 46)
                                .glassCircle(tint: .cyan.opacity(0.2))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Фон из галереи")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text(store.background == nil ? "Фото не выбрано" : "Фото установлено")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.55))
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white.opacity(0.3))
                        }
                        .padding(14)
                        .glassCard()
                    }
                    .buttonStyle(.plain)

                    if let image = store.background {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(height: 150)
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .strokeBorder(.white.opacity(0.15), lineWidth: 1)
                            }
                            .overlay(alignment: .topTrailing) {
                                Button {
                                    store.setBackground(nil)
                                    Haptics.warning()
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 28, height: 28)
                                        .background(Circle().fill(.black.opacity(0.5)))
                                }
                                .buttonStyle(.plain)
                                .padding(8)
                            }
                    }

                    VStack(spacing: 0) {
                        settingRow("Сетка", icon: "grid", isOn: $store.showGrid)
                        divider
                        settingRow("Магнит к центру", icon: "align.horizontal.center", isOn: $store.snapToCenter)
                        divider
                        HStack {
                            Image(systemName: "rectangle.3.offgrid")
                                .font(.system(size: 13))
                                .foregroundStyle(.white.opacity(0.6))
                                .frame(width: 24)
                            Text("Панелей на холсте")
                                .font(.system(size: 14))
                                .foregroundStyle(.white.opacity(0.85))
                            Spacer()
                            Text("\(store.panels.count)")
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundStyle(.cyan)
                        }
                        .padding(.vertical, 12)
                    }
                    .padding(.horizontal, 14)
                    .glassCard()

                    VStack(spacing: 10) {
                        Text("Как пользоваться")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.5))
                            .frame(maxWidth: .infinity, alignment: .leading)

                        tip("1", "Выберите фото — оно станет фоном холста")
                        tip("2", "Нажмите «Стекло», чтобы создать панель")
                        tip("3", "Касание — выбрать, долгое — открыть настройки")
                        tip("4", "В режиме редактирования панель тянется пальцем, уголок меняет размер")
                    }
                    .padding(14)
                    .glassCard()

                    Button {
                        confirmReset = true
                    } label: {
                        Text("Сбросить всё")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.red.opacity(0.9))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .glassCard(tint: .red.opacity(0.15))
                    }
                    .buttonStyle(.plain)

                    Text("Glass Canvas 1.0")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.28))
                        .padding(.bottom, 8)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
            .background {
                ZStack {
                    Color.black
                    if let image = store.background {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .blur(radius: 30)
                            .opacity(0.55)
                    } else {
                        LinearGradient(
                            colors: [Color(red: 0.10, green: 0.06, blue: 0.20), Color(red: 0.03, green: 0.10, blue: 0.22)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
                }
                .ignoresSafeArea()
            }
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.large)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .onChange(of: picker) { item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        await MainActor.run {
                            store.setBackground(image)
                            Haptics.success()
                        }
                    }
                    await MainActor.run { picker = nil }
                }
            }
            .alert("Сбросить холст?", isPresented: $confirmReset) {
                Button("Отмена", role: .cancel) {}
                Button("Сбросить", role: .destructive) { store.reset() }
            }
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(.white.opacity(0.06))
            .frame(height: 0.5)
    }

    private func settingRow(_ title: String, icon: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.6))
                .frame(width: 24)
            Text(title)
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.85))
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(.cyan)
        }
        .padding(.vertical, 10)
    }

    private func tip(_ number: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(number)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 17, height: 17)
                .background(Circle().fill(.white.opacity(0.85)))
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.7))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension View {
    @ViewBuilder
    func glassCard(tint: Color = .white.opacity(0.08)) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.tint(tint), in: .rect(cornerRadius: 22))
        } else {
            self.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
    }
}
