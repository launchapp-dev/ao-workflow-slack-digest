# Slack Digest — Workflow Plan

## Overview

A daily Slack channel digest pipeline. Connects to configured Slack channels via the Slack MCP server, reads the last 24 hours of messages, clusters them by topic, extracts decisions/action-items/key discussions, generates a structured daily digest, and posts the summary back to a designated digest channel. Archives each digest to the filesystem.

Runs on a daily cron schedule (every morning at 7 AM) via AO daemon.

---

## Data Flow

```
config/channels.yaml           ──→  message-collector  ──→  data/raw-messages.json
                                    topic-clusterer    ──→  data/clustered-topics.json
data/clustered-topics.json     ──→  summarizer         ──→  data/topic-summaries.json
data/topic-summaries.json      ──→  digest-writer      ──→  digests/YYYY-MM-DD.md
                                                            data/digest-payload.json
config/channels.yaml           ──→  digest-publisher   ──→  (posts to Slack digest channel)
data/digest-payload.json       ──→                          data/history/YYYY-MM-DD.json
```

---

## Agents

| Agent | Model | Role |
|---|---|---|
| **message-collector** | claude-haiku-4-5 | Reads Slack channels via Slack MCP, fetches last 24h of messages, normalizes into structured format |
| **topic-clusterer** | claude-sonnet-4-6 | Groups messages into coherent topics/threads using sequential-thinking, classifies importance |
| **summarizer** | claude-opus-4-6 | Writes concise, high-quality summaries for each topic cluster, extracts action items and decisions |
| **digest-writer** | claude-sonnet-4-6 | Compiles topic summaries into a polished daily digest document with sections |
| **digest-publisher** | claude-haiku-4-5 | Posts the digest back to the configured Slack digest channel and archives to filesystem |

### Model Rationale
- **haiku** for message-collector and digest-publisher: simple I/O tasks (read messages, post message) — fast and cheap
- **sonnet** for topic-clusterer and digest-writer: moderate reasoning for grouping and formatting
- **opus** for summarizer: highest quality for the core value — summaries people actually want to read

---

## MCP Servers

| Server | Package | Purpose |
|---|---|---|
| **slack** | `@modelcontextprotocol/server-slack` | Read channel messages, post digest summaries |
| **filesystem** | `@modelcontextprotocol/server-filesystem` | Read/write config, data, and digest files |
| **sequential-thinking** | `@modelcontextprotocol/server-sequential-thinking` | Structured reasoning for topic clustering |

---

## Phases

### Workflow: `daily-digest` (default, scheduled)

1. **collect-messages** — `message-collector` agent
   - Read config/channels.yaml for list of monitored channels
   - Use Slack MCP to fetch messages from each channel for the last 24 hours
   - For each message: capture author, timestamp, text, thread replies, reactions, attachments
   - Normalize into data/raw-messages.json
   - Skip bot messages and automated notifications (configurable in channels.yaml)

2. **check-volume** — `message-collector` agent (decision phase)
   - Count total messages collected
   - Verdict: `sufficient` (≥5 messages) → proceed | `empty` (0-4 messages) → skip digest for today
   - Prevents generating empty/useless digests on quiet days

3. **cluster-topics** — `topic-clusterer` agent
   - Read data/raw-messages.json
   - Use sequential-thinking to group messages into topic clusters:
     - Thread-based grouping (messages in same Slack thread = same topic)
     - Semantic grouping (unthreaded messages about the same subject)
     - Cross-channel grouping (same topic discussed in multiple channels)
   - Classify each cluster's importance: `key-decision`, `action-item`, `discussion`, `fyi`, `noise`
   - Filter out `noise` clusters
   - Write data/clustered-topics.json with: topic_id, title, importance, channel(s), messages[], participant_count

4. **summarize-topics** — `summarizer` agent
   - Read data/clustered-topics.json
   - For each topic cluster, produce:
     - One-paragraph summary (what was discussed, what was decided)
     - Extracted action items with: assignee (if mentioned), description, deadline (if mentioned)
     - Key decisions with: decision text, who decided, context
     - Notable mentions (@-mentions of people, links shared)
   - Write data/topic-summaries.json

5. **review-digest** — `summarizer` agent (decision phase)
   - Self-review the summaries for quality:
     - Are action items specific and actionable?
     - Are decisions clearly stated?
     - Is anything important from raw messages missing in summaries?
   - Verdict: `publish` → proceed | `revise` → loop back to summarize-topics
   - max_rework_attempts: 2

6. **compile-digest** — `digest-writer` agent
   - Read data/topic-summaries.json
   - Generate digest in two formats:
     - digests/YYYY-MM-DD.md — full markdown archive copy
     - data/digest-payload.json — structured payload for Slack posting
   - Digest sections:
     - Header: date, channels covered, message count, participant count
     - Decisions (most important first)
     - Action Items (table: assignee | task | deadline | source channel)
     - Key Discussions (summaries of important threads)
     - FYI / Announcements
     - Activity Stats (messages per channel, most active participants)
   - Slack payload uses Slack Block Kit formatting for rich display

7. **publish-digest** — `digest-publisher` agent
   - Read data/digest-payload.json
   - Use Slack MCP to post the digest to the configured digest channel (from config/channels.yaml → digest_channel)
   - Archive: copy data files to data/history/YYYY-MM-DD.json for trend tracking
   - Update data/digest-log.json with: date, channels_covered, message_count, topic_count, action_items_count

### Workflow: `weekly-rollup` (scheduled weekly, Monday morning)

1. **aggregate-week** — `digest-writer` agent
   - Read data/history/ for last 7 days of daily digests
   - Compile a weekly rollup: top decisions, outstanding action items, recurring topics, most active channels
   - Write digests/weekly/YYYY-WXX.md

2. **publish-weekly** — `digest-publisher` agent
   - Post weekly rollup to Slack digest channel
   - Include stats: total messages, decisions made, action items created vs completed

---

## Configuration Files

### config/channels.yaml
```yaml
# Channels to monitor for daily digest
monitored_channels:
  - id: "C01ABC123"
    name: "engineering"
    priority: high          # high-priority channels get their own section
  - id: "C01DEF456"
    name: "product"
    priority: high
  - id: "C01GHI789"
    name: "general"
    priority: normal
  - id: "C01JKL012"
    name: "random"
    priority: low           # low-priority channels are summarized briefly

# Where to post the digest
digest_channel:
  id: "C01MNO345"
  name: "daily-digest"

# Filtering
filters:
  skip_bots: true           # Ignore bot/app messages
  skip_automated: true      # Ignore CI/CD notifications, etc.
  min_thread_replies: 0     # Include all threads (0 = no minimum)
  lookback_hours: 24        # How far back to look

# Digest preferences
preferences:
  timezone: "America/New_York"
  digest_time: "07:00"      # When the digest runs
  include_stats: true
  max_fyi_items: 10         # Cap FYI section length
  mention_threshold: 3      # Highlight people mentioned 3+ times
```

### config/importance-rules.yaml
```yaml
# Rules for classifying message importance
keywords:
  key_decision:
    - "decided"
    - "we're going with"
    - "approved"
    - "final answer"
    - "ship it"
    - "let's do"
  action_item:
    - "TODO"
    - "action item"
    - "need to"
    - "please do"
    - "can you"
    - "by EOD"
    - "by Friday"
  fyi:
    - "FYI"
    - "heads up"
    - "just so you know"
    - "announcement"

# Reaction-based signals
reactions:
  important: ["eyes", "rotating_light", "pushpin", "star"]
  decision: ["white_check_mark", "heavy_check_mark", "thumbsup"]

# Thread engagement signals
engagement:
  high_engagement_threshold: 5   # 5+ replies = important discussion
  many_participants_threshold: 3 # 3+ unique participants = important
```

---

## Sample Data Files

### data/raw-messages.json
```json
{
  "collected_at": "2026-03-31T07:00:00Z",
  "lookback_hours": 24,
  "channels": {
    "engineering": {
      "channel_id": "C01ABC123",
      "message_count": 47,
      "messages": [
        {
          "ts": "1743350400.000100",
          "user": "U01USER01",
          "user_name": "alice",
          "text": "We decided to go with PostgreSQL for the new service",
          "thread_ts": null,
          "reply_count": 8,
          "reactions": [{"name": "white_check_mark", "count": 5}],
          "is_bot": false
        }
      ]
    }
  },
  "total_messages": 142
}
```

### data/clustered-topics.json
```json
{
  "clustered_at": "2026-03-31T07:02:00Z",
  "topics": [
    {
      "topic_id": "t001",
      "title": "Database Selection for New Service",
      "importance": "key-decision",
      "channels": ["engineering"],
      "messages": ["1743350400.000100", "1743350400.000200"],
      "participant_count": 6,
      "thread_count": 1,
      "reaction_count": 12
    }
  ],
  "noise_filtered": 15,
  "total_topics": 12
}
```

### data/topic-summaries.json
```json
{
  "summarized_at": "2026-03-31T07:03:00Z",
  "summaries": [
    {
      "topic_id": "t001",
      "title": "Database Selection for New Service",
      "importance": "key-decision",
      "summary": "The team decided to use PostgreSQL for the new payments service after comparing it with DynamoDB. Key factors: need for complex joins, existing team expertise, and cost at expected scale.",
      "decisions": [
        {
          "text": "Use PostgreSQL for the payments service",
          "decided_by": "alice",
          "context": "After 2-day evaluation comparing PostgreSQL vs DynamoDB"
        }
      ],
      "action_items": [
        {
          "assignee": "bob",
          "description": "Set up PostgreSQL RDS instance in staging",
          "deadline": "Friday",
          "source_channel": "engineering"
        }
      ],
      "mentions": ["alice", "bob", "carol"],
      "links": ["https://wiki.internal/db-comparison"]
    }
  ]
}
```

---

## Output: Daily Digest Format

### digests/YYYY-MM-DD.md
```markdown
# Daily Digest — March 31, 2026

**Channels:** #engineering, #product, #general
**Messages:** 142 across 3 channels | **Topics:** 12 | **Participants:** 23

---

## Decisions

### Database Selection for New Service
**Channel:** #engineering | **Decided by:** alice
The team decided to use PostgreSQL for the payments service after comparing
it with DynamoDB. Key factors: complex joins, team expertise, cost at scale.

---

## Action Items

| Assignee | Task | Deadline | Channel |
|----------|------|----------|---------|
| bob | Set up PostgreSQL RDS instance in staging | Friday | #engineering |
| carol | Update API docs with new endpoints | EOD Tuesday | #product |
| dave | Review security audit findings | Next sprint | #engineering |

---

## Key Discussions

### Sprint Retro Takeaways
**Channel:** #engineering | **Participants:** 8
The team discussed improving code review turnaround time...

### Q2 Roadmap Priorities
**Channel:** #product | **Participants:** 5
Product shared updated Q2 priorities focusing on...

---

## FYI / Announcements

- **Office closed Friday** for company offsite (#general, posted by hr-bot)
- **New design system v2 available** (#product, posted by eve)

---

## Activity Stats

| Channel | Messages | Threads | Top Contributor |
|---------|----------|---------|-----------------|
| #engineering | 47 | 12 | alice (9 msgs) |
| #product | 38 | 8 | frank (7 msgs) |
| #general | 57 | 15 | eve (6 msgs) |
```

---

## Workflow Routing

```
collect-messages → check-volume ──[empty]──→ (skip, no digest today)
                                 │
                              [sufficient]
                                 │
                                 ▼
                   cluster-topics → summarize-topics → review-digest
                                                          │
                                                    [revise] ──→ summarize-topics (max 2)
                                                          │
                                                       [publish]
                                                          │
                                                          ▼
                                              compile-digest → publish-digest
```

---

## Schedules

| Schedule | Cron | Workflow |
|----------|------|----------|
| morning-digest | `0 7 * * 1-5` | daily-digest (weekdays at 7 AM) |
| weekly-rollup | `0 8 * * 1` | weekly-rollup (Monday at 8 AM) |

---

## Directory Structure

```
examples/slack-digest/
├── .ao/workflows/
│   ├── agents.yaml
│   ├── phases.yaml
│   ├── workflows.yaml
│   ├── mcp-servers.yaml
│   └── schedules.yaml
├── config/
│   ├── channels.yaml            # Which Slack channels to monitor
│   └── importance-rules.yaml    # Keyword/reaction rules for importance classification
├── data/                        # Runtime data (gitignored except samples)
│   ├── .gitkeep
│   └── history/                 # Archived daily digests for trend tracking
├── digests/                     # Generated daily digest markdown files
│   ├── .gitkeep
│   └── weekly/                  # Weekly rollup digests
├── scripts/
│   └── cleanup-old-digests.sh   # Remove digests older than 90 days
├── CLAUDE.md                    # Agent context document
└── README.md                    # Setup and usage guide
```

---

## AO Features Demonstrated

1. **Scheduled workflows** — daily cron trigger for morning digest, weekly for rollup
2. **Multi-agent pipeline** — 5 agents with distinct roles and model choices
3. **Decision contracts** — check-volume (sufficient/empty), review-digest (publish/revise)
4. **Rework loops** — review-digest can loop back to summarize-topics (max 2 attempts)
5. **MCP server integration** — Slack MCP for real channel reads/posts
6. **Sequential thinking** — topic clustering uses structured reasoning
7. **Model variety** — haiku for I/O, sonnet for moderate reasoning, opus for quality summaries
8. **Filesystem archiving** — daily digest history for weekly rollups and trend analysis
