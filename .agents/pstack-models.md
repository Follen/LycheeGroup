# Project-local pstack model configuration for LycheeGroup (overrides skill defaults).
# One line per role. Delete a line to fall back to the skill default.
# `inherit-parent` or `auto` as a value: the role runs on the parent chat model (omit the subagent `model` and spawn a general-purpose subagent). Alias entries in a panel list still count toward its fan-out.
# T3 Code detected enabled providers:
#   - antigravity: gemini-4-neon (thought_level: low|medium|high|xhigh), gemini-4-carbon (thought_level: low|medium|high), gemini-4-hydrogen (thought_level: low|medium|high|xhigh)
#   - codex: gpt-6.2-sol (reasoningEffort: low|medium|high|xhigh|max|ultra; serviceTier: default|priority|ultrafast), gpt-6.2-astra (reasoningEffort: low|medium|high|xhigh|max|ultra; serviceTier: default|priority), gpt-6.1-terra, gpt-6-luna
#   - cursor (Grok Build): grok-4.7 (reasoning_effort: low|medium|high|xhigh; fastMode: true|false; contextWindow: 256k|500k)
# T3 Code delegate_task mapping:
#   - gpt-6.2-astra-xhigh -> target.providerInstanceId="codex", target.model="gpt-6.2-astra", target.options={reasoningEffort:"xhigh", serviceTier:"default"}
#   - gpt-6.2-astra-high -> target.providerInstanceId="codex", target.model="gpt-6.2-astra", target.options={reasoningEffort:"high", serviceTier:"default"}
#   - gpt-6.2-sol-high -> target.providerInstanceId="codex", target.model="gpt-6.2-sol", target.options={reasoningEffort:"high", serviceTier:"ultrafast"}
#   - gemini-4-neon-xhigh -> target.providerInstanceId="antigravity", target.model="gemini-4-neon", target.options={thought_level:"xhigh"}
#   - gemini-4-neon-high -> target.providerInstanceId="antigravity", target.model="gemini-4-neon", target.options={thought_level:"high"}
#   - gemini-4-hydrogen-high -> target.providerInstanceId="antigravity", target.model="gemini-4-hydrogen", target.options={thought_level:"high"}
#   - gemini-4-carbon-high -> target.providerInstanceId="antigravity", target.model="gemini-4-carbon", target.options={thought_level:"high"}
# defaults: 3
# budget: medium (high)
feature, refactoring: gpt-6.2-astra-xhigh
bug-fix: gpt-6.2-astra-xhigh
perf-issue: gpt-6.2-astra-xhigh
hillclimb: gpt-6.2-astra-xhigh
judgment and prose: gemini-4-neon-xhigh
arena runners: gpt-6.2-astra-xhigh, gemini-4-neon-xhigh, gemini-4-carbon-high
arena cross-judge pool: gemini-4-carbon-high, gpt-6.2-sol-high
swarm workers: gpt-6.2-astra-xhigh
interrogate reviewers: gpt-6.2-sol-high, gemini-4-hydrogen-high, gpt-6.2-astra-high, gemini-4-neon-high
