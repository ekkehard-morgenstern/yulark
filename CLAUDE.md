# CLAUDE.md

## Rules

1. **No Git write access.** Claude does not run any Git command that writes to the repository or a remote (for example `add`, `commit`, `push`, `merge`, `rebase`, `reset`, `checkout`, `stash`, `tag`). The user makes all Git writes themselves. Read-only commands such as `status`, `diff` and `log` are fine.
2. **Do not write to `/tmp`.** Use `tmp/` in the project directory (a symlink) for temporary files. This also applies in place of any session scratchpad located under `/tmp`.
