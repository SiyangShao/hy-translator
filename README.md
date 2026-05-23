# hy-translator

Local-only Swift/MLX server for `tencent/Hy-MT2-1.8B`.

## Setup

```bash
scripts/prepare-model
scripts/start                                       # default: 4-bit, ~80 tok/s decode
HY_MODEL_PATH=.models/hy-mt2-1.8b-bf16 scripts/start # higher quality, ~25 tok/s
```

The server binds to `127.0.0.1:53127` by default.
`scripts/start` copies MLX's `mlx.metallib` next to the Swift executable before launch; this is required for SwiftPM command-line binaries.

## API

```bash
curl -sS http://127.0.0.1:53127/translate \
  -H 'Content-Type: application/json' \
  -d '{"text":"今天天气真好。","source_lang":"Chinese","target_lang":"English"}'
```

OpenAI-compatible subset:

```bash
curl -sS http://127.0.0.1:53127/v1/chat/completions \
  -H 'Content-Type: application/json' \
  -d '{"model":"tencent/Hy-MT2-1.8B","target_lang":"Chinese","messages":[{"role":"user","content":"Hello, world."}]}'
```

`stream=true` is intentionally rejected.

## Configuration

- `HY_HOST`: default `127.0.0.1`
- `HY_PORT`: default `53127`
- `HY_MODEL_PATH`: default `.models/hy-mt2-1.8b-4bit`
- `HY_MAX_TOKENS`: default `4096`
- `HY_TEMPERATURE`: default `0.7`
- `HY_TOP_P`: default `0.6`
- `HY_TOP_K`: default `20`
- `HY_REPETITION_PENALTY`: default `1.05`
- `HY_CACHE_MB`: MLX free-buffer pool cap, default `2048`. Upper bound, not a reservation. Lower it on tighter machines; raise it if you see decode tok/s degrading over repeated calls.
- `HY_BENCH`: set to `1` to log prompt/decode tokens/sec to stderr.

## Package as a .app

```bash
scripts/build-app                                # → dist/hy-translator.app
mkdir -p "$HOME/Library/Application Support/hy-translator"
ln -sfn "$(pwd)/.models" "$HOME/Library/Application Support/hy-translator/models"
open dist/hy-translator.app
```

Move `dist/hy-translator.app` into `/Applications` if you want it installed. The
bundle has `LSUIElement=YES` so there is no dock icon — it just runs the server
in the background.

- Default model: `~/Library/Application Support/hy-translator/models/hy-mt2-1.8b-4bit`
  (the resolver also accepts `HY_MODEL_PATH` and falls back to `.models/...`
  relative to CWD for `scripts/start`).
- Logs: `~/Library/Logs/hy-translator.log` (when launched from the bundle).
- Stop: `scripts/stop` or `pkill -f hy-translator.app`.

## Bench

Set `HY_BENCH=1` to log per-request token counts and tokens/sec to stderr:

```
bench: Prompt:     31 tokens, 558 tokens/s, 0.06s
Generation: 7 tokens, 82 tokens/s, 0.08s
```

## Tests

```bash
scripts/test
```

Unit tests use a fake engine and do not load model weights.
