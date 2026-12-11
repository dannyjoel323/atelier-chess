import AppKit
import Foundation

/// Y2K board renderer: glossy themed squares inside a chrome bezel, Blender-rendered
/// piece sprites, neon move hints and a particle layer for captures, checks and mates.
@MainActor
public final class PhysicalBoardView: NSView {
    public var state: ChessAppState {
        didSet { needsDisplay = true }
    }

    // Drag & animation state
    private var draggingFrom: SquareCoord? = nil
    private var dragPoint: CGPoint? = nil
    private var pointerDownPoint: CGPoint? = nil
    private var pointerDownWasSelected: Bool = false
    private var hoverSquare: SquareCoord? = nil

    private var animFrom: SquareCoord? = nil
    private var animTo: SquareCoord? = nil
    private var animRookFrom: SquareCoord? = nil
    private var animRookTo: SquareCoord? = nil
    private var animProgress: CGFloat = 1.0
    private var lastAnimatedUUID: UUID? = nil
    private var lastFXUUID: UUID? = nil

    // Effects
    private struct Particle {
        var pos: CGPoint
        var vel: CGVector
        var life: CGFloat
        var maxLife: CGFloat
        var size: CGFloat
        var color: CGColor
        var spin: CGFloat
        var isRing: Bool = false
    }
    private var particles: [Particle] = []
    private var shake: CGFloat = 0
    private var checkPulse: CGFloat = 0
    private var frameTimer: Timer? = nil
    private var lastTick = CACurrentMediaTime()

    private var cachedBoardImage: CGImage? = nil
    private var cachedBoardKey: String = ""

    public init(state: ChessAppState) {
        self.state = state
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = .clear
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    public override var isOpaque: Bool { false }
    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeAlways, .inVisibleRect, .mouseEnteredAndExited], owner: self))
    }

    private var didInitialSync = false

    public func syncAnimationIfNeeded() {
        // A freshly created board (or one with no size yet) adopts the current move/FX without replaying it.
        if !didInitialSync || bounds.width < 10 {
            didInitialSync = bounds.width >= 10
            lastAnimatedUUID = state.lastMoveAnimation?.id
            lastFXUUID = state.moveFX?.id
            needsDisplay = true
            return
        }
        if let anim = state.lastMoveAnimation, anim.id != lastAnimatedUUID {
            lastAnimatedUUID = anim.id
            animFrom = anim.from
            animTo = anim.to
            animRookFrom = anim.rookFrom
            animRookTo = anim.rookTo
            animProgress = 0.0
            startTicking()
        }
        if let fx = state.moveFX, fx.id != lastFXUUID {
            lastFXUUID = fx.id
            spawnFX(fx)
        }
        needsDisplay = true
    }

    // MARK: - Frame loop

    private func startTicking() {
        guard frameTimer == nil else { return }
        lastTick = CACurrentMediaTime()
        frameTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func tick() {
        let now = CACurrentMediaTime()
        let dt = CGFloat(min(0.05, now - lastTick))
        lastTick = now

        if animProgress < 1 {
            animProgress = min(1, animProgress + dt / 0.26)
            if animProgress >= 1 { animFrom = nil; animTo = nil; animRookFrom = nil; animRookTo = nil }
        }
        for i in particles.indices {
            particles[i].pos.x += particles[i].vel.dx * dt
            particles[i].pos.y += particles[i].vel.dy * dt
            if !particles[i].isRing { particles[i].vel.dy -= 520 * dt }   // gravity (AppKit y-up)
            particles[i].vel.dx *= (1 - 1.6 * dt)
            particles[i].life -= dt
            particles[i].spin += dt * 6
        }
        particles.removeAll { $0.life <= 0 }
        shake = max(0, shake - dt * 2.8)
        checkPulse = max(0, checkPulse - dt * 0.9)

        let busy = animProgress < 1 || !particles.isEmpty || shake > 0 || checkPulse > 0
        needsDisplay = true
        if !busy {
            frameTimer?.invalidate()
            frameTimer = nil
        }
    }

    private func spawnFX(_ fx: MoveFX) {
        let layout = computeLayout()
        let r = rectForSquare(fx.to, layout: layout)
        let c = CGPoint(x: r.midX, y: r.midY)
        let sq = layout.squareSize
        let palette = BoardPalette.forEdition(state.boardEdition)

        // Landing ripple
        particles.append(Particle(pos: c, vel: .zero, life: 0.45, maxLife: 0.45, size: sq * 0.9, color: palette.accent, spin: 0, isRing: true))

        if fx.isCapture {
            let colors: [CGColor] = [
                NSColor(calibratedRed: 1.0, green: 0.31, blue: 0.85, alpha: 1).cgColor,
                NSColor(calibratedRed: 0.37, green: 0.95, blue: 1.0, alpha: 1).cgColor,
                NSColor(calibratedRed: 0.78, green: 1.0, blue: 0.24, alpha: 1).cgColor,
                NSColor.white.cgColor,
            ]
            for i in 0..<34 {
                let a = CGFloat.random(in: 0..<(2 * .pi))
                let spd = CGFloat.random(in: 160...520) * (sq / 80)
                particles.append(Particle(
                    pos: c, vel: CGVector(dx: cos(a) * spd, dy: sin(a) * spd + 220),
                    life: CGFloat.random(in: 0.5...0.95), maxLife: 0.95,
                    size: CGFloat.random(in: 4...11) * (sq / 80), color: colors[i % colors.count], spin: a
                ))
            }
            shake = max(shake, 0.35)
        }
        if fx.isCheck { checkPulse = 1; shake = max(shake, 0.6) }
        if fx.isMate {
            shake = 1.0
            let w = bounds.width
            for i in 0..<140 {
                let x = CGFloat.random(in: 0...w)
                particles.append(Particle(
                    pos: CGPoint(x: x, y: bounds.height + CGFloat.random(in: 0...120)),
                    vel: CGVector(dx: CGFloat.random(in: -90...90), dy: CGFloat.random(in: -200 ... -40)),
                    life: CGFloat.random(in: 1.4...2.6), maxLife: 2.6,
                    size: CGFloat.random(in: 6...14), color: [palette.accent, palette.accent2, NSColor.white.cgColor][i % 3],
                    spin: CGFloat(i)
                ))
            }
        }
        startTicking()
    }

    // MARK: - Board Geometry

    private struct BoardLayout {
        let frameRect: CGRect
        let gridRect: CGRect
        let squareSize: CGFloat
    }

    private func computeLayout() -> BoardLayout {
        // Leave headroom above the top rank for tall sprites.
        let side = max(240, min(bounds.width - 16, bounds.height - 30))
        let outerSide = floor(side)
        let frameBorder = floor(outerSide * 0.045)
        let gridSide = outerSide - frameBorder * 2
        let sq = gridSide / 8.0
        let originX = floor((bounds.width - outerSide) * 0.5)
        let originY = floor((bounds.height - outerSide) * 0.5) - 8
        let frameRect = CGRect(x: originX, y: originY, width: outerSide, height: outerSide)
        let gridRect = CGRect(x: originX + frameBorder, y: originY + frameBorder, width: gridSide, height: gridSide)
        return BoardLayout(frameRect: frameRect, gridRect: gridRect, squareSize: sq)
    }

    private func rectForSquare(_ sq: SquareCoord, layout: BoardLayout) -> CGRect {
        let col = state.orientation == .white ? sq.file : (7 - sq.file)
        let row = state.orientation == .white ? sq.rank : (7 - sq.rank)
        return CGRect(
            x: layout.gridRect.minX + CGFloat(col) * layout.squareSize,
            y: layout.gridRect.minY + CGFloat(row) * layout.squareSize,
            width: layout.squareSize, height: layout.squareSize
        )
    }

    private func squareAtPoint(_ pt: CGPoint, layout: BoardLayout) -> SquareCoord? {
        guard layout.gridRect.contains(pt) else { return nil }
        let col = Int((pt.x - layout.gridRect.minX) / layout.squareSize)
        let row = Int((pt.y - layout.gridRect.minY) / layout.squareSize)
        guard (0..<8).contains(col), (0..<8).contains(row) else { return nil }
        let file = state.orientation == .white ? col : (7 - col)
        let rank = state.orientation == .white ? row : (7 - row)
        return SquareCoord(file: file, rank: rank)
    }

    // MARK: - Mouse

    public override func mouseMoved(with event: NSEvent) {
        let sq = squareAtPoint(convert(event.locationInWindow, from: nil), layout: computeLayout())
        if sq != hoverSquare { hoverSquare = sq; needsDisplay = true }
    }

    public override func mouseExited(with event: NSEvent) {
        hoverSquare = nil
        needsDisplay = true
    }

    public override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        pointerDownPoint = pt
        let layout = computeLayout()
        guard let sq = squareAtPoint(pt, layout: layout) else {
            state.selectedSquare = nil
            state.legalTargets = []
            pointerDownWasSelected = false
            return
        }
        pointerDownWasSelected = (state.selectedSquare == sq)
        if state.canPickUpPiece(at: sq) {
            draggingFrom = sq
            dragPoint = pt
            state.beginDragSelection(at: sq)
            SoundPlayer.shared.playPickup()
        }
    }

    public override func mouseDragged(with event: NSEvent) {
        guard draggingFrom != nil else { return }
        dragPoint = convert(event.locationInWindow, from: nil)
        hoverSquare = squareAtPoint(dragPoint!, layout: computeLayout())
        needsDisplay = true
    }

    public override func mouseUp(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        let layout = computeLayout()
        let clickedSq = squareAtPoint(pt, layout: layout)
        let dragDist = pointerDownPoint.map { hypot(pt.x - $0.x, pt.y - $0.y) } ?? 0
        let wasSelectedBeforeDown = pointerDownWasSelected
        pointerDownWasSelected = false

        if let from = draggingFrom, dragDist > 6 {
            draggingFrom = nil
            dragPoint = nil
            pointerDownPoint = nil
            if let dest = clickedSq, from != dest, state.tryDragMove(from: from, to: dest) {
                needsDisplay = true
                return
            }
            needsDisplay = true
            return
        }

        draggingFrom = nil
        dragPoint = nil
        pointerDownPoint = nil
        if let sq = clickedSq {
            if wasSelectedBeforeDown && state.selectedSquare == sq {
                state.selectedSquare = nil
                state.legalTargets = []
            } else {
                state.selectOrMove(square: sq)
            }
        }
        needsDisplay = true
    }

    // MARK: - Drawing

    public override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let palette = BoardPalette.forEdition(state.boardEdition)
        let layout = computeLayout()
        let scaleFactor = window?.backingScaleFactor ?? 2.0

        ctx.saveGState()
        if shake > 0 {
            let amp = shake * shake * layout.squareSize * 0.09
            let t = CACurrentMediaTime() * 60
            ctx.translateBy(x: CGFloat(sin(t * 1.7)) * amp, y: CGFloat(cos(t * 2.3)) * amp)
        }

        // 1. Cached static board (bezel + squares + coordinates)
        let cacheKey = "\(Int(bounds.width))x\(Int(bounds.height))-\(scaleFactor)-\(state.boardEdition.rawValue)-\(state.orientation.rawValue)-\(state.showCoordinates)"
        if cachedBoardKey != cacheKey || cachedBoardImage == nil {
            cachedBoardKey = cacheKey
            cachedBoardImage = renderStaticBoardImage(layout: layout, palette: palette, scale: scaleFactor)
        }
        if let bgImg = cachedBoardImage { ctx.draw(bgImg, in: bounds) }

        // 2. Highlights
        let pos = state.displayedPosition
        let lastMove = state.lastMoveSquares
        let checkedKing = state.checkedKingSquare
        let legalSet = Set(state.legalTargets.map(\.to))
        let captureSet = Set(state.legalTargets.filter(\.isCapture).map(\.to))
        let time = CACurrentMediaTime()

        for rank in 0..<8 {
            for file in 0..<8 {
                guard let sq = SquareCoord(file: file, rank: rank) else { continue }
                let rect = rectForSquare(sq, layout: layout)
                let center = CGPoint(x: rect.midX, y: rect.midY)

                if let lm = lastMove, lm.from == sq || lm.to == sq {
                    ctx.setFillColor(palette.lastMoveTint)
                    ctx.fill(rect)
                }
                if state.selectedSquare == sq {
                    ctx.setFillColor(palette.selectedTint)
                    ctx.fill(rect)
                    ctx.setStrokeColor(palette.accent)
                    ctx.setLineWidth(max(2, layout.squareSize * 0.04))
                    ctx.stroke(rect.insetBy(dx: layout.squareSize * 0.03, dy: layout.squareSize * 0.03))
                }
                if hoverSquare == sq, legalSet.contains(sq) || state.canPickUpPiece(at: sq) {
                    ctx.setFillColor(palette.hoverTint)
                    ctx.fill(rect)
                }
                if checkedKing == sq {
                    let pulse = 0.55 + 0.45 * CGFloat(sin(time * 7)) * 0.5 + checkPulse * 0.4
                    let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
                        NSColor(calibratedRed: 1, green: 0.18, blue: 0.35, alpha: 0.85 * pulse).cgColor,
                        NSColor(calibratedRed: 1, green: 0.18, blue: 0.35, alpha: 0).cgColor,
                    ] as CFArray, locations: [0, 1])!
                    ctx.drawRadialGradient(grad, startCenter: center, startRadius: 2, endCenter: center,
                                           endRadius: rect.width * (0.62 + checkPulse * 0.4), options: [])
                }
                if legalSet.contains(sq) {
                    ctx.saveGState()
                    ctx.setShadow(offset: .zero, blur: layout.squareSize * 0.18, color: palette.accent)
                    if captureSet.contains(sq) {
                        ctx.setStrokeColor(palette.accent2)
                        ctx.setLineWidth(max(2.5, layout.squareSize * 0.06))
                        ctx.strokeEllipse(in: rect.insetBy(dx: layout.squareSize * 0.08, dy: layout.squareSize * 0.08))
                    } else {
                        let r = layout.squareSize * 0.13
                        ctx.setFillColor(palette.legalInk)
                        ctx.fillEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
                    }
                    ctx.restoreGState()
                }
            }
        }
        if checkedKing != nil && frameTimer == nil { startTicking() }

        if let arrow = state.bestMoveArrow {
            drawNeonArrow(ctx: ctx, from: arrow.from, to: arrow.to, layout: layout, color: palette.accent2)
        }

        // 3. Pieces (back rows first so front pieces overlap)
        if !state.blindfoldMode {
            var entries: [(piece: ChessPiece, center: CGPoint, lift: CGFloat)] = []
            for idx in 0..<64 {
                guard let piece = pos.squares[idx], let sq = SquareCoord.fromIndex(idx) else { continue }
                if draggingFrom == sq { continue }
                let rect = rectForSquare(sq, layout: layout)
                var center = CGPoint(x: rect.midX, y: rect.midY)
                var lift: CGFloat = (state.selectedSquare == sq) ? 0.35 : 0.0

                if let aTo = animTo, let aFrom = animFrom, aTo == sq, animProgress < 1.0 {
                    let f = rectForSquare(aFrom, layout: layout)
                    let t = easeOutBack(animProgress)
                    center.x = f.midX + (rect.midX - f.midX) * t
                    center.y = f.midY + (rect.midY - f.midY) * t
                    lift = sin(min(1, animProgress) * .pi) * 1.1
                } else if let rTo = animRookTo, let rFrom = animRookFrom, rTo == sq, animProgress < 1.0 {
                    let f = rectForSquare(rFrom, layout: layout)
                    let t = easeOutBack(animProgress)
                    center.x = f.midX + (rect.midX - f.midX) * t
                    center.y = f.midY + (rect.midY - f.midY) * t
                    lift = sin(min(1, animProgress) * .pi) * 0.7
                }
                entries.append((piece, center, lift))
            }
            entries.sort { $0.center.y > $1.center.y }
            for e in entries {
                drawPiece(ctx: ctx, piece: e.piece, center: e.center, squareSize: layout.squareSize, lift: e.lift)
            }
            if let dragSq = draggingFrom, let dragPiece = pos.piece(at: dragSq), let dPt = dragPoint {
                drawPiece(ctx: ctx, piece: dragPiece, center: dPt, squareSize: layout.squareSize, lift: 1.2)
            }
        }

        // 4. Particles
        drawParticles(ctx: ctx)
        ctx.restoreGState()
    }

    // MARK: - Pieces

    private func drawPiece(ctx: CGContext, piece: ChessPiece, center: CGPoint, squareSize: CGFloat, lift: CGFloat) {
        let sprites = PieceSprites.shared
        guard let img = sprites.image(for: piece, set: state.pieceSet) else {
            drawFallbackPiece(ctx: ctx, piece: piece, center: center, squareSize: squareSize)
            return
        }
        let meta = sprites.meta
        // One world unit (= one board square in Blender) maps to ~one square on screen.
        let unit = squareSize * 0.94
        let h = meta.unitsPerImageHeight * unit
        let w = h * meta.aspect
        let liftPx = lift * squareSize * 0.32

        if lift > 0.01 {
            // Extra floating shadow when the piece is lifted.
            ctx.saveGState()
            let sr = squareSize * 0.36
            let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
                NSColor.black.withAlphaComponent(0.35 - min(0.2, lift * 0.12)).cgColor,
                NSColor.black.withAlphaComponent(0).cgColor,
            ] as CFArray, locations: [0, 1])!
            let sc = CGPoint(x: center.x + liftPx * 0.25, y: center.y - squareSize * 0.08)
            ctx.drawRadialGradient(grad, startCenter: sc, startRadius: 0, endCenter: sc, endRadius: sr * (1 + lift * 0.25), options: [])
            ctx.restoreGState()
        }

        // Sprite anchor (base centre) sits slightly below the square centre for a grounded look.
        let baseY = center.y - squareSize * 0.04 + liftPx
        let rect = CGRect(
            x: center.x - meta.anchorX * w,
            y: baseY - (1 - meta.anchorY) * h,
            width: w, height: h
        )
        ctx.saveGState()
        ctx.interpolationQuality = .high
        ctx.draw(img, in: rect)
        ctx.restoreGState()
    }

    private func drawFallbackPiece(ctx: CGContext, piece: ChessPiece, center: CGPoint, squareSize: CGFloat) {
        let glyphs: [PieceKind: String] = [.king: "♚", .queen: "♛", .rook: "♜", .bishop: "♝", .knight: "♞", .pawn: "♟"]
        let color = piece.color == .white ? NSColor.white : NSColor(calibratedRed: 0.42, green: 0.06, blue: 0.78, alpha: 1)
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.5)
        shadow.shadowBlurRadius = 4
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: squareSize * 0.78),
            .foregroundColor: color,
            .shadow: shadow,
        ]
        let str = NSAttributedString(string: glyphs[piece.kind] ?? "?", attributes: attrs)
        let sz = str.size()
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        str.draw(at: CGPoint(x: center.x - sz.width / 2, y: center.y - sz.height / 2))
        NSGraphicsContext.restoreGraphicsState()
    }

    // MARK: - Particles

    private func drawParticles(ctx: CGContext) {
        for p in particles {
            let a = max(0, min(1, p.life / p.maxLife))
            ctx.saveGState()
            if p.isRing {
                let k = 1 - a
                let r = p.size * (0.35 + k * 0.45)
                ctx.setStrokeColor(p.color.copy(alpha: a * 0.9) ?? p.color)
                ctx.setLineWidth(3 * a + 1)
                ctx.setShadow(offset: .zero, blur: 10, color: p.color)
                ctx.strokeEllipse(in: CGRect(x: p.pos.x - r, y: p.pos.y - r, width: r * 2, height: r * 2))
            } else {
                ctx.translateBy(x: p.pos.x, y: p.pos.y)
                ctx.rotate(by: p.spin)
                ctx.setShadow(offset: .zero, blur: p.size, color: p.color)
                ctx.setFillColor(p.color.copy(alpha: a) ?? p.color)
                ctx.addPath(sparklePath(size: p.size * (0.6 + 0.4 * a)))
                ctx.fillPath()
            }
            ctx.restoreGState()
        }
    }

    private func sparklePath(size: CGFloat) -> CGPath {
        let p = CGMutablePath()
        let r = size, k = size * 0.18
        p.move(to: CGPoint(x: 0, y: r))
        p.addQuadCurve(to: CGPoint(x: r, y: 0), control: CGPoint(x: k, y: k))
        p.addQuadCurve(to: CGPoint(x: 0, y: -r), control: CGPoint(x: k, y: -k))
        p.addQuadCurve(to: CGPoint(x: -r, y: 0), control: CGPoint(x: -k, y: -k))
        p.addQuadCurve(to: CGPoint(x: 0, y: r), control: CGPoint(x: -k, y: k))
        return p
    }

    // MARK: - Arrows & coordinates

    private func drawNeonArrow(ctx: CGContext, from: SquareCoord, to: SquareCoord, layout: BoardLayout, color: CGColor) {
        let fRect = rectForSquare(from, layout: layout)
        let tRect = rectForSquare(to, layout: layout)
        let start = CGPoint(x: fRect.midX, y: fRect.midY)
        let end = CGPoint(x: tRect.midX, y: tRect.midY)
        let angle = atan2(end.y - start.y, end.x - start.x)
        let headLen = layout.squareSize * 0.3
        let shaftEnd = CGPoint(x: end.x - cos(angle) * headLen * 0.65, y: end.y - sin(angle) * headLen * 0.65)

        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 12, color: color)
        ctx.setStrokeColor(color.copy(alpha: 0.85) ?? color)
        ctx.setFillColor(color.copy(alpha: 0.85) ?? color)
        ctx.setLineWidth(layout.squareSize * 0.12)
        ctx.setLineCap(.round)
        ctx.move(to: start)
        ctx.addLine(to: shaftEnd)
        ctx.strokePath()
        let p1 = CGPoint(x: end.x - headLen * cos(angle - .pi / 6), y: end.y - headLen * sin(angle - .pi / 6))
        let p2 = CGPoint(x: end.x - headLen * cos(angle + .pi / 6), y: end.y - headLen * sin(angle + .pi / 6))
        ctx.move(to: end)
        ctx.addLine(to: p1)
        ctx.addLine(to: p2)
        ctx.closePath()
        ctx.fillPath()
        ctx.restoreGState()
    }

    private func drawCoordinates(ctx: CGContext, layout: BoardLayout, palette: BoardPalette) {
        let files = ["a", "b", "c", "d", "e", "f", "g", "h"]
        let font = NSFont.monospacedSystemFont(ofSize: max(9, layout.squareSize * 0.15), weight: .bold)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor(cgColor: palette.coordColor) ?? NSColor.white,
        ]
        let margin = (layout.gridRect.minY - layout.frameRect.minY) * 0.5
        for i in 0..<8 {
            let fIdx = state.orientation == .white ? i : 7 - i
            let rIdx = state.orientation == .white ? i : 7 - i
            let fStr = NSAttributedString(string: files[fIdx], attributes: attrs)
            let fSize = fStr.size()
            let fx = layout.gridRect.minX + (CGFloat(i) + 0.5) * layout.squareSize - fSize.width * 0.5
            fStr.draw(at: CGPoint(x: fx, y: layout.frameRect.minY + margin - fSize.height * 0.5))
            let rStr = NSAttributedString(string: "\(rIdx + 1)", attributes: attrs)
            let rSize = rStr.size()
            let ry = layout.gridRect.minY + (CGFloat(i) + 0.5) * layout.squareSize - rSize.height * 0.5
            rStr.draw(at: CGPoint(x: layout.frameRect.minX + margin - rSize.width * 0.5, y: ry))
        }
    }

    // MARK: - Static board

    private func renderStaticBoardImage(layout: BoardLayout, palette: BoardPalette, scale: CGFloat) -> CGImage? {
        let pxW = max(1, Int(bounds.width * scale))
        let pxH = max(1, Int(bounds.height * scale))
        guard let b = CGContext(data: nil, width: pxW, height: pxH, bitsPerComponent: 8, bytesPerRow: pxW * 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        b.scaleBy(x: scale, y: scale)
        let space = CGColorSpaceCreateDeviceRGB()

        // Neon under-glow
        b.saveGState()
        b.setShadow(offset: CGSize(width: 0, height: -14), blur: 44, color: palette.glow)
        let frame = CGPath(roundedRect: layout.frameRect, cornerWidth: layout.squareSize * 0.32, cornerHeight: layout.squareSize * 0.32, transform: nil)
        b.addPath(frame)
        b.setFillColor(palette.frameDark)
        b.fillPath()
        b.restoreGState()

        // Chrome bezel gradient
        b.saveGState()
        b.addPath(frame)
        b.clip()
        let bezel = CGGradient(colorsSpace: space, colors: palette.bezel as CFArray, locations: nil)!
        b.drawLinearGradient(bezel, start: CGPoint(x: layout.frameRect.minX, y: layout.frameRect.maxY),
                             end: CGPoint(x: layout.frameRect.maxX, y: layout.frameRect.minY), options: [])
        b.restoreGState()
        b.saveGState()
        b.addPath(frame)
        b.setStrokeColor(NSColor.white.withAlphaComponent(0.7).cgColor)
        b.setLineWidth(1.5)
        b.strokePath()
        b.restoreGState()

        // Inner well
        b.setFillColor(palette.frameDark)
        b.fill(layout.gridRect.insetBy(dx: -2.5, dy: -2.5))

        for rank in 0..<8 {
            for file in 0..<8 {
                guard let sq = SquareCoord(file: file, rank: rank) else { continue }
                let rect = rectForSquare(sq, layout: layout)
                let base = sq.isLight ? palette.lightSquare : palette.darkSquare
                b.setFillColor(base)
                b.fill(rect)
                // Glossy candy sheen on every square
                b.saveGState()
                b.clip(to: rect)
                let sheen = CGGradient(colorsSpace: space, colors: [
                    NSColor.white.withAlphaComponent(palette.sheen).cgColor,
                    NSColor.white.withAlphaComponent(0).cgColor,
                ] as CFArray, locations: [0, 1])!
                b.drawLinearGradient(sheen, start: CGPoint(x: rect.minX, y: rect.maxY), end: CGPoint(x: rect.minX, y: rect.midY), options: [])
                b.restoreGState()
            }
        }

        // Neon grid lines (cyber themes)
        if let gridCol = palette.gridLine {
            b.saveGState()
            b.setShadow(offset: .zero, blur: 6, color: gridCol)
            b.setStrokeColor(gridCol)
            b.setLineWidth(1)
            for i in 0...8 {
                let x = layout.gridRect.minX + CGFloat(i) * layout.squareSize
                let y = layout.gridRect.minY + CGFloat(i) * layout.squareSize
                b.move(to: CGPoint(x: x, y: layout.gridRect.minY)); b.addLine(to: CGPoint(x: x, y: layout.gridRect.maxY))
                b.move(to: CGPoint(x: layout.gridRect.minX, y: y)); b.addLine(to: CGPoint(x: layout.gridRect.maxX, y: y))
            }
            b.strokePath()
            b.restoreGState()
        }

        if state.showCoordinates {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: b, flipped: false)
            drawCoordinates(ctx: b, layout: layout, palette: palette)
            NSGraphicsContext.restoreGraphicsState()
        }
        return b.makeImage()
    }

    private func easeOutBack(_ t: CGFloat) -> CGFloat {
        let c1: CGFloat = 1.4, c3 = c1 + 1
        let x = t - 1
        return 1 + c3 * x * x * x + c1 * x * x
    }
}

// MARK: - Themes

private func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    NSColor(calibratedRed: r, green: g, blue: b, alpha: a).cgColor
}

private struct BoardPalette {
    let lightSquare: CGColor
    let darkSquare: CGColor
    let sheen: CGFloat
    let gridLine: CGColor?
    let frameDark: CGColor
    let bezel: [CGColor]
    let glow: CGColor
    let coordColor: CGColor
    let lastMoveTint: CGColor
    let selectedTint: CGColor
    let hoverTint: CGColor
    let legalInk: CGColor
    let accent: CGColor
    let accent2: CGColor

    static let chromeBezel = [rgb(1, 1, 1), rgb(0.72, 0.76, 0.92), rgb(0.35, 0.33, 0.58), rgb(0.95, 0.82, 1), rgb(0.62, 0.66, 0.86)]

    static func forEdition(_ edition: BoardEdition) -> BoardPalette {
        switch edition {
        case .cyber:
            return BoardPalette(
                lightSquare: rgb(0.20, 0.15, 0.42), darkSquare: rgb(0.08, 0.05, 0.20), sheen: 0.10,
                gridLine: rgb(0.37, 0.95, 1.0, 0.55), frameDark: rgb(0.04, 0.02, 0.10),
                bezel: chromeBezel, glow: rgb(0.37, 0.95, 1.0, 0.75), coordColor: rgb(0.20, 0.12, 0.40),
                lastMoveTint: rgb(1.0, 0.31, 0.85, 0.28), selectedTint: rgb(0.37, 0.95, 1.0, 0.25),
                hoverTint: rgb(1, 1, 1, 0.07), legalInk: rgb(0.37, 0.95, 1.0, 0.85),
                accent: rgb(0.37, 0.95, 1.0), accent2: rgb(1.0, 0.31, 0.85)
            )
        case .bubblegum:
            return BoardPalette(
                lightSquare: rgb(1.0, 0.90, 0.97), darkSquare: rgb(1.0, 0.45, 0.80), sheen: 0.45,
                gridLine: nil, frameDark: rgb(0.45, 0.10, 0.40),
                bezel: [rgb(1, 1, 1), rgb(1, 0.78, 0.95), rgb(0.85, 0.35, 0.75), rgb(1, 0.9, 1), rgb(0.95, 0.6, 0.9)],
                glow: rgb(1.0, 0.31, 0.85, 0.8), coordColor: rgb(0.45, 0.08, 0.38),
                lastMoveTint: rgb(1.0, 0.95, 0.25, 0.40), selectedTint: rgb(0.37, 0.95, 1.0, 0.40),
                hoverTint: rgb(1, 1, 1, 0.18), legalInk: rgb(0.55, 0.12, 0.70, 0.7),
                accent: rgb(0.55, 0.12, 0.80), accent2: rgb(0.2, 0.75, 1.0)
            )
        case .ice:
            return BoardPalette(
                lightSquare: rgb(0.93, 0.97, 1.0), darkSquare: rgb(0.56, 0.68, 0.88), sheen: 0.55,
                gridLine: nil, frameDark: rgb(0.20, 0.25, 0.42),
                bezel: chromeBezel, glow: rgb(0.55, 0.85, 1.0, 0.8), coordColor: rgb(0.16, 0.20, 0.40),
                lastMoveTint: rgb(0.37, 0.95, 1.0, 0.35), selectedTint: rgb(1.0, 0.31, 0.85, 0.30),
                hoverTint: rgb(1, 1, 1, 0.2), legalInk: rgb(0.20, 0.30, 0.65, 0.65),
                accent: rgb(0.10, 0.55, 1.0), accent2: rgb(1.0, 0.31, 0.85)
            )
        case .acid:
            return BoardPalette(
                lightSquare: rgb(0.82, 1.0, 0.30), darkSquare: rgb(0.33, 0.12, 0.60), sheen: 0.30,
                gridLine: rgb(0.10, 0.05, 0.2, 0.35), frameDark: rgb(0.12, 0.04, 0.22),
                bezel: [rgb(0.95, 1, 0.6), rgb(0.78, 1, 0.24), rgb(0.33, 0.12, 0.6), rgb(0.85, 0.6, 1), rgb(0.6, 0.9, 0.3)],
                glow: rgb(0.78, 1.0, 0.24, 0.75), coordColor: rgb(0.15, 0.05, 0.25),
                lastMoveTint: rgb(1.0, 0.31, 0.85, 0.40), selectedTint: rgb(0.37, 0.95, 1.0, 0.40),
                hoverTint: rgb(1, 1, 1, 0.12), legalInk: rgb(1.0, 0.31, 0.85, 0.9),
                accent: rgb(1.0, 0.31, 0.85), accent2: rgb(0.37, 0.95, 1.0)
            )
        case .studio:
            return BoardPalette(
                lightSquare: rgb(0.973, 0.965, 0.941), darkSquare: rgb(0.10, 0.10, 0.11), sheen: 0.15,
                gridLine: nil, frameDark: rgb(0.08, 0.08, 0.09),
                bezel: chromeBezel, glow: rgb(0.79, 0.72, 1.0, 0.6), coordColor: rgb(0.2, 0.2, 0.25),
                lastMoveTint: rgb(0.78, 0.66, 0.38, 0.30), selectedTint: rgb(0.78, 0.63, 0.30, 0.35),
                hoverTint: rgb(1, 1, 1, 0.08), legalInk: rgb(0.55, 0.51, 0.44, 0.6),
                accent: rgb(0.79, 0.72, 1.0), accent2: rgb(1.0, 0.31, 0.85)
            )
        }
    }
}
