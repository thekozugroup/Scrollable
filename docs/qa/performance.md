# Paired performance checkpoints

## CLI baseline on December 4, 2026

Development Mac with Apple silicon and macOS 27.2. Resurf 2.16.0 build 144 and Scrollable Preview 58 each used a disposable local vault containing one identical synthetic note and one identical text attachment. Each row ran 5 warm-ups and 30 measured fresh CLI processes per helper. The harness alternated which helper ran first and timed subprocess launch, output capture and Python JSON parsing. Each operation returned the expected item count during warm-up. Times are milliseconds. The 95th percentile uses the 29th ordered sample out of 30.

| Workflow | Build 144 median | Build 144 p95 | Scrollable median | Scrollable p95 |
| --- | ---: | ---: | ---: | ---: |
| Word search, two matching captures | 17.79 | 19.38 | 6.27 | 7.01 |
| Get one note with content | 14.56 | 16.40 | 5.96 | 6.69 |
| List a page of two captures | 12.69 | 13.89 | 5.95 | 6.81 |

These measurements include process startup and the products’ different result envelopes. They cover a warm-filesystem, two-item CLI workload. Large-vault timings, native interaction latency, and sustained MCP latency need separate paired fixtures.

## Persistent MCP baseline on December 4, 2026

Same Mac, builds, vaults, inputs and warm-up/sample counts as above. Each helper stayed running over stdio. Timings span JSON-RPC request serialization, tool execution and parsing of the two-hit response. Resurf used `words_only: true`. Scrollable used its standard lexical Find tool.

| Workflow | Build 144 median | Build 144 p95 | Scrollable median | Scrollable p95 |
| --- | ---: | ---: | ---: | ---: |
| MCP Find, two matching captures | 3.38 | 3.77 | 0.30 | 0.38 |

One initialization measured 50.82 ms for the reference and 5.00 ms for Scrollable. Startup needs repeated samples before a stable comparison.
