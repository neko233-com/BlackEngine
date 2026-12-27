import Foundation
import UIKit
import CoreText
import Metal

// Canvas-style HUD overlay ported from BlackEngine's mini-game runtime.
// `gameplay.texts()` returns 10-float UI commands; they are rasterized with
// CoreGraphics/CoreText into a design-resolution RGBA texture and composited
// over the Metal sprite pass. The language chip toggles zh/en locally.
final class OverlayRenderer {
    private let gpu: MTLDevice
    private let pipeline: MTLRenderPipelineState
    private let depthState: MTLDepthStencilState
    private let textures: [MTLTexture]
    let designWidth: Int
    let designHeight: Int

    private let pixels: UnsafeMutableRawPointer
    private let context: CGContext
    private let colorSpace: CGColorSpace
    private var commands = [Float](repeating: 0, count: 40960)
    private var localeZH = true
    private var langRect: CGRect?
    private var shapes: [String: TextShape] = [:]

    private struct TextShape {
        let path: CGPath
        let width: CGFloat
        let ascent: CGFloat
        let descent: CGFloat
    }

    private static let weaponZH = ["魔杖", "左轮", "飞刀", "火球"]
    private static let weaponEN = ["WAND", "REVOLVER", "KNIFE", "FIREBALL"]
    private static let weaponSymbols = ["✦", "➤", "†", "●"]
    // Index 1...6: zh name, zh description, en name, en description.
    private static let shop: [[String]] = [
        [],
        ["极速射击", "全武器冷却缩减", "RAPID FIRE", "ALL COOLDOWN -"],
        ["散射弹丸", "额外弹丸", "SPREAD SHOT", "EXTRA PELLET"],
        ["重型弹药", "全体伤害+1", "HEAVY ROUND", "ALL DAMAGE +1"],
        ["迅捷靴子", "移动速度+12%", "SWIFT BOOTS", "MOVE SPEED +12%"],
        ["强化体魄", "生命上限+25", "MAX VITALITY", "MAX HP +25"],
        ["磁力核心", "拾取范围+46", "MAGNET CORE", "PICKUP RANGE +46"]
    ]

    init(gpu: MTLDevice, library: MTLLibrary, colorFormat: MTLPixelFormat, depthFormat: MTLPixelFormat,
         slots: Int) throws {
        self.gpu = gpu
        let size = Self.loadDesignSize()
        designWidth = size.0
        designHeight = size.1
        // The CPU canvas can be reused after replace(). Each submitted
        // command needs its own immutable texture until GPU completion.
        let surface = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm,
                                                               width: size.0, height: size.1, mipmapped: false)
        surface.storageMode = .shared
        surface.usage = .shaderRead
        textures = try (0..<slots).map { _ in
            guard let texture = gpu.makeTexture(descriptor: surface) else { throw PlayerError.metal }
            return texture
        }

        let byteCount = size.0 * size.1 * 4
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: byteCount, alignment: 16)
        buffer.initializeMemory(as: UInt8.self, repeating: 0, count: byteCount)
        pixels = buffer
        colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(data: buffer, width: size.0, height: size.1,
                                  bitsPerComponent: 8, bytesPerRow: size.0 * 4, space: colorSpace,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue |
                                    CGBitmapInfo.byteOrder32Big.rawValue) else {
            buffer.deallocate()
            throw PlayerError.metal
        }
        context = ctx

        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = library.makeFunction(name: "overlayVertex")
        desc.fragmentFunction = library.makeFunction(name: "overlayFragment")
        desc.colorAttachments[0].pixelFormat = colorFormat
        desc.depthAttachmentPixelFormat = depthFormat
        let target = desc.colorAttachments[0]!
        target.isBlendingEnabled = true
        // The CoreGraphics bitmap stores premultiplied alpha.
        target.sourceRGBBlendFactor = .one
        target.destinationRGBBlendFactor = .oneMinusSourceAlpha
        target.sourceAlphaBlendFactor = .one
        target.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        pipeline = try playerPipeline(gpu, desc)

        let ds = MTLDepthStencilDescriptor()
        ds.depthCompareFunction = .always
        ds.isDepthWriteEnabled = false
        guard let state = gpu.makeDepthStencilState(descriptor: ds) else { throw PlayerError.metal }
        depthState = state
    }

    deinit {
        pixels.deallocate()
    }

    private static func loadDesignSize() -> (Int, Int) {
        let fallback = (750, 1624)
        guard let url = Bundle.main.url(forResource: "game", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let cfg = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let w = (cfg["width"] as? NSNumber)?.intValue,
              let h = (cfg["height"] as? NSNumber)?.intValue,
              w > 0, h > 0 else { return fallback }
        return (w, h)
    }

    func hitLanguage(_ designPoint: CGPoint) -> Bool {
        guard let rect = langRect else { return false }
        return rect.contains(designPoint)
    }

    func toggleLanguage() { localeZH.toggle() }

    private var locale: String { localeZH ? "zh" : "en" }

    private func uiTextFor(_ id: Int, _ a1: Double, _ a2: Double) -> String {
        let n = Int(a1.rounded())
        let zh = localeZH
        switch id {
        case 1: return zh ? "第 \(n) 波" : "WAVE \(n)"
        case 2: return "\(Int(a1.rounded()))/\(Int(a2.rounded()))"
        case 3: return zh ? "金币 \(n)" : "GOLD \(n)"
        case 4:
            let wi = max(0, min(3, n))
            return (zh ? "武器 · " : "WEAPON · ") + (zh ? Self.weaponZH[wi] : Self.weaponEN[wi])
        case 5: return zh ? "等级 \(n)" : "LV \(n)"
        case 6: return zh ? "击杀 \(n)" : "KILLS \(n)"
        case 7: return zh ? "武器 4 · 伤害 \(n)" : "ARSENAL 4 · DMG \(n)"
        case 8: return zh ? "拖拽 / WASD 移动 · 自动开火" : "DRAG / WASD · AUTO FIRE"
        case 9: return zh ? "游戏结束" : "GAME OVER"
        case 10:
            return zh ? "第 \(n) 波 · 击杀 \(Int(a2.rounded()))" : "WAVE \(n) · KILLS \(Int(a2.rounded()))"
        case 11: return zh ? "分数 \(n)" : "SCORE \(n)"
        case 12: return zh ? "点击屏幕重开" : "TAP TO RESTART"
        case 13: return zh ? "第 \(n) 波完成" : "WAVE \(n) CLEAR"
        case 14: return zh ? "升级" : "LEVEL UP"
        case 15: return zh ? "选择补给" : "CHOOSE SUPPLY"
        case 20:
            let sec = max(0, n)
            return String(format: "%d:%02d", sec / 60, sec % 60)
        case 21: return String(n)
        default: break
        }
        if id >= 41 && id <= 46 {
            let s = Self.shop[id - 40]
            return zh ? s[0] : s[2]
        }
        if id >= 51 && id <= 56 {
            let s = Self.shop[id - 50]
            return zh ? s[1] : s[3]
        }
        return ""
    }

    private func color(_ rgb: Float, _ alpha: Float) -> CGColor {
        let raw = rgb.isFinite ? max(0, min(0xffffff, rgb)) : 0
        let n = Int32(raw)
        let a = alpha.isFinite ? max(0, min(1, alpha)) : 1
        return CGColor(red: CGFloat((n >> 16) & 0xff) / 255,
                       green: CGFloat((n >> 8) & 0xff) / 255,
                       blue: CGFloat(n & 0xff) / 255, alpha: CGFloat(a))
    }

    private func font(size: CGFloat, bold: Bool) -> CTFont {
        let px = max(10, min(88, size))
        let names = bold ? ["STSongti-SC-Bold", "Songti SC Bold", "STSongti-SC-Regular"] : ["STSongti-SC-Regular", "Songti SC"]
        for name in names {
            if let font = UIFont(name: name, size: px) { return font as CTFont }
        }
        return UIFont.systemFont(ofSize: px, weight: bold ? .bold : .medium) as CTFont
    }

    private func textShape(_ text: String, px: CGFloat, bold: Bool) -> TextShape? {
        let key = "\(bold ? 1 : 0)|\(Int(px))|\(text)"
        if let cached = shapes[key] { return cached }
        let ctFont = font(size: px, bold: bold)
        let attr = NSAttributedString(string: text,
                                      attributes: [NSAttributedString.Key(kCTFontAttributeName as String): ctFont])
        let line = CTLineCreateWithAttributedString(attr as CFAttributedString)
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
        let path = CGMutablePath()
        guard let runs = CTLineGetGlyphRuns(line) as? [CTRun] else { return nil }
        for run in runs {
            let count = CTRunGetGlyphCount(run)
            guard count > 0 else { continue }
            let attrs = CTRunGetAttributes(run) as NSDictionary
            guard let rawFont = attrs[kCTFontAttributeName as String] else { continue }
            let runFont = rawFont as! CTFont
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            let range = CFRange(location: 0, length: count)
            glyphs.withUnsafeMutableBufferPointer { buf in
                if let base = buf.baseAddress { CTRunGetGlyphs(run, range, base) }
            }
            positions.withUnsafeMutableBufferPointer { buf in
                if let base = buf.baseAddress { CTRunGetPositions(run, range, base) }
            }
            for i in 0..<count {
                if let gp = CTFontCreatePathForGlyph(runFont, glyphs[i], nil) {
                    let transform = CGAffineTransform(translationX: positions[i].x, y: positions[i].y)
                    path.addPath(gp, transform: transform)
                }
            }
        }
        let shape = TextShape(path: path, width: width, ascent: ascent, descent: descent)
        if shapes.count > 768 { shapes.removeAll(keepingCapacity: true) }
        shapes[key] = shape
        return shape
    }

    private func drawText(_ text: String, x: CGFloat, y: CGFloat, size: CGFloat, rgb: Float,
                          align: Int, bold: Bool, stroke: Bool, ctx: CGContext) {
        guard !text.isEmpty else { return }
        let px = max(10, min(88, size))
        guard let shape = textShape(text, px: px, bold: bold) else { return }
        let drawX: CGFloat
        switch align {
        case 0: drawX = x
        case 2: drawX = x - shape.width
        default: drawX = x - shape.width / 2
        }
        let baseline = y + (shape.ascent - shape.descent) / 2
        ctx.saveGState()
        ctx.translateBy(x: drawX, y: baseline)
        ctx.scaleBy(x: 1, y: -1)
        if stroke {
            ctx.addPath(shape.path)
            ctx.setLineJoin(.round)
            ctx.setLineWidth(max(3, px * 0.15))
            ctx.setStrokeColor(CGColor(red: 10/255, green: 8/255, blue: 7/255, alpha: 0.62))
            ctx.strokePath()
        }
        ctx.addPath(shape.path)
        ctx.setFillColor(color(rgb, 1))
        ctx.fillPath()
        ctx.restoreGState()
    }

    private func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
        let r = max(0, min(radius, rect.width / 2, rect.height / 2))
        return CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
    }

    private func paint(ctx: CGContext, count: Int) {
        ctx.saveGState()
        ctx.clear(CGRect(x: 0, y: 0, width: designWidth, height: designHeight))
        ctx.translateBy(x: 0, y: CGFloat(designHeight))
        ctx.scaleBy(x: 1, y: -1)
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        langRect = nil
        commands.withUnsafeBufferPointer { buf in
            guard let heap = buf.baseAddress else { return }
            for i in 0..<count {
                let o = i * 10
                let kind = Int(heap[o])
                if kind == 0 {
                    let x = CGFloat(heap[o + 1]), y = CGFloat(heap[o + 2])
                    let w = CGFloat(heap[o + 3]), h = CGFloat(heap[o + 4])
                    let rgb = heap[o + 5]
                    let style = Int(heap[o + 6].rounded())
                    let alpha = heap[o + 7]
                    let rect = CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h)
                    if style == 6 {
                        ctx.setFillColor(color(rgb, alpha))
                        ctx.fill(rect)
                        continue
                    }
                    if w <= 0 || h <= 0 { continue }
                    let radius: CGFloat = style == 0 ? 18 : style == 1 ? 14 : style == 3 ? 8 : style == 4 ? min(8, h / 2) : 9
                    ctx.saveGState()
                    if style == 0 || style == 1 {
                        ctx.setShadow(offset: CGSize(width: 0, height: 4), blur: 12,
                                      color: CGColor(gray: 0, alpha: 0.48))
                    } else if style == 4 {
                        ctx.setShadow(offset: .zero, blur: 10, color: color(rgb, 0.5))
                    }
                    ctx.addPath(rounded(rect, radius))
                    ctx.setFillColor(color(rgb, alpha))
                    ctx.fillPath()
                    ctx.restoreGState()
                    if style == 0 || style == 1 {
                        let inner = CGRect(x: rect.minX + 1, y: rect.minY + 1, width: rect.width - 2, height: rect.height - 2)
                        ctx.addPath(rounded(inner, style == 0 ? 17 : 13))
                        ctx.setStrokeColor(style == 0 ? CGColor(red: 206/255, green: 172/255, blue: 116/255, alpha: 0.55)
                                                      : CGColor(red: 190/255, green: 158/255, blue: 104/255, alpha: 0.35))
                        ctx.setLineWidth(style == 0 ? 2.5 : 1.5)
                        ctx.strokePath()
                    } else if style == 2 || style == 3 {
                        ctx.addPath(rounded(rect, style == 3 ? 8 : 9))
                        ctx.setStrokeColor(CGColor(red: 12/255, green: 10/255, blue: 9/255, alpha: 0.55))
                        ctx.setLineWidth(2)
                        ctx.strokePath()
                    }
                } else if kind == 1 {
                    let id = Int(heap[o + 1].rounded())
                    let a1 = Double(heap[o + 2]), a2 = Double(heap[o + 3])
                    let x = CGFloat(heap[o + 4]), y = CGFloat(heap[o + 5])
                    let size = CGFloat(heap[o + 6])
                    let rgb = heap[o + 7]
                    let align = Int(heap[o + 8].rounded())
                    let bold = Int(heap[o + 9].rounded()) != 0
                    let text = uiTextFor(id, a1, a2)
                    if text.isEmpty { continue }
                    let px = max(10, min(88, size))
                    drawText(text, x: x, y: y, size: px, rgb: rgb, align: align, bold: bold, stroke: true, ctx: ctx)
                } else if kind == 2 {
                    let wi = max(0, min(3, Int(heap[o + 1].rounded())))
                    let x = CGFloat(heap[o + 2]), y = CGFloat(heap[o + 3])
                    let s = CGFloat(max(20, min(64, heap[o + 4])))
                    let rgb = heap[o + 5]
                    let ratio = CGFloat(max(0, min(1, heap[o + 6])))
                    let rect = CGRect(x: x - s / 2, y: y - s / 2, width: s, height: s)
                    ctx.addPath(rounded(rect, 10))
                    ctx.setFillColor(CGColor(red: 20/255, green: 17/255, blue: 15/255, alpha: 0.92))
                    ctx.fillPath()
                    ctx.addPath(rounded(rect, 10))
                    ctx.setStrokeColor(color(rgb, 0.9))
                    ctx.setLineWidth(2.5)
                    ctx.strokePath()
                    ctx.saveGState()
                    ctx.setShadow(offset: .zero, blur: 8, color: color(rgb, 0.7))
                    drawText(Self.weaponSymbols[wi], x: x, y: y - 1, size: s * 0.48, rgb: rgb,
                             align: 1, bold: true, stroke: false, ctx: ctx)
                    ctx.restoreGState()
                    let bw = s - 10, bx = rect.minX + 5, by = rect.minY + s - 8
                    let track = CGRect(x: bx, y: by, width: bw, height: 4)
                    ctx.addPath(rounded(track, 2))
                    ctx.setFillColor(CGColor(red: 10/255, green: 9/255, blue: 8/255, alpha: 0.8))
                    ctx.fillPath()
                    if ratio > 0.02 {
                        let fill = CGRect(x: bx, y: by, width: bw * ratio, height: 4)
                        ctx.addPath(rounded(fill, 2))
                        ctx.setFillColor(color(rgb, 1))
                        ctx.fillPath()
                    }
                } else if kind == 3 {
                    let x = CGFloat(heap[o + 1]), y = CGFloat(heap[o + 2])
                    let w = CGFloat(max(40, min(240, heap[o + 3])))
                    let h = CGFloat(max(24, min(96, heap[o + 4])))
                    let rect = CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h)
                    langRect = rect
                    ctx.addPath(rounded(rect, 12))
                    ctx.setFillColor(CGColor(red: 26/255, green: 22/255, blue: 20/255, alpha: 0.94))
                    ctx.fillPath()
                    ctx.addPath(rounded(rect, 12))
                    ctx.setStrokeColor(localeZH ? CGColor(red: 233/255, green: 196/255, blue: 126/255, alpha: 0.9)
                                                : CGColor(red: 132/255, green: 214/255, blue: 224/255, alpha: 0.9))
                    ctx.setLineWidth(2.5)
                    ctx.strokePath()
                    let label = localeZH ? "中文 / EN" : "中 / EN"
                    let textColor: Float = localeZH ? 0xf3d08a : 0xa8e6ee
                    drawText(label, x: x, y: y + 1, size: 19, rgb: textColor,
                             align: 1, bold: true, stroke: false, ctx: ctx)
                } else if kind == 4 {
                    let x = CGFloat(heap[o + 1]), y = CGFloat(heap[o + 2])
                    let s = CGFloat(max(24, min(96, heap[o + 3])))
                    let rgb = heap[o + 4]
                    ctx.saveGState()
                    ctx.addEllipse(in: CGRect(x: x - s / 2, y: y - s / 2, width: s, height: s))
                    ctx.setFillColor(CGColor(red: 20/255, green: 17/255, blue: 15/255, alpha: 0.95))
                    ctx.fillPath()
                    ctx.setShadow(offset: .zero, blur: 14, color: color(rgb, 0.8))
                    ctx.addEllipse(in: CGRect(x: x - s / 2, y: y - s / 2, width: s, height: s))
                    ctx.setStrokeColor(color(rgb, 0.95))
                    ctx.setLineWidth(3.5)
                    ctx.strokePath()
                    ctx.restoreGState()
                    let inner = s * 0.29
                    ctx.addEllipse(in: CGRect(x: x - inner, y: y - inner, width: inner * 2, height: inner * 2))
                    ctx.setFillColor(color(rgb, 0.28))
                    ctx.fillPath()
                    drawText("✦", x: x, y: y + 1, size: s * 0.42, rgb: rgb,
                             align: 1, bold: true, stroke: false, ctx: ctx)
                } else if kind == 5 {
                    let x = CGFloat(heap[o + 1]), y = CGFloat(heap[o + 2])
                    let w = CGFloat(max(8, min(240, heap[o + 3])))
                    let h = CGFloat(max(4, min(20, heap[o + 4])))
                    let r = CGFloat(max(0, min(1, heap[o + 5])))
                    let rect = CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h)
                    ctx.addPath(rounded(rect, h / 2))
                    ctx.setFillColor(CGColor(red: 12/255, green: 10/255, blue: 9/255, alpha: 0.86))
                    ctx.fillPath()
                    if r > 0.01 {
                        let fill = CGRect(x: rect.minX + 1.5, y: rect.minY + 1.5,
                                          width: (w - 3) * r, height: h - 3)
                        ctx.addPath(rounded(fill, (h - 3) / 2))
                        ctx.setFillColor(CGColor(red: 229/255, green: 72/255, blue: 77/255, alpha: 1))
                        ctx.fillPath()
                    }
                }
            }
        }
        ctx.restoreGState()
    }

    /// Queries gameplay.texts, rasterizes the batch and encodes the overlay quad.
    func encode(gameHandle: UnsafeMutableRawPointer, encoder: MTLRenderCommandEncoder, slot: Int) {
        let count = commands.withUnsafeMutableBufferPointer { buf -> Int32 in
            guard let base = buf.baseAddress else { return -1 }
            return BEGameTexts(gameHandle, Int32(designWidth), Int32(designHeight), base, Int32(buf.count))
        }
        guard count >= 0, count <= 1024 else { return }
        // Clear even when the batch is empty so a previous HUD cannot linger.
        paint(ctx: context, count: Int(count))
        let texture = textures[slot]
        texture.replace(region: MTLRegionMake2D(0, 0, designWidth, designHeight), mipmapLevel: 0,
                        withBytes: pixels, bytesPerRow: designWidth * 4)
        encoder.setRenderPipelineState(pipeline)
        encoder.setDepthStencilState(depthState)
        encoder.setCullMode(.none)
        encoder.setFragmentTexture(texture, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }
}
