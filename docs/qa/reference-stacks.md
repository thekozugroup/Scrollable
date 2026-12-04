# Reference specification: stacks

Target: Resurf 2.16.0 build 144. Evidence below is the publisher's [Stacks and posts guide](https://resurf.so/guides/stacks), updated October 17, 2026, consulted December 3, 2026. The guide is current documentation, not a measured build 144 result; its behavior may differ from that build. Existing candidate tests in [library organization](library-organization.md) do not establish original behavior. This pass did not use the GUI, inspect binaries, or run new reference tests.

| Input and action on Mac | Published observable result |
| --- | --- |
| Select two or more captures and choose Create stack from the context menu, or drag one card onto another until Create stack appears and release. | A stack groups at least two captures as one tile; a name is optional. |
| Open a stack and drag or paste another capture into it. | The new capture joins at the end. Captures cannot be reordered within the stack. |
| Remove a member from a two-capture stack. | The stack disappears when fewer than two members remain; its captures remain available. |
| View the same stack in unfiltered Library or a space, then in Inbox, Starred, or a search/filter. | The first views show the stack; Inbox, Starred, and search or filtered views show individual captures. |
| Choose Delete stack (keep items). | The stack is removed and captures remain. Delete stack & items instead asks for confirmation and sends captures to Trash. |

## Minimal test oracle

Using three synthetic captures, create a two-item stack, add the third and check that it appears last. Check the collapsed Library tile and individual results after a search. Remove two members and verify that the stack disappears and all three captures still exist. Separately create a stack and use Delete stack (keep items), verifying both captures remain. These are assertions derived from the guide, not measured build 144 assertions.

## Unknowns

Build 144 has not been measured for these actions, initial member order, multi-space membership, selection behavior on collapsed stacks, persistence across restart, undo, confirmation text, or interaction with Trash. The guide does not resolve those details. Post-derived stacks and automatic media grouping are outside this oracle. A dedicated GUI lease and synthetic vault would be needed for version-specific confirmation.

## Distribution boundary

The publisher's [terms](https://resurf.so/terms), last updated February 2026, permit licensed use on controlled devices and archival software backups; they prohibit reverse engineering, decompilation, disassembly, and sharing a license key. They do not expressly grant redistribution of the app bundle. No binary analysis or redistribution was performed for this report.
