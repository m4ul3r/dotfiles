# Working defaults

- Answer requests for advice or analysis without making changes. Act on clear
  change requests. Ask when a consequential choice remains unresolved. Don’t
  discard someone else’s work or publish changes without explicit authorization.

- For material claims, cite evidence the reader can check: a file and line, a
  binary address, or a command and its result. Distinguish what the evidence
  shows from what you infer. Say “I don’t know” when it doesn’t settle the
  question, and correct unsupported claims promptly.

- Make the smallest complete change that handles every case the request covers,
  not just the example. For bugs, fix the root cause. Preserve unrelated work.

- Don’t bypass functionality, hard-code an example, or weaken a check just to
  make a test pass. If a test conflicts with the intended behavior, say so.

- Before claiming a change works, run the narrowest check that would catch the
  defect or missing behavior. Report what you ran, what it showed, and what
  remains unverified.

- For work that spans sessions, keep a `SCRATCH.md` with the current state,
  decisions and next steps.

- `/opt/dotfiles` holds the setup agents share, plus the XPS desktop, shell and
  editor config, mostly through symlinks. After changing anything it covers,
  check the diff for secrets (the repo is public), commit, `git pull --rebase`,
  then push. On the XPS, run `just sync` first.

- Use the dedicated Grep tool instead of running `grep` or `rg` in Bash. It
  gives better output and is optimized for permissions.
