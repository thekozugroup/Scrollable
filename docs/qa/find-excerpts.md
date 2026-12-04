# MCP Find lexical excerpts

The Build 144 helper ran through stdio with an explicit disposable vault. Scrollable used an independent vault seeded with the same 15 synthetic notes, titles, descriptions, tags, URLs, and source apps. The projector compared every result's rank, match mode, match field, and excerpt in brief, summary, and context. Test queries included repeated and quoted terms, prefixes, mixed case, punctuation, accented words, empty queries, missing terms, fields that shared a match, and a late match within a long note. The compared result fields exclude IDs, app-specific fields, and the full response envelope.

| Projection | Preview 72 | Preview 73 |
| --- | ---: | ---: |
| Rank, match mode, match field, and excerpt | 15/84 | 84/84 |
| Reported terms | 78/84 | 84/84 |
| Total matches | 84/84 | 84/84 |
| Alternatives object | 84/84 | 84/84 |

Tags and URLs can identify a field when terms span more than one field. Descriptions and saved notes contribute content. Source app matches can appear as metadata. Search excerpts can include the description, readable Markdown, and bounded text before and after a late match. Brief browsing without a query shows a compact description or body excerpt. Scrollable uses a Rust Markdown parser for excerpts.

The reference returned an empty alternatives object in every tested case. These tests did not exercise enabled semantic alternatives, every field discriminator, or native source provenance. Scrollable reports its own supported search field list.
