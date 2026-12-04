# Agent guide

Learning Path is an Elixir/Phoenix LiveView app in `learning_path/`. Read `learning_path/AGENTS.md` for the Elixir, Phoenix, LiveView and Ecto rules; this file covers the repo itself.

## Commands

Run from `learning_path/`:

- `mix setup`: deps, database, skill graph import, assets
- `mix test`: the full suite; it must never touch the network
- `mix precommit`: run before every commit (warnings as errors, format, tests)
- `mix run priv/repo/demo.exs`: seed a demo profile

## Architecture rules

- Domain logic lives in contexts (`Skills`, `Profiles`, `Goals`, `Paths`, `Coach`). LiveViews call contexts and never `Repo` directly.
- Ordering logic stays pure: `Skills.Graph`, `Paths.Planner` and `Coach.Referee` take data and return data. Test them with `ExUnit.Case, async: true` and hand-built graphs.
- The skill graph is the only hard rule on order. Every order, from the user or the LLM, goes through `Planner`/`Referee` before it is saved.
- Every LLM failure must degrade to `Coach.Referee`. Add a `Req.Test` stub test for each new failure mode.
- `Paths.sync/1` must never lose completed steps or an order the user agreed to.

## Secrets

Never write API keys, tokens or `.env` values to files, tests, logs or commit messages. The Anthropic key is only read from `ANTHROPIC_API_KEY` in `config/runtime.exs`, and the test config sets it to `nil`.

## Work log

`.worklog/README.md` is the decision log. For every real decision:

1. Add a `Dn` entry in the same commit as the first code that carries it out, or in an earlier one.
2. End each commit that carries it out with a `Decision: Dn` trailer (one line per decision).
3. Never squash, rebase or force-push.
