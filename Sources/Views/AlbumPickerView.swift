import SwiftUI

struct AlbumPickerView: View {
    @EnvironmentObject private var store: PhotoStore
    @Environment(\.dismiss) private var dismiss

    private var userAlbums: [AlbumBucket] {
        store.availableAlbums.filter { !$0.isSmart }
    }

    private var smartAlbums: [AlbumBucket] {
        store.availableAlbums.filter(\.isSmart)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    albumRow(
                        icon: "photo.on.rectangle.angled",
                        color: Theme.accent,
                        title: "Semua Album",
                        count: nil,
                        selected: store.selectedAlbum == nil
                    ) {
                        store.setAlbum(nil)
                        dismiss()
                    }
                }
                .listRowBackground(Theme.surface)

                if !userAlbums.isEmpty {
                    Section("Album Aplikasi & Pribadi") {
                        ForEach(userAlbums) { album in
                            albumRow(
                                icon: "folder.fill",
                                color: Theme.caution,
                                title: album.title,
                                count: album.count,
                                selected: store.selectedAlbum?.id == album.id
                            ) {
                                store.setAlbum(album)
                                dismiss()
                            }
                        }
                    }
                    .listRowBackground(Theme.surface)
                }

                if !smartAlbums.isEmpty {
                    Section("Smart Album iOS") {
                        ForEach(smartAlbums) { album in
                            albumRow(
                                icon: "sparkles.rectangle.stack.fill",
                                color: Theme.accent,
                                title: album.title,
                                count: album.count,
                                selected: store.selectedAlbum?.id == album.id
                            ) {
                                store.setAlbum(album)
                                dismiss()
                            }
                        }
                    }
                    .listRowBackground(Theme.surface)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.canvas.ignoresSafeArea())
            .navigationTitle("Pilih Album")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Tutup") { dismiss() }
                }
            }
        }
        .onAppear {
            store.refreshAvailableAlbums()
        }
    }

    private func albumRow(
        icon: String,
        color: Color,
        title: String,
        count: Int?,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(color)
                    .frame(width: 28, height: 28)
                    .background(color.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(Theme.textPrimary)

                Spacer()

                if let count {
                    Text(count.formatted())
                        .font(.caption.monospacedDigit())
                        .foregroundColor(Theme.textSecondary)
                }

                if selected {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundColor(Theme.accent)
                }
            }
        }
    }
}
