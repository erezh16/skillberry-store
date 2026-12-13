# Manual check: update channels for an installed skill

A quick, hands-on check that a skill stored in SBS reaches an agent through each
delivery venue, and that a new version of the skill reaches it too. Each venue
uses a different update mode:

| Venue | How the agent gets the skill | How it gets an update |
|---|---|---|
| **npx** | `npx skills add <store>/pub/update-check` | **manual**: you run `npx skills update` |
| **CLI** | `sbs export-anthropic-skill`, unzipped into the agent | **manual pull**: you export again |
| **vNFS (WebDAV)** | a WebDAV server that follows the skill, mounted into the agent with `rclone` | **automatic** (`update_policy=auto`) |
| **vMCP** | a vMCP server that follows the skill, connected as an MCP server | **approved**: held as pending until you click **Apply update** in the GUI (`update_policy=notify`) |

The skill under test, `update-check`, has one tool, `sbs_check_version`. It
returns, and as a script prints, `update-check vN`. The skill's description says
`VERSION vN`. So at every step you can see both which version an agent has and
that the agent can actually use it.

**Time:** about 10 minutes for the one-time setup, then about 10 minutes for the
check itself.

## The scripts

All in this directory; run them from anywhere.

| Script | What it does |
|---|---|
| `00-setup-fedora.sh` | One-time setup: packages, the Python 3.11 venv, the UI and CLI builds |
| `01-start-store.sh` | Starts a **fresh** store (empty data) on `http://localhost:8000` |
| `02-publish.sh N` | Publishes version N of the skill (a new tool version and a new skill version) |
| `03-install.sh [venue]` | Installs the skill into a fresh agent per venue (`npx`, `cli`, `webdav`, `vmcp`, or all) |
| `04-proof.sh [venue]` | **The proof**, per venue: installed version, the output of using it, and what the store serves |
| `05-npx-update.sh` | The npx agent's manual update (`npx skills update`) |
| `06-apply-vmcp.sh` | Approves the vMCP update from the CLI. Optional: the walkthrough uses the GUI |
| `99-cleanup.sh [--all]` | Unmounts and stops the store; `--all` also deletes `~/sbs-update-check` |

Everything they create is under `~/sbs-update-check/`. Set `CHECK_DIR` to move it,
and `SBS_PORT` if port 8000 is taken; see `env.sh`. Each agent is a Claude Code
project directory, `~/sbs-update-check/agents/<venue>/`. For the file venues, the
skill sits in `.claude/skills/update-check/`.

## 0. One-time setup (Fedora 44)

```bash
git clone -b update-channel https://github.com/erezh16/skillberry-store.git
cd skillberry-store
docs/check-update/00-setup-fedora.sh
```

This needs `sudo` for `dnf`. It installs `git make uv golang nodejs npm rclone
fuse3 jq curl`, creates `.venv` with Python 3.11 (Fedora's own 3.14 is too new for
the store's NFS library; `uv` fetches 3.11), runs `make install-requirements` and
`make ui-build`, and builds the `sbs` CLI for this machine (`make cli-dist`) so
that the store can serve it.

## 1. Start a fresh store and publish version 1

```bash
cd docs/check-update
./01-start-store.sh
./02-publish.sh 1
```

**GUI check:** open <http://localhost:8000/ui/> and go to **Skills**. `update-check`
is listed, and its page shows the description "…VERSION v1…" and the tool
`sbs_check_version`.

## 2. Install it into fresh agents

```bash
./03-install.sh
./04-proof.sh
```

`03-install.sh` installs the skill in four ways:

- **npx:** runs the install command the store hands out (`_npx_install`).
- **CLI:** downloads `sbs` from the store (`/cli/download`) and runs
  `sbs export-anthropic-skill update-check`.
- **WebDAV:** creates the vNFS server `check-webdav` with
  `skill_uuid_or_name=update-check`. A name means "follow". The policy is `auto`.
  The script then mounts the server on the agent's `.claude/skills/update-check/`.
- **vMCP:** creates the vMCP server `check-vmcp`, following the skill with policy
  `notify`, and writes the agent's `.mcp.json`.

**Expected proof:** all four venues report `OK: installed and usable, v1`. For
each one, `installed` (from the agent's copy of `SKILL.md`, or what the vMCP
serves) and `used` (the output of running the tool) agree on `v1`.

**GUI check:**

- **Virtual NFS Servers:** `check-webdav` is labelled **Follows**.
- **Virtual MCP Servers:** `check-vmcp` is labelled **Follows**.
- Open `check-vmcp`. The served-version panel says "Follows **update-check**",
  policy **Notify**, and the served version is v1's UUID; `04-proof.sh` prints
  that UUID next to `v1`.

## 3. Publish version 2

```bash
./02-publish.sh 2
./04-proof.sh
```

**Expected proof:** each venue does what its update mode says.

| Venue | Reports | Why |
|---|---|---|
| npx | `v1` | waits for you to run `npx skills update` |
| CLI | `v1` | waits for you to pull again |
| WebDAV | **`v2`**, within seconds | follows with policy `auto`: the mounted files changed under the agent, with no remount. `.sbs-version.json` names v2 |
| vMCP | `v1`, and `store: … PENDING <v2 uuid>` | follows with policy `notify`: v2 waits for approval |

**GUI check:**

- **Virtual MCP Servers:** `check-vmcp` now also shows **Update available**.
- On `check-vmcp`'s page, an info alert, "A newer version is available", offers
  an **Apply update** button.
- `check-webdav`'s page shows v2's UUID as the served version.

## 4. Approve the vMCP update in the GUI

On `check-vmcp`'s page, click **Apply update**. Then:

```bash
./04-proof.sh vmcp
```

**Expected:** `vmcp` reports `v2`, `tools/call sbs_check_version -> update-check v2`,
and `nothing pending`. The server kept its port, so the agent's `.mcp.json` is
unchanged. In the GUI, "Update available" is gone. (Without the GUI:
`./06-apply-vmcp.sh`.)

## 5. Update the manual venues

```bash
./05-npx-update.sh      # npx skills update, in the npx agent
./03-install.sh cli     # pull again with the CLI
./04-proof.sh
```

**Expected:** all four venues report `OK: installed and usable, v2`. That's the
end of the check.

## Optional: use the skill from a real agent

`04-proof.sh` runs the skill's tool the way an agent would. To see an actual agent
use it, run Claude Code in an agent directory at any step. The answer should match
what `04-proof.sh` printed for that venue at that moment.

```bash
# npx, cli or webdav: the skill is in the project's .claude/skills/
cd ~/sbs-update-check/agents/npx
claude -p "Use the update-check skill: run its script and reply with exactly what it prints." \
  --allowedTools "Bash(python3:*)"

# vmcp: the skill's tool comes from the vMCP server in .mcp.json
cd ~/sbs-update-check/agents/vmcp
claude -p "Call the sbs_check_version tool and reply with exactly what it returns." \
  --mcp-config .mcp.json --strict-mcp-config --allowedTools mcp__update-check__sbs_check_version
```

## Clean up

```bash
./99-cleanup.sh          # unmount, stop the store
./99-cleanup.sh --all    # ...and delete ~/sbs-update-check
```

`01-start-store.sh` always starts from an empty store, so to repeat the check, run
`./99-cleanup.sh --all`, then go back to step 1.

## Troubleshooting

- **"something already answers on http://localhost:8000"**: another store is
  running. Stop it, or use another port: `export SBS_PORT=8100` before every script.
- **The WebDAV mount failed**: `rclone mount` needs FUSE (`sudo dnf install fuse3`).
  `04-proof.sh` then reads the same files over HTTP, which still proves what the
  server serves, but the agent directory has no skill in it.
- **The store did not start**: see `~/sbs-update-check/store.log`.
- **The CLI download fails** (404 or "not available"): the CLI was not built.
  Re-run `make cli-dist CLI_PLATFORMS=linux-amd64` (or `linux-arm64`) in the repo
  and restart the store.
- **NFS** (the other vNFS protocol) is not part of this check; it needs root to
  mount. To try it, create a server with `protocol=nfs` and see the mount command
  in the README's *Virtual NFS Servers* section.
