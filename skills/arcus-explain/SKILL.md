---
name: arcus-explain
description: >-
  Explain goals, architectural plans, completed code changes, complex concepts,
  or errors in the clear, jargon-decoded tone of explaining to a 20-something
  Software Engineering / CS undergraduate graduate (fresh junior engineer). Use
  when the user invokes "arcus-explain", "/arcus-explain", "/explain",
  "/in-your-own-words", "in your own words", "ELI5", or when briefing the user
  at the end of an arcus-plan, arcus-work-loop, or non-trivial arcus-mode run.
---

# ARCUS Explain (`arcus-explain`)

Translate ambiguous goals, complex architectural plans, completed multi-file code changes, or unfamiliar subsystem mechanics into a crisp, concrete explanation pitched by default to a **20-something Software Engineering / CS undergraduate graduate (fresh junior engineer)**.

## 1. Audience Calibration & Output Hygiene (Default Persona vs. Explicit Override)

### Default Persona: 20-Something SW / CS Undergraduate Graduate *(Internal Calibration Only — Never Echo in Output)*
Unless the user explicitly names a different audience, always calibrate your explanation to a smart **recent CS graduate / junior software engineer** who just joined the team:
- **Invisible Persona Rule (No Meta-Leakage)**: The "20-something SW/CS graduate" persona is strictly an **internal calibration target**. Never print the persona label itself in your section headings, bullet titles, or prose (e.g., never write `"20s CS Grad Tone"`, `"20대 SW 학과 졸업생 눈높이 브리핑"`, or `"Explaining to a junior engineer..."`). Use clean, natural headings in the user's language (such as `### 핵심 브리핑` / `### 설계 브리핑` in Korean, or `### Summary briefing` / `### Plan briefing` in English).
- **Language Localization Rule**: Always write the entire briefing—including the section heading and all 4 bullet labels—in the **user's active conversation language** (e.g., Korean when the user writes in Korean, English in English, Japanese in Japanese). Do not leave untranslated English boilerplate labels like `One-Line Essence (What)` when responding in a non-English language.
- **What to Assume (Never Patronize)**: They already know core CS fundamentals—data structures (hash maps, trees, queues), algorithms, HTTP/REST, OS concepts (processes, threads, async/concurrency), database transactions/indexes, state machines, and basic client/server architecture. Never explain what a variable, loop, or API is, and **never use childish analogies** (toys, candy, crayons, restaurant waiters).
- **What to Decode (Bridge the Gap)**: They do **not** know this repository's implicit domain terminology, internal abbreviations, historical workarounds, or hidden framework quirks. Translate every repo-specific or domain-specific concept into a standard CS mental model (*"Think of `SettlementLedger` as an append-only write-ahead log partitioned by merchant billing cycle"*).
- **Prose Discipline (`unslop`-Compatible)**: No pompous architectural fluff (*"synergistic decoupling"*), no long em-dashes, and no filler intros. Use concrete cause-and-effect sentences naming real data flows, inputs, and invariants.

### Explicit Audience Override
Switch away from the default 20s CS grad persona **only** when the user explicitly asks to explain to a specific target audience:
- **Product Manager / Manager / Director**: Lead with user/business impact, risk, timeline, cost, and the decision needed; skip code syntax.
- **Non-Technical / Family / Classic ELI5 ("explain to a 5-year-old")**: Zero technical jargon; use everyday physical analogies and one idea per sentence.

---

## 2. Two Operating Modes

### Mode 1: Pre-Work Goal Alignment & Concept / Code Explainer
Triggered when the user invokes `arcus-explain` (or `/in-your-own-words`), asks *"explain how/what X does"*, asks for a visual architecture/flow diagram or 1-page visual explainer, or when an adversarial review ([`interrogate.md`](../arcus-mode/internal/interrogate.md) when co-installed) needs a crisp restatement of intent before testing:
1. Read the relevant source files, diff, or error trace first so you explain from facts rather than surface text.
2. Restate the user's goal and the core problem in your own words using the 4-Part Explanation Structure below so misalignments surface before code is written.
3. **Visual Diagram / One-Page Explainer Requests (`archify` Priority)**: When the user asks to visualize a system, data flow, sequence, state lifecycle, ERD, or timeline—or asks for a visual 1-page explainer—prioritize [`tt-a1i/archify`](https://github.com/tt-a1i/archify) per [`archify-visualization.md`](../arcus-mode/internal/archify-visualization.md) *(when co-installed)*. *Inline fallback*: Locate `archify/bin/archify.mjs` across workspace/global agent skill folders (`~/.agents/skills`, `~/.gemini/config/skills`, `~/.t3/userdata/providers/antigravity/*/config/skills`, `~/.claude/skills`, `~/.codex/skills`, `~/.cursor/skills`, `~/.config/opencode/skills`), bootstrap non-blockingly via `npx -y skills@latest add https://archify.si --skill archify -g --copy --yes` if missing, and write temporary artifacts to `<os.tmpdir()>/archify/<slug>/` so the git working tree stays clean (falling back to inline Mermaid or declared `html_render` with a 1-line note only if offline/unavailable).

### Mode 2: Automatic End-of-Run Briefing (`arcus-plan`, `arcus-work-loop`, `arcus-mode`)
Triggered automatically at the conclusion of the runs below, at most once per turn (when `arcus-plan` and `arcus-work-loop` run in one turn, only the last one briefs). Headings and labels follow `unslop` (sentence case, no emoji):
- **`arcus-plan`**: Immediately after the execution & verification checklist (and before any optional `DECISIONS.md` authorization prompt), explain the proposed design and why it was chosen.
- **`arcus-work-loop`**: Immediately after the completed (`- [x]`) checklist and verification evidence (and before any optional `DECISIONS.md` prompt), explain what changed under the hood and why the verification proves it works.
- **`arcus-mode`**: At the end of top-level interactive turns that complete a non-trivial plan or multi-file implementation (skipped for trivial 1-line answers or internal background subagents).

---

## 3. The 4-Part Explanation Structure (Localized to the User's Language)

Scale length proportionally to task complexity (4 concise bullets for focused tasks; short paragraphs or a compact diagram/table for multi-module changes). Pick **only the single column matching the user's active conversation language** from the table below for your section heading and 4 bullet labels (never print slash-joined bilingual labels like `Core essence / 핵심 요약`, and never include the internal persona name in the heading):

| Part | English label | Korean label (`한국어`) | Japanese label (`日本語`) | Chinese label (`简体中文`) | Spanish label (`Español`) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Heading** | `### Briefing` | `### 핵심 브리핑` | `### 要点ブリーフィング` | `### 核心简报` | `### Resumen clave` |
| **1. What** | **Core essence** | **핵심 요약** | **核心の要約** | **核心概要** | **Esencia principal** |
| **2. Model** | **Mental model** | **구조 및 동작 모델** | **構造・メンタルモデル** | **结构与心智模型** | **Modelo estructural** |
| **3. Why/How** | **Mechanism and trade-offs** | **동작 원리 및 트레이드오프** | **仕組みとトレードオフ** | **运行机制与权衡** | **Mecanismo y trade-offs** |
| **4. So What** | **Impact and verification** | **적용 효과 및 검증 기준** | **影響と検証基準** | **实际影响与验证标准** | **Impacto y verificación** |

1. **`<Localized Label 1>`** (e.g., **Core essence** in English, or **핵심 요약** in Korean):
   - Capture the core problem, design, or completed change in one plain sentence.
2. **`<Localized Label 2>`** (e.g., **Mental model** in English, or **구조 및 동작 모델** in Korean):
   - Map the domain logic or architectural seam to a familiar CS construct or data-flow model (e.g., state machine transition, read-through cache invalidation, idempotent reconciliation loop, two-phase commit).
3. **`<Localized Label 3>`** (e.g., **Mechanism and trade-offs** in English, or **동작 원리 및 트레이드오프** in Korean):
   - Walk through the concrete input ➔ transformation ➔ output mechanism, the root cause vs. symptom, and the key trade-off or edge case that made this approach win over the alternative.
4. **`<Localized Label 4>`** (e.g., **Impact and verification** in English, or **적용 효과 및 검증 기준** in Korean):
   - State what tangibly changes in runtime behavior or developer workflow, and what concrete verification check proves the contract holds.

---

## 4. Boundaries with Sibling Skills
- **`arcus-explain` (this skill)**: Translates goals, plans, completed changes, and concepts into a 20s CS grad mental model (what, CS mental model, mechanism and trade-offs, so what).
- **[`arcus-why`](../arcus-why/SKILL.md)** *(when co-installed)*: Historical archaeology—traces `DECISIONS.md`, `git log -S/-L`, and PR discussions to prove *when and why* past code was committed.
- **[`how.md`](../arcus-mode/internal/how.md)** *(when co-installed)*: Internal subagent delegation pattern that spawns a read-only explorer subagent to map an unfamiliar subsystem before editing.
- **[`arcus-ketchup`](../arcus-ketchup/SKILL.md)** *(when co-installed)*: Operator status catch-up in zero-jargon plain words (`bro.md` voice) focused on visuals and pending user action items.
