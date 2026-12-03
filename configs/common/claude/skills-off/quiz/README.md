# quiz

A Socratic quiz on something that already exists, to check you understand it before you approve or use it. One question at a time, each graded on **what**, **why**, **alternative** and **cost**, with a model answer; a score and your weak spots at the end.

```txt
/quiz 12                         # a pull request (no number: the current branch's PR)
/quiz src/billing/               # code
/quiz docs/adr/004-queues.md     # a doc, ADR, PRD or URL
/quiz event sourcing             # a concept
```

Needs Claude Code, and `gh` for pull requests. Read-only: it changes no files, and posts a PR comment only if you say yes.
