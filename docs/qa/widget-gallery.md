# WidgetKit gallery check

## Preview 20

PluginKit reported the Scrollable and Resurf widget extensions. Finder exposed the desktop but returned `noWindowsAvailable` when asked to Control-click the wallpaper from its screenshot. The Notification Center target timed out. Gallery search, timeline and link opening remain open. Widget and Sharing settings stayed unchanged. [Apple widget gallery instructions](https://support.apple.com/guide/mac-help/add-and-customize-widgets-mchl52be5da5/mac)

## Earlier previews

On macOS 27.2, PluginKit listed the Resurf 2.16.0 widget from the mounted app and the Scrollable Preview 14 widget from the earlier candidate copy. Registering the embedded widget in the retained Preview 14 bundle produced a second Scrollable registration at the expected path. The task removed that registration and confirmed both pre-existing entries remained.

The normal gallery could not be opened through the available native controls. The Finder desktop was visible, but its desktop container rejected an accessibility right-click, and the coordinate action returned `noWindowsAvailable`. Finder’s desktop Edit and View menus had no widget command. The Notification Center and Control Center targets timed out. This check therefore established registration only. Gallery search, preview rendering, live timeline population and deep-link opening remain unverified for both apps.

No widget was added, no snapshot sharing was enabled, and no personal vault or Share setting was used. Finder’s menu was dismissed. The closed synthetic PDF from the previous Share check remained mapped by the pre-existing Preview process, so the task retained that scratch directory.

## Preview 18

PluginKit listed the widget from the verified local Preview 18 bundle and the installed build 144 widget. The accessible Notification Center view did not expose **Edit Widgets**. Follow-up requests to Notification Center and Control Center timed out. Finder exposed the Desktop, but the accessibility right-click returned `AXError.illegalArgument` and the View menu offered no widget action. The gallery, active timeline, and deep link remain unverified. The test changed no widget or macOS setting and opened no vault. [Apple widget gallery instructions](https://support.apple.com/en-ie/guide/mac-help/mchl52be5da5/27/mac/27)

## Preview 24 follow-up

Finder exposed the desktop after F11. The wallpaper was visible, but a coordinate right-click still returned `noWindowsAvailable`. Direct access to the Notification Center process timed out. No widget was added, and the gallery, timeline and deep link remain open.

## Preview 44 simulator comparison

Apple's WidgetKit Simulator listed both apps. For Build 144, choosing **Medium** loaded a 17 KB timeline with 12 entries for the retained synthetic link fixture. The initial reload used Small and failed with `CHSErrorDomain` code 1100 because that family was unsupported. Calendar provided a chooser control with four named widget types.

Scrollable Preview 44 appeared in the chooser, but its detail row was blank and **Open** stayed disabled. macOS launched the registered extension to query its descriptor, then reported an interrupted connection and code 4099. AMFI also recorded code −423 for its ad-hoc signature. This comparison leaves the Scrollable timeline and deep link open. No desktop widget was added or preference changed. [Apple WidgetKit debugging guide](https://developer.apple.com/documentation/widgetkit/debugging-widgets)

## Descriptor and timeline review

The bundle declares the WidgetKit extension point and embeds the executable declared by its plist. The provider builds preview and timeline entries when the snapshot is missing, so snapshot access alone would not explain the descriptor failure. The host and widget use the same widget kind and fallback path. The source plists passed lint. A properly signed host and extension are still needed to distinguish a signing failure from a WidgetKit runtime failure.
