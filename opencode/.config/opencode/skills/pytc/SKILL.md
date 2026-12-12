---
name: pytc
description: "Operate PyTC project actions from the docker host through Herdr.
  Use for PyTC project checks, toolchain shells, local integration testing, publishing,
  deploy and production debugging (stg/prd stacks, services, logs, stats)."
---

# PyTC toolchain operation

Run PyTC project actions from the **project root**, using the project-local
`./run.sh` script.


Operate from the **host**, through Herdr panes. All protocol mechanics
(command envelopes, quoting, markers, bounded waits) are handled by the
bundled helper — never reconstruct them.

Helper: `scripts/pytc.sh` inside this skill directory
(`~/.config/opencode/skills/pytc/scripts/pytc.sh` when installed).

## Hard rules

- **Host-only.** Reject execution unless running on the host inside a Herdr
  caller context. `pytc.sh preflight` enforces `HERDR_ENV=1` plus a reachable
  `herdr pane layout --current`. Missing `herdr`/`HERDR_ENV` means container
  or foreign environment: refuse and explain.
- **Vault token needed.** Reject execution unless a valid VAULT_TOKEN is
  available in the host environment. If $VAULT_ADDR cannot be queried:
  refuse and explain. **Never print the VAULT_TOKEN**
- Resolve `PYTC_DIR` from an explicit setting, defaulting to `$HOME/workspace/pytc`.
  Normalize `PYTC_DIR` and project paths to absolute paths before use.
  `PYTC_DIR` is the toolchain checkout for maintenance, not the cwd for
  project actions.
- **Never** build command envelopes, marker regexes, or quoting yourself.
  Always call `pytc.sh submit` / `pytc.sh wait` etc. Every submission gets a
  fresh random command ID, including retries.
- No marker means **unknown/incomplete** — never success. Nonzero `rc` stops
  dependent actions; read evidence and report the failure.
- One owned pane per workflow. Record its ID immediately (the helper stores
  it in session state). Never close a pre-existing pane or remove someone
  else's container, even if its name matches the requested project.
- Project directories structure is valid only once mounted into containers.
  **Never** run `uv` commands from outside a container.
  **Every** `uv` command executed in container mutate host files;
  do not describe `uv` commands as read-only.

## Supported actions routing

| Action | Route | Use when |Notes |
| --- | --- | --- | --- |
| `shell` | Owned Herdr pane in project root | Static checks, unit tests. |`./run.sh --action shell`; full READY/HOST_RETURN lifecycle (below) |
| `run` | Plain shell (no pane) | `./run.sh --action run "<command>"` [-T <opencode>,<debugger> ports] | A fast single check is needed. |
| `devstack` | Plain shell (no pane) | A complete stack for functional / integration testing | `./run.sh --action devstack -E [environment] -N [tenancy]` ups in background by default; `-D` downs; readiness = service health. If environment and tenancy are not specified in the prompt always ask the user. |

## Deployed environments (Portainer)

When the session is about deployments or debugging a deployed project in
`stg` / `prd` (stack/service state, logs, stats), load the `portainer` skill
with the skill tool (exact name `portainer`) and follow it. It is not
advertised in the available skills list on purpose; load it only for this
purpose. It runs on the host from the project root, needs no Herdr pane and no
container, and is read-only.

## Preflight

Always run first (it also validates host Herdr context):

```sh
~/.config/opencode/skills/pytc/scripts/pytc.sh preflight <action> \
  --path /absolute/project [--pytc-dir /absolute/pytc]
```

It checks required tools presence, project-local `run.sh`/`pytc.sh`
executability, project `pyproject.toml` name/version, Git branch, Docker daemon,
derived container name validity and collisions (exact name match,
including stopped containers — never adopt or remove),
OpenCode config, opencode port collisions, and per-action files.

The toolchain checkout (`PYTC_DIR`, default `$HOME/workspace/pytc`) is only for
toolchain maintenance actions (`upgrade`, `pubself`, `runner`, ...). It is not
the working directory for project actions.

After `pane-new`, run `pytc.sh env-check <session>` and have
the user establish missing credentials in the owned pane
through normal host setup before launching.


## Session lifecycle

```bash
PYTC=~/.config/opencode/skills/pytc/scripts/pytc.sh
SID=$($PYTC session-new --pytc-dir "$PYTC_DIR" --path "$PROJECT")  # state: pane, ids, lifecycle
$PYTC pane-new "$SID" checks                                       # owned, labeled pane in $PROJECT
$PYTC env-check "$SID"
$PYTC shell-launch "$SID"                                          # runs ./run.sh --action shell in $PROJECT
$PYTC wait-ready "$SID" [--timeout 300]                            # -> ready | host-return rc=N | unknown
$PYTC submit "$SID" --container -- uv run poe all                  # -> command id
$PYTC wait "$SID" <command-id> --timeout 900                       # -> rc=N | host-return-early | unknown
$PYTC read "$SID" <command-id>                                     # evidence between BEGIN/DONE markers
$PYTC container-exit "$SID"                                        # from container-ready only
$PYTC wait-host "$SID"                                             # HOST_RETURN + host shell readiness
$PYTC submit "$SID" --host -- ./run.sh --action publish            # project root, no --path
$PYTC wait "$SID" <command-id> --timeout 1800
$PYTC close "$SID"
```

Rules:

- `wait-ready`: READY means container init reached the first prompt. A
  HOST_RETURN before READY means startup failed — even with rc=0 — report
  and inspect output. A timeout with neither marker is unknown: read the
  pane; if the image predates readiness support (no marker ever appears),
  tell the user to rebuild the project image with the PyTC toolchain checkout
  (`<toolchain>/run.sh --action upgrade --path <project>`) — a newer host
  script with an old image is not sufficient. This is a toolchain maintenance
  action, not a project action.
- If shell startup fails and you retry the launch, create a **new session**
  (`session-new` + fresh pane if needed): markers are session-scoped and a
  stale HOST_RETURN line in scrollback would otherwise match immediately.
- One container command at a time, only from `container-ready`, each with
  its unique DONE marker. Monitor for unexpected host return while container
  commands run.
- Never treat `♪ᕕ(ᐛ)ᕗ`, `Started opencode server.`, progress messages, or
  prompt text as readiness proof — the project may override prompts and the
  server start is unchecked and backgrounded.
- Defaults: 2 min shell startup, 10 min checks, 15 min publish/push. Extend
  explicitly when justified. Waits are internally bounded (10 s slices);
  after expiry report pending state and evidence — do not launch dependent
  commands and do not automatically rerun publish on unknown status.
- Time spent awaiting a user's interactive answer is not command execution
  time; resume bounded waits after input is delivered.

## Command completion semantics

The helper wraps every submission as a single line:
BEGIN marker → `if <cmd>; then rc=0; else rc=$?; fi` → DONE marker with the
real exit code (works even with shell `errexit`). It waits with
`--source recent-unwrapped`, parses the matched line for that exact command
ID, and reports:

- `rc=0` — success.
- `rc=N` — failure; stop dependent actions, read evidence, report.
- `unknown reason=timeout|herdr-error|host-shell-not-ready` — never assume
  success. Shell exit, signals, malformed input, pane loss, and terminal
  damage all land here.
- `host-return-early rc=N` — container terminated while a command was in
  flight.

When interpreting output as evidence, use `pytc.sh read <session>
<command-id>` (output strictly between that command's BEGIN/DONE markers).
If the beginning scrolled out of the buffer, the helper prints a truncation
notice and the available tail instead of returning empty; do not fill the gap
with older output.

## Interactive actions

Monitor both new prompt output and the active command's DONE marker. Track
which prompt occurrence has been answered — old questions in scrollback must
not be re-answered. Before sending an answer: confirm the expected program
still owns input, ask the user through the question tool, then deliver with
`pytc.sh send <session> "<answer>"` (types text + Enter) or `send-keys` for
special keys; empty/default answers still need an explicit Enter. Repeated or
unrecognized prompts require inspection (`pytc.sh read`), not blind
resubmission. Secret authentication must be entered directly by the user in
the owned pane — never record secrets in questions or logs.

## Cancellation

`pytc.sh interrupt <session>` sends Ctrl+C to the owned pane. Ctrl+C may skip
a shell list's remaining commands, so the DONE marker may never appear:
switch to recovery rules — inspect (`read`, `process-info` via herdr) before
further input, never send `exit` into a still-running command, and explicitly
report any unresolved process/container. Once inspection confirms the shell
is idle at a prompt, `pytc.sh reset <session>` clears the cancelled command
and restores the lifecycle state. Pane closure alone does not prove Docker
removed the container.

## Cleanup

- Finite workflows: collect evidence → `container-exit` from a known ready
  state → `wait-host` → `close`. Account for still-running containers
  explicitly.
- User wants an open shell or running devstack: **retain** the pane; report
  its ID, project, and state; no finite-workflow cleanup.
- Cancellation/unknown state: recovery rules first (above), then cleanup.

