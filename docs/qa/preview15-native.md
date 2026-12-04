# Preview 15 native Library search and export

The final build 15 app passed deep, strict signature verification. A disposable app copy ran with a task vault and separate preferences home. Its bundled Store RPC seeded the six [recovered build 144 notes](../../tests/fixtures/semantic-corpus-build144-native.json). The blank-title save produced no capture. Numeric titles 1–6 avoided adding words to the queries. A read-only database check matched all six stored bodies byte for byte.

In **Settings → Experiments**, **Search by meaning** was on and **Use in library search** was initially off. Turning the second switch on and using the ordinary Library search field produced these results:

| Query | Matching captures in displayed order |
| --- | --- |
| woodland | 3, Forest paths |
| bike | 6, Careful repair; 5, Railway commute |
| volcano | None |

The known build 144 difference for `bike` remained visible. Turning **Use in library search** off removed both `bike` hits. The literal query `bicycle` still returned capture 6, confirming ordinary search remained available.

After the search checks, the fixture added a stored highlight via Store RPC to capture 6. Opening its context menu and choosing **Send to Agent… → Copy as Markdown** produced the capture link, note body, and a **Highlight** block with the quote **fixes a bicycle**, UTF-16 offset 37 and length 15. This checks export of an existing annotation. No recipient opened. A native pasteboard fixture kept the previous representations in memory and restored them after reading the synthetic Markdown.
