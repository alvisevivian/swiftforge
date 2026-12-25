# ForgeBench

ForgeBench compares a local model on identical Swift fixtures in four configurations.

| Mode | Additional evidence available |
| --- | --- |
| `baseline` | Task prompt and bundled Swift sources |
| `skills` | Same prompt and one task-specific Forge Skill |
| `mcp` | Same prompt and a read-only selection of real Forge MCP tools |
| `full` | Task-specific skill and the same Forge MCP tool set |

Each mode has the same task, labels, generation temperature, output budget, and per-request timeout. Tool-enabled modes have an additional bounded tool loop. The evaluator is independent of the model. The runner records accepted tool calls, available tokens from the provider, wall time and exact-label correctness. Patch tasks separately record syntax/type-check results, fixture-specific code criteria and solution counts. Patch criteria are intentionally narrow and do not establish production runtime correctness.

## Run locally

```bash
swiftforge benchmark discover
swiftforge benchmark run --model qwen3.5:9b-q4_K_M \
  --task accessible-toolbar --reasoning none --timeout 65 --output experiment.json
swiftforge benchmark compare experiment.json
```

The runner uses Python 3 and localhost-only HTTP, bypasses proxy settings and rejects redirects. It checks that the chosen model already appears in the endpoint's model list. It sends only the bundled task and fixture sources. Use `--endpoint` for another loopback OpenAI-compatible provider. Ollama reasoning settings are optional and applied equally to all modes. Model-dependent tool support and unavailable token usage are reported in the results.

The eight tasks cover SwiftUI, accessibility, architecture, concurrency, pagination, platform compatibility, navigation migration and project orientation. Repeat `--task` to select a subset. Without task options, the accessibility smoke runs. The runner rotates the starting mode across tasks and repetitions. A single trial per group is insufficient to draw general performance conclusions. Provider warm-up and prompt-cache effects can affect timings.

## Measured local smoke

Model: `qwen3.5:9b-q4_K_M`, Apple Silicon, Ollama over loopback, one trial per mode, reasoning effort `none`.

| Mode | Correct | False positives | MCP calls | Prompt / completion tokens | Time |
| --- | ---: | ---: | ---: | ---: | ---: |
| Baseline | 0/1 | 1 | 0 | 251 / 8 | 0.87 s |
| Skills | 0/1 | 1 | 0 | 453 / 26 | 2.12 s |
| MCP | 1/1 | 0 | 1 | 2,044 / 29 | 8.97 s |
| Full | 1/1 | 0 | 2 | 3,109 / 40 | 9.40 s |

This classification task had no patch or compile step. See [the complete run](Results/local-smoke.json) for raw answers, measurements and settings.

[Ollama OpenAI compatibility](https://docs.ollama.com/api/openai-compatibility)

## Eight-task local suite

The same model ran all eight tasks once per mode, with reasoning effort `none` and a 45-second per-request timeout. The experiment used the [original fixture and skill revision](https://github.com/alvisevivian/swiftforge/tree/2dcc62d). The table shows sums from the [32 measured trials](Results/local-suite.json). Compilation was applicable to three tasks per mode.

| Mode | Passed | Patches type-checked | Patches met criteria | False positives counted | Invalid outputs | MCP calls | Prompt / completion tokens | Inference + tool time |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Baseline | 5/8 | 1/3 | 1/3 | 4 | 0 | 0 | 1,736 / 473 | 46.64 s |
| Skills | 5/8 | 1/3 | 1/3 | 3 | 0 | 0 | 3,336 / 380 | 46.94 s |
| MCP | 5/8 | 1/3 | 0/3 | 3 | 0 | 8 | 15,215 / 831 | 93.25 s |
| Full | 5/8 | 1/3 | 1/3 | 1 | 1 | 13 | 22,917 / 957 | 121.41 s |

Invalid output counts as a failed task and is excluded from false-positive counting. Every mode passed five tasks. The tool-enabled modes consumed more tokens and elapsed time in this run. More repetitions and models are needed for conclusions beyond these fixtures.

## v0.2.0 matched replay

The replay used the same eight fixtures, task prompts, labels, patch criteria, four configurations, Qwen 3.5 9B model, output budget, reasoning setting and request timeout. The updated skill text and MCP evidence are the interventions. We also retained the historical answers and rescored them using the same evaluator as the replay. The compiler now shares its module cache within each evaluation run and records errors, with a 60-second timeout. The original measurements remain available above.

| Mode | v0.1.0 rescored | v0.2.0 passed | v0.2.0 patches type-checked | Old → new prompt tokens | Old → new calls |
| --- | ---: | ---: | ---: | ---: | ---: |
| Baseline | 5/8 | 5/8 | 2/3 | 1,736 → 1,736 | 0 → 0 |
| Skills | 5/8 | 5/8 | 3/3 | 3,336 → 3,672 | 0 → 0 |
| MCP | 5/8 | 7/8 | 3/3 | 15,215 → 20,483 | 8 → 10 |
| Full | 5/8 | 7/8 | 3/3 | 22,917 → 29,791 | 13 → 15 |

The MCP mode recovered the navigation and pagination tasks. The full mode recovered navigation and the empty state. The remaining failed tasks were the empty state for MCP alone and architecture for the full mode. These counts describe one matched replay and do not establish a model-wide gain.

A separate transport check called the same MCP audit repeatedly on TrailLog. The compact response contained the same five findings while reducing the serialized result from 10,176 to 5,988 bytes, about 41%. Across seven warm samples, median round-trip time was 1.431 ms for the v0.1.0 release build and 1.249 ms for the v0.2.0 release build on this host. Model prompt usage still increased in the suite. Response bytes, tool calls and model tokens measure different parts of the interaction.

[Replay](Results/v0.2.0-suite.json) · [Historical reevaluation](Results/v0.1.0-rescored.json) · [Transport samples](Results/v0.2.0-transport.json)
