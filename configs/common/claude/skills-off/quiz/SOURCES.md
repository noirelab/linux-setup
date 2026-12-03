# What to ask about a pull request

Read for step 2 of [`SKILL.md`](SKILL.md) when the source is a PR. Ask about the **system** the diff changes, not only its lines.

- **Decisions and trade-offs**: why this way, the alternative, what is lost.
- **Failures**: a dependency down, failing halfway, running twice, arriving out of order.
- **Numbers and limits**: where each constant, timeout, size or limit comes from.
- **Consistency and concurrency**: the source of truth, what can disagree and for how long, two operations at once.
- **Impact**: who is affected, what can break outside the diff.

Spend questions on decisions; renames, translations and formatting carry none.

Review comments: `gh api repos/{owner}/{repo}/pulls/<n>/comments`.
