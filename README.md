# agentic

A collection of agentic-practice skills for Claude Code — reusable, self-contained
tools that extend Claude Code with platform-specific capabilities.

## Skills

| Skill | Description |
|---|---|
| [`terminal-alert`](./skills/terminal-alert/) | Windows toast notifications + taskbar flashing when Claude Code needs user attention |

## Structure

```
agentic/
├── README.md                   ← you are here
└── skills/
    └── terminal-alert/         ← skill folder
        ├── SKILL.md            ← Claude Code skill definition
        ├── README.md           ← detailed docs
        └── scripts/            ← bundled scripts
```

## Installing a skill

Copy the skill folder into `~/.claude/skills/`, then invoke it with `/skill-name`.

```bash
# Example: install terminal-alert
cp -r skills/terminal-alert ~/.claude/skills/terminal-alert
```

Then in Claude Code: `/terminal-alert`
