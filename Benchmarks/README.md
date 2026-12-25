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
