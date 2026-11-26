//
//  MapPanelView.swift
//  LetGoRunPet
//
//  地图页的列表 / 收藏侧栏。
//  竖屏时在下方，横屏时在右侧；列表永远不覆盖地图。
//

import SwiftUI
import Foundation
import CoreLocation

struct MapPanelView: View {
    @ObservedObject var viewModel: MapViewModel
    @ObservedObject var favourites: MapFavouritesStore

    let origin: CLLocationCoordinate2D?
    let isSideBySide: Bool

    @Binding var selectedPlace: MapPlace?
    @Binding var panelMode: MapPanelMode

    @FocusState.Binding var searchFieldFocused: Bool

    @State private var noteTarget: MapPlace?

    let onSearch: () -> Void
    /// 空态里「切到香港」用：把地图移回香港并重搜。
    let onFocusHongKong: () -> Void
    let onSelect: (MapPlace) -> Void
    let onRoute: (MapPlace) -> Void
    let onLocate: () -> Void

    /// 竖屏：顶部给一个「收起列表 / 展开列表」的按钮，点一下切换地图大小。
    /// 刻意不做拖拽 —— 面板高度每帧跟着手指变，背后的 MKMapView 就要每帧重新布局，
    /// 在模拟器上会直接把主线程拖到卡死（画面冻结）。一次点击只重排一次，安全。
    var showsPanelToggle: Bool = false
    var isPanelCollapsed: Bool = false
    var onTogglePanel: (() -> Void)?

    var body: some View {
        Group {
            if let place = selectedPlace {
                PlaceDetailPanel(
                    place: place,
                    distance: viewModel.distance(to: place, from: origin),
                    isFavourite: favourites.contains(place),
                    reasons: viewModel.recommendationReasons(for: place,
                                                             origin: origin,
                                                             favouriteIDs: favourites.ids),
                    personalNote: favourites.place(withID: place.id)?.note,
                    personalTags: favourites.place(withID: place.id)?.tags ?? [],
                    onBack: {
                        selectedPlace = nil
                    },
                    onToggleFavourite: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            favourites.toggle(place)
                        }
                    },
                    onEditNote: {
                        noteTarget = favourites.place(withID: place.id) ?? place
                    },
                    onRoute: {
                        onRoute(place)
                    }
                )
            } else {
                listContent
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.themeBg)
        .tint(Color.themeGreen)
        .sheet(item: $noteTarget) { target in
            PlaceNoteEditor(place: target, store: favourites)
        }
    }

    // MARK: - 列表

    private var listContent: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                if showsPanelToggle {
                    panelToggleRow
                }

                modePicker

                if panelMode == .nearby {
                    searchField
                    filterRow
                    statusRow
                } else {
                    favouritesSummary
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, isSideBySide ? 12 : 2)

            // 收起时整块列表都不渲染：面板只剩「分类 + 搜索 + 状态」这一条，
            // 地图拿到最大空间；避免把空状态压成一条缝。
            if !isPanelCollapsed {
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.bottom, 6)
    }

    /// 顶部一行小按钮：点一下把列表收起来，地图变大；再点一下恢复。
    private var panelToggleRow: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)

            Button {
                onTogglePanel?()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: isPanelCollapsed ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                    Text(isPanelCollapsed ? L10n.string("展开列表") : L10n.string("收起列表"))
                        .font(.system(size: 10, design: .rounded).weight(.semibold))
                }
                .foregroundColor(Color.themeText.opacity(0.45))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Color.themeCard.opacity(0.9))
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.themeBorder.opacity(0.35), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPanelCollapsed ? L10n.string("展开地点列表") : L10n.string("收起地点列表，放大地图"))
        }
    }

    private var modePicker: some View {
        HStack(spacing: 3) {
            modeButton(.nearby)
            modeButton(.favourites)
        }
        .padding(3)
        .background(Color.themeCard)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.themeBorder.opacity(0.45), lineWidth: 1)
        )
    }

    private func modeButton(_ mode: MapPanelMode) -> some View {
        let selected = panelMode == mode

        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                panelMode = mode
                selectedPlace = nil
                if mode == .favourites {
                    searchFieldFocused = false
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: mode.symbolName)
                    .font(.system(size: 11, weight: .bold))
                Text(mode.title)
                    .font(.system(.footnote, design: .rounded).weight(.bold))

                if mode == .favourites && !favourites.places.isEmpty {
                    Text("\(favourites.places.count)")
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(selected ? Color.themeCard.opacity(0.25) : Color.themeGreen.opacity(0.16))
                        .cornerRadius(6)
                }
            }
            .foregroundColor(selected ? Color.themeCard : Color.themeText.opacity(0.65))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(selected ? Color.themeGreen : Color.clear)
            .cornerRadius(9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(Color.themeBorder)

            TextField(L10n.string("搜索地点（例如：图书馆、咖啡店）"), text: $viewModel.keyword)
                .font(.system(.subheadline, design: .rounded))
                .foregroundColor(Color.themeText)
                .focused($searchFieldFocused)
                .submitLabel(.search)
                .disableAutocorrection(true)
                .onSubmit {
                    submitSearch()
                }

            if !viewModel.keyword.isEmpty {
                Button {
                    viewModel.keyword = ""
                    searchFieldFocused = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundColor(Color.themeBorder.opacity(0.8))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 11)
        .frame(height: 40)
        .background(Color.themeCard)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.themeBorder.opacity(0.55), lineWidth: 1.3)
        )
    }

    private var filterRow: some View {
        HStack(spacing: 7) {
            ForEach(MapPlaceFilter.allCases) { filter in
                filterChip(filter)
            }

            Spacer(minLength: 2)

            radiusMenu
        }
    }

    private func filterChip(_ filter: MapPlaceFilter) -> some View {
        let selected = viewModel.filter == filter

        return Button {
            guard viewModel.filter != filter else { return }
            // 先清掉旧结果：否则新搜索被「搜索中」挡掉时，列表还是上一个类别的店，
            // 看起来就像「自修室筛出了食肆」。
            viewModel.filter = filter
            viewModel.clearResults()
            searchFieldFocused = false
            onSearch()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: filter.symbolName)
                    .font(.system(size: 9, weight: .bold))
                Text(filter.title)
                    .font(.system(.caption, design: .rounded).weight(.bold))
                    .lineLimit(1)
            }
            .foregroundColor(selected ? Color.themeCard : Color.themeText.opacity(0.7))
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(selected ? Color.themeGreen : Color.themeCard)
            .cornerRadius(10)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(selected ? Color.clear : Color.themeBorder.opacity(0.45), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var radiusMenu: some View {
        Menu {
            ForEach([1.0, 3.0, 5.0, 10.0], id: \.self) { km in
                Button {
                    viewModel.radiusKm = km
                    searchFieldFocused = false
                    if viewModel.hasSearched {
                        onSearch()
                    }
                } label: {
                    if viewModel.radiusKm == km {
                        Label(L10n.format("%@ 公里", "\(Int(km))"), systemImage: "checkmark")
                    } else {
                        Text(L10n.format("%@ 公里", "\(Int(km))"))
                    }
                }
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "scope")
                    .font(.system(size: 10, weight: .bold))
                Text(String(format: "%.0f km", viewModel.radiusKm))
                    .font(.system(.caption, design: .rounded).weight(.bold))
                Image(systemName: "chevron.down")
                    .font(.system(size: 7, weight: .bold))
            }
            .foregroundColor(Color.themeText.opacity(0.75))
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .background(Color.themeCard)
            .cornerRadius(10)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(Color.themeBorder.opacity(0.45), lineWidth: 1)
            )
        }
    }

    private var statusRow: some View {
        HStack(spacing: 6) {
            if viewModel.isSearching {
                ProgressView()
                    .scaleEffect(0.65)
                Text(viewModel.places.isEmpty
                     ? L10n.string("正在搜索附近…")
                     : L10n.format("已找到 %@ 个，继续补全…", "\(viewModel.places.count)"))
            } else if let error = viewModel.errorMessage, viewModel.places.isEmpty {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(Color.themeYellow)
                Text(error)
                    .lineLimit(1)
                Button(L10n.string("重试")) {
                    onSearch()
                }
                .fontWeight(.bold)
            } else if viewModel.hasSearched {
                if viewModel.usedWholeHongKongFallback {
                    Text(L10n.string("附近没有"))
                    Text(L10n.format("· 已扩大到全港 %@ 个", "\(viewModel.places.count)"))
                        .foregroundColor(Color.themeGreen)
                    Spacer(minLength: 2)
                } else {
                    Text(L10n.format("%@ 个地点", "\(viewModel.places.count)"))
                    Text(L10n.string("· 按推荐排序"))
                        .foregroundColor(Color.themeText.opacity(0.45))

                    Spacer(minLength: 2)

                    if viewModel.isLoadingMore {
                        ProgressView()
                            .scaleEffect(0.6)
                        Text(L10n.string("加载中"))
                    } else if viewModel.canLoadMore {
                        Button(L10n.string("加载更多")) {
                            viewModel.loadMore()
                        }
                        .fontWeight(.bold)
                    }
                }
            } else {
                Text(L10n.string("选择分类，或搜索这个区域"))
            }

            if !viewModel.isSearching && viewModel.errorMessage == nil {
                Spacer(minLength: 0)
            }
        }
        .font(.system(.caption, design: .rounded))
        .foregroundColor(Color.themeText.opacity(0.62))
        .frame(height: 20)
    }

    private var favouritesSummary: some View {
        HStack(spacing: 6) {
            Image(systemName: "star.fill")
                .font(.system(size: 10))
                .foregroundColor(Color.themeYellow)
            Text(favourites.places.isEmpty
                 ? L10n.string("还没有收藏")
                 : L10n.format("%@ 个收藏 · 保存在这台手机", "\(favourites.places.count)"))
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .font(.system(.caption, design: .rounded))
        .foregroundColor(Color.themeText.opacity(0.6))
        .frame(height: 20)
    }

    // MARK: - 内容

    @ViewBuilder
    private var content: some View {
        if panelMode == .favourites {
            favouritesContent
        } else if viewModel.isSearching && viewModel.places.isEmpty {
            MapStateView(systemName: "location.magnifyingglass",
                         title: L10n.string("正在搜索附近"),
                         message: L10n.string("先显示中心结果，再补全周边区块。范围越大，需要的时间越长。"))
        } else if let error = viewModel.errorMessage, viewModel.places.isEmpty {
            MapStateView(systemName: "exclamationmark.triangle",
                         title: L10n.string("搜索没有完成"),
                         message: error,
                         actionTitle: L10n.string("重试"),
                         action: {
                             onSearch()
                         })
        } else if viewModel.hasSearched && viewModel.places.isEmpty {
            if viewModel.isOutsideHongKong {
                // 模拟器默认位置在 Cupertino，香港的店当然搜不到；直接给一键切回香港。
                MapStateView(systemName: "location.slash",
                             title: L10n.string("当前位置不在香港"),
                             message: L10n.string("这个 App 的地点库在香港。模拟器默认位置在 Cupertino，点下面切回香港再搜。"),
                             actionTitle: L10n.string("切到香港"),
                             action: { onFocusHongKong() })
            } else {
                MapStateView(systemName: "mappin.slash",
                             title: L10n.string("没有找到地点"),
                             message: L10n.string("试试扩大搜索范围，或换一个更具体的关键字。"),
                             actionTitle: L10n.string("扩大到 10 km"),
                             action: {
                                 viewModel.radiusKm = 10
                                 onSearch()
                             })
            }
        } else if !viewModel.hasSearched {
            MapStateView(systemName: "map",
                         title: L10n.string("从附近开始"),
                         message: L10n.string("拖动地图，或从左上角选择地区，然后点「搜索此区域」；也可以直接选一个分类。"),
                         actionTitle: L10n.string("搜索此区域"),
                         action: {
                             onSearch()
                         })
        } else {
            resultsContent
        }
    }

    private var resultsContent: some View {
        let places = viewModel.displayedPlaces(origin: origin, favouriteIDs: favourites.ids)
        let recommendedID = places.count >= 3 ? (places.first?.id ?? "") : ""

        return ScrollView(showsIndicators: true) {
            LazyVStack(spacing: isSideBySide ? 7 : 9) {
                ForEach(places) { place in
                    PlaceRow(
                        place: place,
                        distance: viewModel.distance(to: place, from: origin),
                        isFavourite: favourites.contains(place),
                        isRecommended: place.id == recommendedID,
                        isCompact: isSideBySide,
                        onTap: {
                            onSelect(place)
                        },
                        onToggleFavourite: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                favourites.toggle(place)
                            }
                        }
                    )
                }

                if viewModel.canLoadMore {
                    loadMoreRow
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, 14)
        }
    }

    private var favouritesContent: some View {
        Group {
            if favourites.places.isEmpty {
                MapStateView(systemName: "star",
                             title: L10n.string("还没有收藏"),
                             message: L10n.string("在地点详情点右上角的星星，收藏会保存在这台手机上，下次打开还在。"),
                             actionTitle: L10n.string("去找地点"),
                             action: {
                                 panelMode = .nearby
                             })
            } else {
                ScrollView(showsIndicators: true) {
                    LazyVStack(spacing: isSideBySide ? 7 : 9) {
                        ForEach(sortedFavourites) { place in
                            PlaceRow(
                                place: place,
                                distance: viewModel.distance(to: place, from: origin),
                                isFavourite: true,
                                isRecommended: false,
                                isCompact: isSideBySide,
                                onTap: {
                                    onSelect(place)
                                },
                                onToggleFavourite: {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        favourites.remove(place)
                                    }
                                }
                            )
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 8)
                    .padding(.bottom, 14)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var sortedFavourites: [MapPlace] {
        if let origin = origin {
            return favourites.places.sorted {
                $0.distance(from: origin) < $1.distance(from: origin)
            }
        }
        return favourites.places.sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    private var loadMoreRow: some View {
        Button {
            viewModel.loadMore()
        } label: {
            HStack(spacing: 6) {
                if viewModel.isLoadingMore {
                    ProgressView()
                        .scaleEffect(0.7)
                } else {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 14, weight: .semibold))
                }

                Text(viewModel.isLoadingMore ? L10n.string("正在加载…") : L10n.string("加载更多"))
                    .font(.system(.footnote, design: .rounded).weight(.bold))
            }
            .foregroundColor(Color.themeGreen)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(Color.themeCard)
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.themeBorder.opacity(0.4), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isLoadingMore)
    }

    private func submitSearch() {
        searchFieldFocused = false
        onSearch()
    }
}

// MARK: - 单行地点

struct PlaceRow: View {
    let place: MapPlace
    let distance: CLLocationDistance?
    let isFavourite: Bool
    let isRecommended: Bool
    let isCompact: Bool
    let onTap: () -> Void
    let onToggleFavourite: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onTap) {
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(place.kind == .study
                                  ? Color.themeGreen.opacity(0.14)
                                  : Color.themeYellow.opacity(0.20))
                            .frame(width: isCompact ? 34 : 40,
                                   height: isCompact ? 34 : 40)

                        Image(systemName: place.kind.symbolName)
                            .font(.system(size: isCompact ? 13 : 15, weight: .semibold))
                            .foregroundColor(place.kind == .study ? Color.themeGreen : Color.themeText)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Text(place.name)
                                .font(.system(isCompact ? Font.TextStyle.subheadline : Font.TextStyle.body,
                                              design: .rounded).weight(.semibold))
                                .foregroundColor(Color.themeText)
                                .lineLimit(1)

                            if isRecommended {
                                Text(L10n.string("推荐"))
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(Color.themeCard)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(Color.themeGreen)
                                    .cornerRadius(5)
                            }
                        }

                        HStack(spacing: 4) {
                            Text(place.kind.title)

                            if let distance = distance {
                                Text("·")
                                Text(MapFormat.distance(distance))
                            }

                            if !isCompact,
                               let address = place.address,
                               !address.isEmpty {
                                Text("·")
                                Text(address)
                                    .lineLimit(1)
                            }
                        }
                        .font(.system(.caption2, design: .rounded))
                        .foregroundColor(Color.themeText.opacity(0.55))
                    }

                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onToggleFavourite) {
                Image(systemName: isFavourite ? "star.fill" : "star")
                    .font(.system(size: isCompact ? 15 : 17, weight: .semibold))
                    .foregroundColor(isFavourite ? Color.themeYellow : Color.themeBorder.opacity(0.75))
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isFavourite ? L10n.string("取消收藏") : L10n.string("收藏地点"))
        }
        .padding(isCompact ? 9 : 11)
        .background(Color.themeCard)
        .cornerRadius(isCompact ? 14 : 16)
        .overlay(
            RoundedRectangle(cornerRadius: isCompact ? 14 : 16)
                .stroke(isFavourite ? Color.themeYellow.opacity(0.8) : Color.themeBorder.opacity(0.42),
                        lineWidth: isFavourite ? 1.5 : 1)
        )
    }
}

// MARK: - 空 / 加载 / 错误状态

struct MapStateView: View {
    let systemName: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemName)
                .font(.system(size: 38, weight: .semibold))
                .foregroundColor(Color.themeGreen)
                .padding(.bottom, 2)

            Text(title)
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeText)

            Text(message)
                .font(.system(.footnote, design: .rounded))
                .foregroundColor(Color.themeText.opacity(0.6))
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .padding(.horizontal, 8)

            if let actionTitle = actionTitle, let action = action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.system(.footnote, design: .rounded).weight(.bold))
                        .foregroundColor(Color.themeCard)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Color.themeGreen)
                        .cornerRadius(11)
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
