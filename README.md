# slack-digest

Daily Slack channel digest — reads monitored channels, clusters messages by topic, extracts decisions and action items, and posts a structured summary every morning.

## Workflow Diagram

```
                    ┌─────────────────────────────────────┐
                    │  morning-digest (cron: 0 7 * * 1-5)  │
                    └──────────────────┬──────────────────┘
                                       │
                                       ▼
                            ┌─────────────────────┐
                            │  collect-messages   │  haiku
                            │  (Slack MCP fetch)  │
                            └──────────┬──────────┘
                                       │
                                       ▼
                            ┌─────────────────────┐
                            │   check-volume      │  haiku  ← decision
                            └──────────┬──────────┘
                        [sufficient]   │   [empty]
                                       │      └──────────→ skip (log only)
                                       ▼
                            ┌─────────────────────┐
                            │  cluster-topics     │  sonnet
                            │  (sequential-think) │
                            └──────────┬──────────┘
                                       │
                                       ▼
                            ┌─────────────────────┐
                            │  summarize-topics   │  opus
                            └──────────┬──────────┘
                                       │
                                       ▼
                            ┌─────────────────────┐
                            │   review-digest     │  opus   ← decision
                            └──────────┬──────────┘
                    [publish]          │   [revise] ──→ summarize-topics (max 2)
                                       ▼
                            ┌─────────────────────┐
                            │  compile-digest     │  sonnet
                            │  (markdown + Slack  │
                            │   Block Kit payload)│
                            └──────────┬──────────┘
                                       │
                                       ▼
                            ┌─────────────────────┐
                            │  publish-digest     │  haiku
                            │  (post + archive)   │
                            └─────────────────────┘

                    ┌─────────────────────────────────────┐
                    │  weekly-rollup (cron: 0 8 * * 1)    │
                    └──────────────────┬──────────────────┘
                                       │
                         ┌─────────────┴──────────────┐
                         ▼                            ▼
               aggregate-week (sonnet)       publish-weekly (haiku)
```

## Quick Start

```bash
cd examples/slack-digest

# Set required credentials
export SLACK_BOT_TOKEN="xoxb-your-bot-token"
export SLACK_TEAM_ID="T0XXXXXXXXX"

# Edit channel configuration
vi config/channels.yaml

# Start the daemon — digest runs automatically at 7 AM on weekdays
ao daemon start --autonomous

# Or trigger a digest manually
ao workflow run daily-digest

# Watch live execution
ao daemon stream --pretty
```

## Agents

| Agent | Model | Role |
|---|---|---|
| **message-collector** | claude-haiku-4-5 | Reads configured Slack channels via Slack MCP, fetches messages from the last 24 hours, normalizes into structured format |
| **topic-clusterer** | claude-sonnet-4-6 | Groups messages into coherent topic clusters using sequential-thinking; classifies each cluster as key-decision, action-item, discussion, fyi, or noise |
| **summarizer** | claude-opus-4-6 | Writes high-quality summaries for each cluster; extracts decisions, action items, and notable mentions; self-reviews before publishing |
| **digest-writer** | claude-sonnet-4-6 | Compiles summaries into a polished markdown digest and a Slack Block Kit payload for rich display |
| **digest-publisher** | claude-haiku-4-5 | Posts the digest to the configured Slack channel; archives daily data for weekly rollup trend analysis |

## AO Features Demonstrated

1. **Scheduled workflows** — daily cron at 7 AM weekdays, weekly rollup on Monday morning
2. **Decision contracts** — `check-volume` (sufficient/empty), `review-digest` (publish/revise)
3. **Rework loops** — review phase loops back to summarize-topics if quality fails (max 2 attempts)
4. **Multi-agent pipeline** — 5 specialized agents with distinct models matched to task complexity
5. **MCP server integration** — Slack MCP for real channel reads and message posting
6. **Sequential thinking** — structured multi-pass reasoning for topic clustering
7. **Model variety** — haiku for I/O, sonnet for reasoning, opus for quality writing
8. **Filesystem archiving** — daily digests archived to `data/history/` for weekly rollup aggregation

## Requirements

### API Keys / Credentials

| Variable | Description |
|---|---|
| `SLACK_BOT_TOKEN` | Slack bot token (`xoxb-...`) — needs `channels:history`, `channels:read`, `chat:write` scopes |
| `SLACK_TEAM_ID` | Your Slack workspace ID (`T0XXXXXXXXX`) |

### Slack App Setup

1. Create a Slack app at https://api.slack.com/apps
2. Add bot token scopes: `channels:history`, `channels:read`, `chat:write`, `users:read`
3. Install app to your workspace
4. Invite the bot to each monitored channel: `/invite @your-bot-name`
5. Copy the Bot User OAuth Token and Team ID to your environment

### Configuration

Edit `config/channels.yaml` to:
- Add your actual channel IDs (find them in Slack channel settings)
- Set the `digest_channel` where summaries will be posted
- Adjust `lookback_hours`, timezone, and filter preferences

Edit `config/importance-rules.yaml` to customize:
- Keywords that mark messages as decisions or action items
- Reaction emoji that signal importance
- Engagement thresholds for discussion classification

## Directory Structure

```
slack-digest/
├── .ao/workflows/
│   ├── agents.yaml          # 5 agent profiles
│   ├── phases.yaml          # 9 phases (daily + weekly)
│   ├── workflows.yaml       # daily-digest + weekly-rollup
│   ├── mcp-servers.yaml     # slack, filesystem, sequential-thinking
│   └── schedules.yaml       # morning-digest + weekly-rollup crons
├── config/
│   ├── channels.yaml        # Channels to monitor + digest channel
│   └── importance-rules.yaml # Keywords/reactions for classification
├── data/
│   ├── .gitkeep
│   └── history/             # Daily archived digests (for weekly rollup)
├── digests/
│   ├── .gitkeep
│   └── weekly/              # Weekly rollup markdown files
├── scripts/
│   └── cleanup-old-digests.sh
├── CLAUDE.md
└── README.md
```
