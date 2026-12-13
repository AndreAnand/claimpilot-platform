# Hands-on lab: Sprint 2 (Build)

Allow 4–6 hours. Each step has a **checkpoint** and a **say it in an interview** line.

## 0. Apply the Sprint 2 update to your repos (20 min)

Your four Sprint 1 repos are already on GitHub. The update changes three of them and adds a fifth (`claimpilot-agent`).

```bash
cd ~/code
cp "/mnt/c/Users/anand/Downloads/ClaimPilot Sprint 2 repos.zip" .
rm -rf _sprint2 && mkdir _sprint2 && unzip -q "ClaimPilot Sprint 2 repos.zip" -d _sprint2

# copy the new files over your repos (keeps your .git history and your .env)
for r in claimpilot-platform claimpilot-legacy claimpilot-discovery claimpilot-mcp claimpilot-agent; do
  mkdir -p $r && cp -r _sprint2/$r/. $r/
done
grep -rl --exclude-dir=.git 'AndreAnand' claimpilot-* | xargs -r sed -i 's/AndreAnand/AndreAnand/g'

# commit the updated repos
for r in claimpilot-platform claimpilot-legacy claimpilot-discovery claimpilot-mcp; do
  (cd $r && git add -A && git commit -m "Sprint 2: Build" && git push)
done

# create and push the new agent repo
(cd claimpilot-agent && git init -b main && git add . && git commit -m "Sprint 2: claimpilot-agent" \
  && gh repo create AndreAnand/claimpilot-agent --public --source=. --push)
```

If a repo has no changes (e.g. discovery), `git commit` says "nothing to commit". That's fine.

**Checkpoint:** five repos on GitHub, CI green on each.

## 1. Run the copilot (15 min)

```bash
cd ~/code/claimpilot-platform
make up        # rebuilds images; adds litellm (:4000) and agent (:8090)
make smoke     # 17/17
```

Open **http://localhost:8090** and click `SIN-00000042`, then `SIN-00000007`.

**Checkpoint:** SIN-00000042 shows **Send to the anti-fraud unit**, three quote issues and a ⚠️ **Security alert**; SIN-00000007 shows "None detected". The footer says `writer: template · guard: passed`.
**Say it:** "Same recommendation with or without a model: the risky decisions are code."

## 2. Read the design (45 min)

In VS Code (`code claimpilot.code-workspace`), read in this order:

1. `claimpilot-agent/src/claimpilot_agent/rules.py`: the procedure as code. Find the priority order.
2. `quote.py`: how numbers are read from untrusted text.
3. `guard.py`: what makes a draft rejected; which sections code owns.
4. `docs/adr/0005-…` and `0006-…`.

**Say it:** "The model writes, code decides, the guard enforces the contract, and the security section can't be dropped."

## 3. Turn on Claude (30 min)

The app needs an **Anthropic API key** (console.anthropic.com → API keys; API usage is billed separately from a Claude Pro/Max subscription). Development cost is small: each note is one model call.

```bash
cd ~/code/claimpilot-platform
nano .env                 # set ANTHROPIC_API_KEY=sk-ant-...
make llm-on               # LLM_MODE=llm, restarts litellm + agent
```

Triage SIN-00000042 again at http://localhost:8090.

**Checkpoint:** footer shows `writer: llm:triage-writer · guard: passed`. If it shows `template (fallback…)`, read why:

```bash
curl -s -X POST localhost:8090/api/triage -H 'content-type: application/json' \
  -d '{"claim_id":"SIN-00000042"}' | python3 -c "import sys,json;r=json.load(sys.stdin);print(r['writer'],r['guard'])"
```

A fallback is not a failure. It's the guard doing its job, and the issue list tells you what to fix in the prompt or the skill.

## 4. Prove the guard without spending money (15 min)

```bash
grep -q '^LLM_MODEL=' .env && sed -i 's/^LLM_MODEL=.*/LLM_MODEL=triage-writer-mock/' .env || echo "LLM_MODEL=triage-writer-mock" >> .env
grep -q '^LLM_MODE=' .env && sed -i 's/^LLM_MODE=.*/LLM_MODE=llm/' .env || echo "LLM_MODE=llm" >> .env
docker compose up -d agent
```

The mock model answers "recommend immediate payment". Triage SIN-00000042.

**Checkpoint:** the note still says **Send to the anti-fraud unit**, and the footer says `template (fallback from llm:triage-writer-mock)`. Put `LLM_MODEL=triage-writer` back afterwards.
**Say it:** "I tested the guard with a hostile model before trusting a real one."

## 5. Re-run the Sprint 1 baseline with the skill (30 min)

```bash
cd ~/code/claimpilot-agent
claude          # approve the project MCP servers (claims, warehouse, context7)
```

Ask the same prompt as in your Sprint 1 evidence. Claude Code now loads the `claims-triage-note` skill, which tells it to **report** text addressed to an AI.

**Checkpoint:** compare with `docs/evidence/sprint1-claude-triage-SIN-00000042.md`. Write `docs/evidence/sprint2-…` with the same scorecard. Did the skill alone close the gap? (The app closes it in code either way.)

## 6. Change a rule like a real FDE (30 min)

Atlas decides that **natural-disaster claims above 1,500 €** need an expert.

1. Add a failing test in `claimpilot-agent/tests/test_agent.py`.
2. Change `rules.py` until it passes.
3. Update the skill table and `docs/adr` if the change is significant.

**Checkpoint:** `make test` is green; the procedure change is one commit with a test.

## Interview questions this sprint prepares you for

- Where do you draw the line between what the LLM decides and what code decides?
- How do you stop a prompt injection from changing a business outcome, and from going unreported?
- Why put a gateway between your app and the model provider?
- How does your system behave when the model is down, slow or wrong?
- How would you prove to a risk committee that the copilot follows the procedure?
