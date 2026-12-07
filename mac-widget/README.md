# Capture Highlights widget

Capture Highlights shows saved references in WidgetKit. Enable **Share captures with Capture Highlights** in General settings. To include image thumbnails, enable the separate cover setting. The widget reads a snapshot written by the app and does not open the library database.

A signed deployment can set the same `ScrollableWidgetGroup` Info.plist value and corresponding App Group entitlement on both targets. Sign both targets with authorization for that group. The app and widget prefer the configured container when macOS returns it. The ad-hoc build uses a single-file read-only entitlement for the widget's snapshot.
