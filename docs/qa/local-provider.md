# Local AI provider comparison

A temporary Ollama 0.40.19 server on the same Mac ran the installed smollm2:360m model. Its HTTP listener was restricted to loopback. The fixtures contained synthetic material.

In Resurf 2.16.0 (144), Providers showed Ollama connected. In AI settings, selecting the custom model and confirming Reprocess with the two known library items produced two successful chat completions. The reference displayed “Reprocessing 2 captures”. Its Assistant separately displayed a setup prompt, even though the AI actions model was connected. This check covers AI actions, not Assistant configuration.

In the packaged Scrollable preview, the Assistant searched for the synthetic backup note. Review Request displayed its title, its full one-line excerpt, the question, and the loopback destination. Send to Ollama returned an answer with the note and a source reference. A separate native provider test also received a nonempty answer naming the supplied reference.

Cloud provider credentials, model quality, and independent acceptance of suggested edits remain open.

## Failure and retry

With one known note active, the local Ollama server was stopped. Resurf reported that it was reprocessing one capture. The opened note retained its title and full original text. Scrollable returned “Couldn’t get an answer from Ollama.” Its question stayed in the composer. Once the server restarted, the same note and excerpt appeared in the review sheet. Both retries completed with HTTP 200 on loopback, and Scrollable displayed its answer with the note citation. Resurf showed no explicit per-capture outage message in the observed settings window. Its separate model compatibility check had also surfaced a failed verification against this small model.
