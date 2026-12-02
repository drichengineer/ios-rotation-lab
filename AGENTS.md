# Rotation Lab development

- Use `RotationLab.xcodeproj` and the shared `RotationLab` scheme. The app targets iOS and iPadOS 26 or later. Configure device signing locally.
- Use Metal for the moving road and UIKit for scene orientation, controls and accessibility. Keep the drawable stable through a portrait-to-landscape handoff.
- Change `make_project.py` alongside generated project settings so the checked-in project can be regenerated.
- Run a focused UI test on the affected device family for orientation changes. Report UIKit's animation duration separately from any observed frame artifacts. The landscape Home-swipe control can be inconclusive.
