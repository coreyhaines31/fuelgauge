<p align="center">
  <img src="FuelGauge/Assets.xcassets/AppIcon.appiconset/icon_256x256@2x.png" width="128" alt="Fuel Gauge icon">
</p>

<h1 align="center">Fuel Gauge</h1>

<p align="center">Know if you'll make it to reset. A free menu bar app that forecasts when you'll hit your Claude Code, Codex, Grok Bot, and Cursor limits.</p>

<p align="center">
  <a href="https://fuelgauge.app">fuelgauge.app</a> ·
  <a href="https://github.com/coreyhaines31/fuelgauge/releases/latest">Download</a> ·
  <a href="#install">Install</a> ·
  <a href="#first-run">First run</a> ·
  <a href="#command-line">Command line</a> ·
  <a href="#troubleshooting">Troubleshooting</a>
</p>

---

Your coding plan has limits: a 5-hour window, a weekly window, sometimes a monthly one. A percentage tells you how much you've used. It doesn't tell you whether, at the pace you're going, you'll run out before the window resets. Fuel Gauge does. It watches your pace and says, in plain words, "Makes it to reset" or "Runs out around 3:40p, 1h 20m early", so you can keep going, switch to a cheaper model, or save the big build for after the reset.

It's free, the source is on GitHub, and your usage never leaves your Mac.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/images/panel-dark.png">
    <img src=".github/images/panel-light.png" width="380" alt="The Fuel Gauge panel. Summary: Claude Code runs out today at 2:56p, 1 more running short. Claude Code card: 5-hour at 55%, runs out around 2:56p, 1h 30m early, with a chart from now to the run-out; weekly at 41%, makes it to reset. Grok Bot weekly at 89%, runs out early. Codex weekly at 9%, makes it.">
  </picture>
</p>

<p align="center"><sub>Shown with sample data.</sub></p>

## What it does

- **Forecasts each limit.** Learns your usual hours and weekday/weekend patterns for daily, weekly, and monthly limits, with recent activity adjusting the forecast. Short windows and sparse histories use recent pace. Learning is automatic and local.
- **Explains its assumptions.** Shows when a forecast uses your usual hours and when continuing the current session would run out sooner. Stale or conflicting readings say "Waiting for a reliable reading" instead of claiming you will make it.
- **Shows what it has learned.** Forecast details compares weekday and weekend usage by hour. Select an hour for its estimate and supporting observations; quiet hours, missing data, and estimates borrowed from other days stay distinct. Recent workload shows whether usage is heavier or lighter than usual.
- **Shows how predictions turned out.** In Forecast details, compare saved 1-, 6-, and 24-hour predictions with actual readings. Select a forecast to see its error and context; missed readings remain gaps, never zero usage.
- **Helps plan the next session.** Choose another 30 minutes to four hours at your current pace and check all tracked limits for a tool together. See which limit runs out first; sparse activity and usage after quota resets stay unknown.
- **Checks its predictions.** Open **Forecast details** for the current method, source freshness, schedule-learning progress, and measured error at 1, 6, and 24 hours. Predictions are recorded automatically on this Mac; scores appear after enough future outcomes arrive.
- **Tells you your budget.** "You can use up to 9% an hour and still make it." That's the number that changes how you work.
- **Lives in the menu bar.** A fuel pump fills with the fuel left in whichever limit is closest to running out. It turns orange when one will run out before it resets, and red when one is out.
- **Shows up inside Claude Code.** A strip under the prompt: `⛽ 5h 55% out ~12:05p · wk 41% ok`. If you already have a status line, it stays, with the forecast under it.
- **Warns you once.** Two fresh readings must confirm that a limit will run out at least 30 minutes before it resets. Optional alerts at 50%, 80%, and 95% used remain based on observed usage.
- **Works from Terminal.** The [`fuelgauge` command](#command-line) prints the forecast and exits with code 2 when a limit will run out, so an agent can check before starting a long task.
- **Keeps local history private.** No sign-in, no browser cookies, no Full Disk Access, no keychain, no telemetry. It goes online only to check for updates, to check Codex account usage and reset credits through your installed Codex CLI and read Claude's weekly, 5-hour, and Fable usage through your installed Claude Code (both on by default, off in Settings › Resets), and for Cursor if you turn it on.

## Install

Requires macOS 14 Sonoma or later.

**Homebrew:**

```sh
brew install --cask coreyhaines31/tap/fuelgauge
open -a "Fuel Gauge"
```

**Or download** `FuelGauge.dmg` from [Releases](https://github.com/coreyhaines31/fuelgauge/releases/latest), open it, and drag **Fuel Gauge** to **Applications**.

**Or ask your coding agent.** Paste this into Claude Code or Codex:

```text
Install Fuel Gauge on my Mac: run `brew install --cask coreyhaines31/tap/fuelgauge`, open Fuel Gauge, then run `fuelgauge install-statusline` and `fuelgauge status`. Then ask me whether future agent sessions should check Fuel Gauge before long tasks. Only if I say yes, append this to your own global instructions file (~/.claude/CLAUDE.md for Claude Code, ~/.codex/AGENTS.md for Codex), unless it's already there, and tell me which file you changed: Before starting a long or expensive task, run `fuelgauge status`. If it exits with code 2, a Claude Code, Codex, or Grok Bot limit is forecast to run out before it resets: tell me which one and when, and ask before starting, or switch to a cheaper model. `fuelgauge status --json` has the details.
```

## First run

Click the fuel pump in the menu bar.

| Tool | What to do | Where the numbers come from |
| --- | --- | --- |
| Claude Code | Click **Turn On** in the panel (or run `fuelgauge install-statusline`). | Claude Code passes its 5-hour and weekly limits to its status line after each reply. Fuel Gauge becomes the status line, saves each reading, and prints the forecast. Your `settings.json` is backed up first, and an existing status line keeps showing. Claude limits appear for Pro, Max, and Ultra plans (a verified Ultra account has no 5-hour limit, so only its weekly one shows). Fuel Gauge also asks your installed Claude Code for the same limits once an hour, so the weekly row stays current between replies. |
| Codex | Nothing. | Codex records its limits in its session logs in `~/.codex/sessions`. The last 8 days are read on first launch, so weekly forecasts start right away. |
| Grok Bot | Nothing. | Grok Bot saves its weekly usage on your Mac while it's open. |
| Cursor | Turn it on in **Settings › Tools** (it's off by default). | Cursor keeps no usage on your Mac, so Fuel Gauge asks cursor.com every 10 minutes, signed in with the Cursor app's own sign-in. Current Cursor plans have one weekly pool; legacy plans are monthly. |

Recent-pace forecasts need about 10 minutes of readings for a 5-hour limit, or 3 hours for a weekly limit. Until then a card says "Learning your pace". Choose which tools to track in **Settings › Tools**.

### Several accounts

If you run more than one Claude Code or Codex account by giving each its own config folder (`CLAUDE_CONFIG_DIR=~/.claude-work claude`, `CODEX_HOME=~/.codex-work codex`), add each folder in **Settings › Tools**. Fuel Gauge offers folders like `~/.claude-*` and `~/.codex-*` it finds with a sign-in or logs in them, or choose one with **Add Folder…**. Each account gets its own card, forecast, alerts, Fable check, and recorded resets, and the menu bar shows the tightest limit across all of them. For Claude Code, turn the status line on for each account; `fuelgauge statusline` reads `CLAUDE_CONFIG_DIR` to know which account a session is. Your first account keeps all its history.

## Reading a card

| Line | Meaning |
| --- | --- |
| **Makes it to reset, about 70% by then** | At your recent pace, you'll still have fuel when the window resets. |
| **Runs out around 3:40p, 1h 20m early** | At your recent pace, you'll hit the limit before it resets. |
| **Too early to call** | Your pace would run out before the reset, but you've used less than 10% of the limit. It becomes a warning, with alerts and exit code 2, from 10%. |
| **Out until 5:00p** | The limit is used up. |
| **Learning your pace** | Not enough readings yet. |
| **Waiting for a reliable reading** | Reports are too old or contradict one another. Open the tool and use it to refresh its limits. |
| Based on your usual hours and recent activity | A learned schedule is being used, including observed nights and weekends. |
| If you keep this session's pace | A conditional run-out estimate for continuing the current burst, separate from the main forecast. |
| Using 6% an hour | Your pace over the recent stretch: the last hour for a 5-hour window, the last day for a weekly one. |
| You can use up to 9% an hour | The fastest pace that still lasts until the reset. |

Forecasts are estimates. Schedule learning uses up to eight weeks of local readings and starts only after two weeks, with observed intervals covering at least half of the latest fortnight. It falls back to recent pace when coverage is sparse; missing hours are not assumed quiet. Reset credits are a separate fallback and are never assumed to be redeemed. See [how forecasting works](docs/forecasting.md).

## Command line

The app includes a `fuelgauge` command. Homebrew puts it on your PATH; otherwise use **Settings › General › Install…**.

```sh
fuelgauge status              # every limit, in plain words; exits 2 if one will run out before it resets
fuelgauge status --json       # the same, for scripts and agents
fuelgauge resets --json       # Claude's recorded Fable and weekly resets, and which one would help
fuelgauge history --days 2    # the readings behind the forecasts
fuelgauge backtest --days 7   # compare forecasts against observed history; local and read-only
fuelgauge install-statusline  # make Fuel Gauge Claude Code's status line
fuelgauge uninstall-statusline
```

**For agents.** Add this to `CLAUDE.md` or `AGENTS.md` (it's also under **Settings › General › Prompt for AI agents**):

```text
Before starting a long or expensive task, run `fuelgauge status`. If it exits with code 2, a Claude Code, Codex, or Grok Bot limit is forecast to run out before it resets: tell me which one and when, and ask before starting, or switch to a cheaper model. `fuelgauge status --json` has the details.
```

### Use Fuel Gauge from Claude Desktop

Download [`fuelgauge.mcpb`](https://github.com/coreyhaines31/fuelgauge/releases/latest/download/fuelgauge.mcpb) and double-click it (or drag it onto Claude Desktop) to install the Fuel Gauge extension. Then ask Claude things like *how much Claude Code do I have left?*, *will I hit my limit today?*, or *when does my Codex limit reset?*

The extension runs the `fuelgauge` tool from your installed Fuel Gauge app, so install Fuel Gauge first. It only reads (`status` and `history`), and its answers are trimmed short, since reading them uses the same limits. The source is in [`mcpb/`](mcpb/); `cd mcpb && npm install && npm run pack` builds `mcpb/dist/fuelgauge.mcpb`, and `npm test` calls every tool on your Mac.

## Token usage and cost

Choose **View usage** in the menu panel to see Claude Code and Codex usage on this Mac. Each tool card
also shows today's tokens and estimated API cost. Usage remains available even when no quota forecast exists.

- **Today / 7 days / 30 days:** daily token or cost charts, with an elapsed-period token comparison.
- **Token categories:** uncached input, output, cache reads, and cache writes. Recorded reasoning is included
  in output rather than added to the total again. Cache hit rate is the cached share of all prompt tokens.
- **Breakdowns:** tool, model, project directory, and session, sorted by token usage. Hover a project for its full path.
- **Cost:** USD equivalents at bundled standard short-context API rates, not your subscription bill.
  Long-context premiums, service tiers, regional adjustments, and tool fees are excluded. Unknown models
  show unavailable cost; mixed totals explicitly say “+ unpriced.” Cache writes without a recorded duration
  use the short-duration rate. Rates were checked October 30, 2026 against
  [OpenAI](https://developers.openai.com/api/docs/pricing) and
  [Anthropic](https://platform.claude.com/docs/en/about-claude/pricing).

The first import runs in the background and may take a few minutes for large histories. Later refreshes
read appended records and reuse a local cache. Claude streaming snapshots and copied Codex token events
are deduplicated. A missing or unreadable source does not erase cached history; read errors are shown in Usage.
This is local history, so remote tasks, other devices, deleted transcripts before the first import, and other
providers may be missing. It is independent of account-wide quota percentages.

Sources: `$CLAUDE_CONFIG_DIR/projects` (default `~/.claude/projects`), and `$CODEX_HOME/sessions` plus
`archived_sessions` (default `~/.codex`). Turn a tool off in **Settings › Tools** to stop importing and hide it.

Screenshots: [previous panel](.github/images/contrast-light.png),
[new panel](.github/images/usage-panel-light.png), [Usage light](.github/images/usage-light.png),
[Usage dark](.github/images/usage-dark.png).

## Privacy

Fuel Gauge reads local data: Claude Code's status line JSON and session logs, Codex's session logs, and Grok Bot's usage cache. It saves readings (tool, limit, percent, reset time) in `~/Library/Application Support/Fuel Gauge/Readings` for about two months. Local usage metadata (timestamps, model names, token counts, session identifiers, and project paths) is cached alongside them in per-session files under `usage-history-v1.json.files`, with about 61 days of usage events. The earlier `usage-history-v1.json` cache is imported on upgrade. Prompt and response text are not saved in that cache. Live prediction records are stored locally in `forecast-history-v1.json` for up to 60 days (10,000 records), containing quota readings, forecast metadata, and observed outcomes. It never signs in to anything, reads browser cookies, or asks for Full Disk Access, and it sends no telemetry. Your usage never leaves your Mac.

It goes online for four things:

- **Update checks**: Sparkle checks this repo's releases (off in Settings › General).
- **Codex usage and resets**: on by default, every 5 minutes it runs a compatible installed Codex CLI (`codex app-server`), which asks OpenAI for current account limits and reset credits. Turn automatic checks off in Settings › Resets. **Refresh usage** still checks once when requested; **OpenAI Usage** opens your usage dashboard.
- **Claude's weekly, 5-hour, and Fable usage**: on by default, once an hour it runs your installed Claude Code CLI (`claude -p` with its `get_usage` request), which asks Anthropic for your plan usage. It sends no prompt, so it uses no tokens, and runs with your hooks, MCP servers, settings, and tools off. Fuel Gauge does not read or store Claude's credentials. Turn it off in Settings › Resets.
- **Cursor**: only if you turn it on, every 10 minutes it asks cursor.com for your Cursor usage, using the sign-in the Cursor app stores.

## Troubleshooting

**No Claude Code card.** Turn on the status line (panel or `fuelgauge install-statusline`), then send Claude a message: readings arrive with each reply. Claude Code only shares limits on Pro, Max, and Ultra plans. Usage from Claude on the web or the desktop app shows up at the next hourly check (**Refresh** in Settings › Resets checks now) or your next Claude Code reply.

**"Learning your pace" doesn't go away.** It needs readings at least 10 minutes apart. For Claude Code that means a couple of replies 10 minutes apart; for Grok Bot, Grok Bot has to be open.

**The menu bar icon is missing.** On a crowded menu bar, macOS hides icons that don't fit beside the notch. Quit an app or two, or use a menu bar manager like [Coat Check](https://coatcheckformac.com).

**My old status line disappeared.** Run `fuelgauge uninstall-statusline` to put it back. A backup of your settings is at `~/.claude/settings.json.fuelgauge-backup`.

## Uninstall

Put Claude Code's status line back first, then remove the app:

```sh
fuelgauge uninstall-statusline
brew uninstall --cask --zap fuelgauge
```

Without Homebrew, drag **Fuel Gauge** from Applications to the Trash, and trash `~/Library/Application Support/Fuel Gauge`.

## Available usage resets

Open **Settings › Resets** to track resets you can redeem when you need more usage.

- **Codex:** Automatic account checks are on by default when Codex is tracked. Fuel Gauge asks a compatible installed,
  signed-in Codex CLI for current limits and reset credits every five minutes. **Refresh usage** updates both immediately,
  even with automatic checks off, and shows when usage was checked. Failed checks keep earlier readings and explain
  what went wrong. **OpenAI Usage** opens the account usage dashboard. Missing reset data is unknown, not zero.
  Turn automatic checks off in Settings › Resets; an explicit opt-out is preserved across updates.
- **Claude:** Claude has two kinds of limit reset. A **Fable reset** refills your Fable allowance and
  gives back what Fable used this week; a **weekly reset** resets your whole week. Open Claude Usage from
  the card, then save each count and its expiration in Settings › Resets. Claude Code's usage check
  doesn't include this balance (Claude Code asks for it only when you use `/limit-reset` or hit a limit,
  and doesn't save it), so the counts are manual; the card shows when you recorded them, and warns a
  week before a kind expires unused. Update them after using a reset or switching accounts.
- **Fable allowance:** Fable has its own weekly allowance inside Claude's week. Fuel Gauge reads it, how
  much of the week Fable took, and the whole week, from your installed Claude Code once an hour, and
  forecasts it like any other limit. When the week won't last, the card suggests the reset that fixes it: a Fable reset when
  giving back Fable's share is enough at your pace, otherwise a weekly reset. It never says a reset was used.
- **Grok Bot:** No saved-reset balance is currently tracked. Its documented additional usage credits
  are distinct from redeemable resets.

Fuel Gauge never redeems a reset. Codex account checks are on by default and contact OpenAI
through the Codex CLI using its existing sign-in. Reading Claude's usage is on by default and
contacts Anthropic through Claude Code using its existing sign-in. Fuel Gauge does not read or store
Codex or Claude credentials.

## Building from source

Needs Xcode 16 or later, [XcodeGen](https://github.com/yonaskolb/XcodeGen), and SwiftLint (`brew install xcodegen swiftlint`).

```sh
xcodegen generate
xcodebuild -project FuelGauge.xcodeproj -scheme FuelGauge -derivedDataPath build/DerivedData \
  DEVELOPMENT_TEAM="" CODE_SIGN_IDENTITY="-" build
open "build/DerivedData/Build/Products/Debug/Fuel Gauge.app"
```

The forecasting logic lives in `Packages/FuelGaugeCore` (`swift test` there). `swift run fuelgauge-dev` prints what the readers find on your Mac. Debug builds take `--demo` (sample data) and `--snapshot <file.png>`. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

Free to use. The source is available under the [Functional Source License 1.1, MIT Future License](LICENSE): you can read, modify, and use it for anything except a competing product, and each version becomes MIT two years after release. The name and icon are covered by [TRADEMARK.md](TRADEMARK.md).

Logos are trademarks of their owners and are used only to identify the tools Fuel Gauge reads. Fuel Gauge isn't affiliated with or endorsed by them. Sources and terms: [docs/third-party-marks.md](docs/third-party-marks.md).
