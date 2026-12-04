# Public EmbeddingGemma 2 replay

On December 4, 2026, an Apple M5 Max with 64 GiB memory and macOS 27.2 ran the six exact synthetic bodies from `tests/fixtures/semantic-corpus-build144-native.json`. Each body SHA-256 was checked against the fixture; no body was trimmed or given a derived title. Queries were the six strings in `semantic-corpus.json`.

The public ungated [LiteRT community 440M text-and-vision package](https://huggingface.co/litert-community/embeddinggemma-2-text-vision-440m-litert-lm) was revision `538e6574db281b4fe17993a3212f10c73bd678c6`, 387,710,976 bytes, SHA-256 `92dcbea108899e5d6e30d919b0744f90d9967e80c67a4ab5503ac16d54f62eb0`. Its 440M and 388 MB specifications match the reference UI label; they do not establish identical weights or runtime. The published model card describes int4 QAT text and int8 QAT vision.

Google's [LiteRT-LM v0.20.1](https://github.com/google-ai-edge/LiteRT-LM/releases/tag/v0.20.1) macOS arm64 executable archive matched SHA-256 `89ac19ebb747cfc17f3de8ead4a6063003be71ff8e4e63df72f8ab0aa4c5cd33`, but its generation runner rejected the embedding-only model with `LlmMetadata not found`. The same release's macOS C API archive matched SHA-256 `218b155de9ec297c208033d53644250f535daba7f2338e7830eac4f7c8315095`. Its embedding engine ran on CPU with two threads, text only, L2 normalization and default 768 dimensions; the cache was task-local. No packages were installed.

The [Google model card](https://huggingface.co/google/embeddinggemma-2) recommends query prefix `task: search result | query: ` and document prefix `title: none | text: `. Those prefixes were used, with the exact stored body appended. The [LiteRT guide](https://developers.google.com/edge/litert-lm/embedding_models) gives a different pair; a [tracked documentation issue](https://github.com/google-ai-edge/LiteRT-LM/issues/3929) notes the conflict. Results are specific to the model-card pair, not a claim about the reference's preprocessing.

| Query | Highest raw cosine (record) | Scores ≥ 0.75 | Build 144 observed results |
| --- | --- | --- | --- |
| ocean | 0.689574 (Harbor crossing) | None | None |
| bicycle | 0.712745 (Careful repair) | None | Careful repair |
| sea | 0.710552 (Harbor crossing) | None | None |
| bike | 0.712530 (Careful repair) | None | None |
| woodland | 0.710225 (Forest paths) | None | Forest paths |
| volcano | 0.637200 (Harbor crossing) | None | None |

The 0.75 column is a direct cosine cutoff applied by this experiment. It is not known whether the reference slider represents the same score or whether its lexical and indexing pipeline changes the observed results. Thus four of six empty/nonempty outcomes match, but the bicycle and woodland results do not. This is not a parity pass.

Single un-warmed observations: engine creation 0.439 s; each of six document embeddings 0.029–0.036 s; each query 0.029 s. `/usr/bin/time -l` reported 1.64 s total, maximum resident set 831,356,928 bytes and peak memory footprint 412,206,520 bytes for the Python process including the runtime and model. These are not controlled benchmarks and include memory mapping and process overhead; no GPU or image inference was exercised.

## Both Build 144 corpora

The same pinned runtime and model embedded both six-note corpora after checking all twelve Markdown hashes. The probe tried the model-card and LiteRT guide prefixes plus unprefixed text, each with whole notes, trimmed notes, and trimmed paragraphs. It took the largest paragraph score per capture and added the verified lexical hits. At cutoff 0.75 the strongest settings for each corpus were:

| Input and prefixes | Truncated corpus | Complete corpus |
| --- | ---: | ---: |
| Model card, whole notes | 5/6 | 8/11 |
| Model card, paragraphs | 5/6 | 11/11 |
| LiteRT guide, whole notes | 4/6 | 10/11 |
| No prefix, whole notes | 4/6 | 10/11 |

The model-card paragraph probe scored Careful repair at 0.755872 on the truncated note and 0.750756 on the complete note for `bike`. No common cutoff could exclude only the higher of those scores. Benchmarked configurations used text only. The solution retains the shipped ranker.
