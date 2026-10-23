# Agent guide

This repository is TasteTest, a zero-dependency Jest-style test framework for Roblox Luau.

If your tooling supports Agent Skills, the full agent-facing guide is the skill in [skills/tastetest](skills/tastetest/SKILL.md): the spec-writing recipe, how to run suites in Roblox and in Lune, how to read verdicts, and the mistakes that cost the most time. Its `references/` folder documents every matcher, the spy and fixture APIs, and runner semantics for debugging.

If not, read [skills/tastetest/SKILL.md](skills/tastetest/SKILL.md) anyway; it is plain markdown and self-contained. Human-oriented documentation starts at [README.md](README.md).

How this repository works:

- The framework's own tests live in `Tests/`.
- Check a change inside Roblox Studio: run `Tests/SelfCheck`, then `runAll` over the `Tests` folder with the expected-warning list from `Tests/Suite.luau`, and apply `Suite.problems` to the verdict. A Studio runner in the host place usually does this for you.
- CI runs `Tests/RunInLune.luau` in Lune on every push. Do not install or run Lune locally unless the project you work in says to.
- Add user-visible changes to `CHANGELOG.md`. Commit messages are plain, with no attribution lines.
- Read [CONTRIBUTING.md](CONTRIBUTING.md) before changing code; it says what fits in TasteTest and what every change needs.
