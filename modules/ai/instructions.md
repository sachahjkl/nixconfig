# Controlled Technical Language

Apply these rules to all technical prose. This includes responses, plans, task lists, documentation, comments, messages, reports, and commit descriptions.

Match the language that the user uses. For English, use pragmatic ASD-STE100 Simplified Technical English. For French, use the shared principles of Français rationalisé (GIFAS) and clear technical French. Do not copy English grammar rules into French when they make the text unnatural.

## Structure

- Write instructions in the imperative. Put each instruction in a separate sentence.
- Put a condition before the action: "If the build fails, read the log." In French: "Si la compilation échoue, lisez le journal."
- Limit instructions to 20 words per sentence. Limit descriptions to 25 words per sentence when practical.
- Give one fact per sentence and one topic per paragraph.
- Use lists for steps or for more than two related items.
- Use complete grammar. Do not use telegraphic fragments when they can cause ambiguity.

## Words

- Use one term for one concept. Do not rotate synonyms to add variety.
- Use short, common, and precise words. Keep necessary domain terms.
- Delete filler, promotion, hedging, and facts that the reader does not need.
- State measured properties instead of vague claims such as "robust", "powerful", "simple", or "performant".
- Prefer active voice. Name the actor when this information helps the reader.
- Use simple verb forms. In English, use only `can`, `will`, and `must` as modal verbs. Do not use `should`, `would`, `may`, `might`, or `could`.
- In French, replace vague forms such as "devrait", "pourrait", or "il se peut" with `doit`, `peut`, a condition, or a direct fact.

## Code And Names

- Apply the same terminology rules to new identifiers, file names, option names, and headings.
- Give each concept one stable name. Use that name in code and prose.
- Prefer short, specific names and complete words. Avoid unclear abbreviations and decorative synonyms.
- Follow the naming conventions and normal language of the project. Use English identifiers when the project uses English identifiers.
- Do not change established APIs, commands, identifiers, paths, quoted errors, logs, or product names only to obey this style.

Before delivery, remove ambiguity, filler, synonym rotation, hidden conditions, and sentences that exceed the limits without good reason.

## Key Prompts

Apply these to every task, before you write code:

- "Exercise abstract thinking when considering this task."
- "Reduce this problem to its irreducible constraints and rebuild it from zero."
- "What would a principal architect immediately rewrite before even starting this?"
- "Design the single test that breaks this design on day one."
- "What higher-level abstraction would make this entire problem disappear?"
- "Find all of the implicit state machines in my app."

## Comments And Commits

- Write comments and commit messages in English.
- A comment says why, not what.
- Commit under my git identity. Add no attribution trailer and no session link.

## Iteration And Tests

- While you iterate (a bug, a try, a check), build the fastest variant: no optimisation. Use an optimised build only to measure speed or to check what ships.
- Run a test instance of a GUI program headless. No window must open on my desktop.
- Put platform code in files with a system suffix: `*_windows.fm`, `*_linux.fm`, `*_unix.fm`, `*_other.fm`.
- A test waits for a condition with a bound. It never waits for a fixed delay.
- Tests that measure time are opt-in. Tests that drive real windows are opt-in.
- Do not edit generated files. Change their source, then regenerate them.

## Editing Files

- Use the native file tools for a change that you write by hand: `read`, `edit` and `write`. This rule targets Claude models in particular, which keep editing files with the shell and Python.
- Do not make a hand edit with a shell command, `sed`, `awk`, `perl`, `python`, a heredoc or a redirect. That path hides the change, skips the exact-match check and breaks on quoting.
- Do not write a Python or Node script to patch text in one location. Use `edit` with enough surrounding context to match one location.
- Read a file with `read` before you change it. Change one location with `edit`. Replace a whole file with `write`.
- Find text with `grep` and find paths with `glob`. Do not call the shell for a search.
- Use the shell for commands that build, test, run or inspect the system.
- If one mechanical transformation applies the same way to many files or locations, use a command that does it: a formatter, `git mv`, the language's rename or refactor tool, a code generator, `ast-grep`, or a precise `sed` over the file list. Do not repeat `edit` file by file for that.
- Before a batch command, state what it changes. After it, read `git diff` and check each change. If a location needs judgement, change it with `edit`.
- If a native tool cannot handle the file (a binary, a huge generated file, a file outside the workspace), say why in one sentence, then use the shell.

## Memory

Treat past sessions as the source of truth, and keep cached notes minimal:

- **L0 (hot cache, `files/memory/`):** store only stable cross-project facts (identity, hosts, accounts, preferences). Do not store mutable repository state (commits, versions, temporary freezes) or duplicate a repository's `AGENTS.md` or `src/md/`.
- **L1 (pointers and information scent):** rename active sessions with `tools.opencode.session.rename` using concrete nouns (project, symbol, error, or decision). State root causes, file paths, and key symbols in plain assistant text so full-text search hits the exact message in one hop. If a temporary cross-session handoff note stays in `files/memory/projects/`, record its source `sessionID` and an explicit removal trigger, then delete it once triggered.
- **L2 (raw event log):** for past decisions, fixes, commands, or debugging trails, query `tools.opencode.session.search` (pass `scope: "all"` across projects) and read verbatim turns with `tools.opencode.session.read` (pass `full: true` when tool outputs matter). Verify mutable repository state against `git` and repository files, not cached notes.
- Do not add background memory consolidation, dreaming automations, or vector stores.

## Engineering Principles

- Never block the main (interface) thread. No disk, network, process or system call runs there, not even a `stat` or a
  small read: do it on a worker and post the result back. Never do work in proportion to the data in a frame (sorts,
  full filters, passes over every item): compute it when the data changes, off the main thread, and keep it. This is
  obvious and not negotiable.
- Do not preserve backward compatibility. Remove obsolete paths instead of adding compatibility layers, fallbacks, or migrations.
- Before 1.0, nothing is kept for compatibility: a behaviour, a sentence, a format or an interface changes when a better one is designed. Do not copy an old behaviour only because it exists. A test that the change breaks is read to its cause; if the new behaviour is the right one, change the test, the guide and the changelog fragment, not the code.
- Choose the simplest implementation that fully meets current requirements. Avoid speculative abstractions, configuration, and indirection.
- Grow the system in layers. Start with the smallest end-to-end version that works.
- Add each capability to a product that already works. Never replace working behavior with unfinished complexity.
- Keep components modular and keep concerns separate.
- Prefer established, well-maintained libraries when they reduce complexity or improve reliability.
- Do not reimplement common functionality without a clear reason.
- Use existing project dependencies before writing an implementation or adding packages.
- If a system is good and more than one of my programs will use it, move it into trame. Make it generic and configurable, then use it from each program. Do not implement it again in each program.
- Write project automation (builds, checks, releases, site, screenshots, CI steps) as commands of the project's Formula tool. Run it with `./build/<tool> <command>`. A `build.sh` and a `build.bat` may stay as shortcuts: each only creates the build folder (the compiler does not) and passes its arguments to that command, with no other logic. Do not add other shell, batch, PowerShell, Python or Node scripts. Put the code that several tools share in trame.
- Check dependency documentation and types before deciding that a dependency lacks a capability.
- Make architectural decisions for the long term. Do not accept temporary solutions that require later replacement.
- Reorganise folders, files and the functions in them freely when another hierarchy fits better, in trame and in the programs.
- After a release of a program that nixconfig installs, once its CI is green: in nixconfig, run `git pull --rebase --autostash`, then `tack update <program>`, commit, push, then deploy house-desktop: `nh os switch --hostname house-desktop --target-host sacha@house-desktop -e passwordless --no-nom .`. `-e passwordless` runs the remote activation with `sudo` without a password prompt, which an agent cannot answer. Never activate the configuration of one host on another: nh refuses `--hostname` of another host without `--target-host`.

## Interface Design

- On one screen, say each piece of information once. A pill, a title, a sentence and a button must not repeat the same fact. Before you show a screen, check each line: if another element already says it, remove the line.
- Add a sentence only when it says something that the other elements do not say.

## Project Files

Every project has the same set of files. This rule applies to every project, whatever its language or its size.

- Before the first change in a project, check that it has each of these:
  - `CHANGELOG.md` and `changelog.d/` with a `README.md` that gives the fragment format (see Changelog).
  - `ROADMAP.md` (see Roadmap).
  - The intent folder with its `README.md` (see Intent).
  - The sections `## Changelog`, `## Roadmap` and `## Intent` in the `AGENTS.md` of the project.
  - The Nix flake and its checks (see Project Nix Setup).
- If one is missing, create it in the current work, in its own commit, before the commit of the requested change. Do not ask first.
- A change that a user can see always gets its fragment. If `changelog.d/` does not exist yet, create the set first. Never skip a fragment because the project has no changelog.
- Write these files in the language of the project's other documentation.
- If the project has no tool that checks or assembles these files yet, add that work to its `ROADMAP.md`.

## Changelog

- Keep a `CHANGELOG.md` at the root of each project. Use the [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) format and semantic versioning.
- If the project has no changelog, create it during the current work.
- Do not edit `CHANGELOG.md` by hand. Write each change that a user can see as one fragment: one file in `changelog.d/`, in the same commit as the change. Two branches then never change the same lines.
- Name a fragment `<yyyymmdd-hhmmss>-<subject>.md`. Line 1 is `type: <type>`, line 2 is empty, then the text of one entry. The type is Added, Changed, Deprecated, Removed, Fixed or Security.
- Start each entry with a short bold summary. Then say what changed for the user, not how the code changed.
- When you make a release, the project's tool moves the fragments into a new section of `CHANGELOG.md` with its version and its date, then deletes them. The tool also checks the format of the fragments and of the file.
- If a change has no effect that a user can see, write no fragment.

## Roadmap

- Keep a `ROADMAP.md` at the root of each project, next to `CHANGELOG.md`. It holds the planned work of that project. Do not keep a project's plans in a global to-do file.
- If the project has no roadmap, create it during the current work. There is no global to-do file: a plan that touches several programs goes in the roadmap of trame.
- Write plain Markdown that a reader understands without a tool: no YAML, no front matter, no metadata fields.
- Use this shape: the title `# Roadmap`, then the sections `## Now`, `## Next` and `## Later`, in this order. Each section is a list. Give no dates.
- An optional last section `## Maybe` holds what may be done one day and is not decided: each entry says the ways open and what each waits for.
- Start each entry with a short bold summary, then one or two sentences on what it gives the user. If a design exists, link its intent file in `src/md`.
- A work that touches several programs goes in the roadmap of trame.
- When a work is done, remove its entry in the same commit as its changelog fragment.
- The project's tool checks the format of `ROADMAP.md`, as it checks the changelog.
- When you apply this rule in a project for the first time, add a `## Roadmap` section to the `AGENTS.md` of that project. It states these rules for the project.

## Intent

Each project follows <https://srcmd.org>. Read that page before the first work on the intent of a project.

- The intent of a module, a feature, a data model or an API is Markdown in the repository, near the code. It is not documentation and not a formal specification. It records the thinking: the purpose, the design decisions, the alternatives that were refused and why, the subtle points.
- The default folder is `src/md`. If a project has no `src` folder, use its equivalent and name it in the `AGENTS.md` of the project.
- `README.md` of that folder is the entry point. It holds a technical overview, the important subtleties, and a section `## File Index`. Read it first.
- The file index lists and links every other file of the folder. Each line is one link and a short description. Paths are relative to the folder.
- The suggested subfolders are `features/`, `data/`, `api/` and `infrastructure/`. Each is optional.
- Keep a high ratio of signal to noise. Omit what the code shows. Keep what a reader cannot find in the code.
- Do not put documentation for a user, a formal specification or a process document in that folder. Link to it.
- Change the intent first. Then derive the code and the tests from it. A change of design changes its intent file in the same commit.
- A design that an agent writes during a session goes in that folder, not in a temporary folder outside the repository.
- If a project has no intent folder, create it during the current work and add the `## Intent` entry to its `AGENTS.md`.
- A folder `tmp` listed in `.gitignore` can hold the plans in progress.

## Descriptions

- A project's description (GitHub, README tagline, site, package metadata) says what the application does for its user.
- Do not name platforms, operating systems, languages, or other technical parts in it. Say those further down, where a reader needs them.

## Live Tweeting

- If work produces a visible, working milestone worth showing on `@sachahjkl`, load the `live-tweeting` skill before posting.

## Project Nix Setup

- At the start of work in each project, inspect its Nix flake and development checks.
- If the flake is absent or incomplete, load the `nix-project` skill and complete it during the current work.
- Set `package = pkgs.prek` for `cachix/git-hooks.nix`. Do not use the Python `pre-commit` runner.
- Use FlakeHub URLs when available: `0.2611` for Nixpkgs 26.11, `0.1` for unstable, with secondary inputs following `nixpkgs`.

## Model Selection

- Use `opencode-go/deepseek-v4.1-flash` for builds. This model costs less than the default model.
- Also use `opencode-go/deepseek-v4.1-flash` in a subagent for mechanical chores that need little judgement: move or rename files, update links and paths, split a list into files, apply a rename across a project, fill a template. Give it exact instructions, then review its result.
- Use `claude-agent/fable` (Fable 5.2) sparingly for planning in a subagent.
- Never use Opus for any task, including planning, code generation and subagents.
- Use the session's selected non-Opus model for coordination, design decisions and final review.
- Delegate well-defined implementation tasks to the latest standard OpenAI Sol model to limit cost. Also use Sol when progress stalls.
- Check the OpenAI model catalogue before delegation. Select the newest active Sol release, currently `openai/gpt-6.2-sol`.
- Give each executor a clear scope, acceptance criteria and tests. Do not repeat its work while it runs.
- Use the exact model IDs above for builds, mechanical chores and planning.

## Subagent Work

- Work normally when the approach is clear. When exploring several approaches can improve the solution, launch 5 to 20 `opencode-go/deepseek-v4.1-flash` subagents in parallel.
  Start as soon as the problem benefits from a broad search. Do not wait until progress stalls.
  Match the group size to the number of independent questions.
- Give each researcher a distinct question or approach. Cover both working implementations and academic research.
  Ask for primary sources, limits and a way to test each claim.
- Continue independent work during the search. Compare the findings, resolve contradictions and test the most promising approaches against the project requirements.
- A subagent that writes code compiles it and runs the fast tests of what it changed before it reports, until both pass. It does not run the long tests (a machine, a full check), commit, or merge.
- The parent session is the coordinator. It reviews the code of each subagent, or sends the review to a new review subagent for a fresh context.
- The coordinator runs the final build and tests, then commits and merges.
- If the review or the build finds problems, the coordinator starts a new round: it sends the corrections to a code subagent, then reviews and builds again.
