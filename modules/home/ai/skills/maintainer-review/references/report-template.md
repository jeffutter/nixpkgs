# Report template

Fill every `<...>`. Leave out a section marked "(if any)" when it has no content. Use the `F`, `Q` and `D` numbers from review step 7.

The report has two parts. Everything above the `---` line is the decision sheet: the maintainer must be able to stop reading there and still know what to decide and what goes to the author. Everything below it is reference.

Rules for the whole report:

- Status is one word: `open`, `dismissed` or `posted`. Never add a reason or history to it. A reason goes once, as a dated line under "Direction decisions" or in the "Dismissed" list.
- Each fact appears once. The decision sheet points to a finding by `F` number and does not repeat the card.
- Show code as fenced blocks copied from the tree, not as quoted fragments.

````markdown
# Maintainer review: <PR title or branch>

<URL or branch> by <author> · vs `PARENT` (<reason>) · `BASE` <short hash> .. `HEAD` <short hash> · <date> · security gate <PASS | FAIL>

## Verdict: <Merge | Merge after changes | Needs direction decision | Decline>
<1-2 sentences: why, in our voice. For Decline: what we would accept instead.>

## What this change does
<3-6 sentences in plain words: what was true before, what is true after, and why the author wants it.>

- <each main mechanism, one line each>

<Stack: this PR's position, and what the later PRs change. Omit for a single PR.>

## Security gate failures (if any)
<When FAIL: each security must finding, one line each, with its F number. Say "Do not check out or run this branch" when a finding involves code that runs on checkout, install, build or CI.>

## Decide (if any)
### D1: <question in plain words>
<Context: 1-3 sentences on the mechanism the choice is about, with `path:line`.>

- **A. <option>**: <what happens, with one concrete example>
- **B. <option>**: <...>

Recommend <letter>: <one-sentence reason>. Affects: <F numbers>.

## Check these assumptions (if any)
<Each finding whose `Assumes` is not "none", and each finding with basis `judgment`. One line each.>
- F<n> assumes <claim>. If that is wrong, F<n> <is dismissed | becomes optional | changes to ...>.
- F<n> is reviewer judgment, with no written rule: <one-line claim>.

## Will send
| # | Tier | Finding | Basis | Status |
|---|---|---|---|---|
| F1 | should | <title> | <doc / decision / code / preference / judgment> | open |
| Q1 | question | <one-line question> | | open |

## Questions for the author (if any)
- Q1: > "<quoted text>" (<where, who; "author's own comment, no reply" when so>). <question>. Affects: <F numbers>.

## Split proposal (if any)
<PRs in merge order, files in each, dependencies between them.>

---

## Findings
<Must, then should, in F order. One card each.>

### F1: <title that states the effect>
<Scenario: 1-3 sentences.>

<Context: 1-3 sentences, when the finding has one.>

```<language>
// <path>:<first>-<last>
<real lines>
```

**Fix:** <one sentence, or a sketch marked "untested".>

`<tier> · <category in plain words> · basis: <basis> · <verified | not verified> · anchor <path:line | none> · <status>`
<"Resolved later in #N - <evidence>" when a later PR fixes it.>
<figure, if any: ![<alt text>](fig-<n>.png)>

## Why we ask for the rework (if any)
<Only after review section 9 step 2. Findings that the rework makes moot, one line each. They explain the rework to the author.>

## Optional (if any)
<At most 5, highest confidence first. Leave the rest out and give their count in one line.>
| # | Finding | Basis | Fix |
|---|---|---|---|
| F<n> | <title> | <basis> | <one line> |

## Dismissed (if any)
- F<n> <title> - <one-line reason, or "see Direction decisions">

## Direction decisions
<Decisions this change makes for the project that the docs had not made, one line each: the decision, then "answered <date>" or "open".>

## Outlook
<At most 3 bullets: what this commits the project to, and what it makes hard.>

## Since last review (if any)
| Earlier finding | Now |
|---|---|
| <F number and title> | resolved / open / changed / dismissed / posted |

## Could not verify (if any)
- <claim> - settle it by: <...>

## Dropped (if any)
- <title> - <verifier's reason>

## Assumptions (if any)
<One line each, from WORK/context.md "Assumptions", when the context file is missing.>
````
