// 从 tools/icon-source.jpg 生成铺满画面的 1024x1024 App 图标（无 alpha）。
// 方形源图直接缩放；非方形旧源图裁掉四周留白。
// 用法：swift tools/make_icon.swift [源图] [输出 PNG]
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let sourcePath = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : root.appendingPathComponent("tools/icon-source.jpg").path
let outputPath = CommandLine.arguments.count > 2
    ? CommandLine.arguments[2]
    : root.appendingPathComponent("Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png").path

guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: sourcePath) as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
    fputs("failed to read source icon: \(sourcePath)\n", stderr)
    exit(1)
}

// 方形源图（如 2048x2048 生成图）直接用整张；非方形旧源图按 1254 布局裁掉四周留白与阴影。
let cropped: CGImage
if image.width == image.height {
    cropped = image
} else {
    let scaleX = CGFloat(image.width) / 1254.0
    let scaleY = CGFloat(image.height) / 1254.0
    let crop = CGRect(x: 144 * scaleX, y: 140 * scaleY, width: 958 * scaleX, height: 958 * scaleY)
    guard let c = image.cropping(to: crop) else {
        fputs("failed to crop source icon\n", stderr)
        exit(1)
    }
    cropped = c
}

let size = 1024
let colorSpace = CGColorSpaceCreateDeviceRGB()
guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                              bytesPerRow: 0, space: colorSpace,
                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { exit(1) }
context.interpolationQuality = .high
context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
context.fill(CGRect(x: 0, y: 0, width: size, height: size))
context.draw(cropped, in: CGRect(x: 0, y: 0, width: size, height: size))

guard let outputImage = context.makeImage(),
      let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: outputPath) as CFURL,
                                                        UTType.png.identifier as CFString, 1, nil) else {
    exit(1)
}
CGImageDestinationAddImage(destination, outputImage, nil)
guard CGImageDestinationFinalize(destination) else { exit(1) }
print("wrote \(outputPath)")
