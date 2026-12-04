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

## Build 144 native promotion

Starting from 0 active captures, 14 synthetic Trash entries, and no Spaces, two short test notes were saved through the native Note editor. Selecting both with Command-A exposed **Create stack** under **Actions for 2 selected captures**. It immediately created an **Untitled stack** containing both notes, without a naming sheet.

The stack context menu exposed **Rename stack**, **Add to space**, **Promote to space**, **Delete stack (keep items)**, and **Delete stack & items**. **Promote to space** immediately created **New space** and showed “Promoted to space New space.” There was no naming sheet. The stack disappeared from Library and its captures appeared as individual items. Opening **New space** showed both captures and **Sort. Newest first**. Named-stack promotion was not tested.

Only the two newly created captures were moved to recoverable Trash. The empty **New space** deletion prompt said captures would stay in the Library. The prompt was canceled, leaving the empty test Space.

### Named promotion and duplicate default name

In a follow-up build 144 run, **Rename stack** opened an inline **Stack name…** field with **Cancel** and **Save**. Return saved **QA Garnet Opal Stack 144**. **Promote to space** immediately created a Space with that exact name and both captures. Library still had two individual items and the stack disappeared.

Regrouping those same two captures and promoting the unnamed stack while the first empty **New space** still existed created a **second Space also named New space**. The sidebar simultaneously showed the original empty Space, the named Space with two captures, and the new duplicate with two captures. The Library total stayed at two. This preserved membership in the named Space.

The two follow-up notes moved to recoverable Trash. All three empty task-created Spaces, including the original from the prior run, were removed through native confirmation. Final UI showed **No spaces yet**, Library **0 items**, and Trash **18**.

### Signed Preview 13 duplicate Space navigation

In the signed build 13 app, Library **Create Stack** grouped two synthetic notes without a name. Clearing the bulk selection exposed **Promote to Space** on the tile context menu. Promotion navigated directly to **New space** and showed both notes. Regrouping the same notes from Library and promoting again created a second **New space** with a different identity. The sidebar displayed identity-qualified labels to distinguish the duplicates. Clicking each row selected it independently and displayed both notes and a count of two. The vault still contained two capture rows.
