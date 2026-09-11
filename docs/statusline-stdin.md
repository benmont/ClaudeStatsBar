# Status line stdin reference

What Claude Code pipes to a `statusLine` command, and which parts ClaudeStatsBar
reads. Verified against Claude Code 2.1.268 and the official status line
documentation.

Everything arrives as one JSON object on stdin. There is **no need to read the
transcript** - the token counts, rate limits and cache statistics are all here.

## Fields used

| Path | Used for | Available from |
|---|---|---|
| `model.display_name` | Left-hand label | always |
| `workspace.current_dir` (falls back to `cwd`) | Project name | always |
| `context_window.total_input_tokens` | **The context size.** Tokens re-sent each turn; includes cache reads and writes | always |
| `context_window.context_window_size` | Window maximum: 200000, or 1000000 on extended-context models | always |
| `context_window.used_percentage` | Pre-computed; drives the bar and the `/compact` warning | always |
| `prompt_cache.requests` | Turn count (API requests on the main conversation) | 2.1.251 |
| `prompt_cache.misses` | Requests that re-processed cached content | 2.1.251 |
| `prompt_cache.miss_recache_tokens` | Tokens wasted rebuilding the cache | 2.1.251 |
| `prompt_cache.last_miss_cause.causes[]` | Why, e.g. `tools_changed` | 2.1.260 |
| `rate_limits.five_hour.used_percentage` | **The real budget on a subscription** | recent |
| `rate_limits.five_hour.resets_at` | Epoch seconds; shown as `↻` past 50% | recent |
| `rate_limits.seven_day.used_percentage` | Weekly budget | recent |
| `cost.total_cost_usd` | Hidden unless `CC_SHOW_COST=1` - see below | always |
| `session_id` | Key for the per-session state file | always |

## Fields deliberately ignored

- **`cost.total_cost_usd`.** The documentation is explicit that this is
  *"estimated... computed client-side at list price"* and *"may differ from your
  actual bill"*. On a Claude subscription no per-token bill exists, so the figure
  is notional. The rate-limit percentages are the real constraint and are
  reported by Anthropic rather than inferred. Kept behind `CC_SHOW_COST` for
  people running on an API key, where it is meaningful.
- `exceeds_200k_tokens` - a fixed threshold regardless of the real window size,
  so it is wrong for 1M-context models. `used_percentage` is correct instead.
- `version`, `output_style`, `vim.mode`, `pr.*`, `worktree.*`, `agent.name`,
  `effort.level`, `fast_mode` - not relevant to cost.

## Also available, unused

`session_name`, `prompt_id`, `transcript_path`, `workspace.project_dir`,
`workspace.added_dirs`, `workspace.git_worktree`, `workspace.repo.{host,owner,name}`,
`cost.{total_duration_ms,total_api_duration_ms,total_lines_added,total_lines_removed}`,
`context_window.current_usage.{input_tokens,output_tokens,cache_creation_input_tokens,cache_read_input_tokens}`,
`prompt_cache.{warm,caching_observed,ttl,expires_at,expected_rebuilds,hit_ratio,cache_write_tokens,last_miss_at,miss_causes,recache_tokens_if_cold}`,
`rate_limits.spend_limit.*`, `thinking.enabled`.

## Runtime behaviour

- **Debounced at 300ms.** Rapid changes batch into one run. If an update fires
  while the script is still running, the in-flight run is cancelled.
- **Event-driven.** Set `refreshInterval` (seconds, minimum 1) in the
  `statusLine` config for time-based segments; ClaudeStatsBar does not need it.
- **ANSI colour is supported**, and multi-line output renders as multiple lines.
- `disableAllHooks: true` in settings disables status line execution too.

## Minimal test payload

```bash
echo '{"session_id":"t","cwd":"/tmp/demo","model":{"display_name":"Opus"},
  "context_window":{"total_input_tokens":186000,"context_window_size":200000,
  "used_percentage":93},"prompt_cache":{"requests":74},
  "rate_limits":{"five_hour":{"used_percentage":41},"seven_day":{"used_percentage":22}}}' \
  | ./statsbar.py
```
