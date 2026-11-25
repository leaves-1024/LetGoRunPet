//
//  PlaceDetailPanel.swift
//  LetGoRunPet
//
//  地点详情。放在地图侧栏 / 底栏里，而不是弹 sheet，
//  这样看详情时地图仍然可见。
//

import SwiftUI
import Foundation
import MapKit
import UIKit

struct PlaceDetailPanel: View {
    let place: MapPlace
    let distance: CLLocationDistance?
    let isFavourite: Bool
    let reasons: [String]
    let personalNote: String?
    let personalTags: [String]

    let onBack: () -> Void
    let onToggleFavourite: () -> Void
    let onEditNote: () -> Void
    let onRoute: () -> Void

    @State private var copiedAddress = false

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView(showsIndicators: true) {
                VStack(alignment: .leading, spacing: 14) {
                    titleBlock

                    if !reasons.isEmpty {
                        reasonSection
                    }

                    infoCard

                    if isFavourite {
                        personalSection
                    }

                    actionButtons

                    Text(L10n.string("地点资料来自 Apple 地图；类别与营业状态可能未更新"))
                        .font(.system(size: 10, design: .rounded))
                        .foregroundColor(Color.themeText.opacity(0.35))
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 2)
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 20)
            }
        }
        .background(Color.themeBg)
    }

    // MARK: - 顶部

    private var header: some View {
        HStack(spacing: 8) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(Color.themeText)
                    .frame(width: 34, height: 34)
                    .background(Color.themeCard)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .stroke(Color.themeBorder.opacity(0.5), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)

            Text(L10n.string("地点详情"))
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeText)

            Spacer()

            Button(action: onToggleFavourite) {
                Image(systemName: isFavourite ? "star.fill" : "star")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(isFavourite ? Color.themeYellow : Color.themeBorder)
                    .frame(width: 34, height: 34)
                    .background(Color.themeCard)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .stroke(Color.themeBorder.opacity(0.5), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isFavourite ? L10n.string("取消收藏") : L10n.string("收藏地点"))
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }

    // MARK: - 标题

    private var titleBlock: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                Circle()
                    .fill(place.kind == .study
                          ? Color.themeGreen.opacity(0.14)
                          : Color.themeYellow.opacity(0.22))
                    .frame(width: 60, height: 60)

                Image(systemName: place.kind.symbolName)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundColor(place.kind == .study ? Color.themeGreen : Color.themeText)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(place.name)
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeText)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 6) {
                    Text(place.kind.title)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Color.themeCard)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(place.kind == .study ? Color.themeGreen : Color.themeYellow)
                        .cornerRadius(6)

                    Text(MapFormat.distance(distance))
                        .font(.system(.caption, design: .rounded).weight(.semibold))
                        .foregroundColor(Color.themeText.opacity(0.55))
                }
            }

            Spacer(minLength: 0)
        }
    }

    // MARK: - 推荐理由

    private var reasonSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10, weight: .bold))
                Text(L10n.string("推荐理由"))
                    .font(.system(.caption, design: .rounded).weight(.bold))
            }
            .foregroundColor(Color.themeText.opacity(0.55))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(reasons, id: \.self) { reason in
                        Text(reason)
                            .font(.system(.caption2, design: .rounded).weight(.semibold))
                            .foregroundColor(Color.themeText.opacity(0.78))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Color.themeCard)
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(Color.themeBorder.opacity(0.35), lineWidth: 1)
                            )
                    }
                }
            }
        }
    }

    // MARK: - 地址 / 电话 / 网址

    private var infoCard: some View {
        VStack(spacing: 0) {
            if let address = place.address, !address.isEmpty {
                addressRow(address)

                if place.phoneURL != nil || place.website != nil {
                    Divider()
                        .background(Color.themeBorder.opacity(0.3))
                }
            }

            if let phoneURL = place.phoneURL {
                detailLinkRow(systemName: "phone.fill",
                              title: L10n.string("电话"),
                              value: place.phoneNumber ?? "",
                              url: phoneURL)

                if place.website != nil {
                    Divider()
                        .background(Color.themeBorder.opacity(0.3))
                }
            }

            if let website = place.website {
                detailLinkRow(systemName: "globe",
                              title: L10n.string("网址"),
                              value: website.absoluteString,
                              url: website)
            }

            if place.address == nil && place.phoneURL == nil && place.website == nil {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle")
                        .foregroundColor(Color.themeBorder)
                    Text(L10n.string("这个地点暂时没有更多资料"))
                        .font(.system(.footnote, design: .rounded))
                        .foregroundColor(Color.themeText.opacity(0.55))
                    Spacer()
                }
                .padding(.vertical, 12)
            }
        }
        .padding(.horizontal, 12)
        .background(Color.themeCard)
        .cornerRadius(14)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color.themeBorder.opacity(0.4), lineWidth: 1)
        )
    }

    private func addressRow(_ address: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "mappin.and.ellipse")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Color.themeGreen)
                .frame(width: 18)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 3) {
                Text(L10n.string("地址"))
                    .font(.system(.caption2, design: .rounded).weight(.semibold))
                    .foregroundColor(Color.themeText.opacity(0.45))
                Text(address)
                    .font(.system(.footnote, design: .rounded))
                    .foregroundColor(Color.themeText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)

            Button {
                UIPasteboard.general.string = address
                copiedAddress = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    self.copiedAddress = false
                }
            } label: {
                Text(copiedAddress ? L10n.string("已复制") : L10n.string("复制"))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(Color.themeGreen)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 5)
                    .background(Color.themeGreen.opacity(0.10))
                    .cornerRadius(7)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 11)
    }

    private func detailLinkRow(systemName: String,
                               title: String,
                               value: String,
                               url: URL) -> some View {
        Link(destination: url) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: systemName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Color.themeGreen)
                    .frame(width: 18)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(.caption2, design: .rounded).weight(.semibold))
                        .foregroundColor(Color.themeText.opacity(0.45))
                    Text(value)
                        .font(.system(.footnote, design: .rounded))
                        .foregroundColor(Color.themeText)
                        .lineLimit(2)
                }

                Spacer(minLength: 4)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(Color.themeBorder)
                    .padding(.top, 4)
            }
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 我的笔记

    private var personalSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: "note.text")
                    .font(.system(size: 10, weight: .bold))
                Text(L10n.string("我的笔记"))
                    .font(.system(.caption, design: .rounded).weight(.bold))

                Spacer()

                Button(action: onEditNote) {
                    Text(personalNote == nil && personalTags.isEmpty ? L10n.string("添加") : L10n.string("编辑"))
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Color.themeGreen)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.themeGreen.opacity(0.10))
                        .cornerRadius(7)
                }
                .buttonStyle(.plain)
            }
            .foregroundColor(Color.themeText.opacity(0.55))

            if !personalTags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(personalTags, id: \.self) { tag in
                            Text(tag)
                                .font(.system(.caption2, design: .rounded).weight(.semibold))
                                .foregroundColor(Color.themeGreen)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(Color.themeGreen.opacity(0.10))
                                .cornerRadius(7)
                        }
                    }
                }
            }

            if let personalNote = personalNote, !personalNote.isEmpty {
                Text(personalNote)
                    .font(.system(.footnote, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.82))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(L10n.string("记录插座、安静程度、WiFi、久坐体验…"))
                    .font(.system(.caption, design: .rounded))
                    .foregroundColor(Color.themeText.opacity(0.42))
            }
        }
        .padding(12)
        .background(Color.themeCard)
        .cornerRadius(14)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color.themeBorder.opacity(0.4), lineWidth: 1)
        )
    }

    // MARK: - 按钮

    private var actionButtons: some View {
        VStack(spacing: 8) {
            Button(action: onRoute) {
                HStack(spacing: 7) {
                    Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                    Text(L10n.string("规划路线"))
                }
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeCard)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(Color.themeGreen)
                .cornerRadius(13)
            }
            .buttonStyle(.plain)

            Button {
                openInAppleMaps()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "map.fill")
                    Text(L10n.string("在 Apple 地图打开"))
                }
                .font(.system(.footnote, design: .rounded).weight(.bold))
                .foregroundColor(Color.themeText)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color.themeCard)
                .cornerRadius(13)
                .overlay(
                    RoundedRectangle(cornerRadius: 13)
                        .stroke(Color.themeBorder.opacity(0.55), lineWidth: 1.2)
                )
            }
            .buttonStyle(.plain)
        }
    }

    private func openInAppleMaps() {
        let placemark = MKPlacemark(coordinate: place.coordinate)
        let item = MKMapItem(placemark: placemark)
        item.name = place.name
        _ = item.openInMaps(launchOptions: nil)
    }
}
