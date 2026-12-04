import CoreGraphics

/// The control groups travel between their resting positions in screen coordinates.
struct MenuLayout {
    let size: CGSize
    let scale: CGFloat
    let hintOpacity: CGFloat
    let title, mode, handoffMode, readout, hint: CGRect
    let left, right, follow, pause, slider, speedLabel: CGRect

    init(viewport: CGSize, angle: CGFloat) {
        let quarter = CGFloat.pi / 2
        let quadrant = floor(angle / quarter)
        let progress = angle - quadrant * quarter
        let startAngle = quadrant * quarter
        let endAngle = startAngle + quarter
        let c = cos(progress), s = sin(progress)
        let blend = s / (c + s)

        let shortestSide = min(viewport.width, viewport.height)
        let compact = shortestSide < 480
        let width = min(420, max(340, shortestSide))
        let headerHeight: CGFloat = 214
        let footerHeight: CGFloat = compact ? 99 : 147
        let scaleAtRest = min(1, shortestSide / width, shortestSide / (headerHeight + footerHeight + 12))
        // Blending adjacent quarter-turn transforms gives a uniform scale and
        // rotation. Every corner follows the line between its two endpoints.
        let groupScale = scaleAtRest / (c + s)
        scale = groupScale
        hintOpacity = compact ? cos(angle) * cos(angle) : 1
        let side = hypot(viewport.width, viewport.height) / scaleAtRest
        size = CGSize(width: side, height: side)

        func centerOffset(for height: CGFloat, edge: CGFloat) -> CGPoint {
            func restingCenter(at tilt: CGFloat) -> CGPoint {
                let screenHeight = abs(cos(tilt)) * viewport.height + abs(sin(tilt)) * viewport.width
                let offset = edge * (screenHeight - height * scaleAtRest) / 2
                return CGPoint(x: -sin(tilt) * offset, y: cos(tilt) * offset)
            }
            let start = restingCenter(at: startAngle)
            let end = restingCenter(at: endAngle)
            let position = CGPoint(x: start.x + (end.x - start.x) * blend,
                                   y: start.y + (end.y - start.y) * blend)
            let local = position.applying(CGAffineTransform(rotationAngle: -angle))
            return CGPoint(x: side / 2 + local.x / groupScale - width / 2,
                           y: side / 2 + local.y / groupScale - height / 2)
        }

        let header = centerOffset(for: headerHeight, edge: -1)
        title = CGRect(x: header.x, y: header.y, width: width, height: 26)
        mode = CGRect(x: header.x, y: header.y + 32, width: width, height: 34)
        handoffMode = CGRect(x: header.x, y: header.y + 71, width: width, height: 34)
        readout = CGRect(x: header.x, y: header.y + 110, width: width, height: 57)
        hint = CGRect(x: header.x, y: header.y + 174, width: width, height: 40)

        let footer = centerOffset(for: footerHeight, edge: 1)
        speedLabel = CGRect(x: footer.x, y: footer.y, width: width, height: 22)
        slider = CGRect(x: footer.x, y: footer.y + 25, width: width, height: 26)
        let gap: CGFloat = 8
        let columns: CGFloat = compact ? 4 : 2
        let buttonWidth = (width - (columns - 1) * gap) / columns
        let stride = buttonWidth + gap
        left = CGRect(x: footer.x, y: footer.y + 59, width: buttonWidth, height: 40)
        right = CGRect(x: footer.x + stride, y: left.minY, width: buttonWidth, height: 40)
        let lastRowY = footer.y + footerHeight - 40
        let lastRowX = footer.x + (columns - 2) * stride
        follow = CGRect(x: lastRowX, y: lastRowY, width: buttonWidth, height: 40)
        pause = CGRect(x: lastRowX + stride, y: lastRowY, width: buttonWidth, height: 40)
    }
}
