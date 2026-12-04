# Provider settings comparison

Status: **not passed**. The acceptance check requires configuring all five providers in both apps. This session inspected available controls without entering credentials or sending requests.

| Observation | Resurf 2.16.0 (144) | Scrollable packaged app |
| --- | --- | --- |
| Choices | Five separate entries: OpenAI, Claude, Gemini, OpenRouter, Ollama. Claude is described as using an Anthropic API key. | Provider menu: OpenAI, Anthropic, Gemini, OpenRouter, Ollama. OpenAI was selected in the observed state; this does not establish a clean-install default. |
| Cloud setup | Each entry has Connect. The OpenAI sheet has an API key field and says Connect sends one test request. Other cloud connection sheets were not inspected. | The OpenAI selection shows Model ID, API key, Save Key and Remove Saved Key. The key field was empty and Save Key disabled. |
| Local setup | Ollama's Connect sheet says it connects to localhost:11434. No connection was attempted. | Source describes a downloaded model and local Ollama on port 11434; this selection was not exercised in this session. |
| Storage | The panel says keys stay in Keychain. | The panel says keys are stored in macOS Keychain. |

No API keys were entered, read, saved, removed or overridden. No provider was configured or tested, and no selection persistence or clean-profile default was verified. The existing [local provider comparison](local-provider.md) documents a separate synthetic Ollama exercise; it does not establish this five-provider acceptance check.

Both task-launched apps were closed. No screen-recording settings were changed.
