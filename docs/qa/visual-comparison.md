# Native visual comparison

## Evidence and limits

Compared window-scoped screenshots of Resurf 2.16.0 build 144 and Scrollable, both showing an empty Starred view. The reference window is 2560 × 1600 pixels (1280 × 800 points at 2×); Scrollable is 1640 × 1224 pixels (820 × 612 points at 2×). Measurements below are approximate screenshot coordinates in points, not pixel-match targets. Window sizes, sidebar contents, and library counts differ. Neither image establishes behavior during resizing or interaction. The reference screenshots remain outside the repository.

The prior native QA documented an empty Library at 1280 × 800 points with a 220-point sidebar and an Add capture action. The paired screenshots here show empty Starred, not empty Library, so they do not verify that Library state. The Scrollable inspector screenshot is a populated, selected-note state; there is no matching reference inspector capture.

## Findings

1. **Toolbar structure:** The reference has one approximately 52-point-high top bar, with back/forward at its left, the current view centered, and grouped controls at the right. Scrollable has a 52-point app-title row plus a roughly 38-point view toolbar, so its content starts around y=90 rather than y=52. Compare at equal window sizes before changing control spacing; the extra row itself is visible regardless of width.
2. **Sidebar geometry and selection:** Sidebar boundaries are approximately x=224 in the reference and x=220 in Scrollable, a 4-point difference. The reference selection is neutral gray, about 36 points tall, with a filled bookmark-shaped icon; Scrollable uses a pale blue, approximately 30-point row with an outlined star. The five primary destinations appear in the same order. Match the selection treatment and icon language only if that visual direction is intended; these are observations, not interaction tests.
3. **Empty-state clarity:** The reference uses a view-specific heading and a secondary sentence explaining how to populate Starred; Scrollable uses a generic heading and no supporting line. Both place an icon above the heading. Add a concise Starred-specific explanation and check its spacing against a same-sized capture. Their different icon shapes and stroke weights are visible, but should not be treated as a request to copy assets.
4. **Canvas and typography:** The reference content surface is light gray, while Scrollable's is white. The reference view title is medium gray and less prominent; Scrollable's title is darker and bolder. Sidebar labels in Scrollable appear darker, while the reference mutes unselected destinations. Confirm colors and type hierarchy with matching appearance settings and window dimensions before tuning exact values.
5. **Controls:** The reference groups top controls in rounded outlined capsules and places compact icon-only sort/display controls at the bottom center. Scrollable uses ungrouped toolbar icons and a larger labeled bottom pill; its shuffle control is also uncontained. The reference has a separate lightning control visible at top right; Scrollable does not show an equivalent in this state. Verify intended control availability and grouping, not merely icon shape. Both views show a count beside the title.
6. **Inspector:** Scrollable's existing selected-note screenshot shows a large preview, title, actions, preference icons and metadata in a right pane. At the bottom of that 1440 × 1074 image, content continues beyond the visible edge; the screenshot alone does not establish whether it can be scrolled. Request a matching reference selection before drawing conclusions about inspector geometry, typography or missing controls.

## Captures needed from the parent

- Capture both apps at the same 1280 × 800-point window size, 2× scale and appearance, in empty Starred with inspector closed. Record build and zoom settings. This separates responsive effects from actual geometry differences.
- Capture both empty Library views under the same conditions, with no selection and the same inspector visibility, to check the documented empty-library action and layout.
- Capture both with a comparable synthetic note selected, inspector open, matching window dimensions and comparable space/tag state. Include the complete inspector at the top and a second capture after scrolling to the bottom if necessary.
- Capture the Display popover in each app from the same library state if comparing layout options and control spacing.

The publisher's [Mac navigation guide](https://resurf.so/guides/mac-navigation) describes the three-pane structure and sidebar destinations; its [layout guide](https://resurf.so/guides/layouts) describes the bottom Display control. These current public guides are supplementary and are not evidence of build-144 pixel geometry.
