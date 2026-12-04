# iOS Rotation Lab

What happens if an app rotates its own content before iOS rotates the interface? iOS Rotation Lab lets you compare both kinds of rotation on iPhone and iPad. A moving Metal road makes visual jumps easy to spot, and the on-screen readout tells you when the system interface actually turns. Use it to compare the animation, check for a flash, and see which edge the Home gesture follows.

<img src="docs/rotation-lab-iphone.png" alt="iOS Rotation Lab in portrait, showing the two rows of modes, diagnostic readout, duration slider, manual turn buttons, and Pause road button" width="330">

## Get the app running

The app targets **iOS and iPadOS 26 or later**. The project was built and tested with **Xcode 27.2**.

1. Clone this repository or use **Code > Download ZIP** on GitHub.
2. Open [RotationLab.xcodeproj](RotationLab.xcodeproj) on your Mac and select the **RotationLab** scheme.
3. Choose an iPhone or iPad simulator and click **Run**. In Device Hub, use its rotate controls to simulate turning the device.
4. For a physical test, pair your device with the Mac and select it as the run destination. In **Signing & Capabilities**, enable automatic signing, select your team, and replace the example app bundle ID with a unique one for your team. Enable Developer Mode on your device if Xcode requests it. Run the app, then confirm the screen title says **iOS Rotation Lab**. [Apple’s guide to running apps from Xcode](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices)

## Try your first comparison

1. Start upright in portrait. Turn off **Orientation Lock** in Control Center for the initial comparison. On iPad, use the app full screen. The lab’s **LOCKED** readout refers to its own scene orientation, which is separate from the Control Center setting.
2. Select **World only** and wait for **LOCKED**. Turn the device sideways and hold it there until the road settles. The road and controls turn, while the **iOS** orientation and system turn count should stay the same if the lock holds.
3. Return to portrait, select **System**, and turn the device the same way. Watch the normal system rotation and confirm the **iOS** orientation changes to landscape. This gives you a baseline for the other modes.
4. Return to portrait and try **Unlock**, **No animation**, and **Geometry** one at a time. Hold each new pose until the result appears. Try both landscape directions and return to portrait between comparisons. Watch for a brief flash, stretched road, or a second rotation when the system interface switches.
5. On a device with a Home gesture, swipe up from the bottom edge for the orientation shown in the **iOS** readout. After a successful landscape handoff, try the landscape bottom edge. If the road turned but the **iOS** readout stayed in portrait, the system gesture stays on the portrait edge. Reopen the app and check whether **exits** increased.

On iPhone, the lab keeps the last supported pose when you turn the device upside down. On iPad, you can also test upside-down portrait. Hold the device at an angle where it can detect a pose. The lab keeps its last supported pose when the device is flat or face down.

## Watch the rotation

These iPhone simulator clips predate the current menu animation. In the first two, the simulator goes from portrait to landscape and back. Compare the **iOS** readout and the system turn count.

| World only | System |
| --- | --- |
| <img src="docs/rotation-demos/world-only.gif" alt="The road and controls rotate sideways and back while iOS stays in portrait and the system turn count stays at zero" width="235"> | <img src="docs/rotation-demos/system.gif" alt="The entire interface rotates to landscape and back, and the system turn count increases" width="235"> |
| The road and controls turn inside the locked interface. [MP4, 4 seconds](docs/rotation-demos/world-only.mp4) | UIKit rotates the interface and the system turn count increases. [MP4, 5 seconds](docs/rotation-demos/system.mp4) |

**No animation.** In this successful landscape-to-portrait handoff, the road turns first. Then the **iOS** readout changes to portrait and reports **Interface matched**. The capture starts in landscape, so the portrait result appears sideways in the recording. [MP4, 3 seconds](docs/rotation-demos/no-animation.mp4)

<img src="docs/rotation-demos/no-animation.gif" alt="The road turns from landscape toward portrait, then the readout changes to portrait and reports Interface matched" width="280">

## Rotation modes

The two rows at the top form one mode selector. The highlighted option is active. **World only** is selected at launch.

| Mode | What it does | What to watch |
| --- | --- | --- |
| **World only** | Requests a lock on the app’s current interface orientation. When you turn the device, the app rotates the road and controls inside that interface. | **World** changes while **iOS** and the system turn count stay fixed. Try the manual turn buttons for a repeatable preview. |
| **System** | Lets UIKit rotate the interface and the app content together. | Use this as the baseline for the normal system animation and Home gesture. The world has no extra rotation relative to the interface. |
| **Unlock** | Turns the road and controls first, then releases the scene lock and waits for iOS to follow the device on its own. | Check whether the **iOS** orientation catches up. This mode relies on automatic rotation once the lock is released. |
| **No animation** | Turns the road and controls first, then releases the scene lock and updates the app’s supported orientation using UIKit’s nonanimated update mechanism. | **Interface matched** means iOS adopted the new orientation. Check visually for a flash or jump even if UIKit reports **0.000s**. |
| **Geometry** | Turns the road and controls first, then releases the scene lock. Once the lock clears, the app explicitly asks the window scene to adopt the new orientation if iOS hasn’t already done so. | **iOS turned before request** means automatic rotation reached the target first. Otherwise, check whether the request matched or was denied. |

**Unlock**, **No animation**, and **Geometry** are handoff modes. They wait for the road to finish turning, then give iOS about three seconds to adopt the target interface orientation. The lab asks to lock the current interface again when the attempt finishes. If an attempt times out, turn to another supported pose or switch modes to try again. A pose that already matches the interface needs no handoff.

UIKit decides whether the scene can be locked. The scene must fill the screen, be centered, and be unobscured by another scene for UIKit to consider the request. On iPad, maximize the app and clear overlapping windows if the lab says **Needs scene lock · use full screen**. [Apple’s scene orientation lock documentation](https://developer.apple.com/documentation/uikit/uiviewcontroller/prefersinterfaceorientationlocked)

## Road controls

During a turn, the menu controls travel directly between their resting positions. Compact screens keep the four action buttons in one row and fade the hint out in landscape. Selecting **System** during a manual preview eases the road and controls back into alignment with iOS.

| Control | How to use it |
| --- | --- |
| **Turn duration** | Move the slider left for a quicker turn or right for a slower one. It ranges from **0.25 to 1.50 seconds** and starts at **0.90 seconds**. It controls the app’s road-and-controls animation. UIKit supplies its own timing in **System** mode and during a system handoff. |
| **Turn left** and **Turn right** | Step through supported poses in either direction without moving the device. These buttons are available in **World only**. The preview stays on the chosen pose until you press a turn button again, tap **Follow device**, or change modes. |
| **Follow device** | Leaves manual preview and uses the device’s position again. Available in **World only**. |
| **Pause road** and **Resume road** | Stop or resume the moving scenery and distance counter. The orientation experiment and controls keep working while the road is paused. |
| **Drag on the road** | Move the yellow car side to side. Try it in portrait and landscape to see how touch follows the rotated road. |

## Read the results

| Readout | What it means |
| --- | --- |
| **iOS** | The app window’s current system orientation. **unknown** means iOS has yet to report it. Use this field to identify the system’s bottom edge even when the road is turned differently. |
| **LOCKED / UNLOCKED** | Whether iOS currently grants the requested scene lock. **UNLOCKED** is expected during a handoff and in **System** mode. |
| **turns** | The number of system interface orientation changes since the app session started. Turning the road alone leaves this count unchanged. |
| **UIKit …s** | The transition duration UIKit reported for the handoff, when available. Use a screen recording to check individual frames for visual artifacts. |
| **World …°** | The road’s angle relative to the system interface. When the interface catches up to the road, this angle returns to **0°**. |
| **… m** | The demo’s simulated travel distance. It increases while the road is running. |
| **exits** | How many times the app entered the background in this session. Reopen the lab after a Home swipe to check whether the count increased. |

The second line can also show one of these results.

| Status | What it means |
| --- | --- |
| **Ready** | The selected mode is ready for a turn. |
| **Manual preview** | The road is following a turn button’s chosen pose. |
| **Waiting for iOS** | The road has settled, and the lab is waiting for the system interface to catch up. |
| **Interface matched** | The system interface reached the requested orientation. |
| **iOS turned before request** | In **Geometry**, iOS reached the target while the lab was waiting for the lock to clear. |
| **Interface did not match** | The handoff ended before the interface reached the target. Check the **iOS** line before testing the Home gesture. |
| **Geometry request denied** | UIKit declined the explicit request, and the interface did not reach the target in time. |
| **Needs scene lock · use full screen** | The lab skipped the handoff because the app’s scene lock was unavailable. |

## For developers

Metal draws the road, scenery, and menu into one square drawable. UIKit handles the window, orientation changes, touch input, and accessibility. The native controls share the menu's geometry, and text masks are rasterized when their strings change. The drawable keeps its dimensions across a portrait-to-landscape swap. [Metal shaders](App/Road.metal) · [Menu renderer](App/MetalMenu.swift) · [UIKit controller](App/RotationLab.swift)

The app saves recent orientation, lock, handoff, and background events to `Documents/rotation-lab.json` inside its app container. Use **Product > Test** in Xcode to run the XCTest suite. Set up signing for the **RotationLabTests** target as well when testing on a physical device. The landscape Home-swipe test compares against **System** and reports a skip if the synthesized swipe fails in both modes. Use a physical device for the final gesture and screen-recording checks. [UI tests](Tests/RotationLabTests.swift)

The Xcode project and asset catalog are included. Run `python3 make_project.py` from the repository root to regenerate the project and shared scheme. [UIKit’s nonanimated orientation update](https://developer.apple.com/documentation/uikit/uiviewcontroller/setneedsupdateofsupportedinterfaceorientations%28%29) · [UIKit’s geometry update request](https://developer.apple.com/documentation/uikit/uiwindowscene/requestgeometryupdate%28_%3Aerrorhandler%3A%29)
