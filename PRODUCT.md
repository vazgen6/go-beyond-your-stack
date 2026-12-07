# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

## Users

A working developer planning their own move into a new role, project or stack. They know some stacks well and want a path that skips what they already know, in an order they believe in. They use it alone, at a desk, in short sessions between other work.

## Product Purpose

Takes a developer's current skills and a goal, and returns a personal learning path they can work through step by step. Success: the developer knows what to do next, trusts the order, and doesn't lose progress when the goal changes.

## Positioning

The path is negotiable. An agent argues with the developer about the order of the steps, and the skill graph acts as referee: the LLM can be persuaded, but it can never put a skill ahead of its prerequisites. When the LLM is unavailable, the rule-based referee keeps the argument going.

## Operating Context

- Built for the "Go beyond your stack" hackathon. The demo is a screen recording of at most 3 minutes, which has to show the skill profile, gap analysis, learning path, progress check and agent feature working.
- Runs locally (`mix phx.server`) with SQLite. The LLM is Anthropic, keyed through `ANTHROPIC_API_KEY`, and the app is optional on it.

## Capabilities and Constraints

- Skill graph: 100 skills from `learning_path/priv/skills.json` in a parent/child tree; parent means "learn first". Users can add custom skills.
- Goals: a curated role, a single stack (one skill), or a free-text project description.
- Gap analysis lists missing, already-covered and removed skills. Skills can be added to or removed from the goal.
- Path: one step per missing skill, each with 2–4 checkpoints. A step is done when all its checkpoints are ticked. Path changes are logged.
- Coach: chat about the order of the steps; proposals are applied explicitly; every reply shows whether it came from the LLM or the rules, and why the LLM was skipped.
- No auth: several profiles, one local user.

## Evidence on Hand

No real users, testimonials or metrics. Don't invent any.

## Product Principles

- Show the reason behind every step: why it is there, and what it builds on.
- Never lose progress: a goal change or a reorder keeps completed work.
- The agent must be honest about itself: say when it was overruled by the graph and when it ran without the LLM.
- The next action is always one obvious click away.
