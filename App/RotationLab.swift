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

/// Coordinates rendering, controls, and orientation handoff.
final class LabController: UIViewController {
    private struct Handoff {
        let id: Int
        let pose: LabPose
        let started: CFTimeInterval
        var requestedGeometry = false
        var requestError: String?
    }

    private let road = RoadSurface()
    private let hud = PassthroughHUD()
    private let menu = PassthroughHUD()
    // UIKit animates this guide on its own rotation curve. Its x position is
    // the native angle in radians, including while a transition is interrupted.
    private let nativeTurnGuide = UIView()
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
    private var turnProgress: Double = 1
    private var manualPose: LabPose?
    private var physicalPose: LabPose?
    private var selectedMode: LabMode = .world
    private var returningToSystem = false
    private var handoff: Handoff?
    private var handoffAttempts = 0
    private var handoffSupersessions = 0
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
    private var menuSafeMargin: CGFloat?
    private var menuLayout: MenuLayout?
    private var previousHint = ""
    private var hintChangedAt: CFTimeInterval = 0
    private var manualFadeStart: CFTimeInterval = 0
    private var manualFadeFrom: CGFloat = 1
    private var settledFrameSubmitted = false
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
    private var worldAngle: CGFloat { followsWorld || returningToSystem ? angle - nativeAngle : 0 }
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
        nativeTurnGuide.isUserInteractionEnabled = false
        view.addSubview(nativeTurnGuide)
        view.addSubview(road)
        hud.backgroundColor = .clear
        view.addSubview(hud)
        hud.addSubview(menu)
        // Keep native touch and accessibility behavior while Metal owns every
        // visible pixel. A layer mask leaves the view hierarchy interactive.
        menu.layer.mask = CALayer()
        mode.selectedSegmentIndex = 0
        mode.accessibilityIdentifier = "rotationMode"
        handoffMode.accessibilityIdentifier = "handoffMode"
        for control in [mode, handoffMode] {
            control.addTarget(self, action: #selector(modeChanged(_:)), for: .valueChanged)
            menu.addSubview(control)
        }
        for label in [titleLabel, readout, speedLabel, hint] {
            label.numberOfLines = 0
            menu.addSubview(label)
        }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        titleLabel.text = ["iOS Rotation Lab", version].compactMap { $0 }.joined(separator: " ")
        readout.accessibilityIdentifier = "rotationDiagnostics"
        speed.minimumValue = 0.25
        speed.maximumValue = 1.5
        speed.value = 0.9
        speed.accessibilityLabel = "Rotation duration"
        speed.addTarget(self, action: #selector(speedChanged), for: .valueChanged)
        menu.addSubview(speed)
        configure(left, "Turn left", #selector(manualLeft))
        configure(right, "Turn right", #selector(manualRight))
        configure(follow, "Follow device", #selector(followDevice))
        configure(pause, "Pause road", #selector(togglePause))
        updateMenuMode(animated: false)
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
        let handoffID = handoff?.id
        let duration = coordinator.transitionDuration
        record("UIKit transition", extra: ["seconds": coordinator.transitionDuration,
               "degrees": atan2(transform.b, transform.a) * 180 / .pi,
               "width": size.width, "height": size.height])
        let id = nextTransitionID
        nextTransitionID += 1
        let delta = atan2(transform.b, transform.a)
        // UIKit supplies the change from the last model orientation. During
        // an interruption, restart from the guide's visible position.
        let destination = nativeTurnGuide.center.x + delta
        let start = transitionsInFlight.isEmpty ? nativeTurnGuide.center.x : presentedNativeAngle
        let remaining = atan2(sin(destination - start), cos(destination - start))
        nativeTurnGuide.layer.removeAllAnimations()
        nativeTurnGuide.center.x = start
        transitionsInFlight.insert(id)
        if !coordinator.animate(alongsideTransition: { [weak self] _ in
            self?.nativeTurnGuide.center.x = start + remaining
            self?.geometryChanged()
        }, completion: { [weak self] context in
            guard let self else { return }
            self.transitionsInFlight.remove(id)
            if !context.isCancelled, let current = self.handoff,
               current.id == handoffID, current.pose.interface == self.native {
                self.transitionDuration = duration
            }
            self.geometryChanged()
            self.record(context.isCancelled ? "UIKit cancelled" : "UIKit completed",
                        extra: ["handoffID": handoffID ?? 0])
        }) {
            transitionsInFlight.remove(id)
            if let current = handoff, current.id == handoffID, current.pose.interface == native {
                transitionDuration = duration
            }
        }
    }

    private func configure(_ button: UIButton, _ text: String, _ action: Selector) {
        button.setTitle(text, for: .normal)
        button.addTarget(self, action: action, for: .touchUpInside)
        menu.addSubview(button)
    }

    @objc private func physicalChanged() {
        if let pose = LabPose(UIDevice.current.orientation),
           allowedOrientations.contains(pose.mask), pose != physicalPose {
            physicalPose = pose
            attemptedPose = nil
            record("device turned")
            if let current = handoff, current.pose != pose {
                handoffSupersessions += 1
                record("handoff superseded")
                handoff = nil
                transitionDuration = nil
                status = "Ready"
                if selectedMode == .nonanimated {
                    // Withdraw the superseded mask while the current scene
                    // relocks. The next request supplies the new target.
                    orientationMask = LabPose.allMatching(native)?.mask ?? .all
                    UIView.performWithoutAnimation {
                        setNeedsUpdateOfPrefersInterfaceOrientationLocked()
                        setNeedsUpdateOfSupportedInterfaceOrientations()
                    }
                } else {
                    setNeedsUpdateOfPrefersInterfaceOrientationLocked()
                }
            }
        }
        updateTarget()
    }
    @objc private func modeChanged(_ sender: UISegmentedControl) {
        let modes = sender === mode ? LabMode.controls : LabMode.handoffs
        guard modes.indices.contains(sender.selectedSegmentIndex) else { return }
        let relativeAngle = atan2(sin(worldAngle), cos(worldAngle))
        selectedMode = modes[sender.selectedSegmentIndex]
        returningToSystem = !followsWorld && abs(relativeAngle) > 0.001
        (sender === mode ? handoffMode : mode).selectedSegmentIndex = UISegmentedControl.noSegment
        manualPose = nil
        handoff = nil
        attemptedPose = nil
        transitionDuration = nil
        status = "Ready"
        orientationMask = .all
        // Start the new mode at the pose that was actually on screen.
        angle = nativeAngle + relativeAngle
        startAngle = angle
        target = angle
        turnProgress = 1
        settledFrameSubmitted = false
        updateMenuMode(animated: true)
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
        pause.setTitle(road.travelPaused ? "Resume road" : "Pause road", for: .normal)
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
            turnProgress = 0
            settledFrameSubmitted = false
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
        guard selectedMode.usesHandoff, worldSettled, transitionsInFlight.isEmpty, let pose = physicalPose,
              pose != attemptedPose, pose.interface != native, native != .unknown else { return }
        transitionDuration = nil
        guard locked else {
            if status != "Needs scene lock · use full screen" {
                status = "Needs scene lock · use full screen"
                record("handoff deferred: scene lock unavailable")
            }
            return
        }
        attemptedPose = pose
        handoffAttempts += 1
        handoff = Handoff(id: handoffAttempts, pose: pose, started: now)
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
            guard let self, self.handoff?.id == current.id else { return }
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
        turnProgress = min(1, turnProgress + dt / Double(speed.value))
        let t = turnProgress
        let ease = t * t * (3 - 2 * t)
        angle = startAngle + (target - startAngle) * ease
        if t == 1 { returningToSystem = false }
        if transitionsInFlight.isEmpty { nativeTurnGuide.center.x = nativeAngle }
        if !road.travelPaused { road.distance += dt * 28 }
        // Let the road and menu submit their final turned frame before UIKit
        // can replace the window's orientation.
        advanceHandoff(at: link.timestamp, worldSettled: t == 1 && settledFrameSubmitted)
        layoutPresentation()
        if diagnosticsDirty || link.timestamp - lastReadout > 0.15 {
            lastReadout = link.timestamp
            refreshReadout()
        }
        road.menuFrame = metalMenuFrame(at: link.timestamp)
        road.didSubmitFrame = false
        road.draw()
        settledFrameSubmitted = t == 1 && road.didSubmitFrame
        if link.timestamp - lastWrite > 1 || lastWrite < 0 {
            lastWrite = link.timestamp
            writeDiagnostics()
        }
    }

    private func layoutPresentation() {
        guard view.bounds.width > 0, view.bounds.height > 0 else { return }
        let sceneSize = geometry?.coordinateSpace.bounds.size ?? view.bounds.size
        if selectedMode == .nonanimated,
           (sceneSize.width > sceneSize.height) != (view.bounds.width > view.bounds.height) {
            // Wait for the scene and root view to agree on the new axes before
            // replacing the locked-world transform with its native equivalent.
            return
        }
        let angle = worldAngle
        let center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        let c = abs(cos(angle)), s = abs(sin(angle))
        // Screen corners transformed into the content axes; continuous through a turn.
        logicalSize = CGSize(width: c * view.bounds.width + s * view.bounds.height,
                             height: s * view.bounds.width + c * view.bounds.height)
        // The square drawable contains both the road and menu. The masked
        // UIKit controls use the same transform for touch and accessibility.
        let side = ceil(hypot(view.bounds.width, view.bounds.height))
        let roadBounds = CGRect(x: 0, y: 0, width: side, height: side)
        if road.bounds != roadBounds { road.bounds = roadBounds }
        road.center = center
        let transform = CGAffineTransform(rotationAngle: angle)
        road.transform = transform
        hud.bounds = roadBounds
        hud.center = center
        hud.transform = transform

        // In handoff modes the road has already turned. Keep the content
        // layout at that angle while UIKit rebases the scene and HUD layers.
        let tilt = followsWorld || returningToSystem ? self.angle : presentedNativeAngle
        let portraitSize = native.isLandscape ? CGSize(width: sceneSize.height, height: sceneSize.width) : sceneSize
        // The rotated bounding box grows at diagonal angles. Interpolating
        // the car's two resting offsets keeps it from following that bulge.
        let sine = sin(tilt)
        let sideways = sine * sine
        let portraitOffset = min(portraitSize.height * 0.12, 150)
        let landscapeOffset = min(portraitSize.width * 0.12, 150)
        road.carOffsetY = portraitOffset + (landscapeOffset - portraitOffset) * sideways
        UIView.performWithoutAnimation { layoutMenu(portraitSize: portraitSize, tilt: tilt) }
    }

    private var presentedNativeAngle: CGFloat {
        guard !transitionsInFlight.isEmpty else { return nativeAngle }
        return nativeTurnGuide.layer.presentation()?.position.x ?? nativeTurnGuide.center.x
    }

    private func layoutMenu(portraitSize: CGSize, tilt: CGFloat) {
        // Reserve the same margin on every edge so UIKit can move the Home
        // indicator without giving the already-turned menu a new destination.
        let insets = view.safeAreaInsets
        if menuSafeMargin == nil, insets != .zero {
            menuSafeMargin = max(insets.top, insets.bottom, insets.left, insets.right) + 10
        }
        let margin = menuSafeMargin ?? 40
        let viewport = CGSize(width: max(1, portraitSize.width - 2 * margin),
                              height: max(1, portraitSize.height - 2 * margin))
        let layout = MenuLayout(viewport: viewport, angle: tilt)
        menuLayout = layout
        menu.bounds = CGRect(origin: .zero, size: layout.size)
        menu.center = CGPoint(x: hud.bounds.midX, y: hud.bounds.midY)
        menu.transform = CGAffineTransform(scaleX: layout.scale, y: layout.scale)
        titleLabel.frame = layout.title
        mode.frame = layout.mode
        handoffMode.frame = layout.handoffMode
        readout.frame = layout.readout
        hint.frame = layout.hint
        hint.alpha = layout.hintOpacity
        hint.accessibilityElementsHidden = layout.hintOpacity < 0.01
        left.frame = layout.left
        right.frame = layout.right
        follow.frame = layout.follow
        pause.frame = layout.pause
        speed.frame = layout.slider
        speedLabel.frame = layout.speedLabel
    }

    private func updateMenuMode(animated: Bool) {
        let text = selectedMode.usesHandoff
            ? "Turn the device. To go Home, use the bottom edge\nfor the orientation shown on the iOS line."
            : "Turn the device to compare with the handoff modes.\nDrag on the road to steer."
        if text != hint.text {
            previousHint = hint.text ?? ""
            hintChangedAt = animated ? CACurrentMediaTime() : 0
            hint.text = text
        }
        if left.isEnabled != worldOnly {
            let now = CACurrentMediaTime()
            manualFadeFrom = manualOpacity(at: now, enabled: left.isEnabled)
            manualFadeStart = animated ? now : 0
            for button in [left, right, follow] { button.isEnabled = worldOnly }
        }
    }

    private func manualOpacity(at now: CFTimeInterval, enabled: Bool) -> CGFloat {
        let progress = CGFloat(min(1, max(0, (now - manualFadeStart) / 0.2)))
        return manualFadeFrom + ((enabled ? 1 : 0) - manualFadeFrom) * progress
    }

    private func metalMenuFrame(at now: CFTimeInterval) -> MetalMenuFrame? {
        guard let layout = menuLayout else { return nil }
        let track = speed.trackRect(forBounds: speed.bounds)
        let thumb = speed.thumbRect(forBounds: speed.bounds, trackRect: track, value: speed.value)
        let opacity = manualOpacity(at: now, enabled: worldOnly)
        let actions = [(left, layout.left, opacity), (right, layout.right, opacity),
                       (follow, layout.follow, opacity), (pause, layout.pause, 1)].map { button, rect, opacity in
            MetalMenuFrame.Action(title: button.title(for: .normal) ?? "", rect: rect,
                                  opacity: opacity, pressed: button.isHighlighted)
        }
        return MetalMenuFrame(
            layout: layout, title: titleLabel.text ?? "", modeTitles: LabMode.controls.map(\.rawValue),
            handoffTitles: LabMode.handoffs.map(\.rawValue), selectedMode: selectedMode.rawValue,
            diagnostics: readout.text ?? "", diagnosticsWarning: followsWorld && !locked && handoff == nil,
            duration: speedLabel.text ?? "", hint: hint.text ?? "", previousHint: previousHint,
            hintBlend: CGFloat(min(1, max(0, (now - hintChangedAt) / 0.2))),
            actions: actions,
            sliderTrack: track.offsetBy(dx: layout.slider.minX, dy: layout.slider.minY),
            sliderThumb: thumb.offsetBy(dx: layout.slider.minX, dy: layout.slider.minY))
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
    }

    private func record(_ event: String, extra: [String: Any] = [:]) {
        var entry: [String: Any] = ["event": event, "time": CACurrentMediaTime(),
            "mode": selectedMode.rawValue, "native": native.rawValue, "locked": locked,
            "pose": physicalPose?.rawValue ?? -1, "relativeDegrees": worldAngle * 180 / .pi,
            "distance": road.distance]
        if let handoff, (extra["handoffID"] as? Int ?? handoff.id) == handoff.id {
            entry["handoffID"] = handoff.id
            entry["handoffElapsed"] = max(0, CACurrentMediaTime() - handoff.started)
        }
        entry.merge(extra) { _, new in new }
        events.append(entry)
        if events.count > 100 { events.removeFirst() }
        diagnosticsDirty = true
    }

    private func diagnosticsString(includeEvents: Bool) -> String {
        let dictionary: [String: Any] = ["locked": locked, "worldOnly": worldOnly,
            "mode": selectedMode.rawValue, "result": status, "backgroundCount": backgroundCount,
            "handoffPending": handoff != nil, "handoffAttempts": handoffAttempts,
            "handoffID": handoff?.id ?? 0, "handoffSupersessions": handoffSupersessions,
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
    var carOffsetY: CGFloat = 0
    fileprivate var menuFrame: MetalMenuFrame?
    var didSubmitFrame = false
    private let commands: MTLCommandQueue?
    private let pipeline: MTLRenderPipelineState?
    private let menuRenderer: MetalMenuRenderer?

    init() {
        let device = MTLCreateSystemDefaultDevice()
        commands = device?.makeCommandQueue()
        let descriptor = MTLRenderPipelineDescriptor()
        let library = device?.makeDefaultLibrary()
        descriptor.vertexFunction = library?.makeFunction(name: "labVertex")
        descriptor.fragmentFunction = library?.makeFunction(name: "labRoad")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipeline = try? device?.makeRenderPipelineState(descriptor: descriptor)
        if let device, let library {
            menuRenderer = MetalMenuRenderer(device: device, library: library)
        } else {
            menuRenderer = nil
        }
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
        var world = SIMD4<Float>(Float(distance), Float(steeringX), Float(carOffsetY), 0)
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&viewport, length: MemoryLayout.size(ofValue: viewport), index: 0)
        encoder.setFragmentBytes(&world, length: MemoryLayout.size(ofValue: world), index: 1)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        if let menuFrame { menuRenderer?.draw(menuFrame, viewport: viewport, encoder: encoder) }
        encoder.endEncoding()
        command.present(drawable)
        command.commit()
        didSubmitFrame = true
    }
}
