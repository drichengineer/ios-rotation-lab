import MetalKit
import UIKit

@main
final class LabAppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        UISceneConfiguration(name: "Rotation Lab", sessionRole: session.role)
    }
}

final class LabSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        window.rootViewController = LabController()
        self.window = window
        window.makeKeyAndVisible()
    }

    func windowScene(_ windowScene: UIWindowScene, didUpdateEffectiveGeometry previousGeometry: UIWindowScene.Geometry) {
        (window?.rootViewController as? LabController)?.geometryChanged()
    }
}

private enum LabMode: String {
    case world = "World only"
    case system = "System"
    case unlock = "Unlock"
    case nonanimated = "No animation"
    case geometry = "Geometry"

    static let controls: [Self] = [.world, .system]
    static let handoffs: [Self] = [.unlock, .nonanimated, .geometry]
    var usesHandoff: Bool { Self.handoffs.contains(self) }
}

private enum LabPose: Int {
    case portrait, landscapeRight, upsideDown, landscapeLeft

    init?(_ device: UIDeviceOrientation) {
        switch device {
        case .portrait: self = .portrait
        case .landscapeLeft: self = .landscapeRight
        case .portraitUpsideDown: self = .upsideDown
        case .landscapeRight: self = .landscapeLeft
        default: return nil
        }
    }

    var interface: UIInterfaceOrientation {
        switch self {
        case .portrait: return .portrait
        case .landscapeRight: return .landscapeRight
        case .upsideDown: return .portraitUpsideDown
        case .landscapeLeft: return .landscapeLeft
        }
    }

    var mask: UIInterfaceOrientationMask { UIInterfaceOrientationMask(rawValue: 1 << interface.rawValue) }
    var angle: CGFloat { CGFloat(rawValue) * .pi / 2 }

    static func allMatching(_ orientation: UIInterfaceOrientation) -> Self? {
        switch orientation {
        case .portrait: return .portrait
        case .landscapeLeft: return .landscapeLeft
        case .landscapeRight: return .landscapeRight
        case .portraitUpsideDown: return .upsideDown
        default: return nil
        }
    }

    var label: String {
        switch self {
        case .portrait: return "portrait"
        case .landscapeLeft: return "landscape L"
        case .landscapeRight: return "landscape R"
        case .upsideDown: return "upside down"
        }
    }
}

/// Standalone presentation experiment. No game source, accounts, purchases or saves.
final class LabController: UIViewController {
    private struct Handoff {
        let pose: LabPose
        let started: CFTimeInterval
        var requestedGeometry = false
        var requestError: String?
    }

    private let road = RoadSurface()
    private let hud = PassthroughHUD()
    private let titleLabel = UILabel()
    private let readout = UILabel()
    private let mode = UISegmentedControl(items: LabMode.controls.map(\.rawValue))
    private let handoffMode = UISegmentedControl(items: LabMode.handoffs.map(\.rawValue))
    private let speed = UISlider()
    private let speedLabel = UILabel()
    private let hint = UILabel()
    private let left = UIButton(type: .system)
    private let right = UIButton(type: .system)
    private let follow = UIButton(type: .system)
    private let pause = UIButton(type: .system)
    private var link: CADisplayLink?
    private var previousTime: CFTimeInterval = 0
    private var angle: CGFloat = 0
    private var startAngle: CGFloat = 0
    private var target: CGFloat = 0
    private var turnElapsed: Double = 0
    private var manualPose: LabPose?
    private var physicalPose: LabPose?
    private var selectedMode: LabMode = .world
    private var handoff: Handoff?
    private var handoffAttempts = 0
    private var attemptedPose: LabPose?
    private var orientationMask: UIInterfaceOrientationMask = .all
    private var observedLock = false
    private var nextTransitionID = 0
    private var transitionsInFlight: Set<Int> = []
    private var transitionDuration: TimeInterval?
    private var status = "Ready"
    private var events: [[String: Any]] = []
    private var diagnosticsDirty = true
    private var lastReadout: Double = -1
    private var backgroundCount = 0
    private var lastNative: UIInterfaceOrientation = .unknown
    private var nativeChanges = 0
    private var logicalSize = CGSize.zero
    private var active = true
    private var lastWrite: Double = -1
    private var touchCount = 0

    private var worldOnly: Bool { selectedMode == .world }
    private var geometry: UIWindowScene.Geometry? { view.window?.windowScene?.effectiveGeometry }
    private var native: UIInterfaceOrientation { geometry?.interfaceOrientation ?? .unknown }
    private var locked: Bool { geometry?.isInterfaceOrientationLocked ?? false }
    private var followsWorld: Bool { selectedMode != .system }
    private var nativeAngle: CGFloat {
        LabPose.allMatching(native)?.angle ?? 0
    }
    private var worldAngle: CGFloat { followsWorld ? angle - nativeAngle : 0 }
    private var allowedOrientations: UIInterfaceOrientationMask {
        traitCollection.userInterfaceIdiom == .phone ? .allButUpsideDown : .all
    }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        orientationMask.intersection(allowedOrientations)
    }
    override var prefersInterfaceOrientationLocked: Bool { followsWorld && handoff == nil }
    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { false }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        view.clipsToBounds = true
        view.addSubview(road)
        hud.backgroundColor = .clear
        view.addSubview(hud)
        mode.selectedSegmentIndex = 0
        mode.accessibilityIdentifier = "rotationMode"
        handoffMode.accessibilityIdentifier = "handoffMode"
        for control in [mode, handoffMode] {
            control.addTarget(self, action: #selector(modeChanged(_:)), for: .valueChanged)
            control.backgroundColor = UIColor(white: 0.08, alpha: 0.95)
            control.selectedSegmentTintColor = .systemYellow
            control.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .normal)
            control.setTitleTextAttributes([.foregroundColor: UIColor.black], for: .selected)
            hud.addSubview(control)
        }
        for label in [titleLabel, readout, speedLabel, hint] {
            label.textColor = .white
            label.numberOfLines = 0
            label.textAlignment = .center
            label.backgroundColor = UIColor(white: 0.04, alpha: 0.82)
            label.layer.cornerRadius = 8
            label.clipsToBounds = true
            hud.addSubview(label)
        }
        titleLabel.text = "iOS Rotation Lab 1.2"
        titleLabel.font = .boldSystemFont(ofSize: 16)
        titleLabel.textColor = .systemYellow
        readout.font = .monospacedSystemFont(ofSize: 11, weight: .medium)
        readout.accessibilityIdentifier = "rotationDiagnostics"
        hint.font = .systemFont(ofSize: 12, weight: .medium)
        speed.minimumValue = 0.25
        speed.maximumValue = 1.5
        speed.value = 0.9
        speed.tintColor = .systemYellow
        speed.accessibilityLabel = "Rotation duration"
        speed.addTarget(self, action: #selector(speedChanged), for: .valueChanged)
        hud.addSubview(speed)
        speedLabel.font = .monospacedSystemFont(ofSize: 12, weight: .semibold)
        configure(left, "Turn left", #selector(manualLeft))
        configure(right, "Turn right", #selector(manualRight))
        configure(follow, "Follow device", #selector(followDevice))
        configure(pause, "Pause road", #selector(togglePause))
        let pan = UIPanGestureRecognizer(target: self, action: #selector(steer(_:)))
        road.addGestureRecognizer(pan)
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        NotificationCenter.default.addObserver(self, selector: #selector(physicalChanged), name: UIDevice.orientationDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(background), name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(enteredBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(foreground), name: UIApplication.didBecomeActiveNotification, object: nil)
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        self.link = link
        speedChanged()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        setNeedsUpdateOfPrefersInterfaceOrientationLocked()
        physicalChanged()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        geometryChanged()
    }

    func geometryChanged() {
        guard isViewLoaded else { return }
        if native != .unknown, lastNative != native {
            if lastNative != .unknown {
                nativeChanges += 1
                record("interface orientation changed")
            }
            lastNative = native
        }
        if locked != observedLock {
            observedLock = locked
            record(locked ? "scene locked" : "scene unlocked")
        }
        updateTarget()
        if selectedMode == .nonanimated, handoff != nil {
            UIView.performWithoutAnimation { layoutPresentation() }
        } else {
            layoutPresentation()
        }
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        let transform = coordinator.targetTransform
        if handoff != nil { transitionDuration = coordinator.transitionDuration }
        record("UIKit transition", extra: ["seconds": coordinator.transitionDuration,
               "degrees": atan2(transform.b, transform.a) * 180 / .pi,
               "width": size.width, "height": size.height])
        let id = nextTransitionID
        nextTransitionID += 1
        transitionsInFlight.insert(id)
        if !coordinator.animate(alongsideTransition: { [weak self] _ in
            self?.geometryChanged()
        }, completion: { [weak self] context in
            self?.transitionsInFlight.remove(id)
            self?.geometryChanged()
            self?.record(context.isCancelled ? "UIKit cancelled" : "UIKit completed")
        }) {
            transitionsInFlight.remove(id)
        }
    }

    private func configure(_ button: UIButton, _ text: String, _ action: Selector) {
        var c = UIButton.Configuration.filled()
        c.title = text
        c.baseBackgroundColor = UIColor(white: 0.05, alpha: 0.94)
        c.baseForegroundColor = .systemYellow
        c.cornerStyle = .medium
        c.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { a in
            var a = a; a.font = .boldSystemFont(ofSize: 12); return a
        }
        button.configuration = c
        button.addTarget(self, action: action, for: .touchUpInside)
        hud.addSubview(button)
    }

    @objc private func physicalChanged() {
        if let pose = LabPose(UIDevice.current.orientation),
           allowedOrientations.contains(pose.mask), pose != physicalPose {
            physicalPose = pose
            attemptedPose = nil
            record("device turned")
        }
        updateTarget()
    }
    @objc private func modeChanged(_ sender: UISegmentedControl) {
        let modes = sender === mode ? LabMode.controls : LabMode.handoffs
        guard modes.indices.contains(sender.selectedSegmentIndex) else { return }
        selectedMode = modes[sender.selectedSegmentIndex]
        (sender === mode ? handoffMode : mode).selectedSegmentIndex = UISegmentedControl.noSegment
        manualPose = nil
        handoff = nil
        attemptedPose = nil
        transitionDuration = nil
        status = "Ready"
        orientationMask = .all
        angle = nativeAngle
        startAngle = angle
        target = angle
        record("mode selected")
        setNeedsUpdateOfPrefersInterfaceOrientationLocked()
        setNeedsUpdateOfSupportedInterfaceOrientations()
        updateTarget()
    }
    @objc private func speedChanged() {
        speedLabel.text = String(format: "TURN DURATION: %.2f seconds", speed.value)
    }
    @objc private func manualLeft() {
        previewTurn(by: 1)
    }
    @objc private func manualRight() {
        previewTurn(by: 3)
    }
    private func previewTurn(by offset: Int) {
        let current = manualPose ?? physicalPose ?? LabPose.allMatching(native) ?? .portrait
        guard let next = (1...3).lazy
            .compactMap({ LabPose(rawValue: (current.rawValue + offset * $0) % 4) })
            .first(where: { allowedOrientations.contains($0.mask) }) else { return }
        manualPose = next
        updateTarget()
    }
    @objc private func followDevice() {
        manualPose = nil
        attemptedPose = nil
        physicalChanged()
    }
    @objc private func togglePause() {
        road.travelPaused.toggle()
        pause.configuration?.title = road.travelPaused ? "Resume road" : "Pause road"
    }
    @objc private func background() { active = false; previousTime = 0 }
    @objc private func enteredBackground() {
        backgroundCount += 1
        record("app went to background")
        writeDiagnostics()
    }
    @objc private func foreground() {
        active = true
        previousTime = 0
        physicalChanged()
        record("app returned to foreground")
    }
    @objc private func steer(_ gesture: UIPanGestureRecognizer) {
        let point = gesture.location(in: road)
        road.steeringX = max(-64, min(64, point.x - road.bounds.midX))
        if gesture.state == .began { touchCount += 1 }
    }

    private func updateTarget() {
        let desired = followsWorld ? (manualPose ?? physicalPose)?.angle ?? nativeAngle : nativeAngle
        var difference = desired - angle
        while difference > .pi { difference -= .pi * 2 }
        while difference < -.pi { difference += .pi * 2 }
        let newTarget = angle + difference
        if abs(newTarget - target) > 0.001 {
            startAngle = angle
            target = newTarget
            turnElapsed = 0
        }
    }

    private func advanceHandoff(at now: CFTimeInterval, worldSettled: Bool) {
        if let current = handoff {
            if native == current.pose.interface, transitionsInFlight.isEmpty {
                let detail = selectedMode == .geometry && !current.requestedGeometry ? "iOS turned before request" : "Interface matched"
                finishHandoff(detail)
            } else if now - current.started > 3 {
                finishHandoff(current.requestError ?? "Interface did not match")
            } else if selectedMode == .geometry, !locked, !current.requestedGeometry {
                requestGeometry(current)
            }
            return
        }
        guard selectedMode.usesHandoff, worldSettled, let pose = physicalPose,
              pose != attemptedPose, pose.interface != native, native != .unknown else { return }
        attemptedPose = pose
        transitionDuration = nil
        guard locked else {
            status = "Needs scene lock · use full screen"
            record("handoff skipped: scene lock unavailable")
            return
        }
        handoff = Handoff(pose: pose, started: now)
        handoffAttempts += 1
        status = "Waiting for iOS"
        record("world settled; releasing lock", extra: ["targetNative": pose.interface.rawValue])
        if selectedMode == .nonanimated {
            UIView.performWithoutAnimation {
                orientationMask = pose.mask
                setNeedsUpdateOfPrefersInterfaceOrientationLocked()
                setNeedsUpdateOfSupportedInterfaceOrientations()
            }
        } else {
            setNeedsUpdateOfPrefersInterfaceOrientationLocked()
        }
    }

    private func requestGeometry(_ current: Handoff) {
        guard let scene = view.window?.windowScene else { return }
        handoff?.requestedGeometry = true
        record("requested scene geometry", extra: ["targetNative": current.pose.interface.rawValue])
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: current.pose.mask)) { [weak self] error in
            guard let self, self.handoff?.started == current.started else { return }
            self.handoff?.requestError = "Geometry request denied"
            self.record("geometry request denied", extra: ["error": error.localizedDescription])
        }
    }

    private func finishHandoff(_ outcome: String) {
        status = outcome
        record(outcome)
        handoff = nil
        setNeedsUpdateOfPrefersInterfaceOrientationLocked()
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard active else { return }
        let dt = previousTime == 0 ? 0 : min(0.05, link.timestamp - previousTime)
        previousTime = link.timestamp
        turnElapsed += dt
        let t = min(1, turnElapsed / Double(speed.value))
        let ease = t * t * (3 - 2 * t)
        angle = startAngle + (target - startAngle) * ease
        if !road.travelPaused { road.distance += dt * 28 }
        advanceHandoff(at: link.timestamp, worldSettled: t == 1)
        layoutPresentation()
        road.draw()
        if diagnosticsDirty || link.timestamp - lastReadout > 0.15 {
            lastReadout = link.timestamp
            refreshReadout()
        }
        if link.timestamp - lastWrite > 1 || lastWrite < 0 {
            lastWrite = link.timestamp
            writeDiagnostics()
        }
    }

    private func layoutPresentation() {
        guard view.bounds.width > 0, view.bounds.height > 0 else { return }
        let angle = worldAngle
        let center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        let c = abs(cos(angle)), s = abs(sin(angle))
        // Screen corners transformed into the content axes; continuous through a turn.
        logicalSize = CGSize(width: c * view.bounds.width + s * view.bounds.height,
                             height: s * view.bounds.width + c * view.bounds.height)
        // UIKit rotates the road and HUD together. The drawable keeps the same
        // square dimensions across a portrait/landscape swap, so a retained
        // frame still has the correct aspect ratio and orientation.
        let side = ceil(hypot(view.bounds.width, view.bounds.height))
        let roadBounds = CGRect(x: 0, y: 0, width: side, height: side)
        if road.bounds != roadBounds { road.bounds = roadBounds }
        road.center = center
        let transform = CGAffineTransform(rotationAngle: angle)
        road.transform = transform
        road.logicalSize = logicalSize
        hud.bounds = CGRect(origin: .zero, size: logicalSize)
        hud.center = center
        hud.transform = transform
        // Place controls inside the actual safe physical rectangle projected into content.
        // A modest inset during diagonal turns keeps the interaction demo readable.
        let safe = view.bounds.inset(by: view.safeAreaInsets).insetBy(dx: 12, dy: 10)
        let axisSize = CGSize(width: c * safe.width + s * safe.height,
                              height: s * safe.width + c * safe.height)
        let inset: CGFloat = abs(sin(2 * angle)) * min(safe.width, safe.height) * 0.25
        let width = min(420, max(220, axisSize.width - inset * 2))
        let x = (logicalSize.width - width) / 2
        let top = max(16, (logicalSize.height - axisSize.height) / 2 + inset)
        let short = logicalSize.height < 480
        titleLabel.frame = CGRect(x: x, y: top, width: width, height: 26)
        mode.frame = CGRect(x: x, y: top + 32, width: width, height: 34)
        handoffMode.frame = CGRect(x: x, y: top + 71, width: width, height: 34)
        readout.frame = CGRect(x: x, y: top + 110, width: width, height: 57)
        let bottom = logicalSize.height - max(18, (logicalSize.height - axisSize.height) / 2 + inset)
        let rowY = bottom - 42
        let gap: CGFloat = 8
        let half = (width - gap) / 2
        if short {
            // Landscape keeps a single compact row of the same actions.
            let quarter = (width - gap * 3) / 4
            for (i, b) in [left, right, follow, pause].enumerated() {
                b.frame = CGRect(x: x + CGFloat(i) * (quarter + gap), y: rowY, width: quarter, height: 40)
            }
            speed.frame = CGRect(x: x, y: rowY - 33, width: width, height: 26)
            speedLabel.frame = CGRect(x: x, y: rowY - 57, width: width, height: 22)
            hint.isHidden = true
        } else {
            left.frame = CGRect(x: x, y: rowY - 48, width: half, height: 40)
            right.frame = CGRect(x: x + half + gap, y: rowY - 48, width: half, height: 40)
            follow.frame = CGRect(x: x, y: rowY, width: half, height: 40)
            pause.frame = CGRect(x: x + half + gap, y: rowY, width: half, height: 40)
            speed.frame = CGRect(x: x, y: rowY - 83, width: width, height: 26)
            speedLabel.frame = CGRect(x: x, y: rowY - 108, width: width, height: 22)
            hint.frame = CGRect(x: x, y: top + 174, width: width, height: 40)
            hint.isHidden = false
        }
    }

    private func refreshReadout() {
        diagnosticsDirty = false
        let nativeLabel = LabPose.allMatching(native)?.label ?? "unknown"
        let lockLabel = locked ? "LOCKED" : "UNLOCKED"
        let duration = transitionDuration.map { String(format: " · UIKit %.3fs", $0) } ?? ""
        let detail = selectedMode.usesHandoff ? status : (manualPose == nil ? status : "Manual preview")
        let degrees = Int((worldAngle * 180 / .pi).rounded()) % 360
        readout.text = "iOS: \(nativeLabel) · \(lockLabel) · \(nativeChanges) turns\n\(detail)\(duration)\nWorld: \(degrees)° · \(Int(road.distance)) m · \(backgroundCount) exits"
        readout.accessibilityValue = diagnosticsString(includeEvents: false)
        readout.textColor = followsWorld && !locked && handoff == nil ? .systemOrange : .white
        hint.text = selectedMode.usesHandoff
            ? "Turn the device. After the road settles,\nswipe Home from the new bottom edge."
            : "Turn the device to compare with the handoff modes.\nDrag on the road to steer."
        for button in [left, right, follow] { button.isEnabled = worldOnly }
    }

    private func record(_ event: String, extra: [String: Any] = [:]) {
        var entry: [String: Any] = ["event": event, "time": CACurrentMediaTime(),
            "mode": selectedMode.rawValue, "native": native.rawValue, "locked": locked,
            "pose": physicalPose?.rawValue ?? -1, "relativeDegrees": worldAngle * 180 / .pi,
            "distance": road.distance]
        entry.merge(extra) { _, new in new }
        events.append(entry)
        if events.count > 100 { events.removeFirst() }
        diagnosticsDirty = true
    }

    private func diagnosticsString(includeEvents: Bool) -> String {
        let dictionary: [String: Any] = ["locked": locked, "worldOnly": worldOnly,
            "mode": selectedMode.rawValue, "result": status, "backgroundCount": backgroundCount,
            "handoffPending": handoff != nil, "handoffAttempts": handoffAttempts,
            "transitionSeconds": transitionDuration ?? -1,
            "native": native.rawValue, "nativeChanges": nativeChanges,
            "angleDegrees": Double((worldAngle * 180 / .pi).truncatingRemainder(dividingBy: 360)),
            "targetDegrees": Double((target - nativeAngle) * 180 / .pi),
            "distance": road.distance, "physicalPose": physicalPose?.rawValue ?? -1,
            "manualPose": manualPose?.rawValue ?? -1, "touches": touchCount, "steeringX": Double(road.steeringX),
            "width": view.bounds.width, "height": view.bounds.height,
            "logicalWidth": logicalSize.width, "logicalHeight": logicalSize.height,
            "drawableWidth": road.drawableSize.width, "drawableHeight": road.drawableSize.height]
        var values = dictionary
        if includeEvents { values["events"] = events }
        guard let data = try? JSONSerialization.data(withJSONObject: values, options: [.sortedKeys]) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }
    private func writeDiagnostics() {
        if let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            try? diagnosticsString(includeEvents: true).write(to: url.appendingPathComponent("rotation-lab.json"), atomically: true, encoding: .utf8)
        }
    }
}

final class PassthroughHUD: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let result = super.hitTest(point, with: event)
        return result === self ? nil : result
    }
}

/// Draw the toy world over the whole drawable in scene coordinates.
final class RoadSurface: MTKView, MTKViewDelegate {
    var distance: Double = 0
    var travelPaused = false
    var steeringX: CGFloat = 0
    var logicalSize = CGSize.zero
    private let commands: MTLCommandQueue?
    private let pipeline: MTLRenderPipelineState?

    init() {
        let device = MTLCreateSystemDefaultDevice()
        commands = device?.makeCommandQueue()
        let descriptor = MTLRenderPipelineDescriptor()
        let library = device?.makeDefaultLibrary()
        descriptor.vertexFunction = library?.makeFunction(name: "labVertex")
        descriptor.fragmentFunction = library?.makeFunction(name: "labRoad")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipeline = try? device?.makeRenderPipelineState(descriptor: descriptor)
        super.init(frame: .zero, device: device)
        colorPixelFormat = .bgra8Unorm
        isPaused = true
        delegate = self
    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let pipeline, let command = commands?.makeCommandBuffer(),
              let descriptor = currentRenderPassDescriptor, let drawable = currentDrawable,
              let encoder = command.makeRenderCommandEncoder(descriptor: descriptor) else { return }
        var viewport = SIMD2<Float>(Float(bounds.width), Float(bounds.height))
        var world = SIMD4<Float>(Float(distance), Float(steeringX), Float(min(logicalSize.height * 0.12, 150)), 0)
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&viewport, length: MemoryLayout.size(ofValue: viewport), index: 0)
        encoder.setFragmentBytes(&world, length: MemoryLayout.size(ofValue: world), index: 1)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        command.present(drawable)
        command.commit()
    }
}
