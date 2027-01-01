# Plugin steps for the owner

These steps change nothing in the repository. You run them, and you can leave any of them out. Checked against the Claude Code docs on 01/01/2027: [plugins synced from claude.ai](https://code.claude.com/docs/en/plugins/loading#plugins-synced-from-claude-ai). Not yet tried with real plugins.

## 1. Turn three plugins off in this project only

`pr-review-toolkit`, `feature-dev` and `code-review` offer their own reviewers and build steps, which compete with `build-slice`, `commissar` and `inquisitor`. All three come from your claude.ai account.

Do not use the `/plugin` menu or a plain `claude plugin disable` for this. For these plugins both turn the plugin off in every project.

In your own terminal, go to this project's folder and run:

```bash
f=.claude/settings.local.json; t=$(mktemp)
[ -f capabilities/cap.sh ] && { [ -s "$f" ] || echo '{}' > "$f"; } &&
  jq '.enabledPlugins += {"pr-review-toolkit@synced": false, "feature-dev@synced": false, "code-review@synced": false}' "$f" > "$t" &&
  cat "$t" > "$f" && jq .enabledPlugins "$f" || echo "Not done. Are you in the bc-guides-factory folder?"
```

It should print the three names with `false`. Your other settings stay as they are. The file is private to this computer and Git ignores it.

The commands leave a copy of your settings in the temporary folder, which macOS clears by itself. To delete it now, run `rm "$t"` in the same terminal.

Then check:

1. Start a new Claude Code session in this project and type `/`. `/feature-dev:feature-dev`, `/code-review:code-review` and `/pr-review-toolkit:review-pr` should be gone. The plain `/code-review` is built in and stays. Then ask Claude which subagents it can use: no name should start with `pr-review-toolkit:` or `feature-dev:`.
2. Start a session in another project. All three should still be there.

If they still load here, the private file is not enough. The docs name the shared file, `.claude/settings.json`, for this. That file is protected and committed, so ask for it as a change of its own. Do not turn the plugins off everywhere unless you want that.

To undo it, run the same lines with this `jq` filter: `del(.enabledPlugins["pr-review-toolkit@synced", "feature-dev@synced", "code-review@synced"])`

## 2. Correct one line in `office-hours`

Line 48 of the skill sends a finished plan "straight to premises and alternatives". That skips its own step 3, "Competitive analysis (always)".

Change it where you edit the plugin, not in the copy under `~/.claude/plugins/synced/`, because the next sync could replace that copy.

Old line:

```text
If the user already has a fully formed plan, keep only a short reality check here and go straight to premises and alternatives.
```

New line:

```text
If the user already has a fully formed plan, keep only a short reality check here, then go on to the competitive analysis, the premises and the alternatives.
```
