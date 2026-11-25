//
//  MistakeCropView.swift
//  LetGoRunPet
//
//  错题图片框选裁剪。只用 UIKit + SwiftUI，兼容 iOS 16 / Xcode 14。
//  用法：拖动白框移动，拖右下角圆点调整大小，按「完成」返回裁好的图。
//

import SwiftUI
import UIKit

struct MistakeCropView: View {
    let image: UIImage
    let onCancel: () -> Void
    let onCrop: (UIImage) -> Void

    @State private var imageFrame: CGRect = .zero
    @State private var cropRect: CGRect = .zero
    @State private var moveStart: CGRect?
    @State private var resizeStart: CGRect?

    init(image: UIImage,
         onCancel: @escaping () -> Void,
         onCrop: @escaping (UIImage) -> Void) {
        // 先把 orientation 烘进像素，避免相机直拍的照片在裁剪时比例错。
        self.image = Self.prepared(image, maxDimension: 2400)
        self.onCancel = onCancel
        self.onCrop = onCrop
    }

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()

            VStack(spacing: 0) {
                header

                GeometryReader { geometry in
                    let bounds = geometry.size

                    ZStack {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(width: bounds.width, height: bounds.height)

                        cropOverlay(bounds: bounds)
                    }
                    .onAppear {
                        configure(for: bounds)
                    }
                    .onChange(of: bounds) { newBounds in
                        configure(for: newBounds)
                    }
                }
                .padding(.horizontal, 16)

                footer
            }
        }
    }

    // MARK: - 顶部 / 底部

    private var header: some View {
        HStack(spacing: 10) {
            Button {
                onCancel()
            } label: {
                Text(L10n.string("取消"))
                    .font(.system(.footnote, design: .rounded).weight(.semibold))
                    .foregroundColor(.white.opacity(0.75))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.plain)

            Spacer()

            Text(L10n.string("裁剪错题"))
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundColor(.white)

            Spacer()

            Button {
                crop()
            } label: {
                Text(L10n.string("完成"))
                    .font(.system(.footnote, design: .rounded).weight(.bold))
                    .foregroundColor(Color.themeCard)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 8)
                    .background(canCrop ? Color.themeGreen : Color.gray.opacity(0.5))
                    .cornerRadius(10)
            }
            .buttonStyle(.plain)
            .disabled(!canCrop)
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Text(L10n.string("拖动白框移动；拖右下角圆点调整大小"))
                .font(.system(.caption2, design: .rounded))
                .foregroundColor(.white.opacity(0.55))
                .lineLimit(2)

            Spacer(minLength: 8)

            Button {
                onCrop(image)
            } label: {
                Text(L10n.string("使用原图"))
                    .font(.system(.caption, design: .rounded).weight(.semibold))
                    .foregroundColor(.white.opacity(0.8))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.12))
                    .cornerRadius(8)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .padding(.bottom, 18)
    }

    private var canCrop: Bool {
        cropRect.width >= 24 && cropRect.height >= 24 && imageFrame.width > 0
    }

    // MARK: - 遮罩 / 框

    @ViewBuilder
    private func cropOverlay(bounds: CGSize) -> some View {
        if imageFrame.width > 0 && cropRect.width > 0 {
            ZStack {
                Path { path in
                    path.addRect(CGRect(origin: .zero, size: bounds))
                    path.addRect(cropRect)
                }
                .fill(Color.black.opacity(0.58), style: FillStyle(eoFill: true))
                .allowsHitTesting(false)

                Path { path in
                    path.addRect(cropRect)
                }
                .stroke(Color.white, lineWidth: 2)
                .allowsHitTesting(false)

                gridLines
                    .allowsHitTesting(false)

                // 拖动整个框
                Color.clear
                    .contentShape(Rectangle())
                    .frame(width: cropRect.width, height: cropRect.height)
                    .position(x: cropRect.midX, y: cropRect.midY)
                    .gesture(moveGesture)

                // 右下角手柄
                Circle()
                    .fill(Color.white)
                    .frame(width: 26, height: 26)
                    .overlay(
                        Circle()
                            .stroke(Color.themeGreen, lineWidth: 3)
                    )
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    .position(x: cropRect.maxX, y: cropRect.maxY)
                    .gesture(resizeGesture)
            }
        }
    }

    private var gridLines: some View {
        Path { path in
            let thirdW = cropRect.width / 3
            let thirdH = cropRect.height / 3

            for index in 1...2 {
                let x = cropRect.minX + thirdW * CGFloat(index)
                path.move(to: CGPoint(x: x, y: cropRect.minY))
                path.addLine(to: CGPoint(x: x, y: cropRect.maxY))

                let y = cropRect.minY + thirdH * CGFloat(index)
                path.move(to: CGPoint(x: cropRect.minX, y: y))
                path.addLine(to: CGPoint(x: cropRect.maxX, y: y))
            }
        }
        .stroke(Color.white.opacity(0.45), lineWidth: 0.8)
    }

    // MARK: - 手势

    private var moveGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                guard imageFrame.width > 0 else { return }
                if moveStart == nil {
                    moveStart = cropRect
                }
                guard let start = moveStart else { return }

                var newRect = start.offsetBy(dx: value.translation.width,
                                             dy: value.translation.height)
                newRect.origin.x = min(max(newRect.minX, imageFrame.minX),
                                       imageFrame.maxX - newRect.width)
                newRect.origin.y = min(max(newRect.minY, imageFrame.minY),
                                       imageFrame.maxY - newRect.height)
                cropRect = newRect
            }
            .onEnded { _ in
                moveStart = nil
            }
    }

    private var resizeGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                guard imageFrame.width > 0 else { return }
                if resizeStart == nil {
                    resizeStart = cropRect
                }
                guard let start = resizeStart else { return }

                let minWidth = min(50, imageFrame.width)
                let minHeight = min(50, imageFrame.height)
                let maxWidth = imageFrame.maxX - start.minX
                let maxHeight = imageFrame.maxY - start.minY

                let width = min(max(minWidth, start.width + value.translation.width), maxWidth)
                let height = min(max(minHeight, start.height + value.translation.height), maxHeight)

                cropRect = CGRect(x: start.minX,
                                  y: start.minY,
                                  width: width,
                                  height: height)
            }
            .onEnded { _ in
                resizeStart = nil
            }
    }

    // MARK: - 计算

    private func configure(for bounds: CGSize) {
        let frame = aspectFitRect(imageSize: image.size, in: bounds)
        guard frame.width > 0, frame.height > 0 else { return }
        imageFrame = frame

        if cropRect.width < 1 || cropRect.height < 1 {
            let inset = min(frame.width, frame.height) * 0.08
            cropRect = frame.insetBy(dx: inset, dy: inset)
        } else {
            cropRect = clamped(cropRect, to: frame)
        }
    }

    private func aspectFitRect(imageSize: CGSize, in bounds: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0,
              bounds.width > 0, bounds.height > 0 else { return .zero }

        let scale = min(bounds.width / imageSize.width,
                        bounds.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale,
                          height: imageSize.height * scale)
        return CGRect(x: (bounds.width - size.width) / 2,
                      y: (bounds.height - size.height) / 2,
                      width: size.width,
                      height: size.height)
    }

    private func clamped(_ rect: CGRect, to frame: CGRect) -> CGRect {
        let minWidth = min(50, frame.width)
        let minHeight = min(50, frame.height)
        var result = rect
        result.size.width = min(max(result.width, minWidth), frame.width)
        result.size.height = min(max(result.height, minHeight), frame.height)
        result.origin.x = min(max(result.minX, frame.minX), frame.maxX - result.width)
        result.origin.y = min(max(result.minY, frame.minY), frame.maxY - result.height)
        return result
    }

    // MARK: - 输出

    private func crop() {
        guard canCrop,
              let cgImage = image.cgImage else {
            onCancel()
            return
        }

        let scaleX = CGFloat(cgImage.width) / imageFrame.width
        let scaleY = CGFloat(cgImage.height) / imageFrame.height

        let rawRect = CGRect(
            x: (cropRect.minX - imageFrame.minX) * scaleX,
            y: (cropRect.minY - imageFrame.minY) * scaleY,
            width: cropRect.width * scaleX,
            height: cropRect.height * scaleY
        ).integral

        let imageBounds = CGRect(x: 0, y: 0,
                                 width: CGFloat(cgImage.width),
                                 height: CGFloat(cgImage.height))
        let pixelRect = rawRect.intersection(imageBounds)

        guard pixelRect.width >= 1, pixelRect.height >= 1,
              let cropped = cgImage.cropping(to: pixelRect) else {
            onCancel()
            return
        }

        let result = UIImage(cgImage: cropped, scale: 1, orientation: .up)
        onCrop(result)
    }

    /// 把 orientation 转成 .up，并按最长边缩小，避免 12MP 原图占太多内存。
    private static func prepared(_ source: UIImage, maxDimension: CGFloat) -> UIImage {
        let pixelSize = source.cgImage.map {
            CGSize(width: CGFloat($0.width), height: CGFloat($0.height))
        } ?? CGSize(width: source.size.width * source.scale,
                    height: source.size.height * source.scale)

        let orientedSize: CGSize
        switch source.imageOrientation {
        case .left, .leftMirrored, .right, .rightMirrored:
            orientedSize = CGSize(width: pixelSize.height, height: pixelSize.width)
        default:
            orientedSize = pixelSize
        }

        guard orientedSize.width > 0, orientedSize.height > 0 else { return source }

        let longest = max(orientedSize.width, orientedSize.height)
        let scale = min(1, maxDimension / longest)
        let targetSize = CGSize(width: orientedSize.width * scale,
                                height: orientedSize.height * scale)

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.image { _ in
            source.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }
}
