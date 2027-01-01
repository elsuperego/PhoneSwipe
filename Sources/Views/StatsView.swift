import SwiftUI

struct StatsView: View {
    @EnvironmentObject private var store: PhotoStore
    @Environment(\.dismiss) private var dismiss
    @State private var showResetConfirm = false

    private let goals = [50, 100, 200]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    // Daily goal progress ring
                    HStack(spacing: 18) {
                        ZStack {
                            Circle()
                                .stroke(Theme.surfaceElevated, lineWidth: 9)
                                .frame(width: 84, height: 84)
                            Circle()
                                .trim(from: 0, to: store.dailyGoalRatio)
                                .stroke(
                                    store.dailyGoalRatio >= 1.0 ? Theme.keep : Theme.accent,
                                    style: StrokeStyle(lineWidth: 9, lineCap: .round)
                                )
                                .frame(width: 84, height: 84)
                                .rotationEffect(.degrees(-90))
                                .animation(Theme.spring, value: store.dailyGoalRatio)
                            VStack(spacing: 0) {
                                Text("\(store.todayProgressCount)")
                                    .font(.headline.bold().monospacedDigit())
                                    .foregroundColor(Theme.textPrimary)
                                Text("/\(store.dailyGoal)")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundColor(Theme.textSecondary)
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Target Harian")
                                .font(.subheadline.bold())
                                .foregroundColor(Theme.textPrimary)
                            Text("\(store.reviewedToday) disimpan · \(store.deletedToday) dihapus hari ini")
                                .font(.caption)
                                .foregroundColor(Theme.textSecondary)
                            HStack(spacing: 6) {
                                ForEach(goals, id: \.self) { g in
                                    Button("\(g)") {
                                        store.setDailyGoal(g)
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    }
                                    .font(.caption2.weight(.bold).monospacedDigit())
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(store.dailyGoal == g ? Theme.accent : Theme.surfaceElevated)
                                    .foregroundColor(store.dailyGoal == g ? .white : Theme.textSecondary)
                                    .clipShape(Capsule())
                                }
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(16)
                    .background(Theme.surface)
                    .overlay(RoundedRectangle(cornerRadius: Theme.radiusCard).stroke(Theme.hairline, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard))

                    // Total freed card
                    VStack(spacing: 6) {
                        Text(MediaFormatters.bytes(store.totalBytesFreed))
                            .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundColor(Theme.textPrimary)
                        Text("Total storage berhasil dihemat")
                            .font(.subheadline)
                            .foregroundColor(Theme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 22)
                    .background(Theme.surface)
                    .overlay(RoundedRectangle(cornerRadius: Theme.radiusCard).stroke(Theme.hairline, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard))

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        statBox(
                            title: "Item Dihapus",
                            value: store.totalItemsDeleted.formatted(),
                            icon: "trash.fill",
                            color: Theme.destructive
                        )
                        statBox(
                            title: "Sudah Direview",
                            value: store.reviewedIds.count.formatted(),
                            icon: "checkmark.circle.fill",
                            color: Theme.keep
                        )
                    }

                    // Favorite protection setting
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle(isOn: Binding(
                            get: { store.protectFavorites },
                            set: { store.setProtectFavorites($0) }
                        )) {
                            HStack(spacing: 8) {
                                Image(systemName: "heart.fill")
                                    .foregroundColor(Theme.caution)
                                Text("Lindungi Foto Favorit")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(Theme.textPrimary)
                            }
                        }
                        .tint(Theme.caution)

                        Text("Otomatis lewati foto ❤️ saat memakai tombol Pilih massal atau Tandai Semua Duplikat.")
                            .font(.caption)
                            .foregroundColor(Theme.textSecondary)
                    }
                    .padding(14)
                    .background(Theme.surface)
                    .overlay(RoundedRectangle(cornerRadius: Theme.radiusSheet).stroke(Theme.hairline, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSheet))

                    VStack(alignment: .leading, spacing: 6) {
                        Label("Tersimpan lokal & aman", systemImage: "lock.shield.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(Theme.textPrimary)
                        Text("Progress review dan statistik disimpan di container app. Saat kamu re-sign mingguan lewat Sideloadly (Bundle ID sama), data ini tetap aman.")
                            .font(.caption)
                            .foregroundColor(Theme.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Theme.surface)
                    .overlay(RoundedRectangle(cornerRadius: Theme.radiusSheet).stroke(Theme.hairline, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSheet))

                    if !store.reviewedIds.isEmpty {
                        Button(role: .destructive) {
                            showResetConfirm = true
                        } label: {
                            Text("Reset Progress Review (\(store.reviewedIds.count.formatted()))")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(Theme.surface)
                                .overlay(RoundedRectangle(cornerRadius: Theme.radiusSheet).stroke(Theme.hairline, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSheet))
                        }
                    }
                }
                .padding(16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.canvas.ignoresSafeArea())
            .navigationTitle("Statistik")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Tutup") { dismiss() }
                }
            }
            .alert("Reset progress review?", isPresented: $showResetConfirm) {
                Button("Batal", role: .cancel) {}
                Button("Reset", role: .destructive) {
                    store.resetReviewedProgress()
                }
            } message: {
                Text("Semua item yang sebelumnya ditandai Simpan akan muncul lagi di filter Baru. Statistik total dihemat tetap disimpan.")
            }
        }
    }

    private func statBox(title: String, value: String, icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .foregroundColor(color)
                .font(.headline)
            Text(value)
                .font(.title2.bold().monospacedDigit())
                .foregroundColor(Theme.textPrimary)
            Text(title)
                .font(.caption)
                .foregroundColor(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Theme.surface)
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusSheet).stroke(Theme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSheet))
    }
}
