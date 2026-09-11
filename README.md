# ClaudeStatsBar

A Claude Code status line that shows what your next message actually costs, and
tells you when a session has grown expensive enough to be worth clearing.

```
Opus 5 (1M context) · grith-website · ▕██████░░░░░░▏ 486k · 49k/turn · 88t · 5h 15% ~162t left · 7d 3%
⚠  486k context — every turn now costs 49k before you type. /clear if you have switched task, /compact to keep going
```

Pure Python stdlib. No dependencies, no network, no transcript parsing, no proxy.
~25ms per render.

---

## Why this exists

I measured two weeks of my own Claude Code usage: **916 transcripts, 711
sessions, 57,451 API requests, 11.6 billion tokens.** The breakdown was not what
I expected.

| Where the weighted spend goes | Share | Raw tokens |
|---|---|---|
| **Cache reads** (re-reading accumulated context every turn) | **57.8%** | 11,105,011,316 |
| Cache writes | 32.1% | 493,795,462 |
| Output (44% of it thinking) | 9.9% | 38,196,610 |
| **Uncached input, i.e. everything I typed** | **0.1%** | 1,279,607 |

Everything I have ever typed is **a tenth of one percent**. Writing shorter
prompts is not an optimisation.

The cost is that the API is stateless. Every turn re-sends the entire
conversation - system prompt, instructions, and all prior turns - so a long
session pays for its whole history on every message. Cached tokens bill at 0.1x,
which is a 10x rescue, but a tenth of a large number is still large.

The average request in that sample carried **193,295 tokens** of context.

### Why it compounds

Because turn N re-reads turns 1..N-1, session cost grows with roughly the
*square* of session length. From the same sample (median start 42.8k, median
growth ~1.7k/turn):

| Same 160 turns of work | Weighted cost |
|---|---|
| One 160-turn session | **2.86M** |
| Four 40-turn sessions | **1.23M** |

**57% cheaper for identical work.** The distribution agrees: the **top 10% of
sessions consumed 71% of all spend**, and 37% of sessions ran past 150k context.

The problem is that none of this is visible while you work, and unlike running
out of context window, it never self-limits. A session can sit at 480k for two
hundred turns, never trigger a compaction, and quietly burn millions of tokens.

That is the gap this fills.

---

## Install

```bash
git clone <this repo> ClaudeStatsBar && cd ClaudeStatsBar
./install.sh
```

The installer merges a `statusLine` entry into `~/.claude/settings.json`,
backing the file up first and refusing to clobber an existing status line.

Open a new session, or run `/hooks` once to reload config.

### Manual

```jsonc
// ~/.claude/settings.json
{
  "statusLine": {
    "type": "command",
    "command": "/absolute/path/to/ClaudeStatsBar/statsbar.py",
    "padding": 0
  }
}
```

**Windows:** `"command": "python C:\\path\\to\\ClaudeStatsBar\\statsbar.py"`
(the shebang and `~` expansion are POSIX-only).

**Uninstall:** delete the `statusLine` key.

---

## Reading the bar

| Field | Meaning |
|---|---|
| `Opus 5 (1M context)` | Model. The window size changes what the bar means. |
| `grith-website` | Current directory. |
| `▕██████░░░░░░▏` | Context window **used** - how much room is left. |
| `486k` | Tokens re-sent on **every** turn. Green under 60k, amber to 120k, red above. |
| `49k/turn` | What that re-send costs each turn, before you type a character. Context x 0.1, the cache-read rate. |
| `7.0×` | How much more a message costs now than at this session's cheapest point. Hidden if the bar started mid-session and never saw the real baseline. |
| `88t` | API requests this session. |
| `5h 15% ~162t left` | Share of the 5-hour limit used, and turns of headroom at this session's measured burn rate. Red under 15 turns. |
| `7d 3%` | Share of the weekly limit. |

A second warning line appears past 120k of context, or past 80% of the window.

### `49k/turn` is rent, not growth

A common misreading. The session grows by roughly **1.7k** tokens a turn. The
49k is what you pay to put the existing 486k in front of the model *again*.

| Turn | Sent | Added | Billed |
|---|---|---|---|
| 49 | 478k | 1.7k | 47.8k |
| 50 | 480k | 1.7k | 48.0k |
| 51 | 482k | 1.7k | 48.2k |

The consequence is counterintuitive: **a one-word reply costs the same as a
complex request.** "Just one more quick thing" at the end of a long session is
the worst-value message you can send.

---

## What to do about it

Ranked by measured impact:

1. **`/clear` between unrelated tasks - roughly 35%.** The whole game, and free.
2. **Fewer turns - roughly 20%.** Each round-trip costs a full context sweep
   regardless of content. Batch tool calls; don't re-read files.
3. **Trim always-loaded instruction files - roughly 2%.** Worth doing, not worth
   agonising over. In my sample only ~8.7k of a 42.8k session baseline was
   user-controlled; the rest is the harness.
4. **Lower reasoning effort - roughly 2%.** Output is only 9.9% of spend.

---

## Configuration

| Variable | Default | Effect |
|---|---|---|
| `CC_CTX_WARN` | `60000` | Amber threshold (tokens). |
| `CC_CTX_HIGH` | `120000` | Red threshold, and the warning line. |
| `CC_CTX_FULL_PCT` | `80` | Window-full percentage that switches the advice to `/compact`. |
| `CC_SHOW_COST` | unset | Show the dollar estimate. Off by default: on a Claude subscription it is a client-side figure at API list price, not money anyone pays. Useful on an API key. |
| `NO_COLOR` | unset | Disable ANSI colour. |

---

## Notes and limitations

- **Weights are a proxy.** Costs use API list-price ratios (input 1x, cache write
  1.25x, cache read 0.1x, output 5x). The shape is right; treat `49k/turn` as an
  index, not a bill. The rate-limit percentages are Anthropic's own figures and
  need no such caveat.
- **The multiplier needs a real baseline.** It compares against the smallest
  context observed. Installed mid-session, it never saw the start, so it
  suppresses the ratio rather than printing a reassuring `1.0×`.
- **The burn projection needs five samples** before it extrapolates, and
  re-baselines when the rolling 5-hour window resets.
- **State** lives in `~/.claude/.statusline-state/<session_id>.json`: the
  minimum context seen and the rate-limit baseline. Pruned after a week.
- **It never breaks your session.** Any exception prints an empty line and
  exits 0.
- Requires Claude Code **2.1.251+** for `prompt_cache`, **2.1.260+** for
  `last_miss_cause`. Older versions degrade gracefully - those fields simply
  do not render.

---

## About

Developed by **[Field Logic](https://fieldlogic.uk)**.

The numbers throughout this README come from instrumenting our own daily Claude
Code use rather than from estimates - 916 transcripts and 11.6 billion tokens
over two weeks. If you find the figures differ materially on your workload, we
would like to hear about it.

## Licence

MIT - see [LICENSE](LICENSE).
