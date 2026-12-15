import MetaSelfCore
import SwiftUI

struct WardrobeOutfitsView: View {
    let garments: [StudioGarment]
    let store: WardrobeStudioStore
    let onRecreate: (WardrobeOutfitRecord) -> Void

    private var byID: [String: StudioGarment] {
        Dictionary(uniqueKeysWithValues: garments.map { ($0.id, $0) })
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                if store.outfits.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "square.stack.3d.up")
                            .font(.largeTitle)
                            .foregroundStyle(MetaSelfStyle.muted)
                        Text("还没有收藏的搭配")
                            .font(.headline)
                        Text("在「我的衣橱」选好季节、上装件数与单品后，点底部「收藏搭配」即可保存。")
                            .font(.subheadline)
                            .foregroundStyle(MetaSelfStyle.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(32)
                    .frame(maxWidth: .infinity)
                    .background(MetaSelfStyle.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                } else {
                    ForEach(store.outfits) { outfit in
                        outfitCard(outfit)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .padding(.bottom, 24)
        }
    }

    private func outfitCard(_ outfit: WardrobeOutfitRecord) -> some View {
        let topItems = outfit.tops.compactMap { byID[$0] }
        let bottomItem = byID[outfit.bottom]
        let shoeItem = byID[outfit.shoes]
        let orderedItems: [StudioGarment] = topItems + [bottomItem, shoeItem].compactMap { $0 }
        let harmony = WardrobeColorHarmony.evaluate(items: orderedItems, rules: store.colorRules)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(outfit.name)
                    .font(.headline)
                    .lineLimit(1)
                Text("\(outfit.season.rawValue)季")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(MetaSelfStyle.background, in: Capsule())
                if outfit.source == "AI" {
                    Text(outfit.confirmed ? "AI · 已确认" : "AI 候选")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(outfit.confirmed ? MetaSelfStyle.mint : MetaSelfStyle.amber)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background((outfit.confirmed ? MetaSelfStyle.mint : MetaSelfStyle.amber).opacity(0.14), in: Capsule())
                }
                if let harmony {
                    Image(systemName: harmony ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(harmony ? MetaSelfStyle.mint : MetaSelfStyle.hardwareRed)
                        .accessibilityLabel(harmony ? "配色协调" : "配色不协调")
                }
                Spacer()
                Menu {
                    Button("在衣橱中复现", systemImage: "arrow.uturn.left") { onRecreate(outfit) }
                    if !outfit.confirmed {
                        Button("确认收藏", systemImage: "checkmark.circle") { store.confirmOutfit(id: outfit.id) }
                    }
                    Button("删除搭配", systemImage: "trash", role: .destructive) { store.deleteOutfit(id: outfit.id) }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .frame(width: 32, height: 32)
                }
            }

            Button {
                onRecreate(outfit)
            } label: {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(outfit.tops.enumerated()), id: \.offset) { idx, id in
                            let roleLabel = WardrobeFittingEngine.arrangement(for: outfit.tops.count)[idx].rawValue
                            itemPreviewTile(garment: byID[id], label: roleLabel)
                        }
                        itemPreviewTile(garment: bottomItem, label: "裤装")
                        itemPreviewTile(garment: shoeItem, label: "鞋履")
                    }
                }
            }
            .buttonStyle(.plain)

            if !outfit.description.isEmpty {
                Text(outfit.description)
                    .font(.caption)
                    .foregroundStyle(MetaSelfStyle.secondary)
            }

            HStack {
                Text("共 \(outfit.tops.count) 件上装 · 点击图片复现")
                    .font(.caption2)
                    .foregroundStyle(MetaSelfStyle.secondary)
                Spacer()
                if !outfit.confirmed {
                    Button("确认") { store.confirmOutfit(id: outfit.id) }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.mint)
                }
            }
        }
        .padding(14)
        .background(MetaSelfStyle.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(MetaSelfStyle.border, lineWidth: 1)
        }
    }

    private func itemPreviewTile(garment: StudioGarment?, label: String) -> some View {
        VStack(spacing: 5) {
            if let garment {
                WardrobeMiniThumb(item: garment.base)
                    .frame(width: 74, height: 74)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(MetaSelfStyle.background)
                    .frame(width: 74, height: 74)
                    .overlay {
                        Image(systemName: "questionmark")
                            .foregroundStyle(MetaSelfStyle.muted)
                    }
            }
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(MetaSelfStyle.secondary)
        }
    }
}
