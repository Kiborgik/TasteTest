# Agent guide

This repository is TasteTest, a zero-dependency Jest-style test framework for Roblox Luau.

If your tooling supports Agent Skills, the full agent-facing guide is the skill in [skills/tastetest](skills/tastetest/SKILL.md): how to write a spec, run it, read the result, and the mistakes that cost the most time. Its `references/` folder covers every check, players and maps, fake services and time, and debugging.

If not, read [skills/tastetest/SKILL.md](skills/tastetest/SKILL.md) anyway; it is plain markdown and self-contained. Human-oriented documentation starts at [README.md](README.md).

How this repository works:

- The framework's own tests live in `Tests/`.
- Check a change inside Roblox Studio: run `Tests/SelfCheck`, then `TasteTest.studio.start` over the `Tests` folder three times: without players, with `players = 1` and with `players = 2`. Pass the expected warnings from `Tests/Suite.luau`.
- CI runs `Tests/RunInLune.luau` in Lune on every push. Do not install or run Lune locally unless the project you work in says to.
- Add user-visible changes to `CHANGELOG.md`. Commit messages are plain, with no attribution lines.
- Read [CONTRIBUTING.md](CONTRIBUTING.md) before changing code; it says what fits in TasteTest and what every change needs.
