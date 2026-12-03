---
name: live-tweeting
description: |
  Post visible, working milestones to @sachahjkl on X through the browse tools.
  Load this skill whenever work produces a striking feature, UI change, hard bug
  fix, or notable release worth showing.
license: MIT
compatibility: claude-code codex gemini-cli opencode
---

# Live Tweeting

Post to `@sachahjkl` on X through the `browse` tools only when work produces something visible and striking: a new feature that works, a clean UI change, a hard bug found or fixed, or a release with a real highlight.

## Frequency and Threading

- Post at most a few tweets a day. Do not spam.
- Skip routine commits, small fixes, failed attempts, and unfinished work in progress.
- Start a new tweet by default. Do not search for an existing thread.
- Reply to a thread only when you posted it in the same session and the new tweet is its direct continuation.

## Content and Tone

- Show, do not explain. Attach a screenshot or short recording when the change is visual. Add a link to the repository, release, or site when it helps.
- Write in a purposeful, natural peer-to-peer tone. State what the thing is or does plainly; let the picture do the rest.
- Keep posts short, mostly English for tech, with lowercase starts.
  - Examples: `Announcing opencode native`, `@opencode beat you guys to going native (made with opencode desktop btw)`.
- Cut jokes, punchlines, metaphors, comparisons ("looks like a 1987 hifi amp"), backstory ("made X because Y"), feature lists, and winks ("VERY on purpose"). If a sentence sounds like a pitch or a bit, delete it. When in doubt, write less.
- Use no marketing words, no hashtags, no emoji, and no "excited to announce".

## Privacy and Reporting

- Never publish private content: no other people's messages or windows, no secrets, tokens, passwords, private paths, or private session contents.
- Inspect every screenshot before posting.
- After posting, report in the conversation what was posted along with its link.
