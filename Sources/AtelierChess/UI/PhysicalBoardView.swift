import AppKit
import Foundation

/// High-craft Retina CoreGraphics renderer modeling a real overhead studio photograph
/// of a physical chessboard and weighted Staunton pieces on a warm gallery table (#F4F1E8).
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

    private var animFrom: SquareCoord? = nil
    private var animTo: SquareCoord? = nil
    private var animRookFrom: SquareCoord? = nil
    private var animRookTo: SquareCoord? = nil
    private var animProgress: CGFloat = 1.0
    private var animTimer: Timer? = nil
    private var lastAnimatedUUID: UUID? = nil

    // Cached subtle noise grain CGImage + cached static board/frame CGImage for 120Hz performance
    private static let woodGrainImage: CGImage? = createGrainCGImage(size: 256, lines: true)
    private static let stoneGrainImage: CGImage? = createGrainCGImage(size: 256, lines: false)
    private var cachedBoardImage: CGImage? = nil
    private var cachedBoardKey: String = ""

    public init(state: ChessAppState) {
        self.state = state
        super.init(frame: .zero)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public func syncAnimationIfNeeded() {
        if let anim = state.lastMoveAnimation, anim.id != lastAnimatedUUID {
            lastAnimatedUUID = anim.id
            animFrom = anim.from
            animTo = anim.to
            animRookFrom = anim.rookFrom
            animRookTo = anim.rookTo
            animProgress = 0.0
            animTimer?.invalidate()
            animTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] t in
                Task { @MainActor in
                    guard let self else { t.invalidate(); return }
                    self.animProgress = min(1.0, self.animProgress + 0.085)
                    self.needsDisplay = true
                    if self.animProgress >= 1.0 {
                        t.invalidate()
                        self.animTimer = nil
                        self.animFrom = nil
                        self.animTo = nil
                        self.animRookFrom = nil
                        self.animRookTo = nil
                    }
                }
            }
        }
        needsDisplay = true
    }

    // MARK: - Board Geometry

    private struct BoardLayout {
        let frameRect: CGRect
        let gridRect: CGRect
        let squareSize: CGFloat
    }

    private func computeLayout() -> BoardLayout {
        let padH: CGFloat = min(bounds.width, bounds.height) * 0.085
        let maxSide = max(240, min(bounds.width - padH * 2, bounds.height - padH * 2))
        let outerSide = floor(maxSide)
        let frameBorder = floor(outerSide * 0.056)
        let gridSide = outerSide - frameBorder * 2
        let sq = gridSide / 8.0

        let originX = floor((bounds.width - outerSide) * 0.5)
        let originY = floor((bounds.height - outerSide) * 0.5)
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
            width: layout.squareSize,
            height: layout.squareSize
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

    // MARK: - Mouse Click & Drag Interaction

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
        }
    }

    public override func mouseDragged(with event: NSEvent) {
        guard draggingFrom != nil else { return }
        dragPoint = convert(event.locationInWindow, from: nil)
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
            // Dropped back on origin or illegal square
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
        let palette = EditionPalette.forEdition(state.boardEdition)
        let layout = computeLayout()
        let scaleFactor = window?.backingScaleFactor ?? 2.0

        // 1. Cached Static Gallery Background + Cabinet Frame + 64 Textured Squares + Coordinates
        let cacheKey = "\(Int(bounds.width))x\(Int(bounds.height))-\(scaleFactor)-\(state.boardEdition.rawValue)-\(state.orientation.rawValue)-\(state.showCoordinates)"
        if cachedBoardKey != cacheKey || cachedBoardImage == nil {
            cachedBoardKey = cacheKey
            cachedBoardImage = renderStaticBoardImage(layout: layout, palette: palette, scale: scaleFactor)
        }
        if let bgImg = cachedBoardImage {
            ctx.draw(bgImg, in: bounds)
        } else {
            ctx.setFillColor(palette.tableColor)
            ctx.fill(bounds)
        }

        // 2. Dynamic Quiet Highlights (Last move, Selection, Check, Legal Dots/Rings)
        let pos = state.displayedPosition
        let lastMove = state.lastMoveSquares
        let checkedKing = state.checkedKingSquare
        let legalSet = Set(state.legalTargets.map(\.to))
        let captureSet = Set(state.legalTargets.filter(\.isCapture).map(\.to))

        for rank in 0..<8 {
            for file in 0..<8 {
                guard let sq = SquareCoord(file: file, rank: rank) else { continue }
                let rect = rectForSquare(sq, layout: layout)

                if let lm = lastMove, lm.from == sq || lm.to == sq {
                    ctx.setFillColor(palette.lastMoveTint)
                    ctx.fill(rect)
                }

                if state.selectedSquare == sq {
                    ctx.setFillColor(palette.selectedTint)
                    ctx.fill(rect)
                }

                if checkedKing == sq {
                    let grad = CGGradient(
                        colorsSpace: CGColorSpaceCreateDeviceRGB(),
                        colors: [
                            NSColor(calibratedRed: 0.78, green: 0.16, blue: 0.16, alpha: 0.45).cgColor,
                            NSColor(calibratedRed: 0.78, green: 0.16, blue: 0.16, alpha: 0.0).cgColor
                        ] as CFArray,
                        locations: [0, 1]
                    )!
                    let center = CGPoint(x: rect.midX, y: rect.midY)
                    ctx.drawRadialGradient(grad, startCenter: center, startRadius: 2, endCenter: center, endRadius: rect.width * 0.55, options: [])
                }

                // Legal move markers (includes En Passant capture rings)
                if legalSet.contains(sq) {
                    let center = CGPoint(x: rect.midX, y: rect.midY)
                    if captureSet.contains(sq) {
                        ctx.setStrokeColor(palette.legalInk)
                        ctx.setLineWidth(max(2.0, layout.squareSize * 0.055))
                        ctx.strokeEllipse(in: rect.insetBy(dx: layout.squareSize * 0.1, dy: layout.squareSize * 0.1))
                    } else {
                        let r = layout.squareSize * 0.125
                        ctx.setFillColor(palette.legalInk)
                        ctx.fillEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
                    }
                }
            }
        }

        // Optional Best Move Arrow when Analysis assistance mode is enabled
        if let arrow = state.bestMoveArrow {
            drawSubtleArrow(ctx: ctx, from: arrow.from, to: arrow.to, layout: layout)
        }

        // 4. Real Physical Overhead Pieces (sorted so edge pieces overlap naturally from board center)
        if !state.blindfoldMode {
            let boardCenter = CGPoint(x: layout.gridRect.midX, y: layout.gridRect.midY)
            var entries: [(sq: SquareCoord, piece: ChessPiece, center: CGPoint, lift: CGFloat)] = []

            for idx in 0..<64 {
                guard let piece = pos.squares[idx], let sq = SquareCoord.fromIndex(idx) else { continue }
                if draggingFrom == sq { continue }

                var center = CGPoint(
                    x: rectForSquare(sq, layout: layout).midX,
                    y: rectForSquare(sq, layout: layout).midY
                )
                var lift: CGFloat = (state.selectedSquare == sq) ? 0.25 : 0.0

                if let aTo = animTo, let aFrom = animFrom, aTo == sq, animProgress < 1.0 {
                    let fromRect = rectForSquare(aFrom, layout: layout)
                    let toRect = rectForSquare(aTo, layout: layout)
                    let t = easeInOutCubic(animProgress)
                    center.x = fromRect.midX + (toRect.midX - fromRect.midX) * t
                    center.y = fromRect.midY + (toRect.midY - fromRect.midY) * t
                    lift = sin(animProgress * .pi) * 1.1
                } else if let rTo = animRookTo, let rFrom = animRookFrom, rTo == sq, animProgress < 1.0 {
                    let fromRect = rectForSquare(rFrom, layout: layout)
                    let toRect = rectForSquare(rTo, layout: layout)
                    let t = easeInOutCubic(animProgress)
                    center.x = fromRect.midX + (toRect.midX - fromRect.midX) * t
                    center.y = fromRect.midY + (toRect.midY - fromRect.midY) * t
                    lift = sin(animProgress * .pi) * 0.65
                }
                entries.append((sq, piece, center, lift))
            }

            // Sort inner-to-outer so taller outer pieces naturally layer over inner ones
            entries.sort { a, b in
                let da = hypot(a.center.x - boardCenter.x, a.center.y - boardCenter.y)
                let db = hypot(b.center.x - boardCenter.x, b.center.y - boardCenter.y)
                return da < db
            }

            for item in entries {
                drawPhysicalPiece(
                    ctx: ctx,
                    piece: item.piece,
                    center: item.center,
                    boardCenter: boardCenter,
                    squareSize: layout.squareSize,
                    lift: item.lift,
                    palette: palette
                )
            }

            if let dragSq = draggingFrom, let dragPiece = pos.piece(at: dragSq), let dPt = dragPoint {
                drawPhysicalPiece(
                    ctx: ctx,
                    piece: dragPiece,
                    center: dPt,
                    boardCenter: boardCenter,
                    squareSize: layout.squareSize,
                    lift: 1.25,
                    palette: palette
                )
            }
        }
    }

    // MARK: - Photorealistic Multi-Layer Turned & Carved Staunton Piece Renderer

    private func drawPhysicalPiece(
        ctx: CGContext,
        piece: ChessPiece,
        center: CGPoint,
        boardCenter: CGPoint,
        squareSize: CGFloat,
        lift: CGFloat,
        palette: EditionPalette
    ) {
        let scale = 1.0 + lift * 0.065
        let baseR = squareSize * 0.39 * scale

        // Radial perspective displacement matching an overhead 50mm studio camera
        let dx = center.x - boardCenter.x
        let dy = center.y - boardCenter.y
        let parallaxStrength: CGFloat = 0.062 + lift * 0.015
        let pOffset = CGPoint(x: dx * parallaxStrength, y: dy * parallaxStrength)

        let spec = piece.color == .white ? palette.whitePiece : palette.blackPiece

        // Layer 0: Diffused studio softbox cast shadow + tight contact AO
        let shadowShift = CGSize(width: 3.0 + lift * 8.0, height: -4.5 - lift * 11.0)
        let aoRadius = baseR * 1.04
        ctx.saveGState()
        let aoGrad = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [
                NSColor.black.withAlphaComponent(0.38 - lift * 0.12).cgColor,
                NSColor.black.withAlphaComponent(0.14).cgColor,
                NSColor.black.withAlphaComponent(0.0).cgColor
            ] as CFArray,
            locations: [0.0, 0.72, 1.0]
        )!
        let shadowCenter = CGPoint(x: center.x + shadowShift.width, y: center.y + shadowShift.height)
        ctx.drawRadialGradient(
            aoGrad,
            startCenter: shadowCenter,
            startRadius: baseR * 0.25,
            endCenter: shadowCenter,
            endRadius: aoRadius * (1.16 + lift * 0.14),
            options: []
        )
        ctx.restoreGState()

        // Helper to compute radially displaced center at normalized height z (0..1)
        func centerAt(_ z: CGFloat) -> CGPoint {
            CGPoint(x: center.x + pOffset.x * z, y: center.y + pOffset.y * z)
        }

        // Helper for realistic turned studio shading per disc layer
        func drawTurnedDisc(z: CGFloat, radius: CGFloat, lightBias: CGFloat = 0.0, isCoveShadow: Bool = false) {
            let c = centerAt(z)
            let rect = CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2)

            let topCol = isCoveShadow ? spec.coveDark : spec.highlight
            let midCol = isCoveShadow ? spec.midTone : spec.body
            let rimCol = isCoveShadow ? spec.coveDark : spec.shadowRim

            let grad = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [topCol, midCol, rimCol] as CFArray,
                locations: [0.0, 0.58 + lightBias, 1.0]
            )!

            ctx.saveGState()
            ctx.addEllipse(in: rect)
            ctx.clip()
            // Softbox key light comes from upper-left (-0.38, +0.38)
            let lightOrigin = CGPoint(x: c.x - radius * 0.34, y: c.y + radius * 0.34)
            ctx.drawLinearGradient(
                grad,
                start: lightOrigin,
                end: CGPoint(x: c.x + radius * 0.92, y: c.y - radius * 0.92),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )

            // Crisp turned lathe rim catchlight on upper-left arc
            if !isCoveShadow {
                ctx.setStrokeColor(spec.catchlight)
                ctx.setLineWidth(max(0.8, radius * 0.07))
                ctx.addArc(center: c, radius: radius - 0.6, startAngle: .pi * 0.45, endAngle: .pi * 1.18, clockwise: false)
                ctx.strokePath()
            }
            ctx.restoreGState()
        }

        // Shared Staunton stepped base + waist cove + lower collar across all pieces
        let sizeFactor: CGFloat
        switch piece.kind {
        case .pawn: sizeFactor = 0.80
        case .knight, .bishop: sizeFactor = 0.92
        case .rook: sizeFactor = 0.90
        case .queen: sizeFactor = 0.98
        case .king: sizeFactor = 1.02
        }

        let r0 = baseR * sizeFactor
        drawTurnedDisc(z: 0.00, radius: r0)
        drawTurnedDisc(z: 0.14, radius: r0 * 0.92, isCoveShadow: true)
        drawTurnedDisc(z: 0.28, radius: r0 * 0.78)
        drawTurnedDisc(z: 0.44, radius: r0 * 0.56, isCoveShadow: true)
        drawTurnedDisc(z: 0.58, radius: r0 * 0.64)

        // Piece-specific authentic overhead geometry
        switch piece.kind {
        case .pawn:
            drawTurnedDisc(z: 0.78, radius: r0 * 0.48, lightBias: 0.08)
            drawSphereHead(ctx: ctx, center: centerAt(0.92), radius: r0 * 0.42, spec: spec)

        case .rook:
            let turretR = r0 * 0.67
            let turretCenter = centerAt(0.84)
            // Flared turret body
            drawTurnedDisc(z: 0.84, radius: turretR)

            // Recessed dark inner turret well
            let wellR = turretR * 0.58
            let wellRect = CGRect(x: turretCenter.x - wellR, y: turretCenter.y - wellR, width: wellR * 2, height: wellR * 2)
            ctx.saveGState()
            let wellGrad = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [spec.coveDark, spec.shadowRim] as CFArray,
                locations: [0.0, 1.0]
            )!
            ctx.addEllipse(in: wellRect)
            ctx.clip()
            ctx.drawRadialGradient(wellGrad, startCenter: turretCenter, startRadius: 1, endCenter: turretCenter, endRadius: wellR, options: [])
            ctx.restoreGState()

            // 6 carved crenelations (battlements) around the rim
            for i in 0..<6 {
                let a0 = CGFloat(i) * (.pi / 3.0) + 0.14
                let a1 = a0 + (.pi / 3.0) - 0.28
                let path = CGMutablePath()
                path.addArc(center: turretCenter, radius: turretR * 0.99, startAngle: a0, endAngle: a1, clockwise: false)
                path.addArc(center: turretCenter, radius: wellR * 1.03, startAngle: a1, endAngle: a0, clockwise: true)
                path.closeSubpath()

                ctx.saveGState()
                ctx.addPath(path)
                ctx.clip()
                let mGrad = CGGradient(
                    colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: [spec.highlight, spec.body, spec.shadowRim] as CFArray,
                    locations: [0.0, 0.55, 1.0]
                )!
                ctx.drawLinearGradient(
                    mGrad,
                    start: CGPoint(x: turretCenter.x - turretR, y: turretCenter.y + turretR),
                    end: CGPoint(x: turretCenter.x + turretR, y: turretCenter.y - turretR),
                    options: []
                )
                ctx.restoreGState()

                ctx.saveGState()
                ctx.setStrokeColor(spec.catchlight)
                ctx.setLineWidth(0.8)
                ctx.addPath(path)
                ctx.strokePath()
                ctx.restoreGState()
            }

        case .knight:
            drawCarvedOverheadKnight(
                ctx: ctx,
                center: centerAt(0.86),
                radius: r0 * 0.68,
                facingUp: (piece.color == state.orientation),
                spec: spec
            )

        case .bishop:
            let headC = centerAt(0.88)
            let headR = r0 * 0.50
            drawSphereHead(ctx: ctx, center: headC, radius: headR, spec: spec)

            // Carved diagonal miter cleft across the bishop's dome
            ctx.saveGState()
            ctx.translateBy(x: headC.x, y: headC.y)
            ctx.rotate(by: -.pi * 0.26)
            let cleftRect = CGRect(x: -headR * 0.72, y: -headR * 0.11, width: headR * 1.44, height: headR * 0.22)
            let cleftPath = CGPath(roundedRect: cleftRect, cornerWidth: headR * 0.1, cornerHeight: headR * 0.1, transform: nil)
            ctx.setFillColor(spec.coveDark)
            ctx.addPath(cleftPath)
            ctx.fillPath()
            ctx.restoreGState()

            // Top finial pip
            drawSphereHead(ctx: ctx, center: centerAt(1.04), radius: r0 * 0.15, spec: spec)

        case .queen:
            let crownC = centerAt(0.84)
            let crownR = r0 * 0.72
            // 9-point scalloped coronet outer ring
            let coronet = CGMutablePath()
            let scallops = 9
            for i in 0..<scallops {
                let aMid = CGFloat(i) * (.pi * 2.0 / CGFloat(scallops))
                let aNext = CGFloat(i + 1) * (.pi * 2.0 / CGFloat(scallops))
                let aValley = (aMid + aNext) * 0.5
                let pPeak = CGPoint(x: crownC.x + cos(aMid) * crownR, y: crownC.y + sin(aMid) * crownR)
                let pValley = CGPoint(x: crownC.x + cos(aValley) * crownR * 0.80, y: crownC.y + sin(aValley) * crownR * 0.80)
                if i == 0 { coronet.move(to: pPeak) } else { coronet.addLine(to: pPeak) }
                coronet.addLine(to: pValley)
            }
            coronet.closeSubpath()

            ctx.saveGState()
            ctx.addPath(coronet)
            ctx.clip()
            let qGrad = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [spec.highlight, spec.body, spec.shadowRim] as CFArray,
                locations: [0.0, 0.55, 1.0]
            )!
            ctx.drawLinearGradient(
                qGrad,
                start: CGPoint(x: crownC.x - crownR, y: crownC.y + crownR),
                end: CGPoint(x: crownC.x + crownR, y: crownC.y - crownR),
                options: []
            )
            ctx.restoreGState()

            ctx.saveGState()
            ctx.setStrokeColor(spec.catchlight)
            ctx.setLineWidth(0.9)
            ctx.addPath(coronet)
            ctx.strokePath()
            ctx.restoreGState()

            // Inner recessed dome + central pearl finial
            drawTurnedDisc(z: 0.90, radius: crownR * 0.64, isCoveShadow: true)
            drawSphereHead(ctx: ctx, center: centerAt(1.00), radius: crownR * 0.44, spec: spec)
            drawSphereHead(ctx: ctx, center: centerAt(1.12), radius: crownR * 0.18, spec: spec)

        case .king:
            drawTurnedDisc(z: 0.78, radius: r0 * 0.71)
            drawTurnedDisc(z: 0.92, radius: r0 * 0.58, isCoveShadow: true)
            drawTurnedDisc(z: 0.98, radius: r0 * 0.50)

            // Sculpted top-down 3D Cross Finial
            let crossC = centerAt(1.10)
            let armLen = r0 * 0.44
            let armThick = r0 * 0.16

            let vBar = CGRect(x: crossC.x - armThick * 0.5, y: crossC.y - armLen * 0.5, width: armThick, height: armLen)
            let hBar = CGRect(x: crossC.x - armLen * 0.5, y: crossC.y - armThick * 0.5, width: armLen, height: armThick)

            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 1.5, height: -2.0), blur: 3, color: NSColor.black.withAlphaComponent(0.35).cgColor)
            ctx.setFillColor(spec.highlight)
            ctx.fill(vBar)
            ctx.fill(hBar)
            ctx.restoreGState()

            ctx.setStrokeColor(spec.catchlight)
            ctx.setLineWidth(0.8)
            ctx.stroke(vBar)
            ctx.stroke(hBar)
        }
    }

    private func drawSphereHead(ctx: CGContext, center: CGPoint, radius: CGFloat, spec: PieceMaterialSpec) {
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        ctx.saveGState()
        ctx.addEllipse(in: rect)
        ctx.clip()

        let grad = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [spec.specularDot, spec.highlight, spec.body, spec.shadowRim] as CFArray,
            locations: [0.0, 0.25, 0.72, 1.0]
        )!
        let highlightCenter = CGPoint(x: center.x - radius * 0.30, y: center.y + radius * 0.30)
        ctx.drawRadialGradient(
            grad,
            startCenter: highlightCenter,
            startRadius: radius * 0.04,
            endCenter: center,
            endRadius: radius * 1.1,
            options: [.drawsAfterEndLocation]
        )
        ctx.restoreGState()
    }

    private func drawCarvedOverheadKnight(
        ctx: CGContext,
        center: CGPoint,
        radius: CGFloat,
        facingUp: Bool,
        spec: PieceMaterialSpec
    ) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        if !facingUp { ctx.rotate(by: .pi) }

        // Top-down sculpted equine profile: broad mane base at bottom (-Y), tapered muzzle forward (+Y), ears flanking
        let horse = CGMutablePath()
        horse.move(to: CGPoint(x: 0, y: -radius * 0.88)) // Back of mane
        horse.addCurve(
            to: CGPoint(x: -radius * 0.62, y: -radius * 0.15),
            control1: CGPoint(x: -radius * 0.56, y: -radius * 0.84),
            control2: CGPoint(x: -radius * 0.72, y: -radius * 0.50)
        )
        // Left ear
        horse.addLine(to: CGPoint(x: -radius * 0.54, y: radius * 0.26))
        horse.addLine(to: CGPoint(x: -radius * 0.34, y: radius * 0.18))
        // Cheek & muzzle
        horse.addCurve(
            to: CGPoint(x: -radius * 0.22, y: radius * 0.92),
            control1: CGPoint(x: -radius * 0.44, y: radius * 0.52),
            control2: CGPoint(x: -radius * 0.34, y: radius * 0.82)
        )
        horse.addQuadCurve(
            to: CGPoint(x: radius * 0.22, y: radius * 0.92),
            control: CGPoint(x: 0, y: radius * 1.04)
        )
        // Right cheek & ear
        horse.addCurve(
            to: CGPoint(x: radius * 0.34, y: radius * 0.18),
            control1: CGPoint(x: radius * 0.34, y: radius * 0.82),
            control2: CGPoint(x: radius * 0.44, y: radius * 0.52)
        )
        horse.addLine(to: CGPoint(x: radius * 0.54, y: radius * 0.26))
        horse.addLine(to: CGPoint(x: radius * 0.62, y: -radius * 0.15))
        horse.addCurve(
            to: CGPoint(x: 0, y: -radius * 0.88),
            control1: CGPoint(x: radius * 0.72, y: -radius * 0.50),
            control2: CGPoint(x: radius * 0.56, y: -radius * 0.84)
        )
        horse.closeSubpath()

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 2, height: -3), blur: 5, color: NSColor.black.withAlphaComponent(0.35).cgColor)
        ctx.addPath(horse)
        ctx.clip()
        let grad = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [spec.highlight, spec.body, spec.shadowRim] as CFArray,
            locations: [0.0, 0.55, 1.0]
        )!
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: -radius * 0.8, y: radius * 0.8),
            end: CGPoint(x: radius * 0.8, y: -radius * 0.8),
            options: []
        )
        ctx.restoreGState()

        // Carved central mane ridge & forehead highlight
        ctx.setStrokeColor(spec.catchlight)
        ctx.setLineWidth(max(1.2, radius * 0.12))
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: 0, y: -radius * 0.76))
        ctx.addLine(to: CGPoint(x: 0, y: radius * 0.38))
        ctx.strokePath()

        ctx.setStrokeColor(spec.coveDark)
        ctx.setLineWidth(0.9)
        ctx.addPath(horse)
        ctx.strokePath()

        ctx.restoreGState()
    }

    private func drawCoordinates(ctx: CGContext, layout: BoardLayout, palette: EditionPalette) {
        let files = ["a", "b", "c", "d", "e", "f", "g", "h"]
        let font = NSFont.monospacedSystemFont(ofSize: max(9, layout.squareSize * 0.17), weight: .medium)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor(cgColor: palette.coordColor) ?? NSColor.secondaryLabelColor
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

    private func drawSubtleArrow(ctx: CGContext, from: SquareCoord, to: SquareCoord, layout: BoardLayout) {
        let fRect = rectForSquare(from, layout: layout)
        let tRect = rectForSquare(to, layout: layout)
        let start = CGPoint(x: fRect.midX, y: fRect.midY)
        let end = CGPoint(x: tRect.midX, y: tRect.midY)
        let angle = atan2(end.y - start.y, end.x - start.x)
        let headLen = layout.squareSize * 0.24
        let shaftEnd = CGPoint(x: end.x - cos(angle) * headLen * 0.65, y: end.y - sin(angle) * headLen * 0.65)

        ctx.saveGState()
        let color = NSColor(calibratedRed: 0.16, green: 0.52, blue: 0.36, alpha: 0.72).cgColor
        ctx.setStrokeColor(color)
        ctx.setFillColor(color)
        ctx.setLineWidth(layout.squareSize * 0.11)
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

    private func renderStaticBoardImage(layout: BoardLayout, palette: EditionPalette, scale: CGFloat) -> CGImage? {
        let pxW = max(1, Int(bounds.width * scale))
        let pxH = max(1, Int(bounds.height * scale))
        guard let bCtx = CGContext(
            data: nil,
            width: pxW,
            height: pxH,
            bitsPerComponent: 8,
            bytesPerRow: pxW * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        bCtx.scaleBy(x: scale, y: scale)
        bCtx.setFillColor(palette.tableColor)
        bCtx.fill(bounds)

        bCtx.saveGState()
        bCtx.setShadow(
            offset: CGSize(width: 4, height: -10),
            blur: 28,
            color: NSColor.black.withAlphaComponent(0.18).cgColor
        )
        bCtx.setFillColor(palette.frameOuter)
        bCtx.fill(layout.frameRect)
        bCtx.restoreGState()

        bCtx.setStrokeColor(palette.frameBevel)
        bCtx.setLineWidth(1.5)
        bCtx.stroke(layout.frameRect.insetBy(dx: 0.75, dy: 0.75))

        let innerLip = layout.gridRect.insetBy(dx: -3.5, dy: -3.5)
        bCtx.setStrokeColor(palette.inlayColor)
        bCtx.setLineWidth(1.2)
        bCtx.stroke(innerLip)

        for rank in 0..<8 {
            for file in 0..<8 {
                guard let sq = SquareCoord(file: file, rank: rank) else { continue }
                let rect = rectForSquare(sq, layout: layout)
                bCtx.setFillColor(sq.isLight ? palette.lightSquare : palette.darkSquare)
                bCtx.fill(rect)

                if let grain = state.boardEdition == .heritage || state.boardEdition == .vintage ? Self.woodGrainImage : Self.stoneGrainImage {
                    bCtx.saveGState()
                    bCtx.clip(to: rect)
                    bCtx.setAlpha(state.boardEdition == .studio ? 0.035 : 0.11)
                    bCtx.draw(grain, in: rect)
                    bCtx.restoreGState()
                }
            }
        }

        if state.showCoordinates {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: bCtx, flipped: false)
            drawCoordinates(ctx: bCtx, layout: layout, palette: palette)
            NSGraphicsContext.restoreGraphicsState()
        }

        return bCtx.makeImage()
    }

    private func easeInOutCubic(_ t: CGFloat) -> CGFloat {
        t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
    }

    private static func createGrainCGImage(size: Int, lines: Bool) -> CGImage? {
        guard let ctx = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        var seed: UInt64 = lines ? 12345 : 67890
        func nextRand() -> CGFloat {
            seed = (seed &* 6364136223846793005 &+ 1)
            return CGFloat((seed >> 33) & 0xFFFF) / 65535.0
        }

        if lines {
            for _ in 0..<180 {
                let y = nextRand() * CGFloat(size)
                ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.18 + nextRand() * 0.2).cgColor)
                ctx.setLineWidth(0.7 + nextRand() * 1.4)
                ctx.move(to: CGPoint(x: 0, y: y))
                ctx.addCurve(
                    to: CGPoint(x: CGFloat(size), y: y + (nextRand() - 0.5) * 10),
                    control1: CGPoint(x: CGFloat(size) * 0.33, y: y + (nextRand() - 0.5) * 14),
                    control2: CGPoint(x: CGFloat(size) * 0.66, y: y + (nextRand() - 0.5) * 14)
                )
                ctx.strokePath()
            }
        } else {
            for _ in 0..<2200 {
                let x = nextRand() * CGFloat(size)
                let y = nextRand() * CGFloat(size)
                let a = 0.08 + nextRand() * 0.22
                ctx.setFillColor(nextRand() > 0.5 ? NSColor.black.withAlphaComponent(a).cgColor : NSColor.white.withAlphaComponent(a).cgColor)
                ctx.fill(CGRect(x: x, y: y, width: 1.5, height: 1.5))
            }
        }
        return ctx.makeImage()
    }
}

// MARK: - Physical Material & Board Edition Palettes

private struct PieceMaterialSpec {
    let specularDot: CGColor
    let highlight: CGColor
    let body: CGColor
    let midTone: CGColor
    let coveDark: CGColor
    let shadowRim: CGColor
    let catchlight: CGColor
}

private struct EditionPalette {
    let tableColor: CGColor
    let frameOuter: CGColor
    let frameBevel: CGColor
    let inlayColor: CGColor
    let lightSquare: CGColor
    let darkSquare: CGColor
    let coordColor: CGColor
    let lastMoveTint: CGColor
    let selectedTint: CGColor
    let legalInk: CGColor
    let whitePiece: PieceMaterialSpec
    let blackPiece: PieceMaterialSpec

    static func forEdition(_ edition: BoardEdition) -> EditionPalette {
        let alabasterWhite = PieceMaterialSpec(
            specularDot: NSColor(calibratedRed: 1.00, green: 1.00, blue: 0.99, alpha: 1).cgColor,
            highlight: NSColor(calibratedRed: 0.98, green: 0.96, blue: 0.92, alpha: 1).cgColor,
            body: NSColor(calibratedRed: 0.89, green: 0.85, blue: 0.76, alpha: 1).cgColor,
            midTone: NSColor(calibratedRed: 0.82, green: 0.76, blue: 0.64, alpha: 1).cgColor,
            coveDark: NSColor(calibratedRed: 0.65, green: 0.56, blue: 0.41, alpha: 1).cgColor,
            shadowRim: NSColor(calibratedRed: 0.53, green: 0.45, blue: 0.33, alpha: 1).cgColor,
            catchlight: NSColor(calibratedWhite: 1.0, alpha: 0.78).cgColor
        )

        let obsidianBlack = PieceMaterialSpec(
            specularDot: NSColor(calibratedRed: 0.56, green: 0.53, blue: 0.49, alpha: 1).cgColor,
            highlight: NSColor(calibratedRed: 0.34, green: 0.31, blue: 0.28, alpha: 1).cgColor,
            body: NSColor(calibratedRed: 0.14, green: 0.13, blue: 0.12, alpha: 1).cgColor,
            midTone: NSColor(calibratedRed: 0.11, green: 0.10, blue: 0.09, alpha: 1).cgColor,
            coveDark: NSColor(calibratedRed: 0.05, green: 0.05, blue: 0.05, alpha: 1).cgColor,
            shadowRim: NSColor(calibratedRed: 0.03, green: 0.03, blue: 0.03, alpha: 1).cgColor,
            catchlight: NSColor(calibratedRed: 0.68, green: 0.64, blue: 0.58, alpha: 0.52).cgColor
        )

        switch edition {
        case .studio:
            // Faithful to media_1796989145482_f0aa2ab7.jpg
            return EditionPalette(
                tableColor: NSColor(calibratedRed: 0.957, green: 0.945, blue: 0.910, alpha: 1).cgColor,
                frameOuter: NSColor(calibratedRed: 0.941, green: 0.929, blue: 0.894, alpha: 1).cgColor,
                frameBevel: NSColor(calibratedRed: 0.835, green: 0.812, blue: 0.757, alpha: 1).cgColor,
                inlayColor: NSColor(calibratedRed: 0.76, green: 0.74, blue: 0.68, alpha: 1).cgColor,
                lightSquare: NSColor(calibratedRed: 0.973, green: 0.965, blue: 0.941, alpha: 1).cgColor,
                darkSquare: NSColor(calibratedRed: 0.086, green: 0.086, blue: 0.082, alpha: 1).cgColor,
                coordColor: NSColor(calibratedRed: 0.42, green: 0.40, blue: 0.37, alpha: 1).cgColor,
                lastMoveTint: NSColor(calibratedRed: 0.78, green: 0.66, blue: 0.38, alpha: 0.20).cgColor,
                selectedTint: NSColor(calibratedRed: 0.78, green: 0.63, blue: 0.30, alpha: 0.30).cgColor,
                legalInk: NSColor(calibratedRed: 0.55, green: 0.51, blue: 0.44, alpha: 0.42).cgColor,
                whitePiece: alabasterWhite,
                blackPiece: obsidianBlack
            )

        case .heritage:
            // Classic Walnut & Maple from Reference 1
            return EditionPalette(
                tableColor: NSColor(calibratedRed: 0.957, green: 0.945, blue: 0.910, alpha: 1).cgColor,
                frameOuter: NSColor(calibratedRed: 0.22, green: 0.16, blue: 0.12, alpha: 1).cgColor,
                frameBevel: NSColor(calibratedRed: 0.15, green: 0.10, blue: 0.07, alpha: 1).cgColor,
                inlayColor: NSColor(calibratedRed: 0.68, green: 0.56, blue: 0.34, alpha: 0.75).cgColor,
                lightSquare: NSColor(calibratedRed: 0.87, green: 0.81, blue: 0.69, alpha: 1).cgColor,
                darkSquare: NSColor(calibratedRed: 0.27, green: 0.19, blue: 0.14, alpha: 1).cgColor,
                coordColor: NSColor(calibratedRed: 0.84, green: 0.76, blue: 0.62, alpha: 1).cgColor,
                lastMoveTint: NSColor(calibratedRed: 0.85, green: 0.70, blue: 0.32, alpha: 0.24).cgColor,
                selectedTint: NSColor(calibratedRed: 0.85, green: 0.70, blue: 0.32, alpha: 0.36).cgColor,
                legalInk: NSColor(calibratedRed: 0.82, green: 0.68, blue: 0.34, alpha: 0.48).cgColor,
                whitePiece: alabasterWhite,
                blackPiece: obsidianBlack
            )

        case .vintage:
            // Artisanal Patina Wood from Reference 2
            return EditionPalette(
                tableColor: NSColor(calibratedRed: 0.957, green: 0.945, blue: 0.910, alpha: 1).cgColor,
                frameOuter: NSColor(calibratedRed: 0.86, green: 0.83, blue: 0.77, alpha: 1).cgColor,
                frameBevel: NSColor(calibratedRed: 0.70, green: 0.66, blue: 0.59, alpha: 1).cgColor,
                inlayColor: NSColor(calibratedRed: 0.32, green: 0.30, blue: 0.27, alpha: 1).cgColor,
                lightSquare: NSColor(calibratedRed: 0.91, green: 0.88, blue: 0.82, alpha: 1).cgColor,
                darkSquare: NSColor(calibratedRed: 0.13, green: 0.13, blue: 0.12, alpha: 1).cgColor,
                coordColor: NSColor(calibratedRed: 0.28, green: 0.26, blue: 0.23, alpha: 1).cgColor,
                lastMoveTint: NSColor(calibratedRed: 0.75, green: 0.62, blue: 0.36, alpha: 0.22).cgColor,
                selectedTint: NSColor(calibratedRed: 0.75, green: 0.62, blue: 0.36, alpha: 0.34).cgColor,
                legalInk: NSColor(calibratedRed: 0.52, green: 0.48, blue: 0.42, alpha: 0.42).cgColor,
                whitePiece: alabasterWhite,
                blackPiece: obsidianBlack
            )

        case .marble:
            return EditionPalette(
                tableColor: NSColor(calibratedRed: 0.957, green: 0.945, blue: 0.910, alpha: 1).cgColor,
                frameOuter: NSColor(calibratedRed: 0.16, green: 0.17, blue: 0.19, alpha: 1).cgColor,
                frameBevel: NSColor(calibratedRed: 0.10, green: 0.11, blue: 0.12, alpha: 1).cgColor,
                inlayColor: NSColor(calibratedRed: 0.74, green: 0.63, blue: 0.36, alpha: 0.8).cgColor,
                lightSquare: NSColor(calibratedRed: 0.93, green: 0.92, blue: 0.90, alpha: 1).cgColor,
                darkSquare: NSColor(calibratedRed: 0.18, green: 0.20, blue: 0.22, alpha: 1).cgColor,
                coordColor: NSColor(calibratedRed: 0.76, green: 0.67, blue: 0.44, alpha: 1).cgColor,
                lastMoveTint: NSColor(calibratedRed: 0.78, green: 0.66, blue: 0.36, alpha: 0.22).cgColor,
                selectedTint: NSColor(calibratedRed: 0.78, green: 0.66, blue: 0.36, alpha: 0.34).cgColor,
                legalInk: NSColor(calibratedRed: 0.78, green: 0.66, blue: 0.36, alpha: 0.46).cgColor,
                whitePiece: alabasterWhite,
                blackPiece: obsidianBlack
            )
        }
    }
}
