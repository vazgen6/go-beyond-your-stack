# Work log

Record the decisions that shaped your solution, and why you made them. Pick real choices you had to weigh, not every small step. Judges and reviewers read this alongside your code, demo and agent files.

Keep it short: a few lines per field is enough. Don't put your name or other personal details in this file.

## Linking decisions to your git history

Every decision must be traceable in your commits. Follow these three rules:

1. **Give each decision an ID**: `D1`, `D2`, `D3`, and so on, in the order you make them.
2. **Log it when you make it.** Add the entry to this file in the same commit as the first code that carries the decision out, or in an earlier commit. Don't write the log at the end.
3. **Tag every commit that carries the decision out** with a trailer on the last line of the commit message:

   ```
   Add retry wrapper for outbound HTTP calls

   Decision: D4
   ```

   A commit that carries out more than one decision gets one trailer line per decision.

Don't squash, rebase or force-push your history, because that removes the link between this log and your code.

Check your links before you submit:

```
git log --grep="Decision: D4" --oneline
git log --oneline -- .worklog/README.md
```

The first command should list the commits for that decision. The second should show this file growing over the five days, not appearing in one commit at the end.

## About your build

| | |
|---|---|
| Stack you built in | Elixir (Phoenix LiveView, Ecto, SQLite) |
| Interface (API, CLI, UI, other) | UI (Phoenix LiveView) |
| Coding agent(s) and model(s) | Cursor agent (Claude Opus) |
| LLM used in the agent feature | Anthropic API (Claude) |
| Extensions built, if any | |

## Decisions

### D1. Build in Elixir with Phoenix LiveView

- **When:** day 1
- **Area:** architecture
- **Context:** the stacks on offer were Rust and Elixir. The demo has to show five capabilities on screen, and one of them relies on LLM calls that can fail.
- **Options considered:** Rust with Axum, a JSON API and a thin HTML UI; Elixir with Phoenix LiveView and a server-rendered, stateful UI.
- **Choice:** Elixir, Phoenix LiveView, Ecto and SQLite.
- **Why:** LiveView gives an interactive UI without a separate frontend. OTP (supervised tasks, timeouts) suits LLM calls that can be slow or fail. SQLite keeps local setup to a single command. Trade-off: OTP and the functional style are the furthest from my habits, so I'll lean on the agent more.
- **Agent's role:** the agent laid out what each stack would look like. I made the choice.
- **Commits:**
- **Looking back:**

### D2. The agent feature argues about the order of the steps

- **When:** day 1
- **Area:** agent setup
- **Context:** the agent feature has to change the experience in a visible way and keep working when the LLM call fails.
- **Options considered:** "what to skip" based on skills you already have; an agent that argues with you about the order of the steps; 20-minute sessions that rebalance after a missed day.
- **Choice:** a chat on the learning path where you propose a reorder. The agent pushes back or agrees, and an agreed reorder is applied to the path.
- **Why:** it turns the path from a static list into something you negotiate, which comes across well in a demo. The prerequisite order from the skill graph is a deterministic baseline the agent argues from. If the LLM fails, the path stays valid and the app explains the rule-based ordering itself.
- **Agent's role:** the agent proposed the options from the brief. I picked this one.
- **Commits:**
- **Looking back:**

### D3. Use the Anthropic API, with a rule-based fallback

- **When:** day 1
- **Area:** agent setup
- **Context:** I needed an LLM provider, and the judges test what happens when a call fails.
- **Options considered:** Anthropic, OpenAI, a local Ollama model, several providers behind an environment variable.
- **Choice:** Anthropic, with the key read from `ANTHROPIC_API_KEY` at runtime and never stored. Every LLM call has a deterministic fallback.
- **Why:** one provider keeps the client small and idiomatic. The fallback keeps every capability working without a key.
- **Agent's role:** I chose the provider. The agent will implement the client and the fallback.
- **Commits:**
- **Looking back:**

### D4. Keep the kit's history and build the app in a subfolder

- **When:** day 1
- **Area:** tooling
- **Context:** the kit says to build in your own repository, separate from the kit repo.
- **Options considered:** a new folder with a fresh `git init`; wiping the history in this folder; building in a subfolder of this clone and pointing `origin` at my own public repo.
- **Choice:** build the Phoenix app in `learning_path/` inside this clone, keep the kit commits, and change the remote to my own repo before pushing.
- **Why:** the kit files stay next to the code, and no history gets rewritten. Trade-off: the kit's commits appear in my log before kick-off. My own commits all come after kick-off.
- **Agent's role:** I chose this. The agent will scaffold the app into the subfolder.
- **Commits:**
- **Looking back:**

### D5. Treat `parent_id` as a prerequisite edge and keep the graph in SQLite

- **When:** day 1
- **Area:** data
- **Context:** `skills.json` is a tree of 100 skills with `parent_id` and nothing else. Gap analysis has to start from it, and users must be able to add skills.
- **Options considered:** load the JSON into a module attribute at compile time; import it into a `skills` table; ask the LLM for prerequisites.
- **Choice:** an idempotent import into a `skills` table, which also holds custom skills (`custom: true`). Traversal happens in a pure `Skills.Graph` struct built per request. A parent is read as "learn this first".
- **Why:** a table lets custom skills reference the graph through foreign keys. The pure struct keeps the planning code testable without the database. The prerequisite reading is the only ordering signal the data gives, and it is deterministic, so it can act as the referee for the agent later.
- **Agent's role:** the agent analysed the graph (no orphans, depth of 3 at most, and no Elixir or Rust in it) and proposed the reading. I agreed.
- **Commits:**
- **Looking back:**

### D6. Goals generate stored requirements that the user can edit

- **When:** day 1
- **Area:** data
- **Context:** a goal can be a role, a project or a new stack, and the gap must allow skills to be added or removed.
- **Options considered:** compute the gap on the fly from the goal; let the LLM pick the skills; store the generated requirements with an `origin` and an `excluded` flag.
- **Choice:** curated roles in code (`Goals.Roles`); a stack goal is one skill plus its ancestors; a project goal uses skills detected in its description by a word-boundary matcher. Requirements are stored with `origin` (goal, prerequisite or manual), and a removed generated requirement is flagged excluded rather than deleted.
- **Why:** the user's edits survive a goal change, and the gap page can explain why each skill is there. Detection works without an LLM; an LLM-based detector can come later as an extension.
- **Agent's role:** the agent drafted the role templates and a test that checks every role skill exists in the graph.
- **Commits:**
- **Looking back:**

### D7. One step per skill, checklists, and a sync that never loses progress

- **When:** day 1
- **Area:** architecture
- **Context:** the progress check has to say when a step is done, what comes next, and what happens when the path changes.
- **Options considered:** regenerate the path from scratch on every change; one step per skill level; one step per skill with a checklist, reconciled by a sync.
- **Choice:** one step per missing skill, with 2–4 checkpoints. A step is done when every checkpoint is ticked, and completing it raises the skill in the profile. `Paths.sync/1` keeps done steps, keeps the user's order, adds new gaps after their prerequisites, marks steps the profile now covers as done, and records each change as a path event. The ordering is a topological sort in which a skill wanted early pulls its prerequisites forward.
- **Why:** "what happens if the path changes" gets a concrete answer you can see on screen (the event log) and test. Regenerating from scratch would wipe the order the user negotiated with the agent.
- **Agent's role:** the agent wrote the planner and its exhaustive permutation test. I chose per-skill steps over per-level ones to keep the demo readable.
- **Commits:**
- **Looking back:**

### D8. The LLM argues, the skill graph decides

- **When:** day 1
- **Area:** agent setup
- **Context:** an agent that reorders the path can be confidently wrong, for example by agreeing to put Angular before TypeScript.
- **Options considered:** trust the model's order; ask it for free text and parse the order out; force a structured tool call and validate it.
- **Choice:** a forced `respond` tool call (verdict, reply, `proposed_order`). Every proposed order goes through `Referee.settle/3`, which maps it to the closest order the graph allows and appends a visible correction when it overrides the model. Proposals stay pending until the user applies them, and they go stale if the path changes in the meantime.
- **Why:** the argument comes from the LLM, but the rules are deterministic and tested. The user always sees when the model was overruled. The prompt includes the developer's skills, years of experience, goal and the hard prerequisite pairs, so the model argues about this particular developer.
- **Agent's role:** the agent wrote a test where a stubbed model proposes an invalid order. It failed at first: the order was silently reset and the model's "Sure!" was left uncorrected. That led to the correction note.
- **Commits:**
- **Looking back:**

### D9. A rule-based coach answers whenever the LLM fails

- **When:** day 1
- **Area:** agent setup
- **Context:** the judges test what happens when an LLM call fails: no key, timeouts, 5xx errors, rate limits, malformed output.
- **Options considered:** show an error and disable the chat; retry until it works; answer with a rule-based referee.
- **Choice:** `Req` with a timeout and retries on transient failures. Any `{:error, _}` result, including a malformed tool call, falls back to `Referee.respond/3`. The referee parses "X before Y", "X first" and "X later", agrees, refuses or offers a compromise using the graph, and explains a step's position. Each reply stores its `source` and the error, so the UI can show "rules: API error 529". An offline toggle simulates an outage for the demo.
- **Why:** the feature degrades to a smaller version of itself instead of a dead end. Tests use `Req.Test` stubs for every failure mode, so nothing in the suite calls the network.
- **Agent's role:** the agent proposed the fallback grammar. I asked for the offline toggle so the failure can be shown on screen in the video.
- **Commits:**
- **Looking back:**

### D10. Three LiveView screens, with the coach running in `start_async`

- **When:** day 1
- **Area:** interface
- **Context:** the demo has to show five capabilities in 3 minutes, and an LLM call can take seconds or fail.
- **Options considered:** a JSON API plus a CLI; a single-page dashboard; three LiveViews (skills and goal, gap, path and coach) sharing a header.
- **Choice:** three LiveViews, one for each part of the story. The coach call runs in `start_async/3`, so the page stays responsive. If the task crashes, `handle_async` answers with the rules and shows a flash. Coach messages are a LiveView stream. Every change to the path flashes what happened ("Added X. Your 1 completed steps are kept.").
- **Why:** it maps one-to-one onto the demo script, and `start_async` is the idiomatic OTP way to keep a slow external call from blocking the UI. Trade-off: no public API. That could be an extension.
- **Agent's role:** the agent built the screens and checked them in the browser. That check found that moving one step to the front highlighted the whole list, so I asked for a longest-common-subsequence diff (`Planner.moved/2`) to highlight only the step that moved. It also found that "Express.js first, we ship an Express API" was misread because "API" is a skill too.
- **Commits:**
- **Looking back:**

---

Copy the block below once per decision.

### D1. Title of the decision

- **When:** day 1, 2, 3, 4 or 5
- **Area:** for example architecture, data, testing, tooling, interface, agent setup
- **Context:** what problem or question you faced
- **Options considered:** the alternatives you weighed, at least two
- **Choice:** what you went with
- **Why:** the reasons, including trade-offs you accepted
- **Agent's role:** what you asked your coding agent to do here, and where you steered, corrected or overruled it
- **Commits:** short hashes of the commits tagged `Decision: D1`, filled in as you go
- **Looking back:** would you decide the same way? What would you change with more time?

---

### Example

*Delete this example before you submit.*

### D1. Use one shared formatter config instead of editor defaults

- **When:** day 1
- **Area:** tooling
- **Context:** files written by the agent and by me were formatted differently, which made diffs noisy.
- **Options considered:** rely on editor defaults; add a formatter with a config file in the repo.
- **Choice:** a formatter with a config file, run before every commit.
- **Why:** clean diffs make the agent's changes easier to review. Trade-off: one extra setup step.
- **Agent's role:** I asked the agent to add the config and reformat the repo, then checked that only whitespace changed.
- **Commits:** `a1b2c3d`, `e4f5a6b`
- **Looking back:** same choice. I'd set it up before the first commit next time.

## Anything else

Optional: known limitations, shortcuts you took because of the five-day window, or what you'd build next.
