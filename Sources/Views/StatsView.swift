import SwiftUI

struct StatsView: View {
    @EnvironmentObject private var store: PhotoStore
    @Environment(\.dismiss) private var dismiss
    @State private var showResetConfirm = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                VStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 32))
                        .foregroundColor(.blue)
                    Text(MediaFormatters.bytes(store.totalBytesFreed))
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Text("Total storage berhasil dihemat")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .background(Color(white: 0.1))
                .clipShape(RoundedRectangle(cornerRadius: 18))

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    statBox(
                        title: "Item Dihapus",
                        value: store.totalItemsDeleted.formatted(),
                        icon: "trash.fill",
                        color: .red
                    )
                    statBox(
                        title: "Sudah Direview",
                        value: store.reviewedIds.count.formatted(),
                        icon: "checkmark.circle.fill",
                        color: .green
                    )
                }

                VStack(alignment: .leading, spacing: 6) {
                    Label("Tersimpan lokal & aman", systemImage: "lock.shield.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                    Text("Progress review dan statistik disimpan di container app. Saat kamu re-sign mingguan lewat Sideloadly (Bundle ID sama), data ini tetap aman.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(Color(white: 0.1))
                .clipShape(RoundedRectangle(cornerRadius: 14))

                Spacer()

                if !store.reviewedIds.isEmpty {
                    Button(role: .destructive) {
                        showResetConfirm = true
                    } label: {
                        Text("Reset Progress Review (\(store.reviewedIds.count.formatted()))")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(Color(white: 0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.ignoresSafeArea())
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
                Text("Semua item yang sebelumnya ditandai Simpan akan muncul lagi di filter Belum Direview. Statistik total dihemat tetap disimpan.")
            }
        }
    }

    private func statBox(title: String, value: String, icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .foregroundColor(color)
                .font(.headline)
            Text(value)
                .font(.title2.bold())
                .foregroundColor(.white)
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(white: 0.1))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}
