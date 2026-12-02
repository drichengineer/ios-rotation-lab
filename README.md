# iOS Rotation Lab

iOS Rotation Lab is a UIKit and Metal experiment for comparing how iPhone and iPad apps handle orientation changes. It requires iOS or iPadOS 26 or later. Open the app with **iOS Rotation Lab 1.2** at the top. Use full screen on iPad and turn off Orientation Lock in Control Center for the initial comparison. The in-app **LOCKED** readout reports the scene lock requested by the lab.

## Compare the five modes

| Mode | What it tests |
| --- | --- |
| **World only** | Turns the world and controls while iOS keeps its current orientation. The Home swipe stays on the edge reported by iOS. |
| **System** | Lets UIKit handle the entire turn. Use this to see the normal corner animation and verify where the Home swipe works. |
| **Unlock** | Turns the world first, releases the scene lock, and gives iOS time to follow the physical device. |
| **No animation** | Turns the world first, then releases the scene lock and changes the app's supported orientation inside `UIView.performWithoutAnimation`. |
| **Geometry** | Turns the world first, releases the scene lock, then explicitly requests the new scene orientation. The readout says **iOS turned before request** if automatic rotation reaches it first. |

For each mode, start in portrait and turn to both landscapes, returning to portrait between turns. In the three handoff modes the road takes about 0.9 seconds to turn by default. Watch for a black flash, a second spin or a jump as the iOS orientation changes. When the readout settles, swipe up from the bottom edge as you are now holding the device. Reopen the lab to try the next direction or mode. The **exits** counter increments when the app enters the background. On iPhone models with a physical Home button, use a Face ID iPhone to test the Home swipe.

On iPhone, rotating into upside-down portrait holds the last supported pose. On iPad, upside-down portrait remains available. iOS Rotation Lab 1.2 holds the Metal drawable at the same size through a quarter turn and updates the road and controls together so UIKit can reuse the previous frame during the orientation switch.

The readout shows the effective iOS orientation, lock state, UIKit's reported duration when available, and distance traveled. The UIKit time is omitted when no transition duration was reported for the current handoff. `Documents/rotation-lab.json` in the lab's app container retains recent scene and background events. The road remains active through turns. **Turn left / Turn right** and **Follow device** preview the original World Only mode. Use the slider to compare different turn durations.

The handoff tests use Apple's [scene orientation lock](https://developer.apple.com/documentation/uikit/uiviewcontroller/prefersinterfaceorientationlocked), [nonanimated supported-orientation update](https://developer.apple.com/documentation/uikit/uiviewcontroller/setneedsupdateofsupportedinterfaceorientations%28%29), and [scene geometry request](https://developer.apple.com/documentation/uikit/uiwindowscene/requestgeometryupdate%28_%3Aerrorhandler%3A%29). iOS decides whether to grant the lock or geometry request. Repeat with Control Center Orientation Lock enabled after the initial comparison if you want to check that condition separately.

## Build and run

Open [RotationLab.xcodeproj](RotationLab.xcodeproj) in Xcode 27.2 or later, select the **RotationLab** scheme, and run it on an iPhone or iPad simulator. The app uses only Apple frameworks.

To run on a physical device, choose your own team under **Signing & Capabilities** and replace the example bundle IDs with identifiers assigned to your team. Configure the **RotationLabTests** target as well if you want to run UI tests on the device.

Use **Product > Test** to run the XCTest suite. The landscape Home-swipe test uses System mode as a control and reports a skip when the synthesized gesture fails in both modes. To check for brief visual artifacts, record a rotation and step through the transition frame by frame.

The Xcode project and asset catalog are included. Use `python3 make_project.py` to regenerate the project and shared scheme from the repository root.
