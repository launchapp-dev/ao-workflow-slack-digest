# Slack Digest — Agent Context

## What This Project Does

This is a daily Slack channel digest pipeline. It runs automatically every weekday morning at 7 AM, reads the last 24 hours of messages from configured Slack channels, clusters them by topic, extracts decisions and action items, and posts a structured digest back to a designated Slack channel.

A weekly rollup runs every Monday morning, aggregating the week's digests for trend analysis.

## Runtime Data Flow

```
config/channels.yaml          → message-collector  → data/raw-messages.json
data/raw-messages.json        → topic-clusterer    → data/clustered-topics.json
data/clustered-topics.json    → summarizer         → data/topic-summaries.json
data/topic-summaries.json     → digest-writer      → digests/YYYY-MM-DD.md
                                                      data/digest-payload.json
data/digest-payload.json      → digest-publisher   → (Slack post)
                                                      data/history/YYYY-MM-DD.json
                                                      data/digest-log.json
data/history/                 → digest-writer      → digests/weekly/YYYY-WXX.md
```

## Important Files

- `config/channels.yaml` — **Edit this first.** Contains the list of Slack channel IDs to monitor and the digest channel where summaries are posted. You must use real Slack channel IDs (format: `C01XXXXXXX`).
- `config/importance-rules.yaml` — Keywords and reactions used to classify messages as decisions, action items, FYIs, or noise. Tune this to your team's communication patterns.
- `data/` — Runtime directory. Contains temporary files during pipeline execution and the historical archive in `data/history/`.
- `digests/` — Output directory. Each day generates a `YYYY-MM-DD.md` file here. Weekly rollups go in `digests/weekly/`.
- `data/digest-log.json` — Append-only log of every digest run (date, counts, success/failure).

## Slack Credentials

The pipeline requires two environment variables:
- `SLACK_BOT_TOKEN` — Bot OAuth token starting with `xoxb-`
- `SLACK_TEAM_ID` — Workspace ID starting with `T`

The bot needs these Slack OAuth scopes: `channels:history`, `channels:read`, `chat:write`, `users:read`.

## Agent Responsibilities

- **message-collector** (haiku): Fast I/O — reads channel config, fetches messages via Slack MCP, writes raw-messages.json. Also checks volume and decides whether to proceed.
- **topic-clusterer** (sonnet): Groups messages into topics using sequential-thinking. Three-pass algorithm: thread-based, semantic, cross-channel.
- **summarizer** (opus): Core value-add. Writes high-quality summaries that busy people actually want to read. Also self-reviews output quality.
- **digest-writer** (sonnet): Formats summaries into the final markdown document and Slack Block Kit payload. Also handles weekly rollup aggregation.
- **digest-publisher** (haiku): Posts to Slack, archives data, updates the digest log.

## Key Design Decisions

- **Opus for summarizer** — this is the core value of the pipeline. Cheap on I/O (haiku), invest on quality (opus).
- **Self-review loop** — the summarizer reviews its own output before publishing. Max 2 revisions.
- **Empty check** — if fewer than 5 meaningful messages, skip the digest entirely to avoid noise.
- **Dual output** — markdown for archival/searching, Slack Block Kit for rich in-Slack display.
- **History archive** — each day's full data is preserved in `data/history/` enabling weekly rollups and future trend analysis.

## Troubleshooting

- **No messages collected**: Check that `SLACK_BOT_TOKEN` is valid and the bot is invited to each monitored channel.
- **Digest skipped**: The `check-volume` phase decided there weren't enough messages. Check `data/digest-log.json` for the skip record.
- **Publish failed**: The digest was compiled but Slack post failed. Check `data/digest-log.json` for `posted_successfully: false`. The markdown digest in `digests/` was still saved.
- **Review looping**: If the summarizer keeps hitting `revise` verdicts, check that `data/raw-messages.json` has substantive content to summarize.
