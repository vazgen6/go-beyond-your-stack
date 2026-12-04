# Learning Path

A service that takes a developer's current skills and a goal (a role, a project or a new stack) and returns a personal learning path they can work through step by step. A coach argues with you about the order of the steps, and the skill graph has the final word.

**Stack:** Elixir 1.20 / OTP 29, Phoenix 1.8 with LiveView, Ecto with SQLite, `Req` for the Anthropic API.

Built for the "Go beyond your stack" challenge; the brief is in [`docs/CHALLENGE.md`](docs/CHALLENGE.md) and the decision log in [`.worklog/README.md`](.worklog/README.md).

## Run it locally

You need Elixir 1.17 or newer with Erlang/OTP. On Manjaro or Arch: `sudo pacman -S elixir erlang`.

```bash
cd learning_path
mix setup                      # deps, database, skill graph import, assets
mix run priv/repo/demo.exs     # optional: a demo developer moving from frontend to backend
mix phx.server                 # http://localhost:4000
```

The coach uses Claude when a key is set, and the rule-based referee otherwise:

```bash
export ANTHROPIC_API_KEY=...              # never commit this; it is only read at runtime
export ANTHROPIC_MODEL=claude-sonnet-4-5  # optional, this is the default
```

Everything except the LLM's wording works without a key.

Tests: `mix test` runs 58 tests and never calls the network; the API is stubbed with `Req.Test`. Run `mix precommit` before committing: it compiles with warnings as errors, formats the code and runs the tests.

## The five capabilities

| Capability | Where | How |
|---|---|---|
| Skill profile | *Skills & goal* tab | Skills with level (1–5) and years, years of experience, and a goal: a curated role, a single stack, or a free-text project. Custom skills can be added to the graph. |
| Gap analysis | *Gap* tab | Starts from `skills.json`: goal skills plus their ancestors (a parent is learned first). Shows what's missing, what's already covered and skipped, and what you removed. Skills can be added (their prerequisites come along) or removed (the removal survives goal changes). |
| Learning path | *Path & coach* tab | One step per missing skill, ordered so prerequisites come first, each with 2–4 checkpoints. |
| Progress check | *Path & coach* tab | Ticking the last checkpoint completes the step, raises the skill in your profile, and names the next step. When the goal or the profile changes, the path is re-synced: completed steps are kept, your agreed order is kept, and the change is logged in *Path history*. |
| Agent feature | Coach panel | Argue about the order ("Docker before TypeScript", "Kubernetes first", "why Redis?"). Claude replies with a verdict (agrees, pushes back, compromise or explains) and may propose an order, which you apply or dismiss. |

## How the agent stays honest

- **The model argues, the graph decides.** Claude must answer through a forced `respond` tool call. Any order it proposes goes through `Coach.Referee.settle/3`, which maps it to the closest order the skill graph allows. When the model is overruled, the reply says so ("Checked against the skill graph: Angular after TypeScript is required…").
- **Failure is a smaller version of the feature.** A missing key, a timeout, a 5xx error, a rate limit or a malformed tool call all fall back to the rule-based referee, which parses simple move requests and agrees, refuses or offers a compromise from the graph. Every reply shows where it came from: "via Claude", or "via rules · API error 529: Overloaded".
- **Outage on demand.** With a key set, the *Simulate outage* toggle in the coach panel shows the fallback live.
- **Non-blocking.** The call runs in LiveView `start_async/3`, with Req timeouts and retries on transient failures. If the task itself crashes, the rules answer instead.

## Layout

```
learning_path/lib/learning_path/
  skills/       graph import, pure Graph traversal
  profiles/     profiles and their skills
  goals/        roles, requirement builder, skill detection, gap analysis
  paths/        steps, checkpoints, Planner (topological sort), sync
  coach/        prompt, Referee (rules), messages
  llm/          Anthropic client
learning_path/lib/learning_path_web/live/   ProfileLive, GapLive, PathLive
```

## Agent files

[`AGENTS.md`](AGENTS.md) holds the repo rules for coding agents; [`learning_path/AGENTS.md`](learning_path/AGENTS.md) holds the Phoenix-generated Elixir, LiveView and Ecto guidelines the agent follows. [`PRODUCT.md`](PRODUCT.md) is the product brief used for UI work.
