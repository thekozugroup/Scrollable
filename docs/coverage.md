# macOS coverage

The supplied reference is Resurf 2.16.0 (144). This ledger groups the publisher's guides into test areas. The scope of a passing check is the behavior named in that row. Unchecked behavior remains part of the parity goal. For the measured UI sequence, see [native QA](qa/native.md). For the reference protocol, see [agent QA](agent-qa.md).

| Area | Implemented and checked | Remaining comparison |
| --- | --- | --- |
| First launch | Measured the source welcome window and walked six screens. Built an independent onboarding flow and opened a new local library. | Compare every final-build step at matching dimensions. The two products have different branding and commercial terms. |
| Library navigation | Opened Library, Starred, a space, and the inspector. Verified counts after creating a note. | Remaining shortcuts, persisted layouts, focus order, command palette, and precise window geometry. |
| Capture | Saved notes and quotes in the native app. Tested file ingestion, image OCR, and PDF text extraction. Browser actions open editable capture drafts. | Original quick-capture widget, paste hint, browser extension installation and special handling for social posts, receipts, and multiple media items. |
| Menu bar and voice | Implemented capture/search hotkeys, screenshot selection, file picker, color sampler, and microphone recording. | Physical microphone, screen capture, permission-denial flows, transcription accuracy, and shortcut collisions across apps. |
| Organization | Store tests cover ordered memberships in multiple spaces, area assignment, tags, stars, triage, later dates, trash and restore. Native space creation and assignment passed. | Bulk manipulation, stack UI, author metadata, reminders, and destructive-action recovery need independent reference checks. |
| Library presentation | Measured reference Grid, Masonry, Justified and List controls. Fixed and exercised empty masonry layout. | Match nonempty grid spacing, scroll positions, search filters and all four layouts at multiple widths. |
| Retrieval | Tested prefix full-text search, space/tag/preference filters, stable pages, and a 12,000-item fixture. Implemented opt-in local meaning search and Vision image similarity. | Compare rank ordering with the original, audio/video indexing and model availability across macOS versions. |
| Readers | Native note/quote, image, PDF, audio and video readers. Verified note open, offline HTML capture, annotation persistence, PDF anchors and preservation of source file bytes. | Long documents, multi-page highlights, dynamic websites and live media behavior against build 144. |
| AI | Built provider configuration, Keychain storage and source review. Request and response fixtures passed for OpenAI, Anthropic, Gemini, OpenRouter and Ollama. | Live provider credentials, model-specific behavior, automatic suggestions, and latency. |
| Agents | A separate MCP process recovered the body, tags, space and preference created in the native app. Tested live write permission revocation. | Exact tool and response parity is tracked in the protocol-specific report. |
| Transfer and backup | Tested local backup, CSV preview/import/export, duplicate detection, relative asset validation, and preservation of attachments and preferences. | Resurf 1.0 migration, hosted assets, scheduled backup and restore UX, portable vault compatibility. |
| Sync | Shared-folder replicas are under separate two-vault tests. | Actual iCloud propagation across two Macs, offline delivery order, and account/identity changes. |
| Platform and distribution | Native app and helper can be locally signed. Local packaging is separate from developer distribution signing. | Developer ID/notarization, a WidgetKit extension, native Share extension, built-in updater and license-management workflows. The iPhone and iPad apps are outside this macOS build. |

The [publisher's guides](https://resurf.so/guides) cover capture, organization, readers, retrieval, providers, agents, transfer and licensing. Current guides may differ from build 144. Scrollable's positive and negative preferences are an additional requirement of this project.
